import Foundation

public struct EventCamera: Sendable {
    public var spot: String
    public var name: String
    public var x, y, z, yaw, pitch: Double
    public var lens: Double

    private init(_ spot: String, _ name: String, _ from: (Double, Double, Double), _ at: (Double, Double, Double), _ lens: Double) {
        self.spot = spot
        self.name = name
        (x, y, z) = (from.0, from.1 - 1.58, from.2)
        yaw = atan2(from.0 - at.0, from.2 - at.2)
        pitch = atan2(at.1 - from.1, hypot2(from.0 - at.0, from.2 - at.2))
        self.lens = lens
    }

    // Fixed views of every line. The hotel rooms are where attendees film them, the roof is from a committee photo.
    public static let all = [
        EventCamera("Ariake Washington Hotel", "Entrance plaza", (59.1, 42.3, -321), (-10, 0, -375), 62),
        EventCamera("Ariake Washington Hotel", "Yagura Bridge", (58, 40, -290), (0, 2, -170), 46),
        EventCamera("Daiwa Roynet Hotel Ariake", "Entrance plaza", (153, 46, -497), (-14, 0, -378), 30),
        EventCamera("TFT Building", "Center Promenade", (-258, 47, -346), (-430, 3, -388), 58),
        EventCamera("Tokyo Baycourt Club", "Yume-no-Ohashi", (-608.7, 72, -327.7), (-690, 0, -392), 62),
        EventCamera("South Halls", "Rooftop", (-78, 34, 213), (-46, 12, 118), 58),
        EventCamera("East 8 roof", "East Parking", (620, 30, 88), (735, 0, -60), 62),
        EventCamera("East 6 roof", "East 3 shutters", (548, 26, 20), (518, 0, 62), 66)
    ]
}
