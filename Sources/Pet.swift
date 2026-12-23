import AppKit
import SwiftUI

enum Placement {
    static func fit(_ frame: NSRect, screens: [NSRect]) -> NSPoint? {
        guard let best = screens.max(by: { area(frame.intersection($0)) < area(frame.intersection($1)) }),
              frame.intersects(best) else { return nil }
        return NSPoint(x: max(best.minX, min(frame.minX, best.maxX - frame.width)),
                       y: max(best.minY, min(frame.minY, best.maxY - frame.height)))
    }

    private static func area(_ frame: NSRect) -> CGFloat { frame.isNull ? 0 : frame.width * frame.height }
}

final class Companion: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let local = LocalStatus()
    private lazy var sources: [ActivitySource] = [local]
    private var openingT3 = false
    private let model = ActivityModel(seenThrough: UserDefaults.standard.object(forKey: "lastVisit") as? Date ?? Date())
    private let popover = NSPopover()
    private let options = NSPopover()
    private let queue = DispatchQueue(label: "be.galaadh.pet.activity", qos: .utility)
    private var demoMood = Mood.resting
    private var demoNightcap = false
    private let pet = PetView(frame: NSRect(x: 0, y: 0, width: 120, height: 108))
    private lazy var panel = NSPanel(contentRect: pet.frame,
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let menu = NSMenu()
    private let status = NSMenuItem()
    private let visibility = NSMenuItem()
    private let preview = NSMenuItem()
    private var item: NSStatusItem!
    private var reactions = Reactions()
    private var demo = CommandLine.arguments.contains("--demo")
    private var index = 0
    private var reading: Int?
    private let choices = NSMenu()
    private let defaults = UserDefaults.standard
    private var mascot = Mascot(rawValue: UserDefaults.standard.string(forKey: "mascot") ?? "") ?? .pico
    private var moments = LifeMoments()
    private let launch = ProcessInfo.processInfo.systemUptime
    private var current = Sprite(mascot: .pico, mood: .resting, count: 0)

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = pet
        options.behavior = .transient
        options.animates = false
        pet.onOptions = { [weak self] in self?.toggleOptions() }
        pet.onClick = { [weak self] in self?.toggleActivity() }
        pet.onOptionClick = { [weak self] in self?.openT3() }
        pet.onDrop = { [weak self] in self?.rememberPosition() }
        pet.setAccessibilityElement(true)
        pet.setAccessibilityRole(.button)
        popover.behavior = .transient
        popover.delegate = self
        popover.animates = false
        let content = ActivityPanel(model: model, toggleTitles: { [weak self] in
            guard let self, self.popover.isShown else { return }
            self.model.setTitles(!self.model.showTitles)
            self.refresh()
        }, close: { [weak self] in self?.popover.performClose(nil) })
        let host = NSHostingController(rootView: content)
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.minimumWidth = 250
        menu.font = .systemFont(ofSize: 15)
        item.menu = menu
        menu.addItem(status)
        menu.addItem(.separator())
        add(NSMenuItem(), "Afficher l’activité", #selector(toggleActivity))
        let picker = NSMenuItem(title: "Mascotte", action: nil, keyEquivalent: "")
        for character in Mascot.allCases {
            let option = NSMenuItem(title: character.menuName, action: #selector(choose(_:)), keyEquivalent: "")
            option.target = self
            option.representedObject = character.rawValue
            choices.addItem(option)
        }
        picker.submenu = choices
        menu.addItem(picker)
        add(visibility, "", #selector(toggleVisibility))
        add(NSMenuItem(), "Replacer en bas à droite", #selector(home))
        add(preview, "", #selector(toggleDemo))
        menu.addItem(.separator())
        add(NSMenuItem(), "Quitter Pico", #selector(quit))
        updateMascot()
        restorePosition()
        panel.orderFrontRegardless()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(updateAnimation),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(restorePosition),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        refresh()
        let timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        timer.tolerance = 0.3
    }

    private func add(_ entry: NSMenuItem, _ title: String, _ action: Selector) {
        entry.title = title
        entry.target = self
        entry.action = action
        menu.addItem(entry)
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let chosen = Mascot(rawValue: value) else { return }
        select(chosen)
    }

    private func select(_ chosen: Mascot) {
        mascot = chosen
        defaults.set(chosen.rawValue, forKey: "mascot")
        updateMascot()
        present(mood: current.mood, count: current.count)
        pet.play(.tail)
    }

    private func updateMascot() {
        for option in choices.items { option.state = option.representedObject as? String == mascot.rawValue ? .on : .off }
        let size = NSSize(width: 21, height: 19)
        item.button?.image = NSImage(size: size, flipped: true) { [mascot] _ in
            PetArt(mascot: mascot).draw(Pose(.happy, at: 0), size: size)
            return true
        }
        visibility.title = (panel.isVisible || visibility.title.isEmpty ? "Masquer " : "Afficher ") + mascot.rawValue
    }

    @objc private func updateAnimation() {
        pet.configure(visible: panel.isVisible, reducedMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private func toggleOptions() {
        if options.isShown { options.performClose(nil); return }
        popover.performClose(nil)
        let content = MascotPanel(selected: mascot, demo: demo) { [weak self] action in
            guard let self else { return }
            self.options.performClose(nil)
            switch action {
            case .choose(let chosen): self.select(chosen)
            case .activity: self.toggleActivity()
            case .visibility: self.toggleVisibility()
            case .home: self.home()
            case .demo: self.toggleDemo()
            case .quit: self.quit()
            case .close: break
            }
        }
        let host = NSHostingController(rootView: content)
        host.sizingOptions = [.preferredContentSize]
        options.contentViewController = host
        options.show(relativeTo: pet.bounds, of: pet, preferredEdge: .maxY)
    }

    private func openT3() {
        guard !openingT3 else { return }
        guard !demo else { showActivity(); return }
        openingT3 = true
        let revision = model.revision
        queue.async { [local] in
            let destination = local.shortcutDestination()
            DispatchQueue.main.async {
                guard !self.demo, self.model.revision == revision, self.panel.isVisible else {
                    self.openingT3 = false
                    return
                }
                guard let destination else {
                    self.openingT3 = false
                    self.showActivity()
                    return
                }
                destination.open { opened in
                    self.openingT3 = false
                    guard !self.demo, self.model.revision == revision, self.panel.isVisible else { return }
                    if opened { self.popover.performClose(nil) } else { self.showActivity() }
                }
            }
        }
    }

    @objc private func toggleActivity() {
        if popover.isShown { popover.performClose(nil) } else { showActivity() }
    }

    private func showActivity() {
        options.performClose(nil)
        guard !popover.isShown else { return }
        let anchor: NSView? = panel.isVisible ? pet : item.button
        guard let anchor else { return }
        if demo {
            demoMood = .waiting
            apply(ActivityReport(sources: [DemoSource(mood: demoMood)], showTitles: false), revision: model.revision)
        }
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        if !demo { refresh() }
    }

    func popoverWillClose(_ notification: Notification) {
        if !demo, let date = model.endVisit() {
            defaults.set(date, forKey: "lastVisit")
        }
        model.setTitles(false)
        refresh()
    }

    private func refresh() {
        preview.title = demo ? "Revenir à T3" : "Voir les animations"
        let revision = model.revision
        let titles = model.showTitles
        if demo {
            if !popover.isShown {
                let sequence: [(Mood, Gesture?)] = [(.resting,nil), (.working,nil), (.waiting,nil),
                    (.happy,nil), (.failed,nil), (.offline,nil), (.resting,.stretch), (.working,.coffee),
                    (.resting,.sandwich), (.working,.tea), (.resting,.yawn), (.happy,nil), (.happy,.dance)]
                let step = sequence[index % sequence.count]
                demoMood = step.0
                demoNightcap = step.1 == .yawn
                index += 1
                apply(ActivityReport(sources: [DemoSource(mood: demoMood)], showTitles: titles), revision: revision)
                if let gesture = step.1 { pet.play(gesture) }
                return
            }
            apply(ActivityReport(sources: [DemoSource(mood: demoMood)], showTitles: titles), revision: revision)
            return
        }
        guard reading != revision else { return }
        reading = revision
        queue.async { [sources] in
            let readAt = Date()
            let report = ActivityReport(sources: sources, showTitles: titles, now: readAt)
            DispatchQueue.main.async {
                if self.reading == revision { self.reading = nil }
                guard !self.demo else { return }
                self.apply(report, revision: revision, readAt: readAt)
            }
        }
    }

    private func apply(_ report: ActivityReport, revision: Int, readAt: Date = Date()) {
        guard model.accept(report, revision: revision, readAt: readAt) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let activity = report.activity
        let count = activity?.inputCount ?? 0
        let mood = demo ? demoMood : reactions.update(activity, now: now)
        let hour = Calendar.current.component(.hour, from: readAt)
        present(mood: mood, count: count, hour: hour)
        if !demo, let moment = moments.due(after: now - launch, mood: mood, working: activity?.isWorking == true,
                                           available: !popover.isShown && !options.isShown && pet.canPlay, hour: hour) {
            pet.play(moment)
        }
    }

    private func present(mood: Mood, count: Int, hour: Int = Calendar.current.component(.hour, from: Date())) {
        let nightcap = demo ? demoNightcap && mood == .resting : LifeMoments.nightcap(hour: hour, mood: mood)
        current = Sprite(mascot: mascot, mood: mood, count: count, nightcap: nightcap)
        pet.display(current, at: ProcessInfo.processInfo.systemUptime)
        updateAnimation()
        let message = count == 0 ? mood.label : count == 1 ? "1 réponse attendue" : "\(count) réponses attendues"
        var label = (demo ? "Démo · " : mascot.rawValue + " · ") + message
        let activity = model.report?.activity
        if let agents = activity?.agents, agents > 0 {
            label += " · " + Activity.agentLabel(agents)
        }
        status.title = label
        let shortcut: String
        if mood == .offline || count > 1 || activity?.decisions == 1 {
            shortcut = "Afficher l’activité"
        } else {
            shortcut = count == 0 ? "Revenir à T3 Code" : "Ouvrir le fil qui attend ta réponse"
        }
        pet.toolTip = demo ? label : label + "\n⌥ + clic · " + shortcut
        pet.setAccessibilityLabel(label + " · Afficher l’activité")
        item.button?.toolTip = label
        item.button?.title = count > 0 ? " \(count)" : mood == .failed ? " !" : ""
    }

    @objc private func toggleDemo() {
        popover.performClose(nil)
        model.setTitles(false)
        demo.toggle()
        index = 0
        reactions = Reactions()
        if demo { moments.enterDemo() }
        if demo && !panel.isVisible { toggleVisibility() }
        refresh()
    }

    @objc private func toggleVisibility() {
        popover.performClose(nil)
        if panel.isVisible { panel.orderOut(nil) }
        else { restorePosition(); panel.orderFrontRegardless() }
        visibility.title = (panel.isVisible ? "Masquer " : "Afficher ") + mascot.rawValue
        updateAnimation()
    }

    @objc private func restorePosition() {
        let saved = defaults.string(forKey: "position").map(NSPointFromString)
        place(at: saved)
    }

    private func place(at preferred: NSPoint?) {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let point = preferred.flatMap {
            Placement.fit(NSRect(origin: $0, size: panel.frame.size), screens: NSScreen.screens.map { $0.visibleFrame })
        }
        panel.setFrameOrigin(point ?? NSPoint(x: screen.maxX - panel.frame.width - 18, y: screen.minY + 16))
    }

    private func rememberPosition() {
        place(at: panel.frame.origin)
        defaults.set(NSStringFromPoint(panel.frame.origin), forKey: "position")
    }

    @objc private func home() {
        defaults.removeObject(forKey: "position")
        place(at: nil)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
