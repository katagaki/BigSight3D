import BigSightEvent
import SpriteKit

final class HUDScene: SKScene {
    private let world: World
    private let areaLabel = SKLabelNode()
    private let subLabel = SKLabelNode()
    private let hint = SKLabelNode()
    private let flashLabel = SKLabelNode()
    private let prompt = SKLabelNode()
    private let eventLabel = SKLabelNode()
    private let stampLabel = SKLabelNode()
    private let viewLabel = SKLabelNode()
    private var viewPlate: SKShapeNode?
    private var lastEvent = ""
    private let mapRoot = SKNode()
    private let mapBackground = SKShapeNode()
    private var layers: [SKNode] = (0..<Area.floorNames.count).map { _ in SKNode() }
    private let levelLabel = SKLabelNode()
    private let compass = SKNode()
    private let marker = SKShapeNode()
    private var bigMap = false
    private var mapScale: CGFloat = 0.24
    private var lastArea = "-"
    private var lastLevel = -1

    private static let venue = CGRect(x: -270, y: -310, width: 1240, height: 770)
    private static let ariake = CGRect(x: -450, y: -704, width: 1500, height: 932)
    private static let aomi = CGRect(x: -1550, y: -704, width: 1500, height: 932)
    private var bounds = HUDScene.venue
    private var mapFrame: CGRect {
        CGRect(x: 0, y: 0, width: bounds.width * mapScale, height: bounds.height * mapScale)
    }

    init(world: World) {
        self.world = world
        super.init(size: CGSize(width: 1280, height: 800))
        scaleMode = .resizeFill
        isUserInteractionEnabled = false

        for (label, size, font) in [(areaLabel, 26.0, "HelveticaNeue-Bold"), (subLabel, 15.0, "HelveticaNeue"),
                                    (hint, 13.0, "HelveticaNeue"), (flashLabel, 22.0, "HelveticaNeue-Medium"),
                                    (prompt, 18.0, "HelveticaNeue-Medium"), (eventLabel, 17.0, "HelveticaNeue-Medium"),
                                    (stampLabel, 20.0, "Menlo-Bold"), (viewLabel, 18.0, "HelveticaNeue-Bold"), (levelLabel, 12.0, "HelveticaNeue-Bold")] {
            label.fontName = font
            label.fontSize = size
            label.fontColor = .white
            label.horizontalAlignmentMode = .left
            addChild(label)
        }
        levelLabel.removeFromParent()
        hint.text = "WASD move · Mouse / arrows look · Shift run · Space jump · F fly (E/Q up/down) · M map · 1–9, 0 jump to area · Esc release mouse"
        flashLabel.horizontalAlignmentMode = .center
        flashLabel.alpha = 0
        stampLabel.horizontalAlignmentMode = .right
        viewLabel.horizontalAlignmentMode = .center
        prompt.horizontalAlignmentMode = .center
        prompt.text = "Click to look around with the mouse"

        mapBackground.strokeColor = SKColor(white: 1, alpha: 0.3)
        mapRoot.addChild(mapBackground)
        layers.forEach { mapRoot.addChild($0) }
        mapRoot.addChild(levelLabel)

        let needle = CGMutablePath()
        needle.move(to: CGPoint(x: 0, y: 13))
        needle.addLine(to: CGPoint(x: 4, y: 0))
        needle.addLine(to: CGPoint(x: -4, y: 0))
        needle.closeSubpath()
        let needleNode = SKShapeNode(path: needle)
        needleNode.fillColor = .white
        needleNode.strokeColor = .clear
        let n = SKLabelNode(text: "N")
        n.fontName = "HelveticaNeue-Bold"
        n.fontSize = 10
        n.fontColor = .white
        n.position = CGPoint(x: 0, y: -12)
        compass.addChild(needleNode)
        compass.addChild(n)
        compass.zRotation = -33.56 * .pi / 180
        n.zRotation = 33.56 * .pi / 180
        mapRoot.addChild(compass)

        let arrow = CGMutablePath()
        arrow.move(to: CGPoint(x: 0, y: 8))
        arrow.addLine(to: CGPoint(x: 5.5, y: -6))
        arrow.addLine(to: CGPoint(x: 0, y: -3))
        arrow.addLine(to: CGPoint(x: -5.5, y: -6))
        arrow.closeSubpath()
        marker.path = arrow
        marker.fillColor = .systemRed
        marker.strokeColor = .white
        marker.lineWidth = 1
        marker.zPosition = 10
        mapRoot.addChild(marker)
        addChild(mapRoot)

        rebuildMap()
        layout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard mapRoot.parent != nil else { return }
        rebuildMap()
        layout()
    }

