import Foundation
import Metal
import simd

// One Comiket 109 day in the venue. Call `update` every frame, then draw `snapshot` with an EventRenderer.
public final class EventSession: @unchecked Sendable {
    public struct Status: Sendable {
        public var running = false
        public var preparing = false
        public var minute = 0.0
        public var daylight = EventDaylight()
        public var stamp = ""
        public var speed = 1.0
        public var clock: String { eventClock(minute) }
        public init(speed: Double = 1) { self.speed = speed }
    }

    public let venue: EventVenue
    private let device: MTLDevice, atlas: SignAtlas
    private let queue = DispatchQueue(label: "BigSightEvent", qos: .userInitiated)

    // Used on the queue only.
    private var festival: Festival?
    private var counts = EventCounts(), revision = 0, used = 0
    private var variation = EventSession.roll()
    private var settings: EventSettings?
    private var ground: (generation: Int, layer: EventSnapshot.Layer)?
    private var plans: [String: FloorPlan] = [:]

    // Guarded by the lock.
    private let lock = NSLock()
    private var state = Status(), shown: EventSnapshot?, grid: TableGrid?, crowd = 0.0
    private var busy = false, paused = false, previous: Double?

    public init?(venue: EventVenue, device: MTLDevice) {
        guard let atlas = SignAtlas(device) else { return nil }
        self.venue = venue
        self.device = device
        self.atlas = atlas
    }

    private static func roll() -> Double { 1 + 0.15 * (Double.random(in: 0..<1) - Double.random(in: 0..<1)) }
    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    public var status: Status { locked { state } }
    public var snapshot: EventSnapshot? { locked { shown } }

    // The clock stops while the event panel is open.
    public func pause(_ on: Bool) { locked { paused = on; previous = nil } }

    public func setSpeed(_ speed: Double) {
        locked { state.speed = speed }
        queue.async { self.festival?.speed = speed }
    }

    // MARK: Running

    // Lays out the day and returns where the player joins the line.
    public func start(_ settings: EventSettings) async -> EventPlace {
        locked { state.preparing = true }
        return await onQueue {
            if self.current(settings) { self.variation = Self.roll() }
            self.begin(settings)
            return self.festival!.origin
        }
    }

    private func current(_ settings: EventSettings) -> Bool { festival != nil && self.settings == settings && used == revision }

    private func begin(_ settings: EventSettings) {
        locked { state.preparing = true }
        let f = Festival(venue: venue, settings: settings, counts: counts, variation: variation, signs: atlas)
        self.settings = settings
        used = revision
        ground = nil
        festival = f
        locked {
            f.speed = state.speed
            state.running = true
            state.preparing = false
            state.minute = f.minute
            state.daylight = f.daylight
            state.stamp = f.time
            grid = f.tables
            shown = nil
            previous = nil
        }
    }

    public func stop() {
        locked { state = Status(speed: state.speed); shown = nil; grid = nil; crowd = 0 }
        queue.async {
            self.festival = nil
            self.settings = nil
            self.ground = nil
            self.variation = Self.roll()
            self.locked { self.state = Status(speed: self.state.speed); self.shown = nil; self.grid = nil; self.crowd = 0 }
        }
    }

    // `time` is in seconds. Heights are measured at the feet.
    public func update(x: Double, y: Double, z: Double, fieldOfView: Double, time: Double) {
        let elapsed: Double? = locked {
            guard state.running, !busy, !paused, !state.preparing else { return nil }
            let elapsed = previous.map { min(1, time - $0) } ?? 0
            if previous != nil && elapsed < 1 / 31 { return nil }
            busy = true
            previous = time
            return elapsed
        }
        guard let elapsed else { return }
        let zoom = max(1, tan(33 * Double.pi / 180) / tan(fieldOfView * .pi / 360))
        queue.async {
            defer { self.locked { self.busy = false } }
            guard let f = self.festival else { return }
            f.step(elapsed, x: x, y: y, z: z, zoom: zoom, time: time)
            if self.ground?.generation != f.generation { self.ground = (f.generation, EventSnapshot.Layer(f.fixed, self.device)) }
            let next = EventSnapshot([self.ground!.layer, EventSnapshot.Layer(f.live, self.device)], self.atlas, f.daylight)
            let crowd = f.crowding(x, y, z)
            self.locked {
                guard self.state.running else { return }
                self.shown = next
                self.crowd = crowd
                self.state.minute = f.minute
                self.state.daylight = next.daylight
                self.state.stamp = f.time
            }
        }
    }

    // MARK: The player

    // Walking speed among the people nearby.
    public func pace(_ speed: Float) -> Float { Float(BigSightEvent.pace(Double(speed), locked { state.running ? crowd : 0 })) }

    // Keeps the player from walking through tables.
    public func slide(from a: SIMD2<Float>, to b: SIMD2<Float>, y: Float) -> SIMD2<Float> {
        let (current, minute) = locked { (grid, state.minute) }
        guard let grid = current else { return b }
        func blocked(_ p: SIMD2<Float>) -> Bool { grid.blocked(Double(p.x), Double(p.y), Double(y), minute) }
        if !blocked(b) || blocked(a) { return b }
        for p in [SIMD2(b.x, a.y), SIMD2(a.x, b.y)] where !blocked(p) { return p }
        return a
    }

    // MARK: The event panel

