import Foundation

public struct DistrictGuide: Decodable, Sendable {
    public struct City: Decodable, Sendable {
        public let blocks, asphalt, rail: [[Float]]
    }

    public struct Place: Decodable, Sendable {
        public let name: String
        public let jp: String
        let outline: [Double]
        let parent: String?
        let height: Float?
        let eventOnly: Bool?
        public let label: [Float]?
    }

    public let around, event: [String]
    public let places: [Place]
    public let water, green, buildings, yards, roads, paths: [[Float]]
    public let city: City

    public static let shared: DistrictGuide = {
        let url = Bundle.module.url(forResource: "district", withExtension: "json")!
        return try! JSONDecoder().decode(DistrictGuide.self, from: Data(contentsOf: url))
    }()

    public func place(at p: SIMD3<Float>, in area: String?, duringEvent: Bool) -> Place? {
        places.first { place in
            if let area, place.parent != area { return false }
            if !duringEvent && place.eventOnly == true { return false }
            guard (-0.5...3.5).contains(p.y - (place.height ?? 0)) else { return false }
            return contains(place.outline, Double(p.x), Double(p.z))
        }
    }
}
