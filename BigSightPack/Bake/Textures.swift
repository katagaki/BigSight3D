import AppKit
import CryptoKit
import ImageIO
import simd

final class TextureStore {
    struct Entry {
        var hash: String
        var width: Int
        var height: Int
        var repeats: Bool
        var block: Int
        var alpha: Bool
        var image: CGImage
    }

    let surfaceLimit: Int
    let signLimit: Int
    var sharpLoss = 2.0
    // WebGPU needs whole blocks at full size.
    var aligned = false
    var cacheDirectory: URL?
    var maxJobs = max(1, ProcessInfo.processInfo.activeProcessorCount / 2)
    static let ktxzMagic: UInt32 = 0x5A58_544B
    private(set) var entries: [Entry] = []
    private var byObject: [ObjectIdentifier: (Int?, Bool, Bool)] = [:]
    private var byHash: [String: Int] = [:]
    private var retained: [NSImage] = []

    init(surfaceLimit: Int, signLimit: Int) {
        self.surfaceLimit = surfaceLimit
        self.signLimit = signLimit
    }

    private static func context(_ width: Int, _ height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    private static func scaled(_ image: CGImage, _ width: Int, _ height: Int, flipped: Bool = false) -> CGContext {
        let ctx = context(width, height)
        ctx.interpolationQuality = .high
        if flipped {
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.scaleBy(x: 1, y: -1)
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx
    }

    // Returns the texture index, whether it needs blending and whether it needs an alpha test.
    func add(_ image: NSImage, repeats: Bool, limit: Int? = nil, block: Int? = nil) -> (Int?, Bool, Bool) {
        if let known = byObject[ObjectIdentifier(image)] { return known }
        retained.append(image)
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return (nil, false, false) }
        let limit = limit ?? (repeats ? surfaceLimit : signLimit)
        let block = block ?? (repeats ? 8 : 4)
        let scale = min(1, Double(limit) / Double(max(source.width, source.height)))
        // Whole ASTC blocks at every size keep tiled edges aligned.
        let width = max(4, Int((Double(source.width) * scale / 4).rounded()) * 4)
        let height = max(4, Int((Double(source.height) * scale / 4).rounded()) * 4)
        let ctx = TextureStore.scaled(source, width, height)
        let bytes = UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: width * height * 4)
        var partial = 0, clear = 0
        for i in stride(from: 3, to: bytes.count, by: 4) {
            if bytes[i] < 16 { clear += 1 } else if bytes[i] < 240 { partial += 1 }
        }
        let pixels = width * height
        let blended = partial * 50 > pixels
        let cutout = !blended && (clear + partial) * 2000 > pixels
        var hasher = SHA256()
        hasher.update(bufferPointer: UnsafeRawBufferPointer(bytes))
        hasher.update(data: Data([UInt8(repeats ? 1 : 0), UInt8(block), UInt8(width & 255), UInt8(width >> 8), UInt8(height & 255), UInt8(height >> 8)]))
        let hash = hasher.finalize().prefix(10).map { String(format: "%02x", $0) }.joined()
        let index: Int
        if let known = byHash[hash] {
            index = known
        } else {
            index = entries.count
            byHash[hash] = index
            entries.append(Entry(hash: hash, width: width, height: height, repeats: repeats, block: block,
                                 alpha: blended || cutout,
                                 // ImageIO writes ASTC rows bottom-up.
                                 image: TextureStore.scaled(source, width, height, flipped: true).makeImage()!))
        }
        let result = (Optional(index), blended, cutout)
        byObject[ObjectIdentifier(image)] = result
        return result
    }

