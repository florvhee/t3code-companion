import AppKit
import QuartzCore

struct Sprite: Equatable {
    let mascot: Mascot
    let mood: Mood
    let count: Int
    var nightcap = false

    // The logical window is always 120 × 108 points. Draw at Retina resolution.
    func image(_ pose: Pose) -> CGImage {
        autoreleasepool {
            let context = CGContext(data: nil, width: 240, height: 216, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            context.translateBy(x: 0, y: 216)
            context.scaleBy(x: 2, y: -2)
            PetArt(mascot: mascot, nightcap: nightcap).draw(pose, size: NSSize(width: 120, height: 108), inputCount: count)
            return context.makeImage()!
        }
    }

    func loop() -> [CGImage] {
        let rate = mood == .resting ? 12 : 24
        // Skip the first cycle's one-off jump and startle.
        return (0..<(4 * rate)).map { image(Pose(mood, at: 4 + Double($0) / Double(rate))) }
    }
}

final class PetView: NSView {
    override var isFlipped: Bool { true }
    private let queue = DispatchQueue(label: "be.galaadh.pet.frames", qos: .userInitiated)
    private let loop = CALayer()
    private let overlay = CALayer()
    private var animation = PetAnimation()
    private var sprite = Sprite(mascot: .pico, mood: .resting, count: 0)
    private var generation = 0
    private var enabled = false
    private var reduced = false
    private var transitionEnd: TimeInterval = 0
    private var gesture: (kind: Gesture, start: TimeInterval)?
    private var timer: Timer?
    private var press: (point: NSPoint, shortcut: Bool)?
    private var dragging = false
    var onClick: (() -> Void)?
    var onOptionClick: (() -> Void)?
    var onOptions: (() -> Void)?
    var onDrop: (() -> Void)?
    var canPlay: Bool { enabled && !reduced && !dragging && gesture == nil && timer == nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for plane in [loop, overlay] {
            plane.frame = bounds
            plane.contentsScale = 2
            layer?.addSublayer(plane)
        }
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    func configure(visible: Bool, reducedMotion: Bool) {
        guard enabled != visible || reduced != reducedMotion else { return }
        enabled = visible
        reduced = reducedMotion
        reset()
    }

    func display(_ next: Sprite, at now: TimeInterval) {
        guard sprite != next else { return }
        let changed = sprite.mood != next.mood
        sprite = next
        animation.change(to: next.mood, at: now)
        if changed {
            transitionEnd = now + (next.mood == .happy ? 1.86 : next.mood == .failed ? 0.6 : 0.24)
        }
        reset()
    }

    private func reset() {
        generation += 1
        timer?.invalidate()
        timer = nil
        if !dragging || !enabled || reduced { gesture = nil }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        loop.removeAllAnimations()
        loop.contents = nil
        overlay.contents = nil
        guard enabled else { return }
        update()
        guard !reduced else { return }
        let version = generation, current = sprite
        queue.async { [weak self] in
            let images = current.loop()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == version else { return }
                let cycle = CAKeyframeAnimation(keyPath: "contents")
                cycle.values = images
                cycle.calculationMode = .discrete
                cycle.duration = 4
                cycle.repeatCount = .infinity
                cycle.beginTime = self.loop.convertTime(CACurrentMediaTime(), from: nil)
                    - self.animation.phase(at: ProcessInfo.processInfo.systemUptime)
                self.loop.add(cycle, forKey: "cycle")
                self.update()
            }
        }
    }

    func play(_ kind: Gesture) {
        guard enabled, !reduced else { return }
        gesture = (kind, ProcessInfo.processInfo.systemUptime)
        update()
    }

    // Only transient gestures and transitions need freshly drawn frames.
    private func update() {
        let now = ProcessInfo.processInfo.systemUptime
        var pose = animation.sample(at: now, reducedMotion: reduced)
        if let action = gesture {
            let elapsed = now - action.start
            if elapsed >= action.kind.duration && !dragging { gesture = nil }
            else { action.kind.apply(to: &pose, elapsed: elapsed) }
        }
        let moving = !reduced && (gesture != nil || now < transitionEnd)
        let showLoop = !moving && loop.animation(forKey: "cycle") != nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        loop.isHidden = !showLoop
        overlay.contents = showLoop ? nil : sprite.image(pose)
        CATransaction.commit()
        let holding = dragging && gesture.map { now - $0.start >= $0.kind.duration } == true
        if !moving || holding {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            let tick = Timer(timeInterval: 1.0 / 24, repeats: true) { [weak self] _ in self?.update() }
            RunLoop.main.add(tick, forMode: .common)
            timer = tick
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func rightMouseDown(with event: NSEvent) { onOptions?() }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { onOptions?(); return }
        press = (event.locationInWindow, event.modifierFlags.contains(.option))
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press = press?.point, let window else { return }
        let end = event.locationInWindow
        if !dragging {
            guard hypot(press.x - end.x, press.y - end.y) >= 3 else { return }
            dragging = true
            play(.lift)
        }
        let point = window.convertPoint(toScreen: end)
        window.setFrameOrigin(NSPoint(x: point.x - press.x, y: point.y - press.y))
    }

    override func mouseUp(with event: NSEvent) {
        guard let press else { return }
        self.press = nil
        if dragging {
            dragging = false
            play(.land)
            onDrop?()
        } else if press.shortcut {
            onOptionClick?()
        } else {
            let p = convert(press.point, from: nil)
            play(.touch(x: p.x / bounds.width, y: p.y / bounds.height))
            onClick?()
        }
    }

    override func accessibilityPerformPress() -> Bool {
        play(.nose)
        onClick?()
        return true
    }
}