    func setCaptured(_ captured: Bool) {
        prompt.isHidden = captured
    }

    func toggleMap() {
        bigMap.toggle()
        rebuildMap()
        layout()
    }

    func flash(_ text: String) {
        flashLabel.text = text
        flashLabel.removeAllActions()
        flashLabel.alpha = 1
        flashLabel.run(.sequence([.wait(forDuration: 1.2), .fadeOut(withDuration: 0.5)]))
    }

    func update(event: EventSession.Status, camera: Int?) {
        let view = camera.map { EventCamera.all[$0] }
        let text = event.running ? "C109 · \(event.clock) · \(Int(event.speed))×" : event.preparing ? "C109 · Preparing…" : ""
        let stamp = view == nil ? "" : event.stamp
        guard text + stamp + (view?.name ?? "") != lastEvent else { return }
        lastEvent = text + stamp + (view?.name ?? "")
        eventLabel.text = text
        stampLabel.text = stamp
        viewLabel.text = view.map { "CAM \(camera! + 1) · \($0.name) · \($0.spot)" }
        for label in [prompt, hint] { label.alpha = view == nil ? 1 : 0 }
        viewPlate?.removeFromParent()
        viewPlate = nil
        guard view != nil else { return }
        let plate = SKShapeNode(rectOf: CGSize(width: viewLabel.frame.width + 32, height: 38), cornerRadius: 19)
        plate.fillColor = SKColor(white: 0.05, alpha: 0.6)
        plate.strokeColor = .clear
        plate.position = CGPoint(x: 0, y: 6.5)
        plate.zPosition = -1
        viewLabel.addChild(plate)
        viewPlate = plate
    }