    private static func astc(_ image: CGImage, block: Int) -> Data {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, "org.khronos.astc" as CFString, 1, nil)!
        let options: [CFString: Any] = [kCGImagePropertyEncoder: kCGImagePropertyASTCEncoder,
                                        kCGImagePropertyASTCBlockSize: block == 8 ? 0x88 : 0x44,
                                        kCGImageDestinationLossyCompressionQuality: 0.9]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        precondition(CGImageDestinationFinalize(destination) && data.length > 16, "ASTC encoding failed")
        let bytes = data as Data
        precondition(Int(bytes[4]) == block, "ASTC encoder ignored the block size")
        return bytes
    }

    private static func pixels(_ image: CGImage) -> [UInt8] {
        let ctx = context(image.width, image.height)
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Array(UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: image.width * image.height * 4))
    }

    // Root mean square colour error of a coarse encoding, in 8-bit steps.
    private static func loss(_ encoded: Data, of image: CGImage) -> Double {
        guard let source = CGImageSourceCreateWithData(encoded as CFData, nil),
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil),
              decoded.width == image.width, decoded.height == image.height else { return .infinity }
        let a = pixels(image), b = pixels(decoded)
        var sum = 0.0
        let row = image.width * 4
        for y in 0..<image.height {
            for x in 0..<row where x % 4 != 3 {
                let d = Double(a[y * row + x]) - Double(b[(image.height - 1 - y) * row + x])
                sum += d * d
            }
        }
        return (sum / Double(a.count / 4 * 3)).squareRoot()
    }

    // BC1, or BC3 when the image has alpha, for desktop GPUs that cannot decode ASTC.
    private static func bc(_ image: CGImage, alpha: Bool) -> Data {
        let source = pixels(image)
        let width = image.width, height = image.height
        let across = (width + 3) / 4, down = (height + 3) / 4
        var out = Data(capacity: across * down * (alpha ? 16 : 8))
        var block = [SIMD4<Float>](repeating: .zero, count: 16)
        func put<T>(_ value: T) { withUnsafeBytes(of: value) { out.append(contentsOf: $0) } }
        for by in 0..<down {
            for bx in 0..<across {
                var lo = SIMD4<Float>(repeating: 255), hi = SIMD4<Float>(repeating: 0), mean = SIMD4<Float>.zero
                for k in 0..<16 {
                    let x = min(width - 1, bx * 4 + k % 4), y = height - 1 - min(height - 1, by * 4 + k / 4)
                    let o = (y * width + x) * 4
                    let a = Float(source[o + 3])
                    let scale = a > 0 ? 255 / a : 0
                    let p = SIMD4(min(255, Float(source[o]) * scale), min(255, Float(source[o + 1]) * scale), min(255, Float(source[o + 2]) * scale), a)
                    block[k] = p
                    lo = simd_min(lo, p)
                    hi = simd_max(hi, p)
                    mean += p
                }
                mean /= 16
                if alpha {
                    let a0 = UInt8(hi.w), a1 = UInt8(lo.w)
                    var bits: UInt64 = 0
                    if a0 > a1 {
                        for k in 0..<16 {
                            let t = Int(((hi.w - block[k].w) / (hi.w - lo.w) * 7).rounded())
                            let index = t == 0 ? 0 : (t == 7 ? 1 : t + 1)
                            bits |= UInt64(index) << UInt64(k * 3)
                        }
                    }
                    put(a0)
                    put(a1)
                    for k in 0..<6 { put(UInt8(truncatingIfNeeded: bits >> UInt64(k * 8))) }
                }
                var covG: Float = 0, covB: Float = 0
                for p in block {
                    covG += (p.x - mean.x) * (p.y - mean.y)
                    covB += (p.x - mean.x) * (p.z - mean.z)
                }
                let inset = (hi - lo) / 16
                var a = hi - inset, b = lo + inset
                if covG < 0 { swap(&a.y, &b.y) }
                if covB < 0 { swap(&a.z, &b.z) }
                func pack(_ c: SIMD4<Float>) -> UInt16 {
                    UInt16((c.x * 31 / 255).rounded()) << 11 | UInt16((c.y * 63 / 255).rounded()) << 5 | UInt16((c.z * 31 / 255).rounded())
                }
                func unpack(_ v: UInt16) -> SIMD3<Float> {
                    SIMD3(Float(v >> 11) * 255 / 31, Float((v >> 5) & 63) * 255 / 63, Float(v & 31) * 255 / 31)
                }
                var c0 = pack(a), c1 = pack(b)
                if c0 < c1 { swap(&c0, &c1) }
                var bits: UInt32 = 0
                if c0 > c1 {
                    let p0 = unpack(c0), p1 = unpack(c1)
                    let axis = p1 - p0, length = simd_length_squared(axis)
                    for k in 0..<16 {
                        let p = SIMD3(block[k].x, block[k].y, block[k].z)
                        let t = Int((simd_dot(p - p0, axis) / length * 3).rounded())
                        let index: UInt32 = t <= 0 ? 0 : (t >= 3 ? 1 : UInt32(t + 1))
                        bits |= index << UInt32(k * 2)
                    }
                }
                put(c0)
                put(c1)
                put(bits)
            }
        }
        return out
    }

    private static func ktx(_ format: UInt32, _ width: Int, _ height: Int, _ levels: [Data]) -> Data {
        var file = Data([0xAB, 0x4B, 0x54, 0x58, 0x20, 0x31, 0x31, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A])
        func put(_ value: UInt32) { withUnsafeBytes(of: value) { file.append(contentsOf: $0) } }
        for value: UInt32 in [0x04030201, 0, 1, 0, format, 0x1908, UInt32(width), UInt32(height), 0, 0, 1, UInt32(levels.count), 0] { put(value) }
        for level in levels {
            put(UInt32(level.count))
            file.append(level)
            while file.count % 4 != 0 { file.append(0) }
        }
        return file
    }

    private static func packKTX(_ raw: Data) -> Data {
        var header = Data(capacity: 8)
        var magic = ktxzMagic, size = UInt32(raw.count)
        withUnsafeBytes(of: &magic) { header.append(contentsOf: $0) }
        withUnsafeBytes(of: &size) { header.append(contentsOf: $0) }
        return header + PackCodec.compress(raw)
    }

    // KTX 1.1 with sRGB ASTC and a full mip chain, compressed on disk with KTXZ.
    func write(to directory: URL, used: Set<Int>) -> [PackTexture] {
        var result = [PackTexture?](repeating: nil, count: entries.count)
        let lock = NSLock()
        let semaphore = DispatchSemaphore(value: maxJobs)
        let group = DispatchGroup()
        let queue = DispatchQueue.global(qos: .userInitiated)
        let codecTag = PackCodec.deflate ? "d" : "l"
        if let cacheDirectory {
            try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        }
        for i in 0..<entries.count {
            let e = entries[i]
            let name = "textures/\(e.hash).ktx"
            if !used.contains(i) {
                result[i] = PackTexture(file: name, width: e.width, height: e.height, mipmaps: 1,
                                        format: e.block == 8 ? "astc-8x8-srgb" : "astc-4x4-srgb",
                                        bytes: 0, alpha: e.alpha)
                continue
            }
            semaphore.wait()
            group.enter()
            queue.async {
                defer {
                    semaphore.signal()
                    group.leave()
                }
                autoreleasepool {
                    let cacheKey = "\(e.hash)-\(e.block)-\(self.aligned ? 1 : 0)-\(codecTag)-\(Int(self.sharpLoss * 10))"
                    let metaURL = self.cacheDirectory?.appendingPathComponent(cacheKey + ".json")
                    let astcCacheURL = self.cacheDirectory?.appendingPathComponent(cacheKey + ".ktx")
                    let bcCacheURL = self.cacheDirectory?.appendingPathComponent(cacheKey + ".bc.ktx")

                    if let metaURL, let astcCacheURL,
                       let metaData = try? Data(contentsOf: metaURL),
                       let cached = try? JSONDecoder().decode(PackTexture.self, from: metaData),
                       let astcPacked = try? Data(contentsOf: astcCacheURL),
                       (!self.aligned || (bcCacheURL.flatMap { try? Data(contentsOf: $0) } != nil)) {
                        try! astcPacked.write(to: directory.appendingPathComponent(name))
                        if self.aligned, let bcCacheURL, let bcPacked = try? Data(contentsOf: bcCacheURL) {
                            try! bcPacked.write(to: directory.appendingPathComponent("textures-bc/\(e.hash).ktx"))
                        }
                        lock.lock()
                        result[i] = cached
                        lock.unlock()
                        return
                    }

                    var block = e.block
                    var first: Data?
                    if self.aligned && (e.width % 8 != 0 || e.height % 8 != 0) { block = 4 }
                    if block == 8 {
                        let coarse = TextureStore.astc(e.image, block: 8)
                        if TextureStore.loss(coarse, of: e.image) > self.sharpLoss { block = 4 } else { first = coarse.dropFirst(16) }
                    }
                    var levels: [Data] = []
                    var fallback: [Data] = []
                    var width = e.width, height = e.height
                    var image = e.image
                    while true {
                        levels.append(levels.isEmpty && first != nil ? first! : TextureStore.astc(image, block: block).dropFirst(16))
                        if self.aligned { fallback.append(TextureStore.bc(image, alpha: e.alpha)) }
                        if width == 1 && height == 1 { break }
                        width = max(1, width / 2)
                        height = max(1, height / 2)
                        image = TextureStore.scaled(image, width, height).makeImage()!
                    }
                    let astcPacked = TextureStore.packKTX(TextureStore.ktx(block == 8 ? 0x93D7 : 0x93D0, e.width, e.height, levels))
                    try! astcPacked.write(to: directory.appendingPathComponent(name))
                    if let astcCacheURL { try? astcPacked.write(to: astcCacheURL) }

                    var item = PackTexture(file: name, width: e.width, height: e.height, mipmaps: levels.count,
                                           format: block == 8 ? "astc-8x8-srgb" : "astc-4x4-srgb",
                                           bytes: levels.reduce(0) { $0 + $1.count }, alpha: e.alpha)
                    if !fallback.isEmpty {
                        let bcPacked = TextureStore.packKTX(TextureStore.ktx(e.alpha ? 0x8C4F : 0x8C4C, e.width, e.height, fallback))
                        try! bcPacked.write(to: directory.appendingPathComponent("textures-bc/\(e.hash).ktx"))
                        if let bcCacheURL { try? bcPacked.write(to: bcCacheURL) }
                        item.fallbackBytes = fallback.reduce(0) { $0 + $1.count }
                    }
                    if let metaURL, let encoded = try? JSONEncoder().encode(item) { try? encoded.write(to: metaURL) }
                    lock.lock()
                    result[i] = item
                    lock.unlock()
                }
            }
        }
        group.wait()
        return result.map { $0! }
    }
}
