import AppKit
import BigSightEvent
import CoreImage
import Metal
import SceneKit

final class GameView: SCNView, SCNSceneRendererDelegate, NSMenuItemValidation {
    private let world = World.shared
    private let cameraNode = SceneBuilder.makeCamera()
    private let hud = HUDScene(world: World.shared)
    private var lighting: EventLighting?
    private let lock = NSLock()

    private var player = Player()
    private var keys: Set<UInt16> = []
    private var shift = false
    private var mouseDX: CGFloat = 0
    private var mouseDY: CGFloat = 0
    private var pendingJump = false
    private var pendingTeleport: Int?
    private var pendingFlyToggle = false
    private var pendingMapToggle = false
    private var pendingPartitions:[Int] = []
    private var pendingSuiteToggle = false
    private var pendingShadeToggle = false
    private var pendingPosterToggle = false
    private var pendingWestToggle = false
    private var captured = false
    private var lastTime: TimeInterval?
    private var displayStart: TimeInterval?
    private var displaySlot = 0
    private var beltMaterial: SCNMaterial?
    private var beltTravel:Float = 0
    private var handrailTravel:Float = 0
    private var handrailMaterial:SCNMaterial?
    private var plazaDisplay: SCNNode?
    private var cars: ParkedCars?
    private lazy var event = EventDay(world: world, device: device)
    private lazy var eventPanel = EventPanel(event: event) { [weak self] place in self?.travel(to: place) }
    private var pendingPlace: EventPlace?
    private var pendingCamera: Int?
    private var pendingExit = false
    // The fixed camera in use and where the player was before.
    private var camera: Int?
    private var before: Teleport?

    private static let numberKeys: [UInt16: Int] = [18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8,
                                                    29: 9]

