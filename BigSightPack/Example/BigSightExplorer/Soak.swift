import BigSightPack
import Foundation
import UIKit

// Launch with "-soak YES" to measure a cold start, a station-to-venue walk, a floor change
// and repeated jumps between distant areas. The report is written to Documents/soak.json.
@MainActor
final class Soak {
    private struct Step {
        var name: String
        var route: PackRoute?
        var spawn: PackSpawn?
        var frames = PackFrameTimes()
        var footprint = 0
        var unreadySeconds: Double = 0
        var seconds: Double = 0
    }

    private let view: PackExplorerView
    private var steps: [Step] = []
    private var index = -1
    private var settled: Double = 0
    private var started = CACurrentMediaTime()
    private var last = CACurrentMediaTime()
    private var coldStart: Double?
    private var peak = 0
    private var peakAssets = 0
    private var done = false
    private(set) var phase: String? = "Cold start"

    init(view: PackExplorerView) {
        self.view = view
        let pack = view.session.pack
        for name in ["Station to venue", "Entrance to West 4F"] {
            if let route = pack.manifest.navigation.routes.first(where: { $0.name == name }) {
                steps.append(Step(name: "Walk: " + name, route: route))
            }
        }
        let rounds = max(1, UserDefaults.standard.integer(forKey: "rounds") == 0 ? 10 : UserDefaults.standard.integer(forKey: "rounds"))
        for round in 1...rounds {
            for name in ["TFT East Atrium", "East 7 · 8 Link Space", "West Atrium", "East Galleria"] {
                if let spawn = pack.spawn(named: name) { steps.append(Step(name: "Round \(round): " + name, spawn: spawn)) }
            }
        }
    }

    private static var processStart: Double {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        sysctl(&mib, 4, &info, &size, nil, 0)
        let t = info.kp_proc.p_starttime
        return Double(t.tv_sec) + Double(t.tv_usec) / 1e6
    }

    func tick() {
        guard !done else { return }
        let now = CACurrentMediaTime()
        let dt = now - last
        last = now
        let session = view.session
        let footprint = PackMemory.footprint
        peak = max(peak, footprint)
        peakAssets = max(peakAssets, session.streamer.statistics.residentBytes)
        let ready = session.isReady
        if index < 0 {
            guard ready else { return }
            coldStart = Date().timeIntervalSince1970 - Soak.processStart
            advance()
            return
        }
        steps[index].seconds += dt
        steps[index].frames.record(dt)
        if !ready { steps[index].unreadySeconds += dt }
        if steps[index].route != nil {
            if session.follower == nil { advance() }
        } else {
            settled = ready ? settled + dt : 0
            if settled > 1.5 { advance() }
        }
    }

    private func advance() {
        if index >= 0 { steps[index].footprint = PackMemory.footprint }
        index += 1
        settled = 0
        guard index < steps.count else {
            finish()
            return
        }
        phase = steps[index].name
        if let route = steps[index].route {
            view.session.follow(route)
        } else if let spawn = steps[index].spawn {
            view.session.teleport(to: spawn)
        }
    }

    private func finish() {
        done = true
        phase = "Soak finished"
        let stream = view.session.streamer.statistics
        var report: [String: Any] = [
            "device": deviceModel, "system": UIDevice.current.systemName + " " + UIDevice.current.systemVersion,
            "physicalMemoryMB": Int(ProcessInfo.processInfo.physicalMemory >> 20),
            "budgetMB": view.session.streamer.configuration.memoryBudget >> 20, "radiusScale": view.session.streamer.configuration.radiusScale,
            "coldStartSeconds": coldStart ?? 0, "peakFootprintMB": peak >> 20, "peakAssetsMB": peakAssets >> 20,
            "finalFootprintMB": PackMemory.footprint >> 20, "memoryWarnings": stream.memoryWarnings,
            "tileLoads": stream.loads, "tileEvictions": stream.evictions, "loadFailures": stream.failures,
            "totalSeconds": CACurrentMediaTime() - started
        ]
        report["steps"] = steps.map { step -> [String: Any] in
            ["name": step.name, "seconds": step.seconds, "footprintMB": step.footprint >> 20,
             "frameP50": step.frames.percentile(0.5), "frameP95": step.frames.percentile(0.95),
             "frameP99": step.frames.percentile(0.99), "unreadySeconds": step.unreadySeconds]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) else { return }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? data.write(to: folder.appendingPathComponent("soak.json"))
        print("SOAK_REPORT", String(decoding: data, as: UTF8.self))
    }

    private var deviceModel: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated + " (simulator)" }
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        var machine = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.machine", &machine, &size, nil, 0)
        return String(cString: machine)
    }
}
