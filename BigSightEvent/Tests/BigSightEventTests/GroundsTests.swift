import XCTest
@testable import BigSightEvent

final class GroundsTests: XCTestCase {
    func testDistrictGuideAndStationForecourt() throws {
        let guide = DistrictGuide.shared
        let names = guide.around + guide.event
        XCTAssertEqual(Set(names).count, names.count)
        for name in names {
            XCTAssertEqual(venue.stops.filter { $0.name == name }.count, 1, name)
        }
        for place in guide.places {
            let stop = try XCTUnwrap(venue.stops.first { $0.name == place.name })
            XCTAssertGreaterThanOrEqual(place.outline.count, 6)
            XCTAssertTrue(place.outline.count.isMultiple(of: 2))
            let position = SIMD3<Float>(Float(stop.x), Float(stop.y), Float(stop.z))
            XCTAssertEqual(guide.place(at: position, in: place.parent, duringEvent: true)?.name, place.name)
            XCTAssertNil(guide.place(at: position + SIMD3(0, 15, 0), in: place.parent, duringEvent: true))
            if place.eventOnly == true {
                XCTAssertNil(guide.place(at: position, in: place.parent, duringEvent: false))
            }
        }
        XCTAssertNil(guide.place(at: SIMD3(869, 0, -151), in: "East Outdoor Parking", duringEvent: false))
        XCTAssertEqual(guide.place(at: SIMD3(886, 0, -151), in: "East Outdoor Parking", duringEvent: false)?.name,
                       "Ariake East Quay")
        XCTAssertNil(guide.place(at: SIMD3(903, 0, -151), in: nil, duringEvent: false))
        let surfaces = [guide.water, guide.green, guide.buildings, guide.yards, guide.city.blocks, guide.city.asphalt]
        for group in surfaces + [guide.roads, guide.paths, guide.city.rail] {
            XCTAssertFalse(group.isEmpty)
            for path in group {
                XCTAssertGreaterThanOrEqual(path.count, 4)
                XCTAssertTrue(path.count.isMultiple(of: 2))
                XCTAssertTrue(path.allSatisfy(\.isFinite))
            }
        }
        let canal = try XCTUnwrap(guide.water.first).map(Double.init)
        XCTAssertTrue(contains(canal, -780, -385))
        XCTAssertFalse(contains(canal, -680, -510))
        XCTAssertFalse(contains(canal, -1042, -231))
        XCTAssertTrue(contains(canal, -1100, 53))
        XCTAssertFalse(contains(canal, -745, 53))
        XCTAssertTrue(contains(canal, -305, 53))
        XCTAssertTrue(guide.city.blocks.contains { contains($0.map(Double.init), -498, -272) })
        for (x, z) in [(53.17, -496.0), (-80.5, -436), (137.15, -474.2)] {
            XCTAssertFalse(venue.open(x, z, 0))
        }
        XCTAssertTrue(venue.open(48, -490, 0))
        XCTAssertTrue(venue.open(-80.5, -429.5, 0))
    }

    func testLightFollowsTheDayAndSeason() {
        let dark = EventDaylight(360, winter: true, day: 1), dawn = EventDaylight(410, winter: true, day: 1)
        let evening = EventDaylight(996, winter: true, day: 1)
        XCTAssertEqual(dark.light, 0)
        XCTAssertGreaterThan(dawn.warmth, 0.95)
        XCTAssertEqual(dawn.light, evening.light)
        XCTAssertGreaterThan(dawn.bearing.x, 0)
        XCTAssertLessThan(evening.bearing.x, 0)
        XCTAssertGreaterThan(EventDaylight(360, winter: false, day: 1).light, dawn.light)
        XCTAssertEqual(EventDaylight(720, winter: true, day: 1), EventSession.Status().daylight)
        XCTAssertEqual(EventDaylight(1020, winter: false, day: 1).light, 1, accuracy: 0.01)
    }