    private func onQueue<T>(_ body: @escaping () -> T) async -> T {
        await withCheckedContinuation { c in queue.async { c.resume(returning: body()) } }
    }

    // Uses the interest counts in a CSV file, or none.
    public func load(csv: String?) async throws -> Int {
        let counts = try csv.map { try EventCounts(csv: $0) } ?? EventCounts()
        return await onQueue {
            self.counts = counts
            self.revision += 1
            return counts.count
        }
    }

    private func plan(_ day: Int, _ floor: EventTable.Floor) -> FloorPlan {
        let key = "\(day)" + floor.rawValue
        if let known = plans[key] { return known }
        let made = FloorPlan(day: day, hall: floor.hall)
        plans[key] = made
        return made
    }

    private func outcome(_ settings: EventSettings, _ table: EventTable) -> (EventReport, time: Double, demand: Demand?) {
        let (s, participants, surge) = Festival.scenario(settings, variation)
        var r = EventReport()
        r.current = current(settings)
        r.running = festival != nil
        let time = r.current ? max(festival!.entry, festival!.minute) : s.entry
        let people = NumberFormatter.localizedString(from: NSNumber(value: Int(participants)), number: .decimal)
        r.estimate = "\(people) participants · Gate \(rounded(surge * 100))%\n\(s.east ? "East" : "West / South") · \(s.site)\nOpens \(eventClock(s.open)) · Moving ~\(eventClock(s.move))\n"
        r.estimate += "Entry ~\(eventClock(s.entry)) · \(Int(s.wait)) min wait\n\(s.samples) historical \(s.samples == 1 ? "example" : "examples")" + (s.extrapolated ? " · Extrapolated" : "")
        r.visitor = r.current ? festival!.visitorReport() : nil

        let booths = plan(settings.day, table.floor).booths.filter(\.occupied)
        r.blocks = Array(Set(booths.map(\.block))).sorted()
        r.table = table
        if !r.blocks.contains(table.block) { r.table.block = r.blocks[0] }
        let row = booths.filter { $0.block == r.table.block }.sorted { $0.number < $1.number }
        r.numbers = row.map(\.number)
        let b = row.first { $0.number == table.number } ?? row[0]
        r.table.number = b.number
        let side = r.table.side, d = demand(b, time, example: settings.example, side: side, counts: counts, pressure: s.pressure)
        let last = min(960, d.sold), missed = time + d.minutes > last, replay = settings.example > 0
        let (served, here) = r.current ? festival!.served(r.table) : (nil, false)
        r.outdoorTail = r.current ? festival!.outdoorTail(r.table) : 0

        var line = b.label(side) + (b.ids[side].map { " · #\($0)" } ?? "") + "\n"
        line += replay ? "Historical example" : d.interest.map { "\($0) interest marks" } ?? "Simulated popularity · " + (b.wall ? "Wall" : b.end ? "Row end" : "Interior")
        line += "\n"
        if time >= 960 { line += "Circle sales closed" }
        else if let served { line += "Served at " + eventClock(served) }
        else if d.shut { line += eventClock(time) + " · " + (d.sold <= time ? "Sold out ~" + eventClock(d.sold) : "Packed up") }
        else {
            line += eventClock(time) + " · " + (replay ? "Historical example" : "\(d.count) ahead") + " · ~\(Int(d.minutes)) min · "
            line += !missed ? "Finish " + eventClock(time + d.minutes) : last < 960 ? "Sells out ~" + eventClock(last) + " before your turn" : "Past closing"
        }
        if time < 960 && b.wall && d.count >= 18 && r.outdoorTail == 0 { line += here ? "\nNo outdoor segment available" : "\nVisit to check for an outdoor queue" }
        if time < 960 {
            let basis = switch table.floor { case .east: "East 2"; case .east7: "East 7"; case .south: "South 2"; case .west: "pooled fallback" }
            line += "\nTable rows · ~\(rounded(10 * density(table.floor.hall, time, participants) * settings.packing)) visitors per 10 tables"
            line += "\nC108 photos · \(basis)" + (settings.packing > 1 ? " · Packed ×\(settings.packing)" : "")
        }
        r.line = line
        r.canVisit = time < 960 && !(here && d.shut)
        r.visitTitle = here && d.shut ? "Nothing Left to Buy" : here && served == nil ? "Queue · +\(Int(d.minutes)) min" : r.current && festival!.waiting ? "Skip to Entry & Visit" : "Visit Table"
        return (r, time, d)
    }

    public func report(_ settings: EventSettings, table: EventTable) async -> EventReport {
        await onQueue { self.outcome(settings, table).0 }
    }

    // Goes to a table, starting the event first if needed. Returns nil after waiting in the line of the table the player is at.
    public func visit(_ settings: EventSettings, table: EventTable) async -> EventPlace? {
        await onQueue {
            if !self.current(settings) { self.begin(settings) }
            let (r, time, d) = self.outcome(settings, table), f = self.festival!
            return f.visit(r.table, at: time, here: f.served(r.table).here, waits: d?.minutes ?? 0, last: min(960, d?.sold ?? 960))
        }
    }

    public func viewTail(_ table: EventTable) async -> EventPlace? { await onQueue { self.festival?.viewTail(table) } }
    public func nextVisitor() async { await onQueue { self.festival?.nextVisitor() } }
    public func locateVisitor(crossing: Bool) async -> EventPlace? { await onQueue { self.festival?.locateVisitor(crossing: crossing) } }
}