    override init(frame: NSRect, options: [String: Any]? = nil) {
        super.init(frame: frame, options: options)
        SceneBuilder.textureDevice = device ?? MTLCreateSystemDefaultDevice()
        scene = autoreleasepool { SceneBuilder.makeScene(world: world) }
        SceneBuilder.textureDevice = nil
        if let scene { lighting = EventLighting(scene) }
        handrailMaterial = scene?.rootNode.childNode(withName:"Moving handrails",recursively:false)?.geometry?.firstMaterial
        beltMaterial = scene?.rootNode.childNode(withName:"Moving treads",recursively:false)?.geometry?.firstMaterial
        cars = scene?.rootNode.childNode(withName:ParkedCars.nodeName,recursively:false) as? ParkedCars
        scene?.rootNode.addChildNode(event.node)
        plazaDisplay = scene?.rootNode.childNode(withName:"Plaza LED",recursively:false)
        scene?.rootNode.addChildNode(cameraNode)
        pointOfView = cameraNode
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 60
        rendersContinuously = true
        isPlaying = true
        overlaySKScene = hud
        delegate = self
        let start = UserDefaults.standard.integer(forKey: "startArea")
        moveTo(world.teleports[world.teleports.indices.contains(start - 1) ? start - 1 : 0])
        if UserDefaults.standard.bool(forKey: "bigMap") { hud.toggleMap() }
        if let path = UserDefaults.standard.string(forKey: "snapshot") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                guard let tiff = self.snapshot().tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return }
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            super.keyDown(with: event)
            return
        }
        lock.lock()
        defer { lock.unlock() }
        guard !event.isARepeat else { return }
        switch event.keyCode {
        case 53: DispatchQueue.main.async { self.releaseMouse() }
        case 49: pendingJump = true
        case 3: pendingFlyToggle = true
        case 46: pendingMapToggle = true
        default:
            if let index = GameView.numberKeys[event.keyCode] { pendingTeleport = index }
        }
        keys.insert(event.keyCode)
    }

    override func keyUp(with event: NSEvent) {
        lock.lock()
        keys.remove(event.keyCode)
        lock.unlock()
    }

    override func flagsChanged(with event: NSEvent) {
        lock.lock()
        shift = event.modifierFlags.contains(.shift)
        lock.unlock()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        captureMouse()
    }

    override func mouseMoved(with event: NSEvent) { addMouseDelta(event) }
    override func mouseDragged(with event: NSEvent) { addMouseDelta(event) }
    override func rightMouseDragged(with event: NSEvent) { addMouseDelta(event) }

    private func addMouseDelta(_ event: NSEvent) {
        guard captured else { return }
        lock.lock()
        mouseDX += event.deltaX
        mouseDY += event.deltaY
        lock.unlock()
    }

    private func captureMouse() {
        guard !captured else { return }
        captured = true
        CGAssociateMouseAndMouseCursorPosition(0)
        NSCursor.hide()
        hud.setCaptured(true)
    }

    func releaseMouse() {
        guard captured else { return }
        captured = false
        CGAssociateMouseAndMouseCursorPosition(1)
        NSCursor.unhide()
        hud.setCaptured(false)
        lock.lock()
        keys.removeAll()
        shift = false
        lock.unlock()
    }

    private func moveTo(_ destination: Teleport) {
        camera = nil
        player.apply(destination)
        cameraNode.camera?.fieldOfView = destination.fieldOfView
    }

    @objc func teleportFromMenu(_ sender: NSMenuItem) {
        lock.lock()
        pendingTeleport = sender.tag
        lock.unlock()
    }

    @objc func openEventPanel(_ sender: Any?) {
        releaseMouse()
        eventPanel.open(over: window)
    }

    @objc func exitEvent(_ sender: Any?) {
        eventPanel.close()
        event.stop()
        lock.lock()
        pendingExit = true
        lock.unlock()
    }

    @objc func setEventSpeed(_ sender: NSMenuItem) {
        event.setSpeed(EventChoices.speeds[sender.tag])
    }

    // Tags are camera numbers. -1 returns to the player.
    @objc func watchFromMenu(_ sender: NSMenuItem) { watch(sender.tag) }
    @objc func nextCamera(_ sender: Any?) { watch(((shownCamera ?? -1) + 1) % EventCamera.all.count) }
    @objc func previousCamera(_ sender: Any?) { watch(((shownCamera ?? 0) + EventCamera.all.count - 1) % EventCamera.all.count) }

    private var shownCamera: Int? {
        lock.lock()
        defer { lock.unlock() }
        return camera
    }

    private func watch(_ index: Int) {
        lock.lock()
        pendingCamera = index
        lock.unlock()
    }

    private func travel(to place: EventPlace) {
        lock.lock()
        pendingPlace = place
        lock.unlock()
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(self)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(setEventSpeed(_:)):
            item.state = event.status.speed == EventChoices.speeds[item.tag] ? .on : .off
            return true
        case #selector(watchFromMenu(_:)):
            let shown = shownCamera
            item.state = shown == item.tag ? .on : .off
            return event.status.running && (item.tag >= 0 || shown != nil)
        case #selector(nextCamera(_:)), #selector(previousCamera(_:)), #selector(exitEvent(_:)):
            return event.status.running
        default:
            return true
        }
    }

    @objc func toggleMapFromMenu(_ sender: Any?) {
        lock.lock()
        pendingMapToggle = true
        lock.unlock()
    }

    @objc func toggleEastPartition(_ sender:NSMenuItem) {
        lock.lock()
        pendingPartitions.append(sender.tag)
        lock.unlock()
    }

    @objc func toggleSouthSuite(_ sender:Any?) {
        lock.lock()
        pendingSuiteToggle.toggle()
        lock.unlock()
    }

    @objc func toggleGalleriaPosters(_ sender:Any?) {
        lock.lock()
        pendingPosterToggle.toggle()
        lock.unlock()
    }

    @objc func toggleGalleriaShades(_ sender:Any?) {
        lock.lock()
        pendingShadeToggle.toggle()
        lock.unlock()
    }

    @objc func toggleWestShutters(_ sender:Any?) {
        lock.lock()
        pendingWestToggle.toggle()
        lock.unlock()
    }

    @objc func toggleFlyFromMenu(_ sender: Any?) {
        lock.lock()
        pendingFlyToggle = true
        lock.unlock()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = Float(min(time - (lastTime ?? time), 0.05))
        lastTime = time
        if displayStart == nil { displayStart = time }
        if let start = displayStart, let bank = plazaDisplay {
            let elapsed = max(0,time-start)
            let slot = Int(elapsed/15)
            if slot != displaySlot {
                displaySlot = slot
                SceneBuilder.syncPlazaDisplay(bank,elapsed:elapsed)
            }
        }

        lock.lock()
        let held = keys
        var input = MoveInput()
        input.run = shift
        input.jump = pendingJump
        let dx = mouseDX, dy = mouseDY
        let teleport = pendingTeleport
        let flyToggle = pendingFlyToggle
        let mapToggle = pendingMapToggle
        let partitions = pendingPartitions
        pendingPartitions.removeAll()
        let suiteToggle = pendingSuiteToggle
        pendingSuiteToggle = false
        let posterToggle = pendingPosterToggle
        pendingPosterToggle = false
        let shadeToggle = pendingShadeToggle
        pendingShadeToggle = false
        let westToggle = pendingWestToggle
        pendingWestToggle = false
        mouseDX = 0
        mouseDY = 0
        pendingJump = false
        pendingTeleport = nil
        pendingFlyToggle = false
        pendingMapToggle = false
        let place = pendingPlace, view = pendingCamera, exit = pendingExit
        pendingPlace = nil
        pendingCamera = nil
        pendingExit = false
        lock.unlock()

        func axis(_ positive: UInt16, _ negative: UInt16) -> Float {
            (held.contains(positive) ? 1 : 0) - (held.contains(negative) ? 1 : 0)
        }
        input.forward = axis(13, 1)
        input.strafe = axis(2, 0)
        input.vertical = held.contains(49) ? 1 : axis(14, 12)
        input.turn = axis(123, 124)
        input.look = axis(126, 125)
        if camera != nil {
            input.forward = 0
            input.strafe = 0
            input.vertical = 0
        }

        if let teleport, world.teleports.indices.contains(teleport) {
            moveTo(world.teleports[teleport])
            hud.flash(world.teleports[teleport].name)
        }
        if exit { moveTo(world.teleports[0]) }
        if let place {
            moveTo(Teleport(name: place.name, pos: V3(Float(place.x), Float(place.y), Float(place.z)), yaw: Float(place.yaw), pitch: Float(place.pitch)))
            hud.flash(place.name)
        }
        if let view { show(camera: view) }
        if flyToggle && camera == nil {
            player.flying.toggle()
            player.vy = 0
            player.onGround = false
            hud.flash(player.flying ? "Fly mode on" : "Fly mode off")
        }
        if mapToggle { hud.toggleMap() }
        for i in partitions where world.eastPartitions.indices.contains(i) {
            let closed = !world.closedEast.contains(i)
            if world.setPartition(i,closed:closed,player:player.pos) {
                if let root = scene?.rootNode { SceneBuilder.syncEastPartitions(world,root:root) }
                hud.syncPartitions()
                hud.flash(world.eastPartitions[i].name + (closed ? " partition closed" : " partition open"))
            } else {
                hud.flash("Move clear of the partition first")
            }
        }
        if suiteToggle, let root = scene?.rootNode {
            if world.divideSouthSuite(!world.southSuiteDivided,player:player.pos) {
                SceneBuilder.syncSouthSuite(world,root:root)
                hud.syncPartitions()
                hud.flash(world.southSuiteDivided ? "South A and B divided" : "South A and B combined")
            } else {
                hud.flash("Move clear of the partition first")
            }
        }
        if posterToggle, let posters = scene?.rootNode.childNode(withName:SceneBuilder.eastPosters,recursively:false) {
            posters.isHidden.toggle()
            hud.flash(posters.isHidden ? "Galleria posters hidden" : "Galleria posters shown")
        }
        if shadeToggle, let shades = scene?.rootNode.childNode(withName:"Galleria roof shades",recursively:false) as? GalleriaShades {
            shades.toggleCoverage()
            hud.flash(shades.isHidden ? "Galleria roof shades hidden" : "Galleria roof shades shown")
        }
        if westToggle, let root = scene?.rootNode {
            if world.setWestShutters(closed:!world.westShuttersClosed,player:player.pos) {
                SceneBuilder.syncWestShutters(world,root:root)
                hud.flash(world.westShuttersClosed ? "West 1–2 shutters closed" : "West 1–2 shutters open")
            } else {
                hud.flash("Move clear of the shutter first")
            }
        }

        player.yaw -= Float(dx) * 0.0025
        player.pitch = min(max(player.pitch - Float(dy) * 0.0025, -1.5), 1.5)
        world.updateElevators(dt: dt, player: player, direction: Int(axis(14,12)))
        let status = event.status
        if let scene { lighting?.update(status.daylight, scene) }
        if status.running != world.lotsEmptied, world.emptyLots(status.running, player: player.pos) { cars?.show(!status.running) }
        let start = player.pos
        player.step(input, dt: dt, world: world, pace: event.pace)
        if !player.flying {
            let end = event.slide(from: P2(start.x, start.z), to: P2(player.pos.x, player.pos.z), y: player.pos.y)
            player.pos.x = end.x
            player.pos.z = end.y
        }
        event.update(player.pos, fieldOfView: Double(cameraNode.camera?.fieldOfView ?? 60), time: time)
        handrailTravel = SceneBuilder.advanceHandrails(handrailTravel,dt:dt)
        handrailMaterial?.setValue(NSNumber(value:handrailTravel),forKey:"handrailTravel")
        beltTravel = SceneBuilder.advanceTreads(beltTravel,dt:dt)
        beltMaterial?.setValue(NSNumber(value:beltTravel),forKey:"beltTravel")
        if let root = scene?.rootNode { SceneBuilder.syncElevators(world, root: root) }

        cameraNode.simdPosition = player.pos + V3(0, Player.eye, 0)
        if let root = scene?.rootNode {
            SceneBuilder.syncEntranceDoors(root:root,eye:cameraNode.simdPosition)
            SceneBuilder.syncEastGates(world,root:root,eye:cameraNode.simdPosition)
        }
        cameraNode.simdEulerAngles = V3(player.pitch, player.yaw, 0)
        hud.update(player: player, duringEvent: status.running)
        hud.update(event: status, camera: camera)
    }

    // Fixed cameras have their own lens and can turn but not move.
    private func show(camera index: Int) {
        guard EventCamera.all.indices.contains(index) else {
            if let before { moveTo(before) }
            before = nil
            return
        }
        if camera == nil {
            before = Teleport(name: "", pos: player.pos, yaw: player.yaw, pitch: player.pitch, fly: player.flying, fieldOfView: cameraNode.camera?.fieldOfView ?? 60)
        }
        let c = EventCamera.all[index]
        moveTo(Teleport(name: c.name, pos: V3(Float(c.x), Float(c.y), Float(c.z)), yaw: Float(c.yaw), pitch: Float(c.pitch), fly: true, fieldOfView: c.lens))
        camera = index
    }
}

