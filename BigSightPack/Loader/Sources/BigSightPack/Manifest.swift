import Foundation

public struct PackBox: Codable, Hashable, Sendable {
    public var min: [Float]
    public var max: [Float]
    public init(min: [Float], max: [Float]) {
        self.min = min
        self.max = max
    }
}

public struct PackCoordinates: Codable, Sendable {
    public var units = "metre"
    public var handedness = "right"
    public var up = "+Y"
    public var east = "+X"
    public var south = "+Z"
    public var frontFace = "counterclockwise"
    public var uvOrigin = "top-left"
    public var yaw = "radians about +Y, zero faces -Z (north), positive turns towards -X (west)"
    public var colors = "sRGB, straight alpha"
    public init() {}
}

// Sun-facing height map: 16-bit rows, LZFSE. A point is lit when its height is not below the stored one.
public struct PackShadow: Codable, Sendable {
    public var file: String
    public var width: Int
    public var height: Int
    // Metres per texel, and metres spanned by the height range.
    public var texel: Float
    public var depth: Float
    // Three rows taking a world position to (s, t, height), each from 0 to 1.
    public var matrix: [Float]
    public var fileBytes: Int
    public var residentBytes: Int
    public init(file: String, width: Int, height: Int, texel: Float, depth: Float, matrix: [Float], fileBytes: Int,
                residentBytes: Int) {
        self.file = file
        self.width = width
        self.height = height
        self.texel = texel
        self.depth = depth
        self.matrix = matrix
        self.fileBytes = fileBytes
        self.residentBytes = residentBytes
    }
}

public struct PackEnvironment: Codable, Sendable {
    public var sunDirection: [Float]
    public var sunColor: [Float]
    public var skyZenith: [Float]
    public var skyHorizon: [Float]
    // Equirectangular panorama with west at the centre and north at three quarters, also used for reflections.
    public var sky: Int?
    public var shadow: PackShadow?
    // Equirectangular lighting probe in the sky's layout, the source of ambient light and reflections.
    public var probe: Int?
    // Multipliers on the sun and the probe, and the share of sunlight left inside a shadow.
    public var sunStrength: Float?
    public var ambientStrength: Float?
    public var shadowFloor: Float?
    public var emissionStrength: Float?
    // Scales the finished frame, sky included, before bloom.
    public var exposure: Float?
    // Luminance above which light blooms, and how strongly.
    public var bloom: [Float]?
    // How far from the viewer moving parts cast shadows.
    public var shadowDistance: Float?
    public var fogColor: [Float]
    public var fogStart: Float
    public var fogEnd: Float
    public init(sunDirection: [Float], sunColor: [Float], skyZenith: [Float], skyHorizon: [Float],
                fogColor: [Float], fogStart: Float, fogEnd: Float, sky: Int? = nil, shadow: PackShadow? = nil) {
        self.sky = sky
        self.shadow = shadow
        self.sunDirection = sunDirection
        self.sunColor = sunColor
        self.skyZenith = skyZenith
        self.skyHorizon = skyHorizon
        self.fogColor = fogColor
        self.fogStart = fogStart
        self.fogEnd = fogEnd
    }
}

public struct PackTier: Codable, Sendable {
    public var name: String
    public var cell: Float
    public var minimumFeature: Float
    public var loadRadius: Float
    public var unloadRadius: Float
    public init(name: String, cell: Float, minimumFeature: Float, loadRadius: Float, unloadRadius: Float) {
        self.name = name
        self.cell = cell
        self.minimumFeature = minimumFeature
        self.loadRadius = loadRadius
        self.unloadRadius = unloadRadius
    }
}

public struct PackFloor: Codable, Sendable {
    public var label: String
    public var minY: Float
    public var maxY: Float
    public init(label: String, minY: Float, maxY: Float) {
        self.label = label
        self.minY = minY
        self.maxY = maxY
    }
}

public struct PackLocation: Codable, Sendable {
    public var id: String
    public var name: String
    public var floors: [PackFloor]
    public var bounds: PackBox
    public init(id: String, name: String, floors: [PackFloor], bounds: PackBox) {
        self.id = id
        self.name = name
        self.floors = floors
        self.bounds = bounds
    }
}

public enum PackBlend: String, Codable, Sendable {
    case opaque, cutout, alpha, add
}

