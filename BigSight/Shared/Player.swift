import Foundation
import simd

struct MoveInput {
    var forward: Float = 0
    var strafe: Float = 0
    var vertical: Float = 0
    var turn: Float = 0
    var look: Float = 0
    var run = false
    var jump = false
}

struct Player {
    static let radius: Float = 0.35
    static let height: Float = 1.7
    static let eye: Float = 1.58
    static let stepHeight: Float = 0.5

    var pos = V3(0, 0, 0)
    var yaw: Float = 0
    var pitch: Float = 0
    var vy: Float = 0
    var flying = false
    var onGround = true

    var forward: V3 { V3(-sin(yaw), 0, -cos(yaw)) }
    var right: V3 { V3(cos(yaw), 0, -sin(yaw)) }

    mutating func apply(_ t: Teleport) {
        pos = t.pos
        yaw = t.yaw
        pitch = t.pitch
        flying = t.fly
        vy = 0
        onGround = !t.fly
    }

    mutating func step(_ input: MoveInput, dt: Float, world: World, pace: ((Float) -> Float)? = nil) {
        yaw += input.turn * 1.8 * dt
        pitch = min(max(pitch + input.look * 1.2 * dt, -1.5), 1.5)

        if flying {
            let speed: Float = input.run ? 150 : 45
            let look = V3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
            pos += (look * input.forward + right * input.strafe + V3(0, 1, 0) * input.vertical) * speed * dt
            pos.y = max(pos.y, 0.5)
            return
        }

        let usual: Float = input.run ? 16 : 5.5
        let speed = pace?(usual) ?? usual
        var move = forward * input.forward + right * input.strafe
        let length = simd_length(move)
        if length > 1 { move /= length }
        move *= speed * dt

        let steps = max(1, Int(ceil(simd_length(move) / 0.15)))
        let delta = P2(move.x, move.z) / Float(steps)
        for _ in 0..<steps {
            let target = P2(pos.x, pos.z) + delta
            if let resolved = world.resolve(target, y: pos.y) {
                pos.x = resolved.x
                pos.z = resolved.y
            }
            if onGround {
                let g = world.ground(P2(pos.x, pos.z), y: pos.y)
                if g > pos.y { pos.y = g }
            }
        }

        if onGround, let v = world.conveyorVelocity(at: P2(pos.x, pos.z), y: pos.y),
           let moved = world.resolve(P2(pos.x, pos.z) + v * dt, y: pos.y) {
            pos.x = moved.x
            pos.z = moved.y
        }

        if input.jump && onGround {
            vy = 7
            onGround = false
        }

        let ground = world.ground(P2(pos.x, pos.z), y: pos.y)
        if onGround && pos.y - ground < 0.6 {
            pos.y = ground
            vy = 0
        } else {
            vy -= 25 * dt
            pos.y += vy * dt
            if pos.y <= ground {
                pos.y = ground
                vy = 0
                onGround = true
            } else {
                onGround = false
            }
        }
    }
}

extension World {
    func ground(_ q: P2, y: Float) -> Float {
        var best: Float = -1000
        for i in candidates(at:q) {
            let s = solids[i]
            guard s.inBounds(q, margin:0.12) else { continue }
            let top = s.top(at: q)
            guard top <= y + Player.stepHeight + 0.01, top > best else { continue }
            if Poly.contains(s.pts, q) || Poly.edgeDistance(s.pts, q) < 0.12 { best = top }
        }
        return best
    }

    private func blocks(_ s: Solid, _ q: P2, _ y: Float) -> Bool {
        let top = s.top(at: q)
        return (s.hollow ? top - s.soffitDepth : s.y0) < y + Player.height && top > y + Player.stepHeight
    }

    func resolve(_ target: P2, y: Float) -> P2? {
        for i in closedEast where eastPartitions[i].occupied(target,y:y) { return nil }
        if southSuiteDivided && SouthSuite.occupied(target,y:y) { return nil }
        if westShuttersClosed && WestPassage.occupied(target,y:y) { return nil }
        let r = Player.radius
        var q = target
        for _ in 0..<3 {
            var pushed = false
            var ids = candidates(at:q)
            var cell = collisionCell(q)
            var cursor = 0
            while cursor < ids.count {
                let index = ids[cursor]
                cursor += 1
                let s = solids[index]
                guard s.inBounds(q,margin:r) else { continue }
                // A push can enter a new cell. Resume at the next solid in
                // the original traversal order, even on a column response.
                defer {
                    if collisionCell(q) != cell {
                        cell = collisionCell(q)
                        ids = candidates(at:q)
                        cursor = ids.firstIndex(where:{ $0 > index }) ?? ids.count
                    }
                }
                guard blocks(s, q, y) else { continue }
                if s.circular {
                    // Resolve once along the column radius. Sequential pushes
                    // from neighbouring facets bias a head-on hit sideways.
                    let centre = (s.lo+s.hi)*0.5
                    let radius = (s.hi.x-s.lo.x)*0.5
                    var delta = q-centre
                    // Ignore sub-millimetre rounding from the site transform.
                    if abs(delta.x)<0.0002 { delta.x = 0 }
                    if abs(delta.y)<0.0002 { delta.y = 0 }
                    let distance = simd_length(delta)
                    if distance <= radius { return nil }
                    if distance < radius+r {
                        q = centre+delta*((radius+r+0.001)/distance)
                        pushed = true
                    }
                    continue
                }
                if Poly.contains(s.pts, q) { return nil }
                for i in s.pts.indices {
                    let c = Poly.closest(onSegment: s.pts[i], s.pts[(i + 1) % s.pts.count], to: q)
                    let d = simd_distance(c, q)
                    if d < r && d > 1e-5 {
                        q += (q - c) / d * (r - d + 0.001)
                        pushed = true
                    }
                }
            }
            if !pushed { return q }
        }
        for i in candidates(at:q) {
            let s = solids[i]
            guard s.inBounds(q,margin:r) else { continue }
            guard blocks(s, q, y) else { continue }
            if Poly.contains(s.pts, q) || Poly.edgeDistance(s.pts, q) < r - 0.02 { return nil }
        }
        return q
    }
}
