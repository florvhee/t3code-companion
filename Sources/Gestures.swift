import Foundation

enum Gesture: Equatable {
    case ear(right: Bool), nose, tail, lift, land, stretch, yawn, coffee

    static func touch(x: CGFloat, y: CGFloat) -> Self {
        if y < 0.32 && x < 0.78 { return .ear(right: x >= 0.44) }
        return x > 0.68 && y > 0.34 ? .tail : .nose
    }

    var duration: TimeInterval {
        switch self {
        case .lift: return 0.3
        case .land: return 0.64
        case .coffee: return 3.2
        case .stretch, .yawn: return 2.4
        default: return 1
        }
    }

    // Overlay a gesture on the current state without restarting its clock.
    func apply(to pose: inout Pose, elapsed: TimeInterval) {
        let t = CGFloat(min(1, max(0, elapsed / duration)))
        func beat(_ start: CGFloat, _ peak: CGFloat, _ hold: CGFloat, _ end: CGFloat) -> CGFloat {
            smooth((t-start)/(peak-start)) * (1-smooth((t-hold)/(end-hold)))
        }
        let active = beat(0, 0.19, 0.63, 1)
        pose.awake = active > 0.1 || self == .lift || self == .land
        pose.tap *= 1 - active
        pose.eyes += (1 - pose.eyes) * active
        pose.smile *= 1 - active
        pose.raisedPaw *= 1 - active
        switch self {
        case .ear(let right):
            let sign: CGFloat = right ? 1 : -1
            let flick = beat(0,0.12,0.15,0.3) + 0.6 * beat(0.3,0.4,0.41,0.62)
            if right { pose.rightEar = -23 * flick } else { pose.leftEar = -23 * flick }
            pose.tilt = pose.tilt * (1 - active) + sign * (8 * active - 4 * beat(0.54,0.73,0.74,0.95))
            pose.turn += 1.5 * sign * active
            pose.gaze = 4 * sign * active
            pose.eyes *= 1 - beat(0.55,0.61,0.63,0.73)
            pose.sweep = (right ? -1 : 1) * flick
        case .nose:
            pose.smile = active
            pose.tilt += 6 * active
            pose.crouch += 5 * beat(0,0.1,0.12,0.23) + 2 * beat(0.48,0.55,0.57,0.72)
            pose.leftEar -= 19 * active
            pose.rightEar -= 17 * active
            pose.tail += 9 * sin(4 * .pi * t) * active
            pose.jump += 4 * beat(0.15,0.30,0.31,0.50)
            pose.pink = active
            pose.heart = beat(0.17,0.33,0.46,0.88) + 0.12 * beat(0.23,0.31,0.32,0.4)
        case .tail:
            pose.jump += 5 * beat(0.1,0.27,0.28,0.52)
            pose.tail = pose.tail * (1-active) + 13 * sin(6 * .pi * t) * active
            pose.turn += 5 * active
            pose.tilt += 7 * active
            pose.raisedPaw += active
            pose.wave = sin(6 * .pi * t) * active
            pose.wink = beat(0.12,0.22,0.46,0.60)
        case .lift, .land:
            let held = self == .lift ? smooth(t) : 1 - smooth(t / 0.29)
            pose.jump = 10 * held
            pose.tilt = pose.tilt * (1-held) - 7 * held
            pose.eyes += (1 - pose.eyes) * held
            pose.leftEar -= 13 * held
            pose.rightEar -= 13 * held
            pose.laptop *= 1 - held
            pose.tap *= 1 - held
            pose.cheer = 0.42 * held
            if self == .land {
                let x = min(1, max(0, (t - 0.35) / 0.36))
                pose.jump += 4 * 3 * x * (1 - x)
                pose.crouch += 6 * beat(0.19,0.28,0.30,0.38) + 3 * beat(0.67,0.74,0.75,0.91)
                pose.eyes *= 1 - beat(0.17,0.24,0.29,0.45)
            }
        case .stretch:
            pose.cheer = active
            pose.smile = active
            pose.nod -= 7 * active
            pose.tilt += 5 * sin(2 * .pi * t) * active
            pose.tail -= 15 * active
        case .yawn:
            pose.yawn = beat(0.06,0.38,0.6,0.9)
            pose.eyes = 0
            pose.tilt += 12 * active
            pose.nod -= 8 * pose.yawn
            pose.leftEar -= 22 * pose.yawn
            pose.rightEar -= 12 * pose.yawn
        case .coffee:
            pose.cup = active
            pose.sip = beat(0.21,0.38,0.59,0.73)
            pose.nod += 3 * pose.sip
            pose.eyes *= 1 - pose.sip
            pose.smile = beat(0.68,0.76,0.8,0.96)
            pose.laptop *= 1 - active
        }
    }
}

struct LifeMoments {
    private var next: TimeInterval = 90
    private var stretch = true

    mutating func due(after seconds: TimeInterval, mood: Mood, available: Bool) -> Gesture? {
        guard available, seconds >= next, mood == .resting || mood == .working else { return nil }
        next = seconds + .random(in: 180...360)
        if mood == .working { return .coffee }
        defer { stretch.toggle() }
        return stretch ? .stretch : .yawn
    }
}
