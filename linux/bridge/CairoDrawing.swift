import Foundation
import Cairo

struct ArtColor {
    let rgb: Int
    var alpha = 1.0

    func withAlphaComponent(_ value: CGFloat) -> Self {
        Self(rgb: rgb, alpha: value)
    }

    func apply(_ ctx: OpaquePointer) {
        func channel(_ shift: Int) -> Double { Double((rgb >> shift) & 255) / 255 }
        cairo_set_source_rgba(ctx, channel(16), channel(8), channel(0), alpha)
    }
}

struct ArtPath {
    let ctx: OpaquePointer
    func l(_ x: CGFloat, _ y: CGFloat) { cairo_line_to(ctx, x, y) }
    func c(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        cairo_curve_to(ctx, a, b, c, d, x, y)
    }
}

extension PetArt {
    static func color(_ rgb: Int) -> ArtColor { ArtColor(rgb: rgb) }

    private func paint(_ fill: ArtColor?, _ width: CGFloat, outline: ArtColor) {
        if let fill {
            cairo_close_path(context)
            fill.apply(context)
            cairo_fill_preserve(context)
        }
        if width > 0 {
            outline.apply(context)
            cairo_set_line_width(context, width)
            cairo_stroke(context)
        }
        cairo_new_path(context)
    }

    func shape(_ fill: ArtColor?, _ width: CGFloat = 0, _ start: (CGFloat,CGFloat), _ draw: (ArtPath) -> Void) {
        cairo_move_to(context, start.0, start.1)
        draw(ArtPath(ctx: context))
        paint(fill, width, outline: ink)
    }

    func stroke(_ color: ArtColor, _ width: CGFloat, _ start: (CGFloat,CGFloat), _ draw: (ArtPath) -> Void) {
        cairo_move_to(context, start.0, start.1)
        draw(ArtPath(ctx: context))
        paint(nil, width, outline: color)
    }

    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: ArtColor, _ stroke: CGFloat = 0) {
        guard w > 0, h > 0 else { return }
        layer(x + w / 2, y + h / 2) {
            scale(x: w / 2, y: h / 2)
            cairo_arc(context, 0, 0, 1, 0, 2 * .pi)
        }
        paint(fill, stroke, outline: ink)
    }

    func layer(_ x: CGFloat = 0, _ y: CGFloat = 0, angle: CGFloat = 0, mirror: Bool = false, draw: () -> Void) {
        cairo_save(context)
        cairo_translate(context, x, y)
        cairo_rotate(context, angle * .pi / 180)
        if mirror { scale(x: -1, y: 1) }
        draw()
        cairo_restore(context)
    }

    func scale(x: CGFloat, y: CGFloat) { cairo_scale(context, x, y) }

    func label(_ mark: String, size: CGFloat) {
        cairo_select_font_face(context, "DejaVu Sans", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD)
        cairo_set_font_size(context, size)
        var box = cairo_text_extents_t()
        cairo_text_extents(context, mark, &box)
        ink.apply(context)
        cairo_move_to(context, -box.x_bearing - box.width / 2, -box.y_bearing - box.height / 2)
        cairo_show_text(context, mark)
        cairo_new_path(context)
    }
}

func portrait(_ mascot: Mascot, to path: String) {
    let image = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 160, 160)!
    let ctx = cairo_create(image)!
    defer { cairo_destroy(ctx); cairo_surface_destroy(image) }
    cairo_translate(ctx, 0, 8)
    cairo_set_line_join(ctx, CAIRO_LINE_JOIN_ROUND)
    cairo_set_line_cap(ctx, CAIRO_LINE_CAP_ROUND)
    var pose = Pose(.working, at: 0)
    pose.laptop = 0
    pose.tilt = mascot == .pico ? -4 : 4
    PetArt(mascot: mascot, context: ctx).draw(pose, size: CGSize(width: 160, height: 144))
    precondition(cairo_surface_write_to_png(image, path) == CAIRO_STATUS_SUCCESS)
}
