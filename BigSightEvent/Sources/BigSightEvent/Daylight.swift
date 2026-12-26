import Foundation

public struct EventDaylight: Sendable, Equatable {
    public var light: Float = 1
    public var warmth: Float = 0
    public var bearing: SIMD2<Float> = .zero

    init() {}

    init(_ minute: Double, winter: Bool, day: Int) {
        let rise = winter ? 410.0 : 300, set = winter ? (day == 1 ? 996.0 : 997) : 1111
        let above = min(minute - rise, set - minute)
        if above >= 97 { return }
        func smooth(_ a: Double, _ b: Double) -> Double {
            let t = clamp((above - a) / (b - a), 0, 1)
            return t * t * (3 - 2 * t)
        }
        light = Float(smooth(-42, 97))
        warmth = Float(smooth(-39, 3) * (1 - smooth(3, 97)))
        let morning = minute < (rise + set) * 0.5
        let azimuth = winter ? (morning ? 118.4 : 241.7) : (morning ? 71.8 : 287.9)
        let angle = Float((azimuth + 33.7) * Double.pi / 180)
        bearing = SIMD2(sin(angle), -cos(angle))
    }
}

extension Festival {
    var daylight: EventDaylight { EventDaylight(minute, winter: settings.season == .winter, day: day) }
}
