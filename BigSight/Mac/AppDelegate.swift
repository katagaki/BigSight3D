import AppKit
import BigSightEvent

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var gameView: GameView!

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        window = NSWindow(contentRect: frame,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Big Sight"
        window.contentMinSize = NSSize(width: 640, height: 400)
        window.collectionBehavior = [.fullScreenPrimary]
        gameView = GameView(frame: frame)
        window.contentView = gameView
        window.acceptsMouseMovedEvents = true
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(gameView)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillResignActive(_ notification: Notification) {
        gameView?.releaseMouse()
    }

    private func buildMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Big Sight",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Big Sight", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit Big Sight", action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let goItem = NSMenuItem()
        let goMenu = NSMenu(title: "Go")
        let stops = World.shared.teleports, guide = DistrictGuide.shared
        func destination(_ index: Int) -> NSMenuItem {
            let item = NSMenuItem(title: stops[index].name, action: #selector(GameView.teleportFromMenu(_:)), keyEquivalent: "")
            item.tag = index
            return item
        }
        for (title, names) in [("Around Big Sight", guide.around), ("Comiket Areas", guide.event)] {
            let group = NSMenu(title: title)
            for name in names {
                if let index = stops.firstIndex(where: { $0.name == name }) { group.addItem(destination(index)) }
            }
            goMenu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = group
        }
        goMenu.addItem(.separator())
        for index in stops.indices { goMenu.addItem(destination(index)) }
        goItem.submenu = goMenu
        main.addItem(goItem)

        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Toggle Map", action: #selector(GameView.toggleMapFromMenu(_:)),
                         keyEquivalent: "")
        viewMenu.addItem(withTitle: "Toggle Fly Mode", action: #selector(GameView.toggleFlyFromMenu(_:)),
                         keyEquivalent: "")
        viewMenu.addItem(withTitle:"Toggle West 1–2 Shutters",action:#selector(GameView.toggleWestShutters(_:)),
                         keyEquivalent:"j")
        viewMenu.addItem(withTitle:"Toggle South A–B Partition",action:#selector(GameView.toggleSouthSuite(_:)),
                         keyEquivalent:"")
        viewMenu.addItem(withTitle:"Toggle Galleria Event Posters",action:#selector(GameView.toggleGalleriaPosters(_:)),
                         keyEquivalent:"")
        viewMenu.addItem(withTitle:"Toggle Galleria Roof Shades",action:#selector(GameView.toggleGalleriaShades(_:)),
                         keyEquivalent:"")
        let partitions = NSMenu(title:"Toggle East Partition")
        for (index,wall) in World.shared.eastPartitions.enumerated() {
            let item = partitions.addItem(withTitle:wall.name,action:#selector(GameView.toggleEastPartition(_:)),
                                          keyEquivalent:String(wall.first))
            item.keyEquivalentModifierMask = [.control,.command]
            item.tag = index
        }
        let partitionItem = NSMenuItem()
        partitionItem.submenu = partitions
        viewMenu.addItem(partitionItem)
        viewMenu.addItem(.separator())
        let fullScreen = NSMenuItem(title: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)),
                                    keyEquivalent: "f")
        fullScreen.keyEquivalentModifierMask = [.control, .command]
        viewMenu.addItem(fullScreen)
        viewItem.submenu = viewMenu
        main.addItem(viewItem)

        let eventItem = NSMenuItem()
        let eventMenu = NSMenu(title: "Comiket")
        eventMenu.addItem(withTitle: "Comiket 109…", action: #selector(GameView.openEventPanel(_:)), keyEquivalent: "e")
        let speedItem = NSMenuItem()
        let speeds = NSMenu(title: "Clock Speed")
        for (index, speed) in EventChoices.speeds.enumerated() {
            speeds.addItem(withTitle: "\(Int(speed))×", action: #selector(GameView.setEventSpeed(_:)), keyEquivalent: "").tag = index
        }
        speedItem.submenu = speeds
        eventMenu.addItem(speedItem)
        let cameraItem = NSMenuItem()
        let cameras = NSMenu(title: "Fixed Cameras")
        for (index, camera) in EventCamera.all.enumerated() {
            cameras.addItem(withTitle: "\(index + 1) · \(camera.name) (\(camera.spot))", action: #selector(GameView.watchFromMenu(_:)), keyEquivalent: "").tag = index
        }
        cameras.addItem(.separator())
        cameras.addItem(withTitle: "Next Camera", action: #selector(GameView.nextCamera(_:)), keyEquivalent: "]")
        cameras.addItem(withTitle: "Previous Camera", action: #selector(GameView.previousCamera(_:)), keyEquivalent: "[")
        cameras.addItem(withTitle: "Leave the Cameras", action: #selector(GameView.watchFromMenu(_:)), keyEquivalent: "").tag = -1
        cameraItem.submenu = cameras
        eventMenu.addItem(cameraItem)
        eventMenu.addItem(.separator())
        eventMenu.addItem(withTitle: "Exit Event", action: #selector(GameView.exitEvent(_:)), keyEquivalent: "")
        eventItem.submenu = eventMenu
        main.addItem(eventItem)

        NSApp.mainMenu = main
    }
}

extension World {
    static let shared = SceneBuilder.loadWorld()
}