public struct PackMaterial: Codable, Hashable, Sendable {
    public var name: String?
    public var color: [Float]
    public var texture: Int?
    public var uv: [Float]
    public var clamp: Bool
    public var lit: Bool
    public var blend: PackBlend
    public var doubleSided: Bool
    public var depthWrite: Bool
    public var emission: [Float]
    public var metalness: Float
    public var roughness: Float
    public var order: Int
    // Texture V travel per second, for handrails.
    public var scroll: Float?
    // Step pitch in metres and speed in metres per second. Vertices hold a flight's run and rise as their uv.
    public var belt: [Float]?
    // Index into the manifest's shaders, and the baked node transform for shaders that work in node space.
    public var shader: Int?
    public var model: [Float]?
    // False for surfaces the sun passes through, such as glazing and floors lit from above.
    public var shadow: Bool?
    // True when emission is the diffuse texture scaled by the emission values.
    public var glow: Bool?
    // A second texture that multiplies the final colour, its own uv transform, and whether it clamps.
    public var multiply: Int?
    public var multiplyUV: [Float]?
    public var multiplyClamp: Bool?
    // The texture that takes over while the named layer is hidden.
    public var multiplyHidden: Int?
    public var multiplyLayer: String?
    // Physically based surfaces keep their highlights and glow at full strength when translucent.
    public var physical: Bool?
    // Opacity of the whole surface, from its node.
    public var fade: Float?
    public init(name: String?, color: [Float], texture: Int?, uv: [Float], clamp: Bool, lit: Bool, blend: PackBlend,
                doubleSided: Bool, depthWrite: Bool, emission: [Float], metalness: Float, roughness: Float, order: Int,
                scroll: Float? = nil, belt: [Float]? = nil) {
        self.scroll = scroll
        self.belt = belt
        self.name = name
        self.color = color
        self.texture = texture
        self.uv = uv
        self.clamp = clamp
        self.lit = lit
        self.blend = blend
        self.doubleSided = doubleSided
        self.depthWrite = depthWrite
        self.emission = emission
        self.metalness = metalness
        self.roughness = roughness
        self.order = order
    }
}

public struct PackTexture: Codable, Sendable {
    public var file: String
    public var width: Int
    public var height: Int
    public var mipmaps: Int
    public var format: String
    public var bytes: Int
    public var alpha: Bool
    public var fallbackBytes: Int?
    public init(file: String, width: Int, height: Int, mipmaps: Int, format: String, bytes: Int, alpha: Bool) {
        self.file = file
        self.width = width
        self.height = height
        self.mipmaps = mipmaps
        self.format = format
        self.bytes = bytes
        self.alpha = alpha
    }
}

public struct PackTile: Codable, Sendable {
    public var id: String
    public var file: String
    public var tier: Int
    public var location: Int
    public var floor: Int?
    public var layer: String?
    public var bounds: PackBox
    public var triangles: Int
    public var fileBytes: Int
    public var residentBytes: Int
    public var materials: [Int]
    public var textures: [Int]
    public var meshes: [Int]
    public init(id: String, file: String, tier: Int, location: Int, floor: Int?, layer: String?, bounds: PackBox,
                triangles: Int, fileBytes: Int, residentBytes: Int, materials: [Int], textures: [Int], meshes: [Int]) {
        self.id = id
        self.file = file
        self.tier = tier
        self.location = location
        self.floor = floor
        self.layer = layer
        self.bounds = bounds
        self.triangles = triangles
        self.fileBytes = fileBytes
        self.residentBytes = residentBytes
        self.materials = materials
        self.textures = textures
        self.meshes = meshes
    }
}

public struct PackChunkRange: Codable, Sendable {
    public var first: Int
    public var count: Int
    public init(first: Int, count: Int) {
        self.first = first
        self.count = count
    }
}

public struct PackSharedMesh: Codable, Sendable {
    public var chunks: PackChunkRange
    public var bounds: PackBox
    public var triangles: Int
    public var instances: Int
    public init(chunks: PackChunkRange, bounds: PackBox, triangles: Int, instances: Int) {
        self.chunks = chunks
        self.bounds = bounds
        self.triangles = triangles
        self.instances = instances
    }
}

public struct PackResident: Codable, Sendable {
    public var file: String
    public var fileBytes: Int
    public var residentBytes: Int
    public var textures: [Int]
    public init(file: String, fileBytes: Int, residentBytes: Int, textures: [Int]) {
        self.file = file
        self.fileBytes = fileBytes
        self.residentBytes = residentBytes
        self.textures = textures
    }
}

public enum PackMovableKind: String, Codable, Sendable {
    case liftCar, liftDoor, proximity, belt, slide
}

