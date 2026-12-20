import Foundation
import Metal
import simd

// Renders the opaque static scene once from the sun into a height map. The loader compares
// each surface against it, so shadows cost one texture and no extra geometry or passes.
enum ShadowMap {
    // The map covers the given box. Casters outside it still shadow whatever falls inside.
    static func bake(meshes: [RawMesh], sun: V3, texel: Float, region: (V3, V3), to url: URL) -> PackShadow? {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        let right = simd_normalize(simd_cross(V3(0, 1, 0), sun))
        let up = simd_cross(sun, right)
        var lo = V3(repeating: .infinity), hi = V3(repeating: -.infinity)
        // Heights span only the box, for precision. Anything nearer the sun clamps to the top.
        for i in 0..<8 {
            let p = V3(i & 1 == 0 ? region.0.x : region.1.x, i & 2 == 0 ? region.0.y : region.1.y, i & 4 == 0 ? region.0.z : region.1.z)
            lo.x = min(lo.x, simd_dot(p, right))
            hi.x = max(hi.x, simd_dot(p, right))
            lo.y = min(lo.y, simd_dot(p, up))
            hi.y = max(hi.y, simd_dot(p, up))
            lo.z = min(lo.z, simd_dot(p, sun))
            hi.z = max(hi.z, simd_dot(p, sun))
        }
        guard lo.z < hi.z else { return nil }
        lo -= V3(texel, texel, 1)
        hi += V3(texel, texel, 1)
        let width = min(16384, Int(((hi.x - lo.x) / texel).rounded(.up)))
        let height = min(16384, Int(((hi.y - lo.y) / texel).rounded(.up)))
        let span = hi - lo
        // Rows of world to (s, t, height), with t running down the image.
        let rows = [
            SIMD4(right.x / span.x, right.y / span.x, right.z / span.x, -lo.x / span.x),
            SIMD4(-up.x / span.y, -up.y / span.y, -up.z / span.y, hi.y / span.y),
            SIMD4(sun.x / span.z, sun.y / span.z, sun.z / span.z, -lo.z / span.z)
        ]
        let clip = simd_float4x4(rows: [rows[0] * 2 - SIMD4(0, 0, 0, 1), -(rows[1] * 2 - SIMD4(0, 0, 0, 1)), rows[2], SIMD4(0, 0, 0, 1)])
        let source = """
        #include <metal_stdlib>
        using namespace metal;
        vertex float4 cast(const device packed_float3 *points [[buffer(0)]], constant float4x4 &m [[buffer(1)]],
                           uint id [[vertex_id]]) {
            return m * float4(float3(points[id]), 1);
        }
        """
        guard let library = try? device.makeLibrary(source: source, options: nil) else { return nil }
        let pipeline = MTLRenderPipelineDescriptor()
        pipeline.vertexFunction = library.makeFunction(name: "cast")
        pipeline.depthAttachmentPixelFormat = .depth32Float
        let depthState = MTLDepthStencilDescriptor()
        depthState.depthCompareFunction = .greater
        depthState.isDepthWriteEnabled = true
        let target = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        target.usage = .renderTarget
        target.storageMode = .private
        guard let state = try? device.makeRenderPipelineState(descriptor: pipeline),
              let depth = device.makeDepthStencilState(descriptor: depthState),
              let texture = device.makeTexture(descriptor: target),
              let readback = device.makeBuffer(length: width * height * 4, options: .storageModeShared),
              let commands = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = texture
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.setRenderPipelineState(state)
        encoder.setDepthStencilState(depth)
        encoder.setCullMode(.none)
        encoder.setDepthClipMode(.clamp)
        var matrix = clip
        encoder.setVertexBytes(&matrix, length: 64, index: 1)
        for mesh in meshes where !mesh.indices.isEmpty {
            var points: [Float] = []
            points.reserveCapacity(mesh.positions.count * 3)
            for p in mesh.positions { points += [p.x, p.y, p.z] }
            guard let vertices = device.makeBuffer(bytes: points, length: points.count * 4, options: .storageModeShared),
                  let indices = device.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * 4, options: .storageModeShared)
            else { return nil }
            encoder.setVertexBuffer(vertices, offset: 0, index: 0)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indices.count, indexType: .uint32,
                                          indexBuffer: indices, indexBufferOffset: 0)
        }
        encoder.endEncoding()
        guard let blit = commands.makeBlitCommandEncoder() else { return nil }
        blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: width, height: height, depth: 1), to: readback, destinationOffset: 0,
                  destinationBytesPerRow: width * 4, destinationBytesPerImage: width * height * 4)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return nil }
        let floats = readback.contents().bindMemory(to: Float.self, capacity: width * height)
        var heights = [UInt16](repeating: 0, count: width * height)
        for i in 0..<(width * height) { heights[i] = UInt16(min(65535, (floats[i] * 65535).rounded(.up))) }
        let packed = PackCodec.compress(heights.withUnsafeBytes { Data($0) })
        try! packed.write(to: url)
        return PackShadow(file: url.lastPathComponent, width: width, height: height, texel: texel, depth: span.z,
                          matrix: rows.flatMap { [$0.x, $0.y, $0.z, $0.w] }, fileBytes: packed.count,
                          residentBytes: width * height * 2)
    }
}
