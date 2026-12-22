import AppKit
import SwiftUI

final class PetView: NSView {
    override var isFlipped: Bool { true }
    private var animation = FoxAnimation()
    private var pose = Pose(.resting, at: 0)
    var reducedMotion = false
    var onClick: (() -> Void)?
    private var press: NSEvent?
    private var inputCount = 0

    func display(_ mood: Mood, at now: TimeInterval, inputCount: Int = 0) {
        self.inputCount = inputCount
        animation.change(to: mood, at: now)
        tick(at: now)
    }

    func tick(at now: TimeInterval) {
        pose = animation.sample(at: now, reducedMotion: reducedMotion)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using: .copy)
        Fox.draw(pose, size: bounds.size, inputCount: inputCount)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { press = event }

    override func mouseDragged(with event: NSEvent) {
        guard let press else { return }
        let start = press.locationInWindow, end = event.locationInWindow
        guard hypot(start.x - end.x, start.y - end.y) >= 3 else { return }
        self.press = nil
        window?.performDrag(with: press)
    }

    override func mouseUp(with event: NSEvent) {
        guard press != nil else { return }
        press = nil
        onClick?()
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }
}

final class Companion: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let sources: [ActivitySource] = [LocalStatus()]
    private let model = ActivityModel()
    private let popover = NSPopover()
    private let queue = DispatchQueue(label: "be.galaadh.pet.activity", qos: .utility)
    private var demoMood = Mood.resting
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
    private var animation: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = pet
        pet.menu = menu
        pet.onClick = { [weak self] in self?.toggleActivity() }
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
        item.menu = menu
        let size = NSSize(width: 21, height: 19)
        item.button?.image = NSImage(size: size, flipped: true) { _ in
            Fox.draw(Pose(.happy, at: 0), size: size)
            return true
        }
        menu.addItem(status)
        menu.addItem(.separator())
        add(NSMenuItem(), "Afficher l’activité", #selector(toggleActivity))
        add(visibility, "Masquer Pico", #selector(toggleVisibility))
        add(NSMenuItem(), "Replacer en bas à droite", #selector(home))
        add(preview, "", #selector(toggleDemo))
        menu.addItem(.separator())
        add(NSMenuItem(), "Quitter Pico", #selector(quit))
        home()
        panel.orderFrontRegardless()
        updateAnimation()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(updateAnimation),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(ensureVisible),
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

    @objc private func updateAnimation() {
        animation?.invalidate()
        pet.reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        pet.tick(at: ProcessInfo.processInfo.systemUptime)
        guard panel.isVisible, !pet.reducedMotion else { return }
        let timer = Timer(timeInterval: 1.0 / 24, repeats: true) { [weak self] _ in
            self?.pet.tick(at: ProcessInfo.processInfo.systemUptime)
        }
        RunLoop.main.add(timer, forMode: .common)
        animation = timer
    }

    @objc private func toggleActivity() {
        if popover.isShown { popover.performClose(nil); return }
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
        model.setTitles(false)
        refresh()
    }

    private func refresh() {
        preview.title = demo ? "Revenir à T3" : "Voir les animations"
        let revision = model.revision
        let titles = model.showTitles
        if demo {
            if !popover.isShown {
                demoMood = Mood.allCases[index % Mood.allCases.count]
                index += 1
            }
            apply(ActivityReport(sources: [DemoSource(mood: demoMood)], showTitles: titles), revision: revision)
            return
        }
        guard reading != revision else { return }
        reading = revision
        queue.async { [sources] in
            let report = ActivityReport(sources: sources, showTitles: titles)
            DispatchQueue.main.async {
                if self.reading == revision { self.reading = nil }
                guard !self.demo else { return }
                self.apply(report, revision: revision)
            }
        }
    }

    private func apply(_ report: ActivityReport, revision: Int) {
        guard model.accept(report, revision: revision) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let activity = report.activity
        let count = activity?.inputCount ?? 0
        let mood = demo ? demoMood : reactions.update(activity, now: now)
        pet.display(mood, at: now, inputCount: count)
        let message = count == 0 ? mood.label : count == 1 ? "1 réponse attendue" : "\(count) réponses attendues"
        var label = (demo ? "Démo · " : "Pico · ") + message
        if let agents = activity?.agents, agents > 0 {
            label += " · " + Activity.agentLabel(agents)
        }
        status.title = label
        pet.toolTip = label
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
        if demo && !panel.isVisible { toggleVisibility() }
        refresh()
    }

    @objc private func toggleVisibility() {
        popover.performClose(nil)
        if panel.isVisible { panel.orderOut(nil) }
        else { ensureVisible(); panel.orderFrontRegardless() }
        visibility.title = panel.isVisible ? "Masquer Pico" : "Afficher Pico"
        updateAnimation()
    }

    @objc private func ensureVisible() {
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) { home() }
    }

    @objc private func home() {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: screen.maxX - panel.frame.width - 18, y: screen.minY + 16))
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
