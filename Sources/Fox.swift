import AppKit

// Logical canvas 160 × 144, with y increasing downwards.
enum Fox {
    private static let ink = color(0x382335), fur = color(0xf17a34), honey = color(0xffac46)
    private static let rust = color(0xc8522f), milk = color(0xfff0ce), blush = color(0xff947e)
    private static let mint = color(0x63d5b2), teal = color(0x247f79), white = color(0xfffcf6)

    static func color(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private static func shape(_ fill: NSColor?, _ width: CGFloat = 0, _ start: (CGFloat,CGFloat),
                              _ draw: (NSBezierPath) -> Void) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: start.0, y: start.1))
        draw(path)
        if let fill { path.close(); fill.setFill(); path.fill() }
        if width > 0 {
            ink.setStroke()
            path.lineWidth = width
            path.lineJoinStyle = .round
            path.lineCapStyle = .round
            path.stroke()
        }
    }

    private static func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: NSColor, _ stroke: CGFloat = 0) {
        let p = NSBezierPath(ovalIn: NSRect(x:x, y:y, width:w, height:h))
        fill.setFill(); p.fill()
        if stroke > 0 { ink.setStroke(); p.lineWidth = stroke; p.stroke() }
    }

    private static func layer(_ x: CGFloat = 0, _ y: CGFloat = 0, angle: CGFloat = 0,
                              mirror: Bool = false, draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        var t = AffineTransform()
        t.translate(x: x, y: y)
        t.rotate(byDegrees: angle)
        if mirror { t.scale(x: -1, y: 1) }
        (t as NSAffineTransform).concat()
        draw()
    }

    static func draw(_ pose: Pose, size: NSSize, inputCount: Int = 0) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        var scale = AffineTransform()
        scale.scale(x: size.width / 160, y: size.height / 144)
        (scale as NSAffineTransform).concat()

        let lift = pose.jump
        oval(30 + lift, 126, 101 - 2 * lift, 11 - 0.3 * lift, ink.withAlphaComponent(0.23 - lift * 0.01))
        layer(0, 2 - lift) {
            tail(pose.tail)
            let sink = pose.crouch + pose.nod * 0.42
            oval(36 - sink / 3, 80 + sink, 68 + sink * 2 / 3, 48 - sink, fur, 4)
            oval(52, 85 + sink, 36, 39 - sink, milk)
            for x: CGFloat in [44, 76] {
                oval(x, 115, 22, 14, ink)
                oval(x + 3, 116, 16, 9, rust)
            }
            layer(0, sink) {
                layer(87, 94, angle: -pose.jump * 1.4 - pose.tail * 0.4) {
                    shape(teal, 3, (-1,-3)) { p in
                        p.c(12,-9,19,14,32,9); p.l(25,20); p.c(13,24,5,15,-1,-3)
                    }
                }
                oval(35, 82, 70, 21, mint, 3.8)
                oval(84, 91, 14, 13, teal, 3)
            }
            layer(70 + pose.turn, 80 + pose.nod + pose.crouch, angle: pose.tilt) {
                layer(-70, -80) { head(pose) }
            }
            paws(pose)
            if pose.laptop > 0 { computer(pose) }
        }
        if pose.cheer > 0 { sparkles(pose) }
        badge(pose, count: inputCount)
    }

    private static func tail(_ angle: CGFloat) {
        layer(91, 119, angle: angle) {
            shape(fur,4,(-5,-4)) { p in
                p.c(18,-30,37,-12,47,-52); p.c(72,-30,48,17,5,7)
            }
            shape(milk,0,(46,-46)) { p in
                p.c(44,-37,37,-30,30,-26); p.l(41,-27); p.l(38,-19)
                p.l(46,-23); p.l(51,-19); p.c(54,-30,52,-40,48,-47)
            }
            shape(rust,0,(10,6)) { p in p.c(26,7,43,0,49,-13); p.c(37,-2,32,1,16,-4) }
        }
    }

    private static func paws(_ pose: Pose) {
        for right in [false, true] {
            let sign: CGFloat = right ? 1 : -1
            let wave = right ? 0 : pose.raisedPaw
            let up = wave + pose.cheer
            let strike = max(0, sign * pose.tap)
            let x = 70 + sign * (15 + 27 * up + 8 * pose.laptop) + pose.wave * wave * 6
            let y = 112 - 29 * up - 7 * pose.laptop - 9 * strike - pose.crouch * 0.4
            if up > 0 || pose.laptop > 0 {
                let root = 70 + sign * 20
                for (width, color) in [(16.0, ink), (10.0, fur)] {
                    let arm = NSBezierPath()
                    arm.move(to: NSPoint(x: root, y: 108))
                    arm.curve(to: NSPoint(x: x, y: y), controlPoint1: NSPoint(x: root + sign * 11 * up, y: 111),
                              controlPoint2: NSPoint(x: x, y: y + 9 * up))
                    arm.lineWidth = width
                    arm.lineCapStyle = .round
                    color.setStroke()
                    arm.stroke()
                }
            }
            layer(x, y, angle: sign * 23 * up + 24 * wave * pose.wave) {
                let r = 6 + up * 3
                oval(-r, -r - 1, r * 2, r * 2 + 2, fur, 3)
                if up > 0.4 {
                    oval(-4, 0, 8, 6, blush)
                    for dx: CGFloat in [-4, 0, 4] { oval(dx - 1.5, dx == 0 ? -6 : -5, 3, 3, milk) }
                }
            }
        }
    }

    private static func computer(_ pose: Pose) {
        layer(70, 126) {
            NSGraphicsContext.current?.cgContext.scaleBy(x: 0.75 + 0.25 * pose.laptop, y: pose.laptop)
            shape(color(0x526281), 3.6, (-24,-1)) { p in p.l(-29,-21); p.l(29,-21); p.l(24,-1) }
            oval(-4, -15, 8, 8, mint)
            shape(nil, 4, (-32,0)) { $0.l(32,0) }
        }
        if abs(pose.tap) > 0.1 {
            let direction: CGFloat = pose.tap > 0 ? -1 : 1
            layer(70 + 37 * direction, 101) {
                for offset: CGFloat in [-1, 1] {
                    let line = NSBezierPath()
                    line.move(to: NSPoint(x: 0, y: offset * 3))
                    line.line(to: NSPoint(x: direction * 5, y: offset * 6))
                    line.lineWidth = 2.3
                    line.lineCapStyle = .round
                    mint.withAlphaComponent(0.85 * abs(pose.tap)).setStroke()
                    line.stroke()
                }
            }
        }
    }

    private static func sparkles(_ pose: Pose) {
        let stars: [(CGFloat, CGFloat, CGFloat)] = [(13, 46, 8), (31, 94, 5), (133, 59, 7), (114, 96, 5)]
        for (x, y, radius) in stars {
            let r = radius * pose.cheer
            layer(x, y - pose.jump * 0.8, angle: pose.jump * 1.4) {
                shape(radius == 5 ? mint : honey, 0, (0, -r)) { p in
                    p.c(1,-2,2,-1,r,0); p.c(2,1,1,2,0,r)
                    p.c(-1,2,-2,1,-r,0); p.c(-2,-1,-1,-2,0,-r)
                }
            }
        }
    }

    private static func badge(_ pose: Pose, count: Int) {
        let mark: String
        switch pose.mood {
        case .resting: mark = "z"
        case .waiting: mark = count > 99 ? "99+" : count > 0 ? String(count) : "?"
        case .happy: mark = "✦"
        case .failed: mark = "!"
        case .offline: mark = ""
        case .working: return
        }
        let fill = pose.mood == .failed ? blush : pose.mood == .waiting ? honey : mint
        layer(138, 30 + pose.badge, angle: pose.mood == .happy ? pose.jump * 5 : 0) {
            oval(-15, -15, 30, 30, fill, 3.5)
            if pose.mood == .offline {
                for i in 0..<3 {
                    let offset = CGFloat(i - 1)
                    let lift = max(0, sin(pose.time * .pi * 2 - offset * 1.4))
                    oval(offset * 7 - 2.4, -1.5 - lift * 4, 4.8, 4.8, ink)
                }
            } else {
                let size: CGFloat = mark.count == 1 ? 22 : mark.count == 2 ? 17 : 12
                let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:.heavy),.foregroundColor:ink]
                let text = mark as NSString, s = text.size(withAttributes:attrs)
                text.draw(at:NSPoint(x:-s.width/2,y:-s.height/2-1),withAttributes:attrs)
            }
        }
    }

    private static func head(_ pose: Pose) {
        for right in [false, true] {
            layer(right ? 140 : 0, 0, mirror: right) {
                layer(41, 46, angle: right ? pose.rightEar : pose.leftEar) {
                    shape(fur,4,(-14,12)) { p in
                        p.c(-20,5,-22,-29,-17,-30); p.c(-9,-32,11,-17,14,-6)
                    }
                    shape(ink,0,(-11,3)) { p in p.c(-14,-4,-15,-17,-13,-20); p.c(-9,-20,2,-9,3,-6) }
                    shape(blush,0,(-9,0)) { p in p.l(-10,-13); p.l(-1,-4) }
                }
            }
        }
        shape(fur,4,(20,72)) { p in
            p.l(25,65);p.c(26,46,43,34,59,34);p.l(56,28);p.c(64,27,69,32,71,32)
            p.l(78,27);p.l(79,34);p.c(98,35,114,48,115,65);p.l(120,72);p.l(115,72)
            p.c(115,81,98,95,70,95);p.c(42,95,25,81,25,72)
        }
        shape(honey,0,(37,49)) { p in p.c(45,38,61,36,65,37);p.l(62,32);p.l(71,36);p.l(76,32);p.l(76,37);p.c(84,36,96,39,103,49);p.c(83,41,58,40,37,49) }
        shape(milk,0,(28,70)) { p in
            p.c(46,66,54,78,62,75);p.c(68,71,72,71,78,75);p.c(86,78,94,66,112,70)
            p.c(111,83,91,93,70,93);p.c(49,93,29,83,28,70)
        }
        for right in [false, true] {
            layer(right ? 140 : 0, 0, mirror: right) {
                oval(35,70,12,6,blush)
                if pose.smile > 0.55 {
                    shape(nil,3.4,(43,65)) { $0.c(45,58,53,58,55,65) }
                } else if pose.eyes < 0.2 {
                    shape(nil,3.3,(43,64)) { $0.c(46,68,52,68,55,64) }
                } else {
                    let h = 15 * pose.eyes
                    layer((right ? -1 : 1) * pose.gaze, 63 + 1.5 * pose.laptop) {
                        oval(44, -h / 2, 12, h, ink)
                        oval(46, -h * 0.42, 5, h * 0.32, white)
                        oval(50, h * 0.16, 3, h * 0.15, honey)
                    }
                    if pose.smile < -0.5 { shape(nil,3,(43,53)) { $0.l(53,49) } }
                }
            }
        }
        shape(ink,0,(64,72)) { p in p.c(64,68,76,68,76,72);p.c(75,77,65,77,64,72) }
        if pose.smile > 0.55 && pose.cheer > 0.2 {
            shape(ink, 0, (62,78)) { p in p.c(66,80,74,80,78,78); p.c(77,92,63,92,62,78) }
            oval(66, 83, 8, 4, blush)
        } else if pose.smile < -0.5 {
            shape(nil, 2.2, (64,83)) { $0.c(66,78,74,78,76,83) }
        } else {
            shape(nil,2.1,(62,78)) { p in p.c(65,82,69,80,70,76);p.c(71,80,75,82,78,78) }
        }
    }
}

private extension NSBezierPath {
    func l(_ x: CGFloat,_ y: CGFloat) { line(to: NSPoint(x:x,y:y)) }
    func c(_ a: CGFloat,_ b: CGFloat,_ c: CGFloat,_ d: CGFloat,_ x: CGFloat,_ y: CGFloat) {
        curve(to: NSPoint(x:x,y:y),controlPoint1: NSPoint(x:a,y:b),controlPoint2: NSPoint(x:c,y:d))
    }
}