private final class EventLighting {
    private let sky: NSImage?
    private let panorama: CIImage?
    private lazy var context = CIContext()
    private let sun: SCNLight?
    private let water: SCNMaterial?
    private var previous = EventSession.Status().daylight

    init(_ scene: SCNScene) {
        let image = scene.background.contents as? NSImage
        sky = image
        panorama = image?.cgImage(forProposedRect: nil, context: nil, hints: nil).map { CIImage(cgImage: $0) }
        sun = scene.rootNode.childNodes.first { $0.light?.type == .directional }?.light
        water = scene.rootNode.childNodes.first { $0.geometry?.firstMaterial?.name == "Ariake channel" }?.geometry?.firstMaterial
        if let shader = water?.shaderModifiers?[.fragment] {
            water?.shaderModifiers?[.fragment] = """
            #pragma arguments
            float tideLight;
            float tideGlow;
            \(shader)
            _output.color.rgb *= mix(float3(0.04,0.07,0.15),float3(1.0),tideLight);
            _output.color.rgb += float3(0.13,0.06,0.025)*tideGlow*grazing;
            """
            water?.setValue(1.0, forKey: "tideLight")
            water?.setValue(0.0, forKey: "tideGlow")
        }
    }

    func update(_ phase: EventDaylight, _ scene: SCNScene) {
        if previous == phase { return }
        if phase.light < 1 && abs(phase.light - previous.light) < 0.012 && abs(phase.warmth - previous.warmth) < 0.018 { return }
        previous = phase
        let light = CGFloat(phase.light), warm = CGFloat(phase.warmth)
        sun?.intensity = 1050 * (0.045 + 0.955 * light)
        sun?.color = NSColor(calibratedRed: 1, green: 0.95 - 0.18 * warm, blue: 0.88 - 0.32 * warm, alpha: 1)
        scene.lightingEnvironment.intensity = 1.15 * (0.29 + 0.71 * light)
        let fog = NSColor(calibratedRed: 0.72, green: 0.8, blue: 0.9, alpha: 1)
        let night = NSColor(calibratedRed: 0.18, green: 0.27, blue: 0.44, alpha: 1)
        let gold = NSColor(calibratedRed: 1, green: 0.74, blue: 0.51, alpha: 1)
        scene.fogColor = night.blended(withFraction: light, of: fog)?.blended(withFraction: warm * 0.27, of: gold) ?? fog
        water?.setValue(phase.light, forKey: "tideLight")
        water?.setValue(phase.warmth, forKey: "tideGlow")
        guard light < 1, let panorama else { scene.background.contents = sky; return }
        let tinted = panorama.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0.018 + 0.982 * light, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 0.034 + 0.966 * light, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0.085 + 0.915 * light, w: 0)
        ])
        let rect = panorama.extent
        let band = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: rect.midY), "inputPoint1": CIVector(x: 0, y: rect.midY + rect.height * 0.135),
            "inputColor0": CIColor(red: 0.45 * warm, green: 0.145 * warm, blue: 0.052 * warm),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0)
        ])?.outputImage
        let result = band?.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: tinted]) ?? tinted
        if let rendered = context.createCGImage(result, from: rect) {
            scene.background.contents = NSImage(cgImage: rendered, size: rect.size)
        }
    }
}
