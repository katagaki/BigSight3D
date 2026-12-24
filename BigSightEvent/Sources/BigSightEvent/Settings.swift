import Foundation

public struct EventSettings: Equatable, Sendable {
    // 1, 2 and 3 are December 29, 30 and 31, 2026.
    public var day = 1
    // Minutes since midnight.
    public var arrival = 570.0
    public var ticket = Ticket.am
    public var gate = Gate.east
    public var season = Season.winter
    // Minutes of a recorded wait to replay at the chosen circle, or 0 to simulate it.
    public var example = 0.0
    // 0 uses the season's usual attendance.
    public var participants = 0.0
    // 0 varies the gate crowd on every run.
    public var surge = 0.0
    public var packing = 1.55
    public init() {}

    public static let arrivals = 360.0...955.0
    public var choosesGate: Bool { ticket != .pm && arrival < 720 }
}

public struct EventTable: Equatable, Sendable {
    public enum Floor: String, CaseIterable, Sendable {
        case east = "E123", east7 = "E7", west = "W12", south = "S12"
        public var name: String {
            switch self {
            case .east: "East 1–3"
            case .east7: "East 7"
            case .west: "West 1–2"
            case .south: "South 1–2"
            }
        }
        var hall: Hall { Hall(rawValue: rawValue)! }
    }
    public var floor = Floor.east
    public var block = "ア"
    public var number = 1
    // 0 for space a, 1 for space b.
    public var side = 0
    public init() {}
}

// Somewhere to put the player. Yaw follows the venue model: 0 faces north and positive turns west.
public struct EventPlace: Sendable {
    public var name: String
    public var x, y, z, yaw, pitch: Double
    public init(name: String, x: Double, y: Double, z: Double, yaw: Double, pitch: Double) {
        self.name = name
        self.x = x
        self.y = y
        self.z = z
        self.yaw = yaw
        self.pitch = pitch
    }
}

public struct EventReport: Sendable {
    public struct Visitor: Sendable {
        public var summary: String
        public var canAdvance: Bool
        public var crossing: Bool
    }
    public var estimate = ""
    public var blocks: [String] = []
    public var numbers: [Int] = []
    public var table = EventTable()
    public var line = ""
    public var visitTitle = "Visit Table"
    public var canVisit = false
    public var outdoorTail = 0
    public var running = false
    // The settings match the event that is running.
    public var current = false
    public var visitor: Visitor?
    public init() {}
}

public func eventClock(_ minute: Double) -> String { String(format: "%02d:%02d", Int(minute) / 60, Int(minute) % 60) }

// The names both apps show for each setting.
public enum EventChoices {
    public static let days: [(name: String, value: Int)] = [("Dec 29 · Tue", 1), ("Dec 30 · Wed", 2), ("Dec 31 · Thu", 3)]
    public static let tickets: [(name: String, value: Ticket)] = [("Early", .early), ("Morning", .am), ("Afternoon", .pm)]
    public static let gates: [(name: String, value: Gate)] = [("East", .east), ("West / South", .west)]
    public static let seasons: [(name: String, value: Season)] = [("Winter", .winter), ("Summer", .summer)]
    public static let examples: [(name: String, value: Double)] = [("Simulated", 0), ("C107 · 50 min", 50), ("C108 · ~130 min", 130)]
    public static let participants: [(name: String, value: Double)] = [
        ("Season default", 0), ("100,000", 100_000), ("120,000", 120_000), ("130,000", 130_000), ("150,000", 150_000), ("170,000", 170_000)
    ]
    public static let surges: [(name: String, value: Double)] = [("Vary per run", 0), ("Light −15%", 0.85), ("Typical", 1), ("Busy +15%", 1.15)]
    public static let packings: [(name: String, value: Double)] = [("Packed · 1.55× rows", 1.55), ("Photo baseline", 1)]
    public static let sides: [(name: String, value: Int)] = [("a", 0), ("b", 1)]
    public static let speeds: [Double] = [1, 5, 10]
    public static let note = "C109 layout · Entry estimates use attendee reports. Circle examples replay individual waits. The clock runs in real time unless you speed it up, and stops while this panel is open. Sell-outs are simulated. Travel is instant. Circle sales close at 16:00."
    public static let countsNote = "Missing counts use a simulated popularity based on placement. Optional CSV columns are wcid,count."
}
