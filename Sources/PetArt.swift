import AppKit

// Logical canvas 160 × 144, with y increasing downwards.
enum Mascot: String, CaseIterable {
    case pico = "Pico"
    case moka = "Moka"

    var menuName: String { self == .pico ? "Pico · Renard" : "Moka · Chat" }
}

struct PetArt {
    let mascot: Mascot
    var nightcap = false
    private var cat: Bool { mascot == .moka }
    private var ink: NSColor { Self.color(0x382335) }
    private var milk: NSColor { Self.color(0xfff0ce) }
    private var white: NSColor { Self.color(0xfffcf6) }
    private var fur: NSColor { Self.color(cat ? 0xb68267 : 0xf17a34) }
    private var honey: NSColor { Self.color(cat ? 0xe7ac7e : 0xffac46) }
    private var rust: NSColor { Self.color(cat ? 0x805046 : 0xc8522f) }
    private var blush: NSColor { Self.color(0xff947e) }
    private var mint: NSColor { Self.color(cat ? 0x93baff : 0x63d5b2) }
    private var teal: NSColor { Self.color(cat ? 0x5876c0 : 0x247f79) }

    static func color(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private func shape(_ fill: NSColor?, _ width: CGFloat = 0, _ start: (CGFloat,CGFloat),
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

    private func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: NSColor, _ stroke: CGFloat = 0) {
        let p = NSBezierPath(ovalIn: NSRect(x:x, y:y, width:w, height:h))
        fill.setFill(); p.fill()
        if stroke > 0 { ink.setStroke(); p.lineWidth = stroke; p.stroke() }
    }

    private func layer(_ x: CGFloat = 0, _ y: CGFloat = 0, angle: CGFloat = 0,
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

    func draw(_ pose: Pose, size: NSSize, inputCount: Int = 0) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        var scale = AffineTransform()
        scale.scale(x: size.width / 160, y: size.height / 144)
        (scale as NSAffineTransform).concat()

        let lift = pose.jump
        oval(30 + lift, 126, 101 - 2 * lift, 11 - 0.3 * lift, ink.withAlphaComponent(0.23 - lift * 0.01))
        layer(0, 2 - lift) {
            if cat { catTail(pose.tail) } else { tail(pose.tail) }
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
                layer(-70, -80) {
                    head(pose)
                    if nightcap { sleepingHat() }
                }
            }
            if pose.cup > 0 { drink(pose) }
            if pose.sandwich > 0 { sandwich(pose) }
            paws(pose)
            if pose.laptop > 0 { computer(pose) }
        }
        if pose.cheer > 0 || pose.wink > 0 { sparkles(pose) }
        if !pose.awake || pose.mood != .resting { badge(pose, count: inputCount) }
        let heart = pose.heart, sweep = abs(pose.sweep)
        if heart > 0.02 {
            layer(16, 29 - 8 * pose.pink, angle:-12 * heart) {
                NSGraphicsContext.current?.cgContext.scaleBy(x: heart, y: heart)
                shape(Self.color(0xff697e),2.6,(0,11)) { p in
                    p.c(-5,7,-14,0,-12,-6); p.c(-10,-13,-3,-12,0,-6)
                    p.c(4,-13,11,-12,12,-6); p.c(14,0,6,7,0,11)
                }
                oval(-9,-8,4,4,white)
            }
        }
        if sweep > 0.08 {
            layer(pose.sweep < 0 ? 123 : 14, 14 - 3 * sweep, angle:-10, mirror: pose.sweep < 0) {
                NSGraphicsContext.current?.cgContext.scaleBy(x: sweep,y:sweep)
                for k in 0...1 {
                    let p = NSBezierPath()
                    p.move(to: NSPoint(x: -1 + 6*k, y:5 - 4*k))
                    p.line(to: NSPoint(x: -7 + 7*k, y:2 - 8*k))
                    p.lineCapStyle = .round
                    p.lineWidth = 3.5
                    mint.setStroke()
                    p.stroke()
                }
            }
        }
    }

    private func catTail(_ angle: CGFloat) {
        layer(90, 117, angle: min(4, angle * 0.6 - 4)) {
            for (w, c) in [(21.0,ink),(13.0,fur)] {
                let p=NSBezierPath()
                p.move(to:NSPoint(x:0,y:0))
                p.c(29,9,47,-2,42,-30); p.c(37,-54,44,-59,52,-59)
                p.lineWidth=w
                p.lineCapStyle = .round
                c.setStroke(); p.stroke()
            }
            for (x,y) in [(35.0,-29.0),(35.0,-40.0)] {
                shape(rust,0,(x,y)) { p in p.l(x+13,y-2);p.l(x+14,y+3);p.l(x+1,y+5) }
            }
            oval(46,-65,12,12,milk)
        }
    }

