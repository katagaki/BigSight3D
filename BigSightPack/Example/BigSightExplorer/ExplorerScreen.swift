import BigSightEvent
import BigSightPack
import SwiftUI

struct PackViewHost: UIViewRepresentable {
    let view: PackExplorerView
    func makeUIView(context: Context) -> PackExplorerView { view }
    func updateUIView(_ uiView: PackExplorerView, context: Context) {}
}

private struct DestinationMenu: View, Equatable {
    let model: ExplorerModel
    private var session: PackSession { model.session! }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.model === rhs.model }

    private func destinations(_ title: String, _ names: [String]) -> some View {
        Menu(title) {
            ForEach(names, id: \.self) { name in
                if let spawn = session.pack.spawn(named: name) {
                    Button(name) { model.go(spawn) }
                }
            }
        }
    }

    var body: some View {
        Menu {
            destinations("Around Big Sight", DistrictGuide.shared.around)
            destinations("Comiket Areas", DistrictGuide.shared.event)
            Section("Entrances") {
                ForEach(Array(session.pack.entrances.enumerated()), id: \.offset) { _, spawn in
                    Button(spawn.name) { model.go(spawn) }
                }
            }
            Section("Guided walks") {
                ForEach(Array(session.pack.manifest.navigation.routes.enumerated()), id: \.offset) { _, route in
                    Button(route.name) {
                        model.event?.leaveCamera(returning: false)
                        session.follow(route)
                    }
                }
            }
            Section("All places") {
                ForEach(Array(session.pack.manifest.spawnPoints.enumerated()), id: \.offset) { _, spawn in
                    Button(spawn.name) { model.go(spawn) }
                }
            }
        } label: {
            Label("Go to", systemImage: "mappin.and.ellipse").padding(10)
                .background(.ultraThinMaterial, in: Capsule())
        }
    }
}

struct ExplorerScreen: View {
    @ObservedObject var model: ExplorerModel
    @ObservedObject var event: EventModel
    @State private var stick = CGSize.zero
    @State private var lastLook = CGSize.zero
    @State private var shown: Set<String> = []
    @State private var refused = false

    private var session: PackSession { model.session! }

    var body: some View {
        ZStack {
            PackViewHost(view: model.view!).ignoresSafeArea().onAppear { shown = session.shownLayers }
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).gesture(move)
                Color.clear.contentShape(Rectangle()).gesture(look)
            }
            .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.place.isEmpty ? "Tokyo Big Sight" : model.place).font(.headline)
                        Text(model.statistics).font(.caption.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
                        if model.loading { Text("Loading nearby halls…").font(.caption) }
                    }
                    .padding(10)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    Spacer()
                    Menu {
                        ForEach(session.pack.manifest.layers.filter { $0.name != EventModel.cars }, id: \.name) { layer in
                                Button {
                                    refused = !session.setLayer(layer.name, shown: !shown.contains(layer.name))
                                    shown = session.shownLayers
                                } label: {
                                    if shown.contains(layer.name) {
                                        Label(layer.name, systemImage: "checkmark")
                                    } else {
                                        Text(layer.name)
                                    }
                                }
                            }
                    } label: {
                        Image(systemName: "rectangle.split.2x1").padding(10).background(.ultraThinMaterial, in: Capsule())
                            .accessibilityLabel("Partitions, shutters and shades")
                    }
                    DestinationMenu(model: model).equatable()
                }
                EventBar(event: event)
                Spacer()
                if event.camera != nil { EventCameraBar(event: event) }
                if event.camera == nil {
                    HStack(alignment: .bottom) {
                        Circle().fill(.ultraThinMaterial).frame(width: 96, height: 96)
                            .overlay(Circle().fill(.white.opacity(0.7)).frame(width: 40, height: 40).offset(stick))
                            .allowsHitTesting(false)
                        Spacer()
                        VStack(spacing: 8) {
                            if model.inLift || model.flying {
                                hold("arrow.up", 1)
                                hold("arrow.down", -1)
                            }
                            Button { model.toggleFlying() } label: {
                                Image(systemName: model.flying ? "airplane" : "figure.walk").frame(width: 44, height: 44)
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .statusBarHidden()
        .sheet(isPresented: $event.showing) { EventPanel(event: event) }
        .alert("Step clear of the partition first", isPresented: $refused) {}
    }

    private func hold(_ symbol: String, _ direction: Int) -> some View {
        Image(systemName: symbol).frame(width: 44, height: 44).background(.ultraThinMaterial, in: Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in
                session.liftDirection = direction
                session.input.vertical = Float(direction)
            }.onEnded { _ in
                session.liftDirection = 0
                session.input.vertical = 0
            })
    }

    private var move: some Gesture {
        DragGesture(minimumDistance: 0).onChanged { value in
            let x = max(-48, min(48, value.translation.width)), y = max(-48, min(48, value.translation.height))
            guard event.camera == nil else { return }
            stick = CGSize(width: x, height: y)
            session.follower = nil
            session.input.strafe = Float(x / 48)
            session.input.forward = Float(-y / 48)
            session.input.run = hypot(value.translation.width, value.translation.height) > 110
        }.onEnded { _ in
            stick = .zero
            session.input.strafe = 0
            session.input.forward = 0
            session.input.run = false
        }
    }

    private var look: some Gesture {
        DragGesture(minimumDistance: 0).onChanged { value in
            let dx = value.translation.width - lastLook.width, dy = value.translation.height - lastLook.height
            lastLook = value.translation
            session.walker.yaw -= Float(dx) * 0.006
            session.walker.pitch = max(-1.5, min(1.5, session.walker.pitch - Float(dy) * 0.006))
        }.onEnded { _ in
            lastLook = .zero
        }
    }
}
