import Metal
import XCTest
@testable import BigSightEvent

final class EventTests: XCTestCase {
    private let clear: Openness = { _, _, _ in true }

    func testAdmission() {
        func entry(_ t: Ticket, _ arrival: Double, _ g: Gate, _ s: Season = .winter, _ participants: Double? = nil, _ surge: Double = 1) -> Admission {
            Admission(ticket: t, arrival: arrival, gate: g, season: s, participants: participants, surge: surge)
        }
        XCTAssertFalse(entry(.pm, 580, .east).east)
        XCTAssertFalse(entry(.early, 720, .east).east)
        XCTAssertTrue(entry(.am, 570, .east).east)
        XCTAssertEqual(entry(.am, 570, .east).entry, 712)
        XCTAssertEqual(entry(.am, 570, .west).entry, 695)
        XCTAssertEqual(entry(.am, 530, .east, .summer, 120000).move, 685)
        XCTAssertEqual(entry(.am, 530, .east, .summer, 130000).entry, 704)
        XCTAssertGreaterThan(entry(.am, 500, .east, .winter, 150000, 1.15).entry, entry(.am, 500, .east, .winter, 150000, 0.85).entry)
    }

    func testFloorPlans() throws {
        for (day, total) in [(1, 5601), (2, 5549), (3, 5513)] {
            XCTAssertEqual(Hall.allCases.reduce(0) { $0 + FloorPlan(day: day, hall: $1).booths.count }, total)
        }
        let table = FloorPlan(day: 1, hall: .init(rawValue: "E123")!).booths.first { $0.number == 42 && $0.block == "ア" }!
        XCTAssertEqual(table.ids, [24017555, 24014504])
        let counts = try EventCounts(csv: "wcid,count\n24017555,0\n24014504,800")
        XCTAssertGreaterThan(demand(table, 700, side: 0, counts: EventCounts(), pressure: 1).count, 0)
        XCTAssertEqual(demand(table, 700, side: 0, counts: counts, pressure: 1).count, 0)
        XCTAssertGreaterThanOrEqual(demand(table, 700, side: 1, counts: counts, pressure: 1).count, 12)
        XCTAssertThrowsError(try EventCounts(csv: "wcid,count\n24017555,-4"))
    }

    // Nobody passes the check before opening. Columns then leave in order.
    func testLineOpensInOrder() {
        let line = Lot.line(LineDay(open: clear, participants: 150000, surge: 1, guest: nil))
        var through: [Int] = []
        func run(_ from: Double, _ to: Double) {
            for m in stride(from: from, to: to, by: 0.0025) { line.tick(m, 0.15, pass: { through.append($0.row.column.k); return true }) }
        }
        line.tick(604, 0.15)
        XCTAssertGreaterThan(line.count, 30000)
        run(604, 629.9)
        XCTAssertTrue(through.isEmpty)
        run(629.9, 650)
        XCTAssertGreaterThan(through.count, 2800)
        XCTAssertEqual(through, through.sorted())
    }

    func testPeopleSitApart() {
        let line = Lot.line(LineDay(open: clear, participants: 150000, surge: 1, guest: Guest(ticket: .am, arrival: 570)))
        line.tick(570, 0.15)
        let own = line.spot()!
        var nearest = Double.infinity, resting = 0
        line.each { nearest = min(nearest, hypot2($0.x - own.x, $0.z - own.z)); resting += line.resting($0, 570) ? 1 : 0 }
        XCTAssertGreaterThan(nearest, 0.4)
        XCTAssertGreaterThan(Double(resting), Double(line.count) * 0.7)
    }

    func testVisitorsServeAndLeave() {
        let plans = Hall.allCases.map { FloorPlan(day: 1, hall: $0) }
        let sim = Visitors(plans: plans, areas: venue.areas, clear: { venue.open($0, $1, 0) }, counts: EventCounts(), pressure: 1, winter: true, limit: 96)
        sim.tick(620, 0)
        XCTAssertTrue(sim.people.isEmpty)
        for i in 0..<900 { sim.tick(710 + Double(i) / 24, 0.25) }
        XCTAssertGreaterThan(sim.stats.joins, 0)
        XCTAssertGreaterThan(sim.stats.served, 0)
        XCTAssertEqual(sim.stats.joins - sim.stats.served - sim.stats.missed, sim.people.filter { $0.state == .queued }.count)
        for i in 0..<6000 where !sim.people.isEmpty { sim.tick(min(960, 958 + Double(i) * 0.02), 0.3) }
        XCTAssertTrue(sim.people.isEmpty)
    }

    func testVenue() {
        XCTAssertEqual(venue.cars.count, 125)
        for camera in EventCamera.all { XCTAssertFalse(venue.solid(camera.x, camera.z, camera.y), camera.name) }
    }

    func testSession() async throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Metal is unavailable") }
        let session = try XCTUnwrap(EventSession(venue: venue, device: device))
        var settings = EventSettings()
        settings.surge = 1
        let origin = await session.start(settings)
        XCTAssertEqual(origin.name, "East Outdoor Parking")
        XCTAssertEqual(session.status.clock, "09:30")

        let table = EventTable(), report = await session.report(settings, table: table)
        XCTAssertTrue(report.current && report.canVisit)
        XCTAssertEqual(report.visitTitle, "Skip to Entry & Visit")
        XCTAssertTrue(report.blocks.contains(report.table.block) && report.numbers.contains(report.table.number))

        let visited = await session.visit(settings, table: report.table), stand = try XCTUnwrap(visited)
        XCTAssertEqual(session.pace(5.5), 5.5)
        for i in 0..<3 {
            session.update(x: stand.x, y: stand.y, z: stand.z, fieldOfView: 60, time: Double(i))
            _ = await session.report(settings, table: table)
        }
        XCTAssertNotNil(session.snapshot)
        XCTAssertLessThan(session.pace(5.5), 5.5)
        XCTAssertGreaterThanOrEqual(session.status.minute, 712)

        let floor = FloorPlan(day: 1, hall: table.floor.hall)
        let b = try XCTUnwrap(floor.booths.first { $0.block == report.table.block && $0.number == report.table.number })
        let from = SIMD2(Float(stand.x), Float(stand.z))
        XCTAssertEqual(session.slide(from: from, to: from, y: 0), from)
        let stopped = session.slide(from: from, to: SIMD2(Float(b.x), Float(b.z)), y: 0)
        XCTAssertNotEqual(stopped, SIMD2(Float(b.x), Float(b.z)))

        session.pause(true)
        let held = session.status.minute
        session.update(x: stand.x, y: stand.y, z: stand.z, fieldOfView: 60, time: 60)
        _ = await session.report(settings, table: table)
        XCTAssertEqual(session.status.minute, held)

        session.stop()
        XCTAssertFalse(session.status.running)
        XCTAssertNil(session.snapshot)
    }
}
