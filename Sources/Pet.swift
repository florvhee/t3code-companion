import AppKit

final class PetView: NSView {
    override var isFlipped: Bool { true }
    private var animation = FoxAnimation()
    private var pose = Pose(.resting, at: 0)
    var reducedMotion = false

    func display(_ mood: Mood, at now: TimeInterval) {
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
        Fox.draw(pose, size: bounds.size)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

final class Companion: NSObject, NSApplicationDelegate {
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
    private var reading = false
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
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = menu
        let size = NSSize(width: 21, height: 19)
        item.button?.image = NSImage(size: size, flipped: true) { _ in
            Fox.draw(Pose(.happy, at: 0), size: size)
            return true
        }
        menu.addItem(status)
        menu.addItem(.separator())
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

    private func refresh() {
        preview.title = demo ? "Revenir à T3" : "Voir les animations"
        if demo {
            show(Mood.allCases[index % Mood.allCases.count], demo: true)
            index += 1
            return
        }
        guard !reading else { return }
        reading = true
        DispatchQueue.global(qos: .utility).async {
            let activity = LocalStatus.read()
            DispatchQueue.main.async {
                self.reading = false
                guard !self.demo else { return }
                let mood = self.reactions.update(activity, now: ProcessInfo.processInfo.systemUptime)
                self.show(mood, demo: false)
            }
        }
    }

    private func show(_ mood: Mood, demo: Bool) {
        pet.display(mood, at: ProcessInfo.processInfo.systemUptime)
        let label = (demo ? "Démo · " : "Pico · ") + mood.label
        status.title = label
        pet.toolTip = label
        item.button?.toolTip = label
        item.button?.title = mood == .waiting ? " ?" : mood == .failed ? " !" : ""
    }

    @objc private func toggleDemo() {
        demo.toggle()
        index = 0
        reactions = Reactions()
        if demo && !panel.isVisible { toggleVisibility() }
        refresh()
    }

    @objc private func toggleVisibility() {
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
