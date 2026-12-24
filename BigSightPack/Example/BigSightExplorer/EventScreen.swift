import BigSightEvent
import SwiftUI
import UniformTypeIdentifiers

// Opens the event and shows its clock, speed and cameras.
struct EventBar: View {
    @ObservedObject var event: EventModel

    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            if event.running {
                Button { event.camera == nil ? event.watch(0) : event.leaveCamera() } label: {
                    Image(systemName: event.camera == nil ? "video" : "video.slash").padding(10).background(.ultraThinMaterial, in: Capsule())
                }
                .accessibilityLabel(event.camera == nil ? "Fixed cameras" : "Leave the cameras")
                Button { event.changeSpeed() } label: {
                    Text("\(Int(event.speed))×").monospacedDigit().padding(10).background(.ultraThinMaterial, in: Capsule())
                }
                .accessibilityLabel("Event speed")
            }
            Button { event.open() } label: {
                Label(event.running ? "C109 · " + event.clock : "C109", systemImage: "person.3.fill").monospacedDigit().padding(10)
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
    }
}

struct EventCameraBar: View {
    @ObservedObject var event: EventModel

    var body: some View {
        let index = event.camera ?? 0, view = EventCamera.all[index]
        VStack(spacing: 8) {
            Text(event.stamp).font(.body.monospacedDigit().bold()).foregroundStyle(.white).shadow(color: .black, radius: 2)
                .frame(maxWidth: .infinity, alignment: .trailing)
            HStack {
                step("chevron.left", "Previous camera", -1)
                VStack(spacing: 2) {
                    Text("CAM \(index + 1) · \(view.name)").font(.headline)
                    Text(view.spot).font(.caption)
                }
                .frame(maxWidth: 320)
                step("chevron.right", "Next camera", 1)
            }
            .padding(6)
            .background(.ultraThinMaterial, in: Capsule())
            .frame(maxWidth: .infinity)
        }
    }

    private func step(_ symbol: String, _ label: String, _ by: Int) -> some View {
        Button { event.watch(by) } label: { Image(systemName: symbol).frame(width: 44, height: 44) }.accessibilityLabel(label)
    }
}

struct EventPanel: View {
    @ObservedObject var event: EventModel
    @State private var importing = false

    private var arrival: Binding<Date> {
        Binding {
            Calendar.current.startOfDay(for: .now).addingTimeInterval(event.settings.arrival * 60)
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            event.settings.arrival = Double((parts.hour ?? 9) * 60 + (parts.minute ?? 30))
        }
    }
    private var arrivals: ClosedRange<Date> {
        let day = Calendar.current.startOfDay(for: .now)
        return day.addingTimeInterval(EventSettings.arrivals.lowerBound * 60)...day.addingTimeInterval(EventSettings.arrivals.upperBound * 60)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Your Arrival") {
                    choice("Day", $event.settings.day, EventChoices.days)
                    DatePicker("Join Line", selection: arrival, in: arrivals, displayedComponents: .hourAndMinute)
                    choice("Ticket", $event.settings.ticket, EventChoices.tickets)
                    choice("Entrance", $event.settings.gate, EventChoices.gates).disabled(!event.settings.choosesGate)
                }
                Section {
                    Text(event.report.estimate).font(.callout).foregroundStyle(.secondary)
                    Button("Start at the Waiting Area") { event.start() }
                }
                Section("Crowd") {
                    choice("Season", $event.settings.season, EventChoices.seasons)
                    choice("Daily Participants", $event.settings.participants, EventChoices.participants)
                    choice("Gate Crowd", $event.settings.surge, EventChoices.surges)
                    choice("Hall Crowd", $event.settings.packing, EventChoices.packings)
                }
                Section("Circle") {
                    Picker("Floor", selection: $event.table.floor) { ForEach(EventTable.Floor.allCases, id: \.self) { Text($0.name) } }
                    Picker("Block", selection: $event.table.block) { ForEach(event.report.blocks, id: \.self) { Text($0) } }
                    Picker("Table", selection: $event.table.number) { ForEach(event.report.numbers, id: \.self) { Text(String(format: "%02d", $0)) } }
                    choice("Space", $event.table.side, EventChoices.sides)
                    choice("Circle Wait", $event.settings.example, EventChoices.examples)
                    Text(event.report.line).font(.callout).foregroundStyle(.secondary)
                    Button(event.report.visitTitle) { event.visit() }.disabled(!event.report.canVisit)
                    if event.report.outdoorTail > 0 {
                        Button("View Outdoor Tail · \(event.report.outdoorTail) outside") { event.viewTail() }
                    }
                }
                Section {
                    Button("Import Interest Counts…") { importing = true }
                } footer: {
                    Text(event.counts)
                }
                if let visitor = event.report.visitor {
                    Section("Visitors") {
                        Text(visitor.summary).font(.callout).foregroundStyle(.secondary)
                        Button("Locate Visitor") { event.locateVisitor(crossing: false) }
                        if visitor.canAdvance { Button("Next Visitor") { event.nextVisitor() } }
                        if visitor.crossing { Button("Locate a Visitor Crossing Between East and West") { event.locateVisitor(crossing: true) } }
                    }
                }
                Section {
                    if event.running { Button("Exit Event", role: .destructive) { event.stop() } }
                } footer: {
                    Text(EventChoices.note)
                }
            }
            .disabled(event.preparing)
            .overlay { if event.preparing { ProgressView("Preparing…").padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)) } }
            .navigationTitle("Comiket 109")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { event.showing = false } } }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText]) { result in
                guard case .success(let url) = result else { return }
                Task { await event.load(url) }
            }
            .task(id: event.settings) { await event.refresh() }
            .task(id: event.table) { await event.refresh() }
            .alert(event.failure ?? "", isPresented: Binding { event.failure != nil } set: { if !$0 { event.failure = nil } }) {}
        }
    }

    private func choice<Value: Hashable>(_ title: String, _ value: Binding<Value>, _ options: [(name: String, value: Value)]) -> some View {
        Picker(title, selection: value) {
            ForEach(options.indices, id: \.self) { Text(options[$0].name).tag(options[$0].value) }
        }
    }
}