    func testBoothFootprintsAndNewDestinations() throws {
        let grounds = Grounds(day: 1)
        let plots = grounds.plots.filter { $0.site.kind == .booth }
        XCTAssertEqual(Set(plots.map(\.id)).count, 127)
        XCTAssertEqual(plots.filter { $0.site.width < 2 }.count, 22)
        for p in plots {
            let s = p.site
            XCTAssertEqual(s.y, 15)
            XCTAssertTrue(grounds.blocked(s.x, s.z, 15, 810))
            XCTAssertFalse(grounds.blocked(s.x, s.z, 0, 810))
            for u in [-0.49, 0.49] {
                for v in [-0.49, 0.49] {
                    let (x, z) = p.world(u * s.width, v * s.depth)
                    XCTAssertTrue(venue.onGround(x, z, 15), s.label)
                    XCTAssertTrue(grounds.blocked(x, z, 15, 810), s.label)
                }
            }
        }
        let names = ["East 2 Loading Yard", "East 7 Antenna Area", "East 8 Photo Area", "West 4B Truck Yard",
                     "Restaurant Avenue Garden", "Tokyo Rinkai Disaster Prevention Park", "Ariake East Quay", "Sona Area Tokyo", "Toyota Arena Tokyo", "Aomi Bridge Landing"]
        for name in names {
            let stop = try XCTUnwrap(venue.stops.first { $0.name == name }, name)
            XCTAssertTrue(venue.open(stop.x, stop.z, stop.y), name)
            for minute in [385.0, 570, 688, 785, 930, 990] {
                XCTAssertFalse(grounds.blocked(stop.x, stop.z, stop.y, minute), name)
            }
        }
    }

    func testHoursAndRelocation() {
        for day in 1...3 {
            let g = Grounds(day: day)
            XCTAssertEqual(g.close, day == 3 ? 960 : 1020)
            XCTAssertEqual(g.photoClose, day == 3 ? 960 : 990)
            let vans = g.plots.map(\.site).filter { $0.kind == .van }
            func active(_ t: Double, _ x: ClosedRange<Double>) -> Int {
                vans.filter { x.contains($0.x) && $0.start <= t && t < $0.end && g.present($0, t) }.count
            }
            XCTAssertEqual(active(360, 800...840), 4)
            XCTAssertEqual(active(660, 800...840), 0)
            XCTAssertEqual(active(779, 590...620), 0)
            XCTAssertEqual(active(780, 590...620), day == 3 ? 1 : 4)
            XCTAssertEqual(active(980, 30...45), day == 3 ? 0 : 1)
            XCTAssertEqual(active(1000, 30...45), day == 3 ? 0 : 1)
            XCTAssertFalse(g.blocked(820.5, -245.12, 0, 675))
            XCTAssertTrue(g.blocked(597, -155.2, 0, 810))
            let painter = Painter()
            var titles = Set<String>()
            let people = g.prepare(painter, x: 397, z: 136, minute: 810, participants: 130000, open: venue.open, roofed: venue.roofed) { text, _, _, _, _, _, _ in
                titles.insert(text)
            }
            XCTAssertEqual(titles.contains("年越しそば"), day == 3)
            XCTAssertEqual(painter.shadows.filter { abs($0.x - 400) < 3 && abs($0.z - 146) < 2 }.count, 5)
            XCTAssertTrue(painter.shadows.contains { $0.x == 400 && $0.z == 146 && $0.w > 5 })
            XCTAssertTrue(people.contains { $0.gear.role == .staff })
            XCTAssertFalse(painter.hard.isEmpty)
        }
    }

    func testWaitingAreasLeaveWalkingRoutesOpen() {
        let g = Grounds(day: 1), painter = Painter()
        let flow = Concourse(venue.open, paths: venue.paths, grounds: g)
        for (x, z) in [(397.0, 136.0), (-44, 100), (59, 86), (-27, 274), (-56, 346), (570, 49), (598, -155)] {
            painter.reset()
            let people = g.prepare(painter, x: x, z: z, minute: 810, participants: 130000, open: { a, b, h in
                venue.open(a, b, h) && !flow.reserved(a, b, h)
            }, roofed: venue.roofed) { _, _, _, _, _, _, _ in }
            let waiting = people.filter { $0.visible && $0.gear.role != .staff }
            XCTAssertFalse(waiting.isEmpty)
            for p in waiting { XCTAssertFalse(flow.reserved(p.x, p.z, p.y)) }
            if x == 570 {
                XCTAssertTrue(waiting.contains { $0.gear.role == .costume })
                XCTAssertTrue(waiting.contains { $0.gear.role == .camera })
            }
        }
    }

