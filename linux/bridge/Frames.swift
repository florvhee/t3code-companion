import Foundation
import Cairo

struct Clip: Decodable {
    let mascot: String
    let mood: String
    let count: Int
    let nightcap: Bool
    let scale: Int
    var reduced: Bool
    var previous: String?
    var gesture: String?
    var x: CGFloat?
    var y: CGFloat?
    var phase: Double?

    var action: Gesture? {
        switch gesture {
        case "touch": return .touch(x: x ?? 0.5, y: y ?? 0.5)
        case "tail": return .tail
        case "lift": return .lift
        case "land": return .land
        case "stretch": return .stretch
        case "yawn": return .yawn
        case "coffee": return .coffee
        case "tea": return .tea
        case "sandwich": return .sandwich
        case "dance": return .dance
        default: return nil
        }
    }

    // One finite gesture, or an optional entrance followed by exactly four seconds of loop.
    // cairo ARGB32 is premultiplied BGRA on both supported little-endian architectures.
    func render(_ emit: (Data) -> Void) {
        guard let character = Mascot(rawValue: mascot), let state = Mood(rawValue: mood),
              scale == 1 || scale == 2 else { return }
        let old = previous.flatMap(Mood.init(rawValue:))
        let rate = state == .resting && action == nil ? 12 : 24
        let intro = old == nil ? 0 : (state == .happy ? 2 : 1) * rate
        let frames = action.map { Int(ceil($0.duration * Double(rate))) + 1 } ?? (intro + 4 * rate)
        let width = Int32(120 * scale), height = Int32(108 * scale)
        let surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, width, height)!
        let ctx = cairo_create(surface)!
        defer { cairo_destroy(ctx); cairo_surface_destroy(surface) }
        let art = PetArt(mascot: character, nightcap: nightcap, context: ctx)
        cairo_set_line_join(ctx, CAIRO_LINE_JOIN_ROUND)
        cairo_set_line_cap(ctx, CAIRO_LINE_CAP_ROUND)
        for frame in 0..<(reduced ? 1 : frames) {
            let time = Double(frame) / Double(rate)
            var pose = Pose(state, at: reduced ? 0 : time + (old == nil ? 4 + (phase ?? 0) : 0))
            if let old, time < 0.24, !reduced {
                pose.blend(from: Pose(old, at: 4 + (phase ?? 0)), progress: time / 0.24)
            }
            if !reduced { action?.apply(to: &pose, elapsed: time) }
            cairo_set_operator(ctx, CAIRO_OPERATOR_CLEAR)
            cairo_paint(ctx)
            cairo_set_operator(ctx, CAIRO_OPERATOR_OVER)
            art.draw(pose, size: CGSize(width: Int(width), height: Int(height)), inputCount: count)
            cairo_surface_flush(surface)
            guard cairo_status(ctx) == CAIRO_STATUS_SUCCESS, let pixels = cairo_image_surface_get_data(surface) else { return }
            emit(Data(bytes: pixels, count: Int(width * height * 4)))
        }
    }
}
