import AppKit

typealias ArtColor = NSColor
typealias ArtPath = NSBezierPath

extension PetArt {
    static func color(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    func shape(_ fill: NSColor?, _ width: CGFloat = 0, _ start: (CGFloat,CGFloat),
                              _ draw: (NSBezierPath) -> Void) {
        path(fill, ink, width, start, draw)
    }

    func stroke(_ color: ArtColor, _ width: CGFloat, _ start: (CGFloat,CGFloat), _ draw: (ArtPath) -> Void) {
        path(nil, color, width, start, draw)
    }

    private func path(_ fill: ArtColor?, _ outline: ArtColor, _ width: CGFloat, _ start: (CGFloat,CGFloat),
                      _ draw: (ArtPath) -> Void) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: start.0, y: start.1))
        draw(path)
        if let fill { path.close(); fill.setFill(); path.fill() }
        if width > 0 {
            outline.setStroke()
            path.lineWidth = width
            path.lineJoinStyle = .round
            path.lineCapStyle = .round
            path.stroke()
        }
    }

    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: NSColor, _ stroke: CGFloat = 0) {
        let p = NSBezierPath(ovalIn: NSRect(x:x, y:y, width:w, height:h))
        fill.setFill(); p.fill()
        if stroke > 0 { ink.setStroke(); p.lineWidth = stroke; p.stroke() }
    }

    func layer(_ x: CGFloat = 0, _ y: CGFloat = 0, angle: CGFloat = 0,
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

    func scale(x: CGFloat, y: CGFloat) {
        NSGraphicsContext.current?.cgContext.scaleBy(x: x, y: y)
    }

    func label(_ mark: String, size: CGFloat) {
        let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:.heavy),.foregroundColor:ink]
        let text = mark as NSString, s = text.size(withAttributes:attrs)
        text.draw(at:NSPoint(x:-s.width/2,y:-s.height/2-1),withAttributes:attrs)
    }
}

extension NSBezierPath {
    func l(_ x: CGFloat,_ y: CGFloat) { line(to: NSPoint(x:x,y:y)) }
    func c(_ a: CGFloat,_ b: CGFloat,_ c: CGFloat,_ d: CGFloat,_ x: CGFloat,_ y: CGFloat) {
        curve(to: NSPoint(x:x,y:y),controlPoint1: NSPoint(x:a,y:b),controlPoint2: NSPoint(x:c,y:d))
    }
}
