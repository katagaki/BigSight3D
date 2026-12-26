import BigSightEvent
import BigSightPack
import SwiftUI

// Runs a Comiket day inside the streamed venue.
@MainActor
final class EventModel: ObservableObject {
    static let cars = "Parked Cars"

    @Published var settings = EventSettings()
    @Published var table = EventTable()
    @Published private(set) var report = EventReport()
    @Published private(set) var running = false
    @Published private(set) var preparing = false
    @Published private(set) var clock = ""
    @Published private(set) var stamp = ""
    @Published private(set) var speed = 1.0
    @Published private(set) var camera: Int?
    @Published private(set) var counts = EventChoices.countsNote
    @Published var failure: String?
    @Published var showing = false {
        didSet { event?.pause(showing) }
    }

    private let session: PackSession
    private var event: EventSession?
    private var before: PackSpawn?

    init(session: PackSession) { self.session = session }

    // MARK: Setting up

    func open() {
        showing = true
        Task { await prepare() }
    }

    // Reading the venue takes a moment, so it waits for the first visit to the panel.
    private func prepare() async {
        guard event == nil, !preparing else { return }
        preparing = true
        defer { preparing = false }
        let navigation = session.navigation, manifest = session.pack.manifest, device = session.renderer.device
        let solids = navigation.solids, points = navigation.points, samples = session.renderer.sampleCount
        let made = await Task.detached(priority: .userInitiated) { () -> (EventSession, EventRenderer)? in
            let venue = EventVenue(
                areas: manifest.areas.map { EventArea(name: $0.name, floor: $0.floor, outline: $0.outline.map(Double.init)) },
                stops: manifest.spawnPoints.map {
                    EventStop(name: $0.name, x: Double($0.position[0]), y: Double($0.position[1]), z: Double($0.position[2]), yaw: Double($0.yaw))
                },
                solids: solids.map { s in
                    EventSolid(outline: Array(points[s.first..<(s.first + s.count)]), y0: s.y0, y1: s.y1, soffit: s.hollow ? s.soffitDepth : nil,
                               ramp: s.isRamp ? (s.rampA, s.rampB, s.rampYA, s.rampYB) : nil)
                })
            guard let event = EventSession(venue: venue, device: device),
                  let renderer = try? EventRenderer(device: device, colorFormat: PackRenderer.hdrFormat, depthFormat: PackRenderer.depthFormat, sampleCount: samples)
            else { return nil }
            return (event, renderer)
        }.value
        guard let (event, renderer) = made else {
            failure = "The event could not be prepared on this device."
            return
        }
        self.event = event
        event.pause(showing)
        session.renderer.overlay = { encoder, view in
            guard let snapshot = event.snapshot else { return }
            renderer.draw(snapshot, view: .init(viewProjection: view.viewProjection, eye: view.eye, right: view.right, up: view.up), in: encoder)
        }
        session.pace = { event.pace($0) }
        session.confine = { event.slide(from: $0, to: $1, y: $2) }
        await refresh()
    }

    // MARK: The panel

    func refresh() async {
        guard let event else { return }
        let next = await event.report(settings, table: table)
        guard !Task.isCancelled else { return }
        report = next
        if table != next.table { table = next.table }
    }

    func load(_ url: URL?) async {
        guard let event else { return }
        do {
            let secured = url?.startAccessingSecurityScopedResource() ?? false
            defer { if secured { url?.stopAccessingSecurityScopedResource() } }
            let count = try await event.load(csv: url.map { try String(contentsOf: $0, encoding: .utf8) })
            counts = url == nil ? EventChoices.countsNote : "\(count) local counts loaded · Missing counts use a simulated popularity"
        } catch {
            counts = error.localizedDescription + " Previous counts retained."
        }
        await refresh()
    }

    // MARK: Going places

    private func work(_ body: @escaping @MainActor (EventSession) async -> EventPlace?) {
        guard let event, !preparing else { return }
        preparing = true
        Task {
            let place = await body(event)
            preparing = false
            sync()
            if let place {
                camera = nil
                go(place)
                showing = false
            } else {
                await refresh()
            }
        }
    }

    func start() {
        let settings = settings
        work { await $0.start(settings) }
    }

    func visit() {
        let settings = settings, table = table
        work { await $0.visit(settings, table: table) }
    }

    func viewTail() {
        let table = table
        work { [weak self] event in
            let place = await event.viewTail(table)
            if place == nil { self?.failure = "There is no clear view of this queue." }
            return place
        }
    }

    func nextVisitor() { work { await $0.nextVisitor(); return nil } }
    func locateVisitor(crossing: Bool) { work { await $0.locateVisitor(crossing: crossing) } }

    func stop() {
        event?.stop()
        camera = nil
        sync()
        if let entrance = session.pack.spawn(named: "Entrance Plaza") ?? session.pack.entrances.first { session.teleport(to: entrance) }
        showing = false
    }

    func changeSpeed() {
        let all = EventChoices.speeds
        speed = all[((all.firstIndex(of: speed) ?? 0) + 1) % all.count]
        event?.setSpeed(speed)
    }

    private func go(_ place: EventPlace, flying: Bool = false, lens: Double = 60) {
        session.input = PackInput()
        session.teleport(to: PackSpawn(name: place.name, position: [Float(place.x), Float(place.y), Float(place.z)], yaw: Float(place.yaw),
                                       pitch: Float(place.pitch), fly: flying, fieldOfView: Float(lens), entrance: false))
    }

    // Fixed cameras can turn but not move.
    func watch(_ step: Int) {
        let all = EventCamera.all, index = camera.map { ($0 + step + all.count) % all.count } ?? 0, view = all[index]
        if camera == nil {
            let w = session.walker
            before = PackSpawn(name: "", position: [w.position.x, w.position.y, w.position.z], yaw: w.yaw, pitch: w.pitch, fly: w.flying,
                               fieldOfView: session.fieldOfView, entrance: false)
        }
        camera = index
        go(EventPlace(name: view.name, x: view.x, y: view.y, z: view.z, yaw: view.yaw, pitch: view.pitch), flying: true, lens: view.lens)
    }

    func leaveCamera(returning: Bool = true) {
        camera = nil
        if returning, let before { session.teleport(to: before) }
        before = nil
    }

    // MARK: Every frame

    func frame() {
        guard let event else { return }
        // Cars only return once the walker is clear of their bays.
        if session.shownLayers.contains(Self.cars) == running { session.setLayer(Self.cars, shown: !running) }
        guard running else { return }
        let p = session.walker.position
        event.update(x: Double(p.x), y: Double(p.y), z: Double(p.z), fieldOfView: Double(session.fieldOfView), time: CACurrentMediaTime())
        sync()
    }

    private func sync() {
        guard let status = event?.status else { return }
        let light = status.daylight
        session.renderer.daylight = SIMD4(light.light, light.warmth, light.bearing.x, light.bearing.y)
        if running != status.running { running = status.running }
        if clock != status.clock { clock = status.clock }
        if stamp != status.stamp { stamp = status.stamp }
    }
}