    func update(player: Player, duringEvent: Bool) {
        let x = player.pos.x, z = player.pos.z
        let district = x < -260 || z < -302 || (x > 810 && z < -90)
        let region = x < -395 ? Self.aomi : district ? Self.ariake : Self.venue
        if bounds != region {
            bounds = region
            rebuildMap()
            layout()
        }
        let area = world.area(at: player.pos)
        let nearby = DistrictGuide.shared.place(at: player.pos, in: area?.name, duringEvent: duringEvent)
        var lift:String?
        if let car = world.elevators.first(where: { $0.bankNumber != nil && $0.containsRider(player) }),
           let n = car.bankNumber {
            let floor = Area.floorNames[World.level(forHeight:car.stops[car.at])]
            lift = "EV "+String(n)+"   "+(car.moving ? "→ " : "")+floor
        }
        let garage = world.elevators.first { $0.parkingCar && $0.containsRider(player) }
        if let car = garage {
            lift = "P3   "+(car.moving ? "→ " : "")+SouthGarage.labels[car.at]
        }
        let ship = world.elevators.first { $0.shipTerminal && $0.containsRider(player) }
        if let car = ship { lift = "Ariake   "+(car.moving ? "→ " : "")+String(car.at+1)+"F" }
        let yagura = world.elevators.first { $0.yagura && $0.containsRider(player) }
        if let car = yagura { lift = "Yagura   "+(car.moving ? "→ " : "")+String(car.at+1)+"F" }
        let arrival = world.elevators.first { $0.southArrival && $0.containsRider(player) }
        if let car = arrival { lift = "South   "+(car.moving ? "→ " : "")+String(car.at+2)+"F" }
        let south = world.elevators.first { $0.southHall != nil && $0.containsRider(player) }
        if let car = south, let hall = car.southHall {
            lift = "South \(hall)   "+(car.moving ? "→ " : "")+Area.floorNames[World.level(forHeight:car.stops[car.at])]
        }
        let west = world.elevators.first { $0.westArrival && $0.containsRider(player) }
        if let car = west { lift = "West   "+(car.moving ? "→ " : "")+Area.floorNames[car.at] }
        let location = nearby?.name ?? area?.name ?? "Tokyo Big Sight"
        let key = (lift ?? "") + location + (area?.floorLabel ?? "") + (player.flying ? "f" : "")
        if key != lastArea {
            lastArea = key
            if let lift {
                areaLabel.text = lift
                let southHint = south?.stops.first == World.deck ? "E  ↑   Q  ↓     2F コンコース   4F 南3·4" : "E  ↑   Q  ↓     1F 展示ホール   2F バルコニー"
                let arrivalHint = arrival?.stops.count == 2 ? "E  ↑   Q  ↓     2F イベントプラザ   3F 屋上テラス" : "E  ↑   Q  ↓     2F · 3F · 4F"
                subLabel.text = arrival != nil ? arrivalHint : south != nil ? southHint : yagura != nil ? "E  ↑   Q  ↓     1F 国際展示場駅   2F やぐら橋" : west != nil ? "E  ↑   Q  ↓     1F 西1·2   2F 連絡通路   4F 西3·4" : ship != nil ? "E  ↑   Q  ↓     1F 桟橋   2F 待合所   3F 連絡橋" : garage != nil ? "E  ↑   Q  ↓     2F → 南1·2    5F → 南3·4" : "E  ↑   Q  ↓     1F · 2F · 6F · 7F · 8F"
            } else if let area, nearby == nil {
                areaLabel.text = area.name
                subLabel.text = "\(area.jp) · \(area.floorLabel)"
            } else {
                areaLabel.text = location
                subLabel.text = (nearby?.jp ?? "東京ビッグサイト") + (player.flying ? " · Fly mode" : "")
            }
            fitTitle()
        }
        let level = area?.level ?? (player.pos.y < 57 ? World.level(forHeight: player.pos.y) : 0)
        if level != lastLevel {
            lastLevel = level
            for (i, layer) in layers.enumerated() {
                layer.isHidden = i != level && i != 0
                layer.alpha = i == level ? 1 : 0.45
            }
        }
        let floor = area?.floorLabel ?? Area.floorNames[level]
        if levelLabel.text != floor { levelLabel.text = floor }
        marker.position = mapPoint(x: min(max(CGFloat(x), bounds.minX), bounds.maxX),
                                   z: min(max(CGFloat(z), bounds.minY), bounds.maxY))
        marker.zRotation = CGFloat(player.yaw)
    }

    private func mapPoint(x: CGFloat, z: CGFloat) -> CGPoint {
        CGPoint(x: (x - bounds.minX) * mapScale, y: (bounds.maxY - z) * mapScale)
    }

    private func color(for zone: Zone) -> SKColor {
        switch zone {
        case .tower: return SKColor(red: 0.62, green: 0.56, blue: 0.82, alpha: 1)
        case .west: return SKColor(red: 0.3, green: 0.6, blue: 0.9, alpha: 1)
        case .south: return SKColor(red: 0.95, green: 0.6, blue: 0.25, alpha: 1)
        case .east: return SKColor(red: 0.32, green: 0.72, blue: 0.48, alpha: 1)
        case .outdoor: return SKColor(red: 0.5, green: 0.52, blue: 0.55, alpha: 1)
        }
    }

