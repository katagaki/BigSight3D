import BigSightEvent
import SceneKit

// Runs a Comiket day inside the venue and draws its crowd with the scene. Safe to use from any thread.
final class EventDay: NSObject, SCNNodeRendererDelegate {
    let node = SCNNode()

    private let world: World
    private let solids: [Solid]
    private let device: MTLDevice?
    private let lock = NSLock()
    private var session: EventSession?
    private var renderers: [String: EventRenderer] = [:]
    private var speed = 1.0

    init(world: World, device: MTLDevice?) {
        self.world = world
        solids = world.solids
        self.device = device
        super.init()
        // After every opaque surface and before the glass.
        node.renderingOrder = 1
        node.rendererDelegate = self
    }

    private var ready: EventSession? {
        lock.lock()
        defer { lock.unlock() }
        return session
    }

    // Reading the venue takes a moment, so it waits for the first visit to the panel.
    func prepare() async -> EventSession? {
        if let ready { return ready }
        guard let device else { return nil }
        let made = await Task.detached(priority: .userInitiated) { [world, solids] in
            EventSession(venue: EventVenue(
                areas: world.areas.map { EventArea(name: $0.name, floor: $0.floorLabel, outline: $0.pts.flatMap { [Double($0.x), Double($0.y)] }) },
                stops: world.teleports.map { EventStop(name: $0.name, x: Double($0.pos.x), y: Double($0.pos.y), z: Double($0.pos.z), yaw: Double($0.yaw)) },
                solids: solids.map { s in
                    EventSolid(outline: s.pts, y0: s.y0, y1: s.y1, soffit: s.hollow ? s.soffitDepth : nil,
                               ramp: s.isRamp ? (s.rampA, s.rampB, s.rampYA, s.rampYB) : nil)
                }), device: device)
        }.value
        return adopt(made)
    }

    private func adopt(_ made: EventSession?) -> EventSession? {
        lock.lock()
        defer { lock.unlock() }
        if session == nil { session = made }
        session?.setSpeed(speed)
        return session
    }

    var status: EventSession.Status { ready?.status ?? EventSession.Status(speed: speed) }
    var pace: ((Float) -> Float)? { ready.map { session in { session.pace($0) } } }
    func slide(from a: P2, to b: P2, y: Float) -> P2 { ready?.slide(from: a, to: b, y: y) ?? b }
    func stop() { ready?.stop() }

    func setSpeed(_ value: Double) {
        lock.lock()
        speed = value
        lock.unlock()
        ready?.setSpeed(value)
    }

    func update(_ p: V3, fieldOfView: Double, time: TimeInterval) {
        ready?.update(x: Double(p.x), y: Double(p.y), z: Double(p.z), fieldOfView: fieldOfView, time: time)
    }

    func renderNode(_ node: SCNNode, renderer view: SCNRenderer, arguments: [String: Any]) {
        guard let snapshot = ready?.snapshot, let encoder = view.currentRenderCommandEncoder, let eye = view.pointOfView?.presentation else { return }
        let pass = view.currentRenderPassDescriptor
        guard let color = pass.colorAttachments[0].texture, let depth = pass.depthAttachment.texture,
              let matrix = arguments["kModelViewProjectionTransform"] as? NSValue else { return }
        let stencil = pass.stencilAttachment.texture?.pixelFormat ?? .invalid
        let key = "\(color.pixelFormat.rawValue) \(depth.pixelFormat.rawValue) \(stencil.rawValue) \(color.sampleCount) \(view.usesReverseZ)"
        if renderers[key] == nil {
            renderers[key] = try? EventRenderer(device: encoder.device, colorFormat: color.pixelFormat, depthFormat: depth.pixelFormat,
                                                stencilFormat: stencil, sampleCount: color.sampleCount, reversedDepth: view.usesReverseZ)
        }
        let m = simd_float4x4(matrix.scnMatrix4Value), w = eye.simdWorldTransform
        renderers[key]?.draw(snapshot, view: .init(viewProjection: m, eye: eye.simdWorldPosition, right: w.columns.0.xyz, up: w.columns.1.xyz), in: encoder)
    }
}

private extension SIMD4<Float> {
    var xyz: SIMD3<Float> { SIMD3(x, y, z) }
}
