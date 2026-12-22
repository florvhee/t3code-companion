import AppKit
import ImageIO

@main
struct Artwork {
    static func main() throws {
        let target = URL(fileURLWithPath: CommandLine.arguments[1])
        let side = CommandLine.arguments.count == 3 ? Int(CommandLine.arguments[2])! : 0
        if target.pathExtension == "gif" {
            let count = 80
            let destination = CGImageDestinationCreateWithURL(target as CFURL, "com.compuserve.gif" as CFString, count, nil)!
            CGImageDestinationSetProperties(destination, [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for i in 0..<count {
                autoreleasepool {
                    let picture = render(time: Double(i) / 20)
                    CGImageDestinationAddImage(destination, picture.cgImage!, [
                        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]] as CFDictionary)
                }
            }
            precondition(CGImageDestinationFinalize(destination))
        } else {
            let picture = render(side: side, time: 0.62)
            try picture.representation(using: .png, properties: [:])!.write(to: target)
        }
    }

    static func render(side: Int = 0, time: Double) -> NSBitmapImageRep {
        let icon = side > 0
        let width = icon ? side : 564
        let height = icon ? side : 378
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
            PetArt(mascot: .pico).draw(Pose(.happy, at: 0), size: NSSize(width: s, height: s * 0.9))
        } else {
            PetArt.color(0x1b1f26).setFill()
            NSRect(x: 0, y: 0, width: width, height: height).fill()
            let poses: [(Mood, String)] = [(.resting, "Au repos"), (.working, "En cours"),
                (.waiting, "À toi de jouer"), (.happy, "Terminé"), (.failed, "Échec"), (.offline, "État inconnu")]
            for (i, pose) in poses.enumerated() {
                context.saveGState()
                context.translateBy(x: CGFloat((i % 3) * 188 + 14), y: CGFloat((i / 3) * 185 + 8))
                PetArt(mascot: .pico).draw(Pose(pose.0, at: time), size: NSSize(width: 160, height: 144))
                let attrs: [NSAttributedString.Key: Any] = [
                    .foregroundColor: PetArt.color(0xe4e9f4), .font: NSFont.systemFont(ofSize: 14, weight: .semibold)]
                let label = pose.1 as NSString
                label.draw(at: NSPoint(x: 80 - label.size(withAttributes: attrs).width / 2, y: 146),
                           withAttributes: attrs)
                context.restoreGState()
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }
}
