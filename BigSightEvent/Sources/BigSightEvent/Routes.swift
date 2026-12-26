import Foundation

struct Trail {
    let name: String
    let rate: Double
    let pulse, departing: Bool
    let points: [Pin]
    let profile: [(Double, Double)]

    private struct Network: Decodable {
        struct Route: Decodable {
            let name, profile: String
            let rate: Double
            let both: Bool
            let points: [[Double]]
        }
        let profiles: [String: [[Double]]]
        let trails: [Route]
    }

    static let all: [Trail] = {
        let url = Bundle.module.url(forResource: "routes", withExtension: "json")!
        let network = try! JSONDecoder().decode(Network.self, from: Data(contentsOf: url))
        var trails: [Trail] = []
        for route in network.trails {
            let points = route.points.map { Pin($0) }
            let profile = network.profiles[route.profile]!.map { ($0[0], $0[1]) }
            let pulse = route.profile == "westIn" || route.profile == "eastIn"
            for path in route.both ? [points, Array(points.reversed())] : [points] {
                trails.append(Trail(name: route.name, rate: route.rate, pulse: pulse, departing: route.profile == "railOut" || route.profile == "walk", points: path, profile: profile))
            }
        }
        return trails
    }()
}
