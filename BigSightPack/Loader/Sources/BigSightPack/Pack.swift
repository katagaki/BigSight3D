import Foundation
import simd

public struct PackConfiguration: Sendable {
    // Bytes of tile geometry and textures kept resident, including the always-loaded base.
    public var memoryBudget = 416 << 20
    public var maxConcurrentLoads = 2
    // Scales the mid and near load radii.
    public var radiusScale: Float = 1
    // Shared-mesh instances such as trees are drawn within this distance.
    public var propDistance: Float = 1200
    // Drops this many top mip levels from textures larger than 256 pixels.
    public var skippedTextureLevels = 0
    public var sampleCount = 4
    public var enabledLayers: Set<String> = []
    // Other floors count as this many times farther away.
    public var verticalWeight: Float = 2.5
    public init() {}

    // Keeps the whole site resident when the process has the room, and streams otherwise.
    public static func fitted(toAvailable bytes: Int) -> PackConfiguration {
        var configuration = PackConfiguration()
        if bytes >= 1200 << 20 {
            configuration.memoryBudget = 640 << 20
            configuration.radiusScale = 8
        }
        return configuration
    }
}

public final class Pack: @unchecked Sendable {
    public let url: URL
    public let manifest: PackManifest
    public let navigationData: Data

    public init(url: URL) throws {
        self.url = url
        let file = url.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: file) else { throw PackError.missing(file.path) }
        let manifest = try JSONDecoder().decode(PackManifest.self, from: data)
        guard manifest.format == "bigsight.pack", manifest.version == PackManifest.currentVersion else {
            throw PackError.unsupported("package version \(manifest.version)")
        }
        self.manifest = manifest
        PackCodec.deflate = manifest.compression == "deflate"
        navigationData = try Data(contentsOf: url.appendingPathComponent(manifest.navigation.file), options: .mappedIfSafe)
    }

    public func makeNavigation() throws -> PackNavigation {
        try PackNavigation(data: navigationData, info: manifest.navigation)
    }

    public func spawn(named name: String) -> PackSpawn? {
        manifest.spawnPoints.first { $0.name == name } ?? manifest.spawnPoints.first { $0.name.contains(name) }
    }

    public var entrances: [PackSpawn] { manifest.spawnPoints.filter(\.entrance) }

    public func area(at p: SIMD3<Float>) -> PackArea? {
        manifest.areas.first { area in
            guard p.y >= area.minY - 0.2 && p.y < area.maxY else { return false }
            var inside = false
            let o = area.outline
            var j = o.count - 2
            for i in stride(from: 0, to: o.count - 1, by: 2) {
                if (o[i + 1] > p.z) != (o[j + 1] > p.z), p.x < (o[j] - o[i]) * (p.z - o[i + 1]) / (o[j + 1] - o[i + 1]) + o[i] {
                    inside.toggle()
                }
                j = i
            }
            return inside
        }
    }
}