    func testServiceCyclesAndCostumes() throws {
        let g = Grounds(day: 1), painter = Painter()
        func crowd(_ x: Double, _ z: Double, _ minute: Double) -> [Attendant] {
            painter.reset()
            return g.prepare(painter, x: x, z: z, minute: minute, participants: 130000, open: venue.open, roofed: venue.roofed) { _, _, _, _, _, _, _ in }
        }
        var people = crowd(397, 136, 810)
        let customer = try XCTUnwrap(people.first { $0.counter?.row == 0 })
        let q = try XCTUnwrap(customer.counter)
        let boundary = (ceil((810 * 60 + q.offset) / q.period) * q.period - q.offset) / 60
        let first = try XCTUnwrap(people.firstIndex { $0.counter?.key == q.key && $0.counter?.row == 0 })
        let exit = try XCTUnwrap(people.firstIndex { $0.counter?.key == q.key && $0.counter?.row == -1 })
        for i in people.indices { people[i].advance(boundary - 0.001, 1, true) }
        let served = people[first].seed
        for i in people.indices { people[i].advance(boundary + 0.016, 1, true) }
        XCTAssertEqual(people[exit].seed, served)
        XCTAssertTrue(people[exit].walking)
        XCTAssertTrue(people[first].walking)
        XCTAssertNotEqual(people[first].seed, served)
        for p in people where p.visible && p.gear.role == .visitor {
            XCTAssertTrue(venue.open(p.x, p.z, p.y))
            XCTAssertFalse(g.blocked(p.x, p.z, p.y, boundary))
        }
        people[exit].advance(boundary + 0.05, 1, true)
        XCTAssertFalse(people[exit].visible)
        let photos = crowd(562, 57, 770)
        XCTAssertTrue(photos.contains { $0.gear.role == .camera })
        XCTAssertTrue(photos.contains { $0.gear.role == .costume })
        XCTAssertFalse(crowd(562, 57, 990).contains { $0.gear.role == .costume })
    }

    func testEventRoutes() {
        let g = Grounds(day: 1)
        let flow = Concourse(venue.open, paths: venue.paths, grounds: g)
        let trails = flow.lanes.compactMap(\.trail)
        XCTAssertEqual(Set(trails.map(\.name)).count, 33)
        XCTAssertEqual(trails.count, 60)
        for lane in flow.lanes where lane.trail != nil {
            for p in lane.path {
                let off = (p.lo + p.hi) / 2
                XCTAssertLessThanOrEqual(p.lo, p.hi)
                XCTAssertTrue(venue.open(p.x + p.v * off, p.z - p.u * off, p.y), lane.trail!.name)
            }
        }
        for t in [385.0, 570, 688, 785, 930, 990] {
            flow.tick(t, 0, view: Waypoint(x: 0, z: 0))
            let walkers = flow.people.filter { $0.lane.trail != nil }
            XCTAssertFalse(walkers.isEmpty)
            let blocked = walkers.first { !venue.open($0.x, $0.z, $0.y) || g.blocked($0.x, $0.z, $0.y, t) }
            XCTAssertNil(blocked?.lane.trail?.name, "At minute \(t)")
        }
    }
}

extension GroundsTests {
    func testStreetSignalsHeadwayAndBraking() throws {
        let roads = RoadTraffic(), local = try XCTUnwrap(roads.lanes.first)
        XCTAssertEqual(roads.lanes.count, 5)
        XCTAssertEqual(local.signals.count, 2)
        XCTAssertEqual(roads.lanes.reduce(0) { $0 + $1.cars.count }, 125)
        var walk = false, braking = false, restart = false
        for i in 0..<1400 {
            let stand = i < 180
            roads.tick(0.1, x: 618, y: 0, z: stand ? -165 : -196, walkers: [])
            if stand { XCTAssertFalse(roads.green) }
            walk = walk || roads.walk
            braking = braking || local.cars.contains { $0.braking && $0.speed < 0.1 }
            restart = restart || (braking && roads.green && local.cars.contains { abs($0.x - 618) < 3 && $0.z < -157 && $0.z > -186 })
            for (j, car) in local.cars.enumerated() {
                let next = local.cars[(j + 1) % local.cars.count]
                let gap = (next.s - car.s + local.length).truncatingRemainder(dividingBy: local.length)
                XCTAssertGreaterThan(gap - (car.span + next.span) / 2, 2.2)
                if roads.walk || stand {
                    for stop in local.signals { XCTAssertGreaterThan(abs(stop - car.s), 3 + car.span / 2) }
                }
            }
        }
        XCTAssertTrue(walk && braking && restart)
    }
}
