import AppKit
import BigSightEvent
import UniformTypeIdentifiers

// Sets up a Comiket day. The clock stops while the panel is open.
@MainActor
final class EventPanel: NSObject, NSWindowDelegate {
    private let event: EventDay
    private let travel: (EventPlace) -> Void
    private var settings = EventSettings(), table = EventTable(), report = EventReport()
    private var actions: [ObjectIdentifier: (Int) -> Void] = [:]
    private var refreshing: Task<Void, Never>?
    private var busy = false

    private let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 720, height: 440), styleMask: [.titled, .closable, .utilityWindow], backing: .buffered, defer: true)
    private let arrival = NSDatePicker()
    private let gate = NSPopUpButton(), block = NSPopUpButton(), number = NSPopUpButton()
    private let estimate = NSTextField(wrappingLabelWithString: ""), line = NSTextField(wrappingLabelWithString: "")
    private let visitors = NSTextField(wrappingLabelWithString: ""), counts = NSTextField(wrappingLabelWithString: EventChoices.countsNote)
    private let start = NSButton(title: "Start at the Waiting Area", target: nil, action: nil), visit = NSButton(title: "Visit Table", target: nil, action: nil)
    private let tail = NSButton(title: "View Outdoor Tail", target: nil, action: nil), exit = NSButton(title: "Exit Event", target: nil, action: nil)
    private let locate = NSButton(title: "Locate Visitor", target: nil, action: nil), next = NSButton(title: "Next Visitor", target: nil, action: nil)
    private let bridge = NSButton(title: "Locate One Crossing Between East and West", target: nil, action: nil)
    private let progress = NSProgressIndicator()

    init(event: EventDay, travel: @escaping (EventPlace) -> Void) {
        self.event = event
        self.travel = travel
        super.init()
        build()
    }

    func open(over parent: NSWindow?) {
        if !window.isVisible, let frame = parent?.frame {
            window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
        }
        window.makeKeyAndOrderFront(nil)
        work { session in
            session?.pause(true)
            return nil
        }
    }

    func close() { window.close() }

    func windowWillClose(_ notification: Notification) {
        Task { await event.prepare()?.pause(false) }
    }

    // MARK: Layout

    private func build() {
        window.title = "Comiket 109"
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.delegate = self

        arrival.datePickerStyle = .textFieldAndStepper
        arrival.datePickerElements = .hourMinute
        let day = Calendar.current.startOfDay(for: .now)
        arrival.minDate = day.addingTimeInterval(EventSettings.arrivals.lowerBound * 60)
        arrival.maxDate = day.addingTimeInterval(EventSettings.arrivals.upperBound * 60)
        arrival.dateValue = day.addingTimeInterval(settings.arrival * 60)
        arrival.target = self
        arrival.action = #selector(changeArrival)

        func choice<Value: Equatable>(_ options: [(name: String, value: Value)], _ path: WritableKeyPath<EventPanel, Value>, _ shared: NSPopUpButton? = nil) -> NSPopUpButton {
            let popup = shared ?? NSPopUpButton()
            popup.addItems(withTitles: options.map(\.name))
            popup.selectItem(at: options.firstIndex { $0.value == self[keyPath: path] } ?? 0)
            connect(popup) { [weak self] index in self?[keyPath: path] = options[index].value }
            return popup
        }
        let left = NSGridView(views: [
            row("Day", choice(EventChoices.days, \.settings.day)),
            row("Join line", arrival),
            row("Ticket", choice(EventChoices.tickets, \.settings.ticket)),
            row("Entrance", choice(EventChoices.gates, \.settings.gate, gate)),
            row("Season", choice(EventChoices.seasons, \.settings.season)),
            row("Daily participants", choice(EventChoices.participants, \.settings.participants)),
            row("Gate crowd", choice(EventChoices.surges, \.settings.surge)),
            row("Hall crowd", choice(EventChoices.packings, \.settings.packing))
        ])
        let floors = EventTable.Floor.allCases.map { (name: $0.name, value: $0) }
        let right = NSGridView(views: [
            row("Circle floor", choice(floors, \.table.floor)),
            row("Block", block),
            row("Table", number),
            row("Space", choice(EventChoices.sides, \.table.side)),
            row("Circle wait", choice(EventChoices.examples, \.settings.example))
        ])
        connect(block) { [weak self] index in
            guard let self, report.blocks.indices.contains(index) else { return }
            table.block = report.blocks[index]
        }
        connect(number) { [weak self] index in
            guard let self, report.numbers.indices.contains(index) else { return }
            table.number = report.numbers[index]
        }
        for grid in [left, right] {
            grid.rowSpacing = 8
            grid.columnSpacing = 8
            grid.column(at: 0).xPlacement = .trailing
            grid.column(at: 1).xPlacement = .fill
            grid.rowAlignment = .firstBaseline
        }

        start.keyEquivalent = "\r"
        for (button, action) in [(start, #selector(startEvent)), (visit, #selector(visitTable)), (tail, #selector(viewTail)), (exit, #selector(exitEvent)),
                                 (locate, #selector(locateVisitor)), (next, #selector(nextVisitor)), (bridge, #selector(locateCrossing))] {
            button.bezelStyle = .rounded
            button.target = self
            button.action = action
        }
        let load = NSButton(title: "Import Interest Counts…", target: self, action: #selector(importCounts))
        load.bezelStyle = .rounded
        let note = NSTextField(wrappingLabelWithString: EventChoices.note)
        for label in [estimate, line, visitors, counts, note] {
            label.textColor = .secondaryLabelColor
            label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            label.isSelectable = false
            label.preferredMaxLayoutWidth = label === note ? 688 : 330
            label.setContentHuggingPriority(.required, for: .vertical)
        }
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false

        func column(_ views: [NSView]) -> NSStackView {
            let slack = NSView()
            slack.setContentHuggingPriority(.init(1), for: .vertical)
            let stack = NSStackView(views: views + [slack])
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 12
            for view in views where view is NSTextField || view is NSGridView { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
            stack.widthAnchor.constraint(equalToConstant: 330).isActive = true
            return stack
        }
        let columns = NSStackView(views: [column([left, estimate, NSStackView(views: [start, progress])]),
                                          column([right, line, buttons(visit, tail), load, counts, visitors, buttons(locate, next), bridge])])
        columns.alignment = .top
        columns.spacing = 28
        let all = NSStackView(views: [columns, note, exit])
        all.orientation = .vertical
        all.alignment = .leading
        all.spacing = 16
        all.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        note.widthAnchor.constraint(equalToConstant: 688).isActive = true
        window.contentView = all
        show()
    }

    private func row(_ title: String, _ control: NSView) -> [NSView] { [NSTextField(labelWithString: title), control] }

    private func buttons(_ views: NSButton...) -> NSStackView { NSStackView(views: views) }

    private func connect(_ popup: NSPopUpButton, _ change: @escaping (Int) -> Void) {
        popup.target = self
        popup.action = #selector(changeChoice(_:))
        actions[ObjectIdentifier(popup)] = change
    }

    // MARK: Changes

    @objc private func changeChoice(_ sender: NSPopUpButton) {
        actions[ObjectIdentifier(sender)]?(sender.indexOfSelectedItem)
        refresh()
    }

    @objc private func changeArrival() {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: arrival.dateValue)
        settings.arrival = Double((parts.hour ?? 9) * 60 + (parts.minute ?? 30))
        refresh()
    }

    private func refresh() {
        refreshing?.cancel()
        refreshing = Task {
            guard let session = await event.prepare() else { return }
            let next = await session.report(settings, table: table)
            guard !Task.isCancelled else { return }
            report = next
            table = next.table
            show()
        }
    }

    private func show() {
        func fill(_ popup: NSPopUpButton, _ titles: [String], _ index: Int?) {
            if popup.itemTitles != titles {
                popup.removeAllItems()
                popup.addItems(withTitles: titles)
            }
            if let index { popup.selectItem(at: index) }
        }
        fill(block, report.blocks, report.blocks.firstIndex(of: table.block))
        fill(number, report.numbers.map { String(format: "%02d", $0) }, report.numbers.firstIndex(of: table.number))
        gate.isEnabled = settings.choosesGate
        estimate.stringValue = report.estimate
        line.stringValue = report.line
        visit.title = report.visitTitle
        tail.title = "View Outdoor Tail · \(report.outdoorTail)"
        visitors.stringValue = report.visitor?.summary ?? ""
        let ready = !busy && !report.blocks.isEmpty
        start.isEnabled = ready
        visit.isEnabled = ready && report.canVisit
        for button in [tail, locate, next, bridge, exit] { button.isEnabled = ready }
        tail.isHidden = report.outdoorTail == 0
        visitors.isHidden = report.visitor == nil
        locate.isHidden = report.visitor == nil
        next.isHidden = report.visitor?.canAdvance != true
        bridge.isHidden = report.visitor?.crossing != true
        exit.isHidden = !report.running
        if busy { progress.startAnimation(nil) } else { progress.stopAnimation(nil) }
        window.setContentSize(window.contentView!.fittingSize)
    }

    // MARK: Buttons

    private func work(_ body: @escaping (EventSession?) async -> EventPlace?) {
        guard !busy else { return }
        busy = true
        show()
        Task {
            let place = await body(await event.prepare())
            busy = false
            if let place {
                travel(place)
                close()
            }
            refresh()
        }
    }

    @objc private func startEvent() { work { [settings] in await $0?.start(settings) } }
    @objc private func visitTable() { work { [settings, table] in await $0?.visit(settings, table: table) ?? nil } }
    @objc private func locateVisitor() { work { await $0?.locateVisitor(crossing: false) ?? nil } }
    @objc private func locateCrossing() { work { await $0?.locateVisitor(crossing: true) ?? nil } }
    @objc private func exitEvent() { NSApp.sendAction(#selector(GameView.exitEvent(_:)), to: nil, from: self) }

    @objc private func nextVisitor() {
        work { session in
            await session?.nextVisitor()
            return nil
        }
    }

    @objc private func viewTail() {
        work { [table] session in
            let place = await session?.viewTail(table) ?? nil
            if place == nil { NSSound.beep() }
            return place
        }
    }

    @objc private func importCounts() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            Task {
                guard let session = await self.event.prepare() else { return }
                do {
                    let count = try await session.load(csv: String(contentsOf: url, encoding: .utf8))
                    self.counts.stringValue = "\(count) local counts loaded · Missing counts use a simulated popularity"
                } catch {
                    self.counts.stringValue = error.localizedDescription + " Previous counts retained."
                }
                self.refresh()
            }
        }
    }
}
