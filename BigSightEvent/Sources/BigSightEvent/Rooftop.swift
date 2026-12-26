import Foundation

// Early entrants for the West side: the wristband line on the Event Plaza, then three lines on the roof.
enum Rooftop {
    private static let f = 5.6, roof = 15.0
    // Wristbands are handed out beside the cafe on the Event Plaza. The line for them runs back over Yagura Bridge and
    // along the south side of the plaza.
    private static let reception = Track([Corner(-150, -347), Corner(-7.9, -347, 6), Corner(-7.9, -262, 5), Corner(-1.6, -254, 3), Corner(-1.6, -140, 8), Corner(0.6, -90, 20), Corner(0.6, -11.5, 8), Corner(-34, -11.5, 8), Corner(-52, 1)])
    private static func slope(_ x: Double, _ z: Double) -> Double { z > -233 ? f : z < -251 ? 0 : curve(Promenade.steps, z) }
    private static let joining: [(Double, Double)] = [(0, 385), (0.08, 420), (0.25, 450), (0.6, 480), (0.9, 515), (0.96, 540), (1, 592)]

    // Three lines wait on the roof, from the left at the top of the stairs: circles, West corporate and South corporate.
    private static let stairs = [Corner(-34.8, 66.4), Corner(-34.8, 69.5, 2)]
    private static let inward = [Corner(-22.5, 80.5, 4), Corner(21.2, 80.5, 4), Corner(31.2, 70.5, 3), Corner(37.2, 65.2, 3), Corner(40, 61)]
    private struct Area { var x, near, far: Double; var path: [Corner] }
    private static let circles: [Area] = [-19, -22.1, -25.2, -28.3].map { x in
        Area(x: x, near: 85, far: 128, path: stairs + [Corner(-31.6, 71.5, 2), Corner(-31.6, 130.4, 1.4), Corner(x, 130.4, 1.4), Corner(x, 80.5, 3)] + inward.dropFirst())
    } + [-47, -50.1, -53.2, -56.3, -59.4, -62.5, -69, -72.1, -75.2].map { x in
        Area(x: x, near: 76, far: 134, path: stairs + [Corner(-43.6, 69.5, 3), Corner(-43.6, 136, 1.4), Corner(x, 136, 1.4), Corner(x, 71.3, 3), Corner(-31.7, 71.3, 3)] + inward)
    }
    private static let westCorporate: [Area] = [-47, -50.1, -53.2, -56.3, -59.4, -62.5].map { x in
        Area(x: x, near: 143, far: 189, path: stairs + [Corner(-43.6, 69.5, 3), Corner(-43.6, 191.5, 1.4), Corner(x, 191.5, 1.4), Corner(x, 138.8, 3), Corner(-29, 138.8)])
    }
    private static let southCorporate: [Area] = [-69, -72.1, -75.2].map { x in
        Area(x: x, near: 190, far: 140, path: stairs + [Corner(-65.8, 69.5, 3), Corner(-65.8, 137.4, 1.2), Corner(x, 137.4, 1.2), Corner(x, 197.5, 1.5), Corner(-65.8, 197.5, 1.5), Corner(-65.8, 212)])
    }

    private static func rows(_ areas: [Area]) -> [Column] {
        areas.enumerated().map { k, a in
            let track = Track(a.path), length = track.length
            var seats: [Double] = [], out = Cursor(), d = 0.0
            while d < length {
                track.ahead(d, 0, &out)
                if abs(out.along - a.x) < 0.05 && (out.across - a.near) * (out.across - a.far) <= 0 && (seats.isEmpty || d >= seats[seats.count - 1] + 0.75) { seats.append(d) }
                d += 0.05
            }
            let c = Column(k: k, ticket: .early, track: track, seats: seats, stands: seats.indices.map { seats[0] + Double($0) * 0.64 }, from: 0, to: 0, release: 0)
            c.begin = length
            return c
        }
    }

    struct Line {
        var name: Flow
        var title: String
        fileprivate var columns: [Column]
        fileprivate var release, rate: Double
        fileprivate var index: Int
    }
    static let lines = [
        Line(name: .circles, title: "サークル", columns: rows(circles), release: 584, rate: 3.2, index: 0),
        Line(name: .westCorporate, title: "西企業", columns: rows(westCorporate), release: 626, rate: 2.1, index: 1),
        Line(name: .southCorporate, title: "南企業", columns: rows(southCorporate), release: 626, rate: 1.2, index: 2)
    ]
    private static let everyone = Double(lines.reduce(0) { $0 + $1.columns.reduce(0) { $0 + $1.depth * 4 } })
    private static let settling: [(Double, Double)] = [(0, 484), (0.3, 497), (0.6, 515), (0.86, 540), (0.95, 575), (1, 600)]
    private static func share(_ participants: Double) -> Double { clamp(participants / 150000, 0.3, 1) }
    // The doors are two narrow openings either side of a post.
    private static let door: Double = {
        let passage = Track([Corner(-30, 80.5)] + inward.dropFirst())
        var out = Cursor(), d = 0.0
        while true {
            passage.ahead(d, 0, &out)
            if out.along <= 23.85 { return d }
            d += 0.05
        }
    }()