    private let suiteLayer = SKNode()
    private let partitionLayer = SKNode()
    func syncPartitions() {
        suiteLayer.removeAllChildren()
        if world.southSuiteDivided && bounds == Self.venue {
            let path = CGMutablePath(), x = CGFloat(SouthSuite.split)
            path.move(to:mapPoint(x:x,z:CGFloat(SouthSuite.rear)))
            path.addLine(to:mapPoint(x:x,z:CGFloat(SouthSuite.front)))
            let line = SKShapeNode(path:path)
            line.strokeColor = .systemOrange
            line.lineWidth = bigMap ? 3 : 2
            line.name = "South A+B divider"
            suiteLayer.addChild(line)
        }
        partitionLayer.removeAllChildren()
        guard bounds != Self.aomi else { return }
        for i in world.closedEast {
            let wall = world.eastPartitions[i]
            let path = CGMutablePath()
            path.move(to:mapPoint(x:CGFloat(wall.x),z:CGFloat(wall.mid-wall.halfClear)))
            path.addLine(to:mapPoint(x:CGFloat(wall.x),z:CGFloat(wall.mid+wall.halfClear)))
            let line = SKShapeNode(path:path)
            line.name = wall.name+" divider"
            line.strokeColor = .systemOrange
            line.lineWidth = bigMap ? 3 : 2
            partitionLayer.addChild(line)
        }
    }