public struct PackPart: Codable, Sendable {
    public var chunks: PackChunkRange
    public var closed: [Float]
    public var open: [Float]?
    public init(chunks: PackChunkRange, closed: [Float], open: [Float]?) {
        self.chunks = chunks
        self.closed = closed
        self.open = open
    }
}

public struct PackMovable: Codable, Sendable {
    public var name: String
    public var kind: PackMovableKind
    public var lift: Int?
    public var stop: Int?
    public var trigger: [Float]?
    public var openWithin: Float?
    public var closedBeyond: Float?
    public var parts: [PackPart]
    public var bounds: PackBox?
    // A slide shows one part at a time, each for this many seconds.
    public var period: Float?
    public init(name: String, kind: PackMovableKind, lift: Int?, stop: Int?, trigger: [Float]?,
                openWithin: Float?, closedBeyond: Float?, parts: [PackPart], bounds: PackBox? = nil, period: Float? = nil) {
        self.bounds = bounds
        self.period = period
        self.name = name
        self.kind = kind
        self.lift = lift
        self.stop = stop
        self.trigger = trigger
        self.openWithin = openWithin
        self.closedBeyond = closedBeyond
        self.parts = parts
    }
}

// A navigation solid that blocks between two heights while its layer is shown.
public struct PackBarrier: Codable, Sendable {
    public var solid: Int
    public var minY: Float
    public var maxY: Float
    public init(solid: Int, minY: Float, maxY: Float) {
        self.solid = solid
        self.minY = minY
        self.maxY = maxY
    }
}

public struct PackLayer: Codable, Sendable {
    public var name: String
    public var visible: Bool
    public var barriers: [PackBarrier]?
    public init(name: String, visible: Bool, barriers: [PackBarrier]? = nil) {
        self.name = name
        self.visible = visible
        self.barriers = barriers
    }
}

// Metal fragments from the Mac build's SceneKit shader modifiers, run unchanged inside the loader's shader.
public struct PackShader: Codable, Hashable, Sendable {
    public var declarations: String
    public var arguments: String
    public var surface: String
    public var fragment: String
    public var usesNode: Bool
    public init(declarations: String, arguments: String, surface: String, fragment: String, usesNode: Bool) {
        self.declarations = declarations
        self.arguments = arguments
        self.surface = surface
        self.fragment = fragment
        self.usesNode = usesNode
    }
}

// A row of city clocks drawn at run time over the material's baked texture.
public struct PackClock: Codable, Sendable {
    public var material: Int
    public var zones: [String]
    public var width: Int
    public var height: Int
    public init(material: Int, zones: [String], width: Int, height: Int) {
        self.material = material
        self.zones = zones
        self.width = width
        self.height = height
    }
}

public struct PackSpawn: Codable, Sendable {
    public var name: String
    public var position: [Float]
    public var yaw: Float
    public var pitch: Float
    public var fly: Bool
    public var fieldOfView: Float
    public var entrance: Bool
    public init(name: String, position: [Float], yaw: Float, pitch: Float, fly: Bool, fieldOfView: Float, entrance: Bool) {
        self.name = name
        self.position = position
        self.yaw = yaw
        self.pitch = pitch
        self.fly = fly
        self.fieldOfView = fieldOfView
        self.entrance = entrance
    }
}

public struct PackArea: Codable, Sendable {
    public var name: String
    public var localName: String
    public var floor: String
    public var minY: Float
    public var maxY: Float
    public var outline: [Float]
    public init(name: String, localName: String, floor: String, minY: Float, maxY: Float, outline: [Float]) {
        self.name = name
        self.localName = localName
        self.floor = floor
        self.minY = minY
        self.maxY = maxY
        self.outline = outline
    }
}

public struct PackLift: Codable, Sendable {
    public var center: [Float]
    public var doorOffset: [Float]
    public var reverseUpperDoor: Bool
    public var stops: [Float]
    public var half: Float
    public var car: Int
    public var barriers: [Int]
    public var doorHeight: Float
    public var selectable: Bool
    public var bank: Int?
    public init(center: [Float], doorOffset: [Float], reverseUpperDoor: Bool, stops: [Float], half: Float, car: Int,
                barriers: [Int], doorHeight: Float, selectable: Bool, bank: Int?) {
        self.center = center
        self.doorOffset = doorOffset
        self.reverseUpperDoor = reverseUpperDoor
        self.stops = stops
        self.half = half
        self.car = car
        self.barriers = barriers
        self.doorHeight = doorHeight
        self.selectable = selectable
        self.bank = bank
    }
}

