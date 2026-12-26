import BigSightEvent
import BigSightPack
import SwiftUI

@main
struct ExplorerApp: App {
    @StateObject private var model = ExplorerModel()

    var body: some Scene {
        WindowGroup {
            if model.view != nil {
                ExplorerScreen(model: model, event: model.event!)
            } else {
                Text(model.failure).padding()
            }
        }
    }
}

@MainActor
final class ExplorerModel: ObservableObject {
    let view: PackExplorerView?
    let failure: String
    @Published var place = ""
    @Published var statistics = ""
    @Published var loading = true
    @Published var inLift = false
    @Published var flying = false
    @Published var guided = false
    private var soak: Soak?
    private var sinceReport: Double = 0
    private var last = CACurrentMediaTime()

    let event: EventModel?
    var session: PackSession? { view?.session }

    init() {
        let arguments = UserDefaults.standard
        let available = arguments.integer(forKey: "available") > 0 ? arguments.integer(forKey: "available") << 20 : PackMemory.available
        var configuration = PackConfiguration.fitted(toAvailable: available)
        if arguments.integer(forKey: "budget") > 0 {
            configuration = PackConfiguration()
            configuration.memoryBudget = arguments.integer(forKey: "budget") << 20
        }
        if arguments.float(forKey: "radius") > 0 { configuration.radiusScale = arguments.float(forKey: "radius") }
        do {
            // 1. Add BigSight.bspack to the app as a folder reference. 2. Open it. 3. Show the view.
            guard let url = Bundle.main.url(forResource: "BigSight", withExtension: "bspack") else {
                throw PackError.missing("BigSight.bspack in the app bundle. Run bake.sh first.")
            }
            let made = try PackExplorerView(pack: try Pack(url: url), configuration: configuration)
            view = made
            event = EventModel(session: made.session)
            failure = ""
            if arguments.bool(forKey: "soak") { soak = Soak(view: made) }
            if let place = arguments.string(forKey: "place"), let spawn = made.session.pack.spawn(named: place) {
                made.session.teleport(to: spawn)
            }
            made.onFrame = { [weak self] view in self?.frame(view) }
        } catch {
            view = nil
            event = nil
            failure = String(describing: error)
        }
    }

    private func frame(_ view: PackExplorerView) {
        soak?.tick()
        event?.frame()
        let now = CACurrentMediaTime()
        sinceReport += now - last
        last = now
        guard sinceReport > 0.4 else { return }
        sinceReport = 0
        let session = view.session
        let stream = session.streamer.statistics
        let area = session.area
        let nearby = DistrictGuide.shared.place(at: session.walker.position, in: area?.name, duringEvent: event?.running == true)
        place = soak?.phase ?? [nearby?.name ?? area?.name, area?.floor].compactMap { $0 }.joined(separator: " · ")
        statistics = String(format: "%.0f ms · %d MB assets · %d MB app", view.frameTimes.percentile(0.5),
                            stream.residentBytes >> 20, PackMemory.footprint >> 20)
        if soak == nil { view.resetFrameTimes() }
        loading = !session.isReady
        inLift = session.navigation.lift(containing: session.walker.position) != nil
        flying = session.walker.flying
        guided = session.follower != nil
    }

    func go(_ spawn: PackSpawn) {
        event?.leaveCamera(returning: false)
        session?.teleport(to: spawn)
    }

    func toggleFlying() {
        guard let session else { return }
        session.follower = nil
        session.walker.flying.toggle()
        session.walker.vy = 0
        session.walker.onGround = false
    }
}