    static func bands(_ day: LineDay) -> WaitingLine {
        let columns = Promenade.procession(track: reception, ticket: .early, people: everyone * share(day.participants), filling: joining, release: 480, lead: 30)
        reception.skirt(day.open, slope)
        return WaitingLine(LineRules(seed: 4000000, columns: columns, rates: [.early: 1.55 / day.surge], push: 1.12, opens: [.early: 480], serving: 90, seated: 0, post: 0,
                                     level: slope, near: { $0 > -280 && $0 < 170 && $1 < 90 && $1 > -520 },
                                     pose: Promenade.pose, come: Promenade.come, coming: Promenade.coming), open: day.open, guest: day.guest)
    }

    static func line(_ line: Line, _ day: LineDay) -> WaitingLine {
        let total = line.columns.reduce(0) { $0 + $1.depth }, all = rounded(Double(total) * share(day.participants))
        var left = all, done = 0, list: [Column] = []
        for c in line.columns {
            let n = min(left, c.depth)
            if n == 0 { break }
            left -= n
            let from = curve(settling, Double(done) / Double(all))
            done += n
            let copy = c.copy(rows: n, from: from, to: curve(settling, Double(done) / Double(all)), stand: 578, release: line.release)
            copy.begin = c.begin
            copy.name = c.k == 0 ? line.title + " 列" : nil
            list.append(copy)
        }
        let doors = line.index == 0
        func split(_ d: Double, _ o: Double) -> Double {
            let near = doors ? max(0, 1 - abs(d - door) / 3) : 0
            return o + ((o > 0 ? 1 : o < 0 ? -1 : 0) * (0.8 + abs(o) * 0.4) - o) * near
        }
        return WaitingLine(LineRules(seed: 4100000 + line.index * 20000, columns: list, rates: [.early: line.rate / day.surge], push: 1.2, opens: [.early: 630], serving: 90,
                                     seated: 0.8, post: 0, wide: 4, staffed: 480, level: { _, _ in roof }, near: { $0 > -140 && $0 < 90 && $1 > -20 && $1 < 270 },
                                     pose: { c, d, o, out in c.track.ahead(d, split(d, o), &out) },
                                     // The stair head is narrow, so people come out of it close together and then spread out.
                                     come: { c, s, o, out in c.track.ahead(c.begin - s, o * clamp(s / 9, 0.25, 1), &out) },
                                     coming: Promenade.coming), open: day.open, guest: day.guest)
    }

    // Down the escalators from 4F, through the shutters into West 4, and over the link to South 3.
    static let descents: [[Pin]] = [(41.1, 56.1, 54.4, 42.8), (42.3, 57.3, 55.6, 44), (43.5, 58.5, 56.8, 45.2)].map { a, b, c, d in
        [[40, 61, roof, 1.2], [a - 1.4, b + 1.4, roof, 0.35], [a, b, roof], [c, d, f, 0.35], [c + 1.6, d - 1.6, f, 0.35], [55.4, 40.2, f, 0.8], [52.5, 39.3, f, 1.4], [45, 40.2, f, 1.6], [36.5, 45.5, f, 1.6], [31.2, 54, f, 1.6], [29.2, 60, f, 1.5], [30.5, 66, f, 1.6]]
    }
    static let shutters: [[Pin]] = [(-26.3, 140.3, 0.0), (-24.88, 138.88, 1)].map { x, z, i in
        [[-29, 138.8, roof, 1.2], [x - 0.7, z - 0.7, roof, 0.35], [x, z, roof, 0.35], [x + 0.7, z + 0.7, roof, 0.35], [-20.5 - i, 144.2 - i * 1.4, roof, 0.8], [-13, 144.5, roof, 1], [-13.4, 150, roof, 1.1], [-13.4, 158, roof, 1.5], [-12, 166, roof, 1.45], [-12, 172.7, roof, 1.3], [3, 173.6, roof, 1.1]]
    }
    static let crossing: [Pin] = [[-65.8, 212, roof, 1.3], [-65.8, 222, roof, 1.2], [-66.2, 225.8, roof, 1], [-69.6, 227.2, roof, 0.6], [-70.4, 230, roof, 0.4], [-70.7, 232, roof, 0.7], [-72.2, 234, roof, 1], [-75, 237.3, roof, 1.2], [-79, 240, roof, 1.4], [-86, 242, roof, 1.4]]
    static let cafe: [Pin] = [[-52, 1, f, 1.5], [-44, 7, f, 1.8], [-40.5, 13, f, 1.8], [-37, 26, f, 2], [-36, 40, f, 2], [-8, 42, f, 2], [-1, 50, f, 2], [-10, 60, f, 2], [-25, 65.5, f, 1]]
}