public enum PackConnectionKind: String, Codable, Sendable {
    case incline, escalator, movingWalk, lift
}

public struct PackConnection: Codable, Sendable {
    public var kind: PackConnectionKind
    public var from: [Float]
    public var to: [Float]
    public var width: Float
    public var solid: Int?
    public var lift: Int?
    public var oneWay: Bool
    public init(kind: PackConnectionKind, from: [Float], to: [Float], width: Float, solid: Int?, lift: Int?, oneWay: Bool) {
        self.kind = kind
        self.from = from
        self.to = to
        self.width = width
        self.solid = solid
        self.lift = lift
        self.oneWay = oneWay
    }
}

public struct PackRoute: Codable, Sendable {
    public var name: String
    public var from: String
    public var to: String
    public var length: Float
    public var points: [Float]
    public init(name: String, from: String, to: String, length: Float, points: [Float]) {
        self.name = name
        self.from = from
        self.to = to
        self.length = length
        self.points = points
    }
}

public struct PackNavigationInfo: Codable, Sendable {
    public var file: String
    public var solids: Int
    public var gridCell: Float
    public var walker: [String: Float]
    public var lifts: [PackLift]
    public var connections: [PackConnection]
    public var routes: [PackRoute]
    public init(file: String, solids: Int, gridCell: Float, walker: [String: Float], lifts: [PackLift],
                connections: [PackConnection], routes: [PackRoute]) {
        self.file = file
        self.solids = solids
        self.gridCell = gridCell
        self.walker = walker
        self.lifts = lifts
        self.connections = connections
        self.routes = routes
    }
}

public struct PackManifest: Codable, Sendable {
    public static let currentVersion = 4
    public var format = "bigsight.pack"
    public var version = PackManifest.currentVersion
    public var generator: String
    public var source: String
    public var coordinates = PackCoordinates()
    public var vertexLayout = "24 bytes: float32 position xyz, int8 normal xyz (snorm) and one reserved byte, float32 uv"
    public var indexLayout = "uint16 triangle lists, at most 65535 vertices per chunk"
    public var bounds: PackBox
    public var environment: PackEnvironment
    public var tiers: [PackTier]
    public var locations: [PackLocation]
    public var materials: [PackMaterial]
    public var textures: [PackTexture]
    public var shared: PackResident
    public var sharedMeshes: [PackSharedMesh]
    public var movableFile: PackResident
    public var movables: [PackMovable]
    public var layers: [PackLayer]
    public var clocks: [PackClock]?
    public var shaders: [PackShader]?
    public var tiles: [PackTile]
    public var spawnPoints: [PackSpawn]
    public var areas: [PackArea]
    public var navigation: PackNavigationInfo
    public var statistics: [String: Int]
    public var losses: [String]
    public var compression: String?
    // A folder of the same textures in BC1 or BC3, for GPUs without ASTC.
    public var fallbackTextures: String?

    public init(generator: String, source: String, bounds: PackBox, environment: PackEnvironment, tiers: [PackTier],
                locations: [PackLocation], materials: [PackMaterial], textures: [PackTexture], shared: PackResident,
                sharedMeshes: [PackSharedMesh], movableFile: PackResident, movables: [PackMovable], layers: [PackLayer],
                tiles: [PackTile], spawnPoints: [PackSpawn], areas: [PackArea], navigation: PackNavigationInfo,
                statistics: [String: Int], losses: [String], clocks: [PackClock]? = nil) {
        self.clocks = clocks
        self.generator = generator
        self.source = source
        self.bounds = bounds
        self.environment = environment
        self.tiers = tiers
        self.locations = locations
        self.materials = materials
        self.textures = textures
        self.shared = shared
        self.sharedMeshes = sharedMeshes
        self.movableFile = movableFile
        self.movables = movables
        self.layers = layers
        self.tiles = tiles
        self.spawnPoints = spawnPoints
        self.areas = areas
        self.navigation = navigation
        self.statistics = statistics
        self.losses = losses
    }
}

public enum PackError: Error, CustomStringConvertible {
    case missing(String)
    case unsupported(String)
    case corrupt(String)

    public var description: String {
        switch self {
        case .missing(let item): return "Missing " + item
        case .unsupported(let item): return "Unsupported " + item
        case .corrupt(let item): return "Corrupt " + item
        }
    }
}
