import SwiftUI

struct MascotPanel: View {
    enum Action: Equatable {
        case choose(Mascot), activity, visibility, home, demo, quit, close
    }

    let selected: Mascot
    let demo: Bool
    let perform: (Action) -> Void
    @State private var hover: Action?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Mascotte").font(.system(size: 18, weight: .semibold))
                Spacer()
                Button { perform(.close) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18)).foregroundStyle(.secondary)
                        .frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Fermer")
            }
            .padding(.horizontal, 8)
            HStack(spacing: 12) {
                ForEach(Mascot.allCases, id: \.self) { character in
                    portrait(character)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
            Divider().padding(.vertical, 5)
            row(.activity, "Afficher l’activité", "list.bullet.rectangle")
            row(.visibility, "Masquer " + selected.rawValue, "eye.slash")
            row(.home, "Replacer en bas à droite", "arrow.down.right.and.arrow.up.left")
            row(.demo, demo ? "Revenir à T3" : "Voir les animations", demo ? "arrow.uturn.backward" : "play.circle")
            Divider().padding(.vertical, 5)
            row(.quit, "Quitter Pico", "power")
        }
        .padding(14)
        .frame(width: 336)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func portrait(_ character: Mascot) -> some View {
        let active = character == selected
        let accent = Color(nsColor: character == .pico ? .systemTeal : .systemIndigo)
        let size = NSSize(width: 70, height: 63)
        let art = NSImage(size: size, flipped: true) { _ in
            var pose = Pose(.working, at: 0)
            pose.laptop = 0
            pose.tilt = character == .pico ? -4 : 4
            PetArt(mascot: character).draw(pose, size: size)
            return true
        }
        return Button { perform(.choose(character)) } label: {
            VStack(spacing: 3) {
                Image(nsImage: art).accessibilityHidden(true)
                Text(character.rawValue).font(.system(size: 15, weight: .semibold))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 9)
            .background(active ? accent.opacity(0.13) : Color.primary.opacity(hover == .choose(character) ? 0.1 : 0.045),
                        in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13).strokeBorder(active ? accent : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if active {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                        .font(.system(size: 17)).padding(8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 ? .choose(character) : nil }
        .accessibilityLabel(character.menuName)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func row(_ action: Action, _ title: String, _ symbol: String) -> some View {
        Button { perform(action) } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 22).foregroundStyle(.secondary)
                Text(title)
                Spacer()
            }
            .font(.system(size: 15))
            .padding(.horizontal, 10).frame(height: 39)
            .background(Color.primary.opacity(hover == action ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 ? action : nil }
    }
}
