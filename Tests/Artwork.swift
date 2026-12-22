import AppKit

@main
struct Artwork {
    static func main() throws {
        let icon = CommandLine.arguments.count == 3
        let side = icon ? Int(CommandLine.arguments[2])! : 0
        let width = icon ? side : 672
        let height = icon ? side : 188
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        if icon {
            let s = CGFloat(side)
            context.translateBy(x: 0, y: s * 0.05)
            Fox.draw(mood: .happy, phase: 0, size: NSSize(width: s, height: s * 0.9))
        } else {
            Fox.color(0x1b1f26).setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: width, height: height),
                         xRadius: 16, yRadius: 16).fill()
            let poses: [(Mood, String)] = [(.resting, "Au repos"), (.working, "En cours"),
                (.waiting, "À toi de jouer"), (.happy, "Terminé")]
            for (i, pose) in poses.enumerated() {
                context.saveGState()
                context.translateBy(x: CGFloat(i * 166 + 7), y: 7)
                Fox.draw(mood: pose.0, phase: 0.24, size: NSSize(width: 160, height: 144))
                let attrs: [NSAttributedString.Key: Any] = [
                    .foregroundColor: Fox.color(0xe4e9f4), .font: NSFont.systemFont(ofSize: 14, weight: .semibold)]
                let label = pose.1 as NSString
                label.draw(at: NSPoint(x: 80 - label.size(withAttributes: attrs).width / 2, y: 146),
                           withAttributes: attrs)
                context.restoreGState()
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(to:
            URL(fileURLWithPath: CommandLine.arguments[1]))
    }
}