    private func addDistrict(clip: CGPath) {
        let guide = DistrictGuide.shared
        func draw(_ features: [[Float]], _ color: SKColor, stroke: CGFloat = 0) {
            let path = CGMutablePath()
            for points in features {
                for i in stride(from: 0, to: points.count, by: 2) {
                    let p = mapPoint(x: CGFloat(points[i]), z: CGFloat(points[i+1]))
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                if stroke == 0 { path.closeSubpath() }
            }
            let node: SKShapeNode
            if stroke > 0 {
                node = SKShapeNode(path: path.lineIntersection(clip))
                node.strokeColor = color
                node.lineWidth = bigMap ? stroke * 1.6 : stroke
                node.lineJoin = .round
            } else {
                node = SKShapeNode(path: path.intersection(clip, using: .winding))
                node.fillColor = color
                node.strokeColor = .clear
            }
            layers[0].addChild(node)
        }
        draw(guide.water, SKColor(red: 0.12, green: 0.27, blue: 0.42, alpha: 1))
        draw(guide.green, SKColor(red: 0.19, green: 0.38, blue: 0.29, alpha: 1))
        draw(guide.yards, SKColor(red: 0.22, green: 0.26, blue: 0.31, alpha: 1))
        let road = SKColor(red: 0.29, green: 0.33, blue: 0.38, alpha: 1)
        draw(guide.city.asphalt, road)
        draw(guide.roads, road, stroke: 2.5)
        draw(guide.city.blocks + guide.buildings, SKColor(red: 0.39, green: 0.45, blue: 0.51, alpha: 1))
        draw(guide.city.rail, SKColor(red: 0.52, green: 0.76, blue: 0.88, alpha: 1), stroke: 0.8)
        draw(guide.paths, SKColor(red: 1, green: 0.83, blue: 0.53, alpha: 1), stroke: 1.5)
        for place in guide.places {
            guard let p = place.label else { continue }
            let label = SKLabelNode(fontNamed: "HiraginoSans-W6")
            label.text = place.jp
            label.fontSize = bigMap ? 12 : 9
            label.verticalAlignmentMode = .center
            label.position = mapPoint(x: CGFloat(p[0]), z: CGFloat(p[1]))
            label.zPosition = 2
            if mapFrame.contains(label.frame) { layers[0].addChild(label) }
        }
    }

    private func rebuildMap() {
        let width = bounds.width, height = bounds.height
        mapScale = bigMap ? min((size.width - 80) / width, (size.height - 170) / height) : min(298, size.width * 0.41) / width
        layers.forEach { $0.removeAllChildren() }
        mapBackground.fillColor = bounds == Self.venue ? SKColor(white: 0.05, alpha: 0.78)
            : SKColor(red: 0.1, green: 0.14, blue: 0.18, alpha: 0.93)
        mapBackground.path = CGPath(roundedRect: CGRect(x: -8, y: -8, width: width * mapScale + 16,
                                                        height: height * mapScale + 16),
                                    cornerWidth: 8, cornerHeight: 8, transform: nil)
        let clip = CGPath(rect: mapFrame, transform: nil)
        if bounds != Self.venue { addDistrict(clip: clip) }
        for area in world.areas.reversed() {
            let path = CGMutablePath()
            for (i, p) in area.pts.enumerated() {
                let q = mapPoint(x: CGFloat(p.x), z: CGFloat(p.y))
                if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            path.closeSubpath()
            let box = path.boundingBoxOfPath
            guard mapFrame.intersects(box) else { continue }
            let node = SKShapeNode(path: mapFrame.contains(box) ? path : path.intersection(clip))
            node.fillColor = color(for: area.zone).withAlphaComponent(0.85)
            node.strokeColor = SKColor(white: 1, alpha: 0.8)
            node.lineWidth = 1
            layers[area.level].addChild(node)

            guard mapFrame.contains(box) else { continue }
            if area.name == EastLot.name {
                guard bigMap else { continue }
                let route = CGMutablePath()
                for (i,point) in [EastLot.point(34,-2),EastLot.point(4.6,-2),EastLot.point(4.6,15.5),EastLot.point(-4,15.5)].enumerated() {
                    let xy = mapPoint(x:CGFloat(point.x),z:CGFloat(point.y))
                    if i==0 { route.move(to:xy) } else { route.addLine(to:xy) }
                }
                let walk = SKShapeNode(path:route)
                walk.strokeColor = .white
                walk.lineWidth = 2.5
                walk.zPosition = 0.5
                layers[area.level].addChild(walk)
                for (index,text) in [area.jp,area.name].enumerated() {
                    let label = SKLabelNode(fontNamed:"HelveticaNeue-Bold")
                    label.text = text
                    label.verticalAlignmentMode = .center
                    label.fontSize = min(12,12*mapScale)
                    let center = EastLot.point(index==0 ? 75 : 95,-107)
                    label.position = mapPoint(x:CGFloat(center.x),z:CGFloat(center.y))
                    label.zRotation = atan2(CGFloat(EastLot.along.y),CGFloat(-EastLot.along.x))
                    layers[area.level].addChild(label)
                }
                continue
            }
            let c = mapPoint(x: CGFloat(area.center.x), z: CGFloat(area.center.y))
            let w = CGFloat(area.span.x) * mapScale, h = CGFloat(area.span.y) * mapScale
            let text = bigMap && w > 90 ? "\(area.jp) \(area.name)" : area.jp
            let fontSize: CGFloat = bigMap ? 12 : 9
            guard w > CGFloat(text.count) * fontSize * 0.75, h > fontSize * 1.3 else { continue }
            let label = SKLabelNode(text: text)
            label.fontName = "HelveticaNeue-Bold"
            label.fontSize = fontSize
            label.fontColor = .white
            label.verticalAlignmentMode = .center
            label.position = c
            layers[area.level].addChild(label)
        }
        suiteLayer.zPosition = 1
        layers[1].addChild(suiteLayer)
        partitionLayer.zPosition = 1
        layers[0].addChild(partitionLayer)
        syncPartitions()
        levelLabel.position = CGPoint(x: 0, y: 0)
        compass.position = CGPoint(x: width * mapScale - 12, y: 16)
    }

    private func fitTitle() {
        areaLabel.setScale(1)
        let available = size.width - (bigMap ? 48 : mapFrame.width + 72)
        if areaLabel.frame.width > available { areaLabel.setScale(available / areaLabel.frame.width) }
    }

    private func layout() {
        let width = mapFrame.width, height = mapFrame.height
        fitTitle()
        mapRoot.position = bigMap
            ? CGPoint(x: (size.width - width) / 2, y: (size.height - height) / 2)
            : CGPoint(x: size.width - width - 24, y: size.height - height - 24)
        areaLabel.position = CGPoint(x: 24, y: size.height - 48)
        subLabel.position = CGPoint(x: 24, y: size.height - 72)
        eventLabel.position = CGPoint(x: 24, y: size.height - 98)
        stampLabel.position = CGPoint(x: size.width - 24, y: 48)
        viewLabel.position = CGPoint(x: size.width / 2, y: 60)
        hint.position = CGPoint(x: 24, y: 20)
        flashLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.7)
        prompt.position = CGPoint(x: size.width / 2, y: 60)
    }
}
