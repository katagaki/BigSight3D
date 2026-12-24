import Foundation
import Metal
import os
import QuartzCore
import simd

public enum PackMemory {
    // The footprint iOS compares with the per-app memory limit.
    public static var footprint: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }

    public static var available: Int {
        #if os(iOS) && !targetEnvironment(simulator)
        return Int(os_proc_available_memory())
        #else
        return 0
        #endif
    }
}

public struct PackFrameTimes: Sendable {
    private var samples: [Float] = []
    public init() {}
    public mutating func record(_ seconds: Double) {
        samples.append(Float(seconds * 1000))
    }
    public mutating func reset() {
        samples.removeAll(keepingCapacity: true)
    }
    public var count: Int { samples.count }
    public func percentile(_ p: Float) -> Float {
        guard !samples.isEmpty else { return 0 }
        let sorted = samples.sorted()
        return sorted[min(sorted.count - 1, Int(Float(sorted.count) * p))]
    }
    public var mean: Float { samples.isEmpty ? 0 : samples.reduce(0, +) / Float(samples.count) }
}

// A walker, its navigation and the streamed scene around it. Use from the main thread.
public final class PackSession {
    public let pack: Pack
    public let renderer: PackRenderer
    public let navigation: PackNavigation
    public var walker = PackWalker()
    public var input = PackInput()
    // Selects the next stop while standing in a lift: 1 up, -1 down.
    public var liftDirection = 0
    public var follower: PackRouteFollower?
    public var fieldOfView: Float = 60
    // Turns the usual walking speed into the one to use, for example in a crowd.
    public var pace: ((Float) -> Float)?
    // Takes the start, end and height of a walking step and returns where it may end.
    public var confine: ((SIMD2<Float>, SIMD2<Float>, Float) -> SIMD2<Float>)?
    public var streamer: PackStreamer { renderer.streamer }
    private var sinceStream: Float = 1

    public init(pack: Pack, device: MTLDevice, configuration: PackConfiguration = PackConfiguration(),
                colorFormat: MTLPixelFormat = .bgra8Unorm_srgb) throws {
        self.pack = pack
        var configuration = configuration
        configuration.enabledLayers.formUnion(pack.manifest.layers.filter(\.visible).map(\.name))
        renderer = try PackRenderer(device: device, pack: pack, configuration: configuration, colorFormat: colorFormat)
        navigation = try pack.makeNavigation()
        for layer in pack.manifest.layers where configuration.enabledLayers.contains(layer.name) {
            for barrier in layer.barriers ?? [] { navigation.set(barrier, closed: true) }
        }
        if let start = pack.spawn(named: "Entrance Hall") ?? pack.entrances.first ?? pack.manifest.spawnPoints.first {
            teleport(to: start)
        }
    }

    public func teleport(to spawn: PackSpawn) {
        walker.apply(spawn)
        fieldOfView = spawn.fieldOfView
        follower = nil
        sinceStream = 1
    }

    public func follow(_ route: PackRoute, run: Bool = false) {
        var next = PackRouteFollower(route: route)
        next.run = run
        guard let first = next.points.first else { return }
        walker.position = first
        walker.flying = false
        walker.onGround = true
        walker.vy = 0
        follower = next
        sinceStream = 1
    }

    // Plans a walking route from the current position, for example to an entrance spawn point.
    public func walk(to spawn: PackSpawn) -> Bool {
        let goal = SIMD3(spawn.position[0], spawn.position[1], spawn.position[2])
        guard let points = navigation.route(from: walker.position, to: goal) else { return false }
        follower = PackRouteFollower(points: points)
        return true
    }

    public var shownLayers: Set<String> { streamer.configuration.enabledLayers }

    // Shows or hides an optional layer such as a hall partition. Refuses to close one on the walker.
    @discardableResult
    public func setLayer(_ name: String, shown: Bool) -> Bool {
        guard let layer = pack.manifest.layers.first(where: { $0.name == name }) else { return false }
        let barriers = layer.barriers ?? []
        if shown && !walker.flying && barriers.contains(where: { navigation.occupies($0, walker.position) }) { return false }
        for barrier in barriers { navigation.set(barrier, closed: shown) }
        if shown {
            streamer.configuration.enabledLayers.insert(name)
        } else {
            streamer.configuration.enabledLayers.remove(name)
        }
        sinceStream = 1
        return true
    }

    public var isReady: Bool { streamer.isReady(around: walker.eyePosition) }
    public var area: PackArea? { pack.area(at: walker.position) }

    public func update(dt: Float) {
        let dt = min(dt, 0.05)
        renderer.time += dt
        if var route = follower {
            route.advance(&walker, dt: dt, navigation: navigation)
            follower = route.finished ? nil : route
        } else {
            navigation.updateLifts(dt: dt, walker: walker, direction: liftDirection)
            let start = walker.position
            walker.step(input, dt: dt, navigation: navigation, pace: pace)
            if let confine, !walker.flying {
                let end = confine(SIMD2(start.x, start.z), SIMD2(walker.position.x, walker.position.z), walker.position.y)
                walker.position.x = end.x
                walker.position.z = end.y
            }
        }
        sinceStream += dt
        if sinceStream > 0.12 {
            sinceStream = 0
            streamer.update(eye: walker.eyePosition)
        }
        renderer.camera.position = walker.eyePosition
        renderer.camera.yaw = walker.yaw
        renderer.camera.pitch = walker.pitch
        renderer.camera.fieldOfView = fieldOfView
        renderer.updateMovables(navigation: navigation, eye: walker.eyePosition)
    }

    public func handleMemoryWarning() {
        streamer.handleMemoryWarning(eye: walker.eyePosition)
    }
}
