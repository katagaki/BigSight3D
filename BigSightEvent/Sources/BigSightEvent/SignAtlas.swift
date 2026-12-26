import CoreText
import Foundation
import MetalKit

// Sign lettering, one array slice per text. Unused slices are recycled each time the surroundings are rebuilt.
final class SignAtlas: @unchecked Sendable {
    static let width = 288, height = 96, capacity = 256, levels = 4
    let texture, prints: MTLTexture
    private var slices: [String: Int] = [:], used = Set<String>(), free = Array((0..<capacity).reversed())
    private let font: CTFont

    init?(_ device: MTLDevice) {
        let d = MTLTextureDescriptor()
        d.textureType = .type2DArray
        d.pixelFormat = .r8Unorm
        d.width = Self.width
        d.height = Self.height
        d.arrayLength = Self.capacity
        d.mipmapLevelCount = Self.levels
        d.usage = .shaderRead
        let url = Bundle.module.url(forResource: "prints", withExtension: "png")!
        guard let texture = device.makeTexture(descriptor: d),
              let prints = try? MTKTextureLoader(device: device).newTexture(URL: url, options: [.SRGB: true, .generateMipmaps: true]) else { return nil }
        self.prints = prints
        self.texture = texture
        font = CTFontCreateUIFontForLanguage(.emphasizedSystem, 64, "ja" as CFString)!
    }

    func begin() { used.removeAll() }

    func slice(_ text: String) -> Int? {
        used.insert(text)
        if let known = slices[text] { return known }
        if free.isEmpty {
            for (old, slice) in slices where !used.contains(old) {
                slices[old] = nil
                free.append(slice)
            }
        }
        guard let slice = free.popLast() else { return nil }
        slices[text] = slice
        draw(text, slice)
        return slice
    }

    private func draw(_ text: String, _ slice: Int) {
        var width = Self.width, height = Self.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { bytes in
            guard let c = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
            ]))
            let wide = CTLineGetTypographicBounds(line, nil, nil, nil), scale = min(1, 274 / max(1, wide))
            c.translateBy(x: (CGFloat(width) - wide * scale) / 2, y: 25)
            c.scaleBy(x: scale, y: 1)
            CTLineDraw(line, c)
        }
        for level in 0..<Self.levels {
            texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: level, slice: slice, withBytes: pixels, bytesPerRow: width, bytesPerImage: 0)
            let (w, h) = (width / 2, height / 2)
            pixels = (0..<w * h).map { i in
                let x = i % w * 2, y = i / w * 2
                return UInt8((Int(pixels[y * width + x]) + Int(pixels[y * width + x + 1]) + Int(pixels[(y + 1) * width + x]) + Int(pixels[(y + 1) * width + x + 1])) / 4)
            }
            (width, height) = (w, h)
        }
    }
}