    private func tail(_ angle: CGFloat) {
        layer(91, 119, angle: min(12, angle)) {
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

    private func paws(_ pose: Pose) {
        for right in [false, true] {
            let sign: CGFloat = right ? 1 : -1
            let wave = right ? 0 : pose.raisedPaw
            let up = wave + pose.cheer + 0.3 * sign * pose.sway
            let strike = max(0, sign * pose.tap)
            let grip = 5 * pose.sandwich - 2 * pose.cup
            let x = 70 + sign * (15 + 27 * up + 8 * pose.laptop + grip) + pose.wave * wave * 6
            var y = 112 - 29 * up - 7 * pose.laptop - 9 * strike - pose.crouch * 0.4
            y -= pose.cup * (4 + pose.sip * (16 + sign * 2.3))
            y -= pose.sandwich * (1 + pose.bite * (14 + sign * 1.7))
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
                let r = 6 + up * 3 - pose.cup
                oval(-r, -r - 1, r * 2, r * 2 + 2, fur, 3)
                if up > 0.4 {
                    oval(-4, 0, 8, 6, blush)
                    for dx: CGFloat in [-4, 0, 4] { oval(dx - 1.5, dx == 0 ? -6 : -5, 3, 3, milk) }
                }
            }
        }
    }

    private func sleepingHat() {
        let indigo = Self.color(0x6a64b9)
        shape(indigo, 3.2, (39,37)) { p in
            p.c(47,10,89,1,104,28); p.l(114,47)
            p.c(103,46,99,39,93,36); p.l(92,39)
        }
        shape(Self.color(0x9891e0), 0, (51,27)) { p in
            p.c(60,16,79,11,91,20); p.c(75,17,68,24,66,27)
        }
        shape(milk, 3, (40,32)) { p in
            p.c(53,26,81,24,96,32); p.c(103,34,101,46,94,44)
            p.c(74,38,61,39,42,45); p.c(34,48,32,35,40,32)
        }
        oval(105,40,16,16,milk,3)
        oval(108,43,6,5,white)
        oval(79,20,5,5,milk)
        oval(88,23,3,3,milk)
    }

    private func sandwich(_ pose: Pose) {
        layer(70, 106 - 14 * pose.bite, angle: -5 * pose.bite) {
            NSGraphicsContext.current?.cgContext.scaleBy(x: pose.sandwich, y: pose.sandwich)
            shape(honey, 2.8, (-21,1)) { p in
                p.l(21,1); p.l(19,8); p.c(18,14,-18,14,-19,8)
            }
            oval(-23,-4,46,11,Self.color(0xe46653),2)
            shape(Self.color(0xffde55), 2, (-19,-3)) { p in p.l(17,-3); p.l(9,8); p.l(1,2) }
            shape(Self.color(0x8add75), 2.2, (-20,-6)) { p in
                p.l(21,-6); p.c(30,2,17,4,12,0); p.c(4,5,1,1,-3,0)
                p.c(-8,4,-12,1,-15,0); p.c(-22,5,-29,-3,-20,-6)
            }
            shape(Self.color(0xffbe5e), 2.8, (-22,-5)) { p in
                p.c(-20,-20,20,-20,22,-5); p.c(20,-2,-20,-2,-22,-5)
            }
            for x: CGFloat in [-11, -3, 5, 12] { oval(x,-11 + abs(x)/5,3,2,milk) }
        }
    }

    private func drink(_ pose: Pose) {
        layer(70, 105 - pose.sip * 16, angle: -pose.sip * 10) {
            NSGraphicsContext.current?.cgContext.scaleBy(x: pose.cup, y: pose.cup)
            oval(6, -7, 14, 14, milk, 3)
            oval(9, -4, 8, 8, ink)
            shape(pose.tea ? mint : white, 3, (-13,-9)) { p in
                p.l(13,-9); p.l(11,5); p.c(9,15,-9,15,-11,5)
            }
            oval(-13,-12,26,6,pose.tea ? honey : rust,2)
            if pose.tea {
                shape(nil, 1.6, (3,-9)) { $0.l(3,0) }
                shape(milk, 1.6, (3,-2)) { p in p.l(7,1); p.l(7,6); p.l(-1,6); p.l(-1,1) }
            } else {
                oval(-3,-4,6,6,mint)
            }
            for x: CGFloat in [-6,4] {
                let steam = NSBezierPath()
                steam.move(to: NSPoint(x:x,y:-16))
                steam.c(x-6,-21,x+6,-23,x,-28)
                steam.lineWidth = 2.4
                steam.lineCapStyle = .round
                milk.withAlphaComponent(0.9 - pose.sip * 0.7).setStroke()
                steam.stroke()
            }
        }
    }

    private func computer(_ pose: Pose) {
        layer(70, 126) {
            NSGraphicsContext.current?.cgContext.scaleBy(x: 0.75 + 0.25 * pose.laptop, y: pose.laptop)
            shape(Self.color(0x526281), 3.6, (-24,-1)) { p in p.l(-29,-21); p.l(29,-21); p.l(24,-1) }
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

    private func sparkles(_ pose: Pose) {
        let stars: [(CGFloat, CGFloat, CGFloat)] = [(13, 46, 8), (31, 94, 5), (133, 59, 7), (114, 96, 5)]
        for (x, y, radius) in stars {
            let r = radius * max(pose.cheer, pose.wink)
            layer(x, y - pose.jump * 0.8, angle: pose.jump * 1.4) {
                shape(radius == 5 ? mint : honey, 0, (0, -r)) { p in
                    p.c(1,-2,2,-1,r,0); p.c(2,1,1,2,0,r)
                    p.c(-1,2,-2,1,-r,0); p.c(-2,-1,-1,-2,0,-r)
                }
            }
        }
    }

    private func badge(_ pose: Pose, count: Int) {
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

    private func head(_ pose: Pose) {
        let pink = pose.pink, wink = pose.wink
        for right in [false, true] {
            layer(right ? 140 : 0, 0, mirror: right) {
                layer(41, 46, angle: right ? pose.rightEar : pose.leftEar) {
                    if cat {
                        shape(fur,4,(-15,12)) { p in
                            p.c(-17,6,-18,-22,-12,-24);p.c(-9,-26,13,-13,17,-4)
                        }
                        shape(blush,0,(-10,1)) { p in p.c(-11,-3,-12,-16,-10,-16); p.l(5,-6) }
                        return
                    }
                    shape(fur,4,(-14,12)) { p in
                        p.c(-20,5,-22,-29,-17,-30); p.c(-9,-32,11,-17,14,-6)
                    }
                    shape(ink,0,(-11,3)) { p in p.c(-14,-4,-15,-17,-13,-20); p.c(-9,-20,2,-9,3,-6) }
                    shape(blush,0,(-9,0)) { p in p.l(-10,-13); p.l(-1,-4) }
                }
            }
        }
        if cat {
            shape(fur,4,(23,66)) { p in
                p.c(23,39,42,30,70,30);p.c(99,30,117,41,117,66)
                p.c(117,87,98,96,70,96);p.c(39,96,23,86,23,66)
            }
            for (x,y,w,h) in [(70.0,32.0,6.0,16.0),(57.0,32.0,5.0,12.0),(83.0,32.0,5.0,12.0)] {
                shape(rust,0,(x-w,y+1)) { p in p.c(x-w,y+h,x+w,y+h,x+w,y+1);p.c(x+w/3,y-1,x-w/3,y-1,x-w,y+1) }
            }
            shape(milk,0,(30,76)) { p in
                p.c(57,83,60,67,70,67); p.c(80,67,83,83,110,76)
                p.c(102,90,90,94,70,94);p.c(50,94,38,90,30,76)
            }
            for right in [true,false] {
                layer(right ? 140 : 0,0,mirror:right) {
                    shape(nil,2.4,(34,75)) { $0.l(14,72) }
                    shape(nil,2.4,(35,80)) { $0.l(18,84) }
                }
            }
        } else {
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
        }
        for right in [false, true] {
            layer(right ? 140 : 0, 0, mirror: right) {
                oval(35 - pink*2,70 - pink,12 + pink*4,6 + pink*2,blush)
                if pink > 0.5 {
                    for i in [0,1,2] {
                        let x = CGFloat(37 + i * 4)
                        let p = NSBezierPath()
                        p.move(to: NSPoint(x:x,y:72))
                        p.line(to: NSPoint(x:x - 1.4,y:74.5))
                        p.lineWidth = 1.35
                        p.lineCapStyle = .round
                        milk.setStroke();p.stroke()
                    }
                }
                if pose.smile > 0.55 || (right && wink > 0.5) {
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
        shape(cat ? Self.color(0x6a3641) : ink,0,(64,72)) { p in p.c(64,68,76,68,76,72);p.c(75,77,65,77,64,72) }
        if pose.yawn > 0.04 {
            oval(70 - 5 * pose.yawn, 78, 10 * pose.yawn, 11 * pose.yawn, ink)
            oval(70 - 3 * pose.yawn, 78 + 7 * pose.yawn, 6 * pose.yawn, 3 * pose.yawn, blush)
        } else if (pose.smile > 0.55 && pose.cheer > 0.2) || pink > 0.45 || wink > 0.45 {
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
