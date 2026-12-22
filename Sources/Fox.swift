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

    static func draw(mood: Mood, phase t: Double, size: NSSize) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        var scale = AffineTransform()
        scale.scale(x: size.width / 160, y: size.height / 144)
        (scale as NSAffineTransform).concat()

        let wave = CGFloat(sin(t * 3))
        let hop: CGFloat = mood == .happy ? -9 * max(0, sin(t * 5)) : 0
        let lift = mood == .working ? CGFloat(sin(t * 6)) * 1.8 : wave * 1.2
        oval(30, 124, 101, 12, ink.withAlphaComponent(0.19))
        layer(0,hop) {
            layer(91,119,angle: wave * (mood == .happy ? 12 : 5)) {
                shape(fur,4,(-5,-4)) { p in
                    p.c(18,-30,37,-12,47,-52); p.c(72,-30,48,17,5,7)
                }
                shape(milk,0,(46,-46)) { p in
                    p.c(44,-37,37,-30,30,-26); p.l(41,-27); p.l(38,-19)
                    p.l(46,-23); p.l(51,-19); p.c(54,-30,52,-40,48,-47)
                }
                shape(rust,0,(10,6)) { p in p.c(26,7,43,0,49,-13); p.c(37,-2,32,1,16,-4) }
            }
            oval(36,80,68,48,fur,4)
            oval(52,85,36,39,milk)
            for x:CGFloat in [44,76] { oval(x,115,22,14,ink); oval(x+3,116,16,9,rust) }
            shape(teal,3,(86,91)) { p in p.c(99,85,106,108,119,103);p.l(112,114);p.c(100,118,92,109,86,91) }
            oval(35,82,70,21,mint,3.8)
            oval(84,91,14,13,teal,3)
            layer(70,80+lift,angle: mood == .waiting ? -7+wave*2 : mood == .failed ? 6 : wave*1.6) {
                layer(-70,-80) { head(mood,t) }
            }
            if mood == .working {
                shape(color(0x526281),3.6,(46,125)) { p in p.l(41,104);p.l(99,104);p.l(94,125) }
                oval(66,110,8,8,mint)
                shape(nil,4,(38,126)) { $0.l(102,126) }
            } else {
                for x:CGFloat in [48,78] { oval(x,105,14,16,ink);oval(x+2,104,10,9,fur) }
            }
        }
        let mark: String
        switch mood {
        case .resting: mark = "z"
        case .waiting: mark = "?"
        case .happy: mark = "✦"
        case .failed: mark = "!"
        case .offline: mark = "…"
        case .working: mark = ""
        }
        if !mark.isEmpty {
            let badge = mood == .failed ? blush : mood == .waiting ? honey : mint
            layer(128,28+wave*2) {
                oval(-16,-16,32,32,badge,3.5)
                let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:23,weight:.heavy),.foregroundColor:ink]
                let text = mark as NSString, s = text.size(withAttributes:attrs)
                text.draw(at:NSPoint(x:-s.width/2,y:-s.height/2-1),withAttributes:attrs)
            }
        }
    }

    private static func head(_ mood: Mood, _ t: Double) {
        for mirror in [false,true] {
            layer(mirror ? 140 : 0,0,mirror:mirror) {
                shape(fur,4,(27,58)) { p in
                    p.c(21,51,19,17,24,16);p.c(32,14,52,29,55,40)
                }
                shape(ink,0,(30,49)) { p in p.c(27,42,26,29,28,26);p.c(32,26,43,37,44,40) }
                shape(blush,0,(32,46)) { p in p.l(31,33);p.l(40,42) }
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
        for mirror in [false,true] {
            layer(mirror ? 140 : 0,0,mirror:mirror) {
                oval(35,70,12,6,blush)
                if mood == .resting || mood == .offline || t.truncatingRemainder(dividingBy: 4.7) > 4.52 {
                    shape(nil,3.3,(43,64)) { $0.c(46,68,52,68,55,64) }
                } else if mood == .happy {
                    shape(nil,3.4,(43,65)) { $0.c(45,58,53,58,55,65) }
                } else {
                    oval(44,55,12,15,ink)
                    oval(46,56,5,5,white)
                    oval(50,65,3,2,honey)
                    if mood == .failed { shape(nil,3,(43,53)) { $0.l(53,49) } }
                }
            }
        }
        shape(ink,0,(64,72)) { p in p.c(64,68,76,68,76,72);p.c(75,77,65,77,64,72) }
        shape(nil,2.1,(62,78)) { p in p.c(65,82,69,80,70,76);p.c(71,80,75,82,78,78) }
    }
}

private extension NSBezierPath {
    func l(_ x: CGFloat,_ y: CGFloat) { line(to: NSPoint(x:x,y:y)) }
    func c(_ a: CGFloat,_ b: CGFloat,_ c: CGFloat,_ d: CGFloat,_ x: CGFloat,_ y: CGFloat) {
        curve(to: NSPoint(x:x,y:y),controlPoint1: NSPoint(x:a,y:b),controlPoint2: NSPoint(x:c,y:d))
    }
}
