import Foundation

// Positions are in the fox's 160 × 144 drawing space. Angles are in degrees.
struct Pose {
    let mood: Mood
    let time: CGFloat
    var nod: CGFloat = 0, tilt: CGFloat = 0, turn: CGFloat = 0
    var leftEar: CGFloat = 0, rightEar: CGFloat = 0, tail: CGFloat = 0
    var gaze: CGFloat = 0, eyes: CGFloat = 1, smile: CGFloat = 0
    var laptop: CGFloat = 0, tap: CGFloat = 0
    var raisedPaw: CGFloat = 0, wave: CGFloat = 0
    var jump: CGFloat = 0, crouch: CGFloat = 0, cheer: CGFloat = 0
    var badge: CGFloat = 0
    var wink: CGFloat = 0, pink: CGFloat = 0, heart: CGFloat = 0, sweep: CGFloat = 0
    var cup: CGFloat = 0, sip: CGFloat = 0, yawn: CGFloat = 0
    var sandwich: CGFloat = 0, bite: CGFloat = 0, sway: CGFloat = 0
    var tea = false
    var awake = false

    init(_ mood: Mood, at seconds: TimeInterval) {
        self.mood = mood
        let t = CGFloat(seconds.truncatingRemainder(dividingBy: 4))
        time = t
        func sine(_ cycles: CGFloat, delay: CGFloat = 0) -> CGFloat {
            sin((t - delay) * .pi / 2 * cycles)
        }
        // Ease in, hold, ease out. A zero hold gives a single soft impulse.
        func beat(_ start: CGFloat, _ rise: CGFloat, _ hold: CGFloat, _ fall: CGFloat) -> CGFloat {
            smooth((t - start) / rise) * (1 - smooth((t - start - rise - hold) / fall))
        }
        let twitch = beat(2.46, 0.09, 0, 0.17) + 0.6 * beat(2.8, 0.08, 0, 0.15)
        eyes = 1 - beat(1.66, 0.075, 0.045, 0.1) - beat(3.62, 0.08, 0.02, 0.1)
        nod = 1.4 * sine(2)
        tail = 8 * sine(2, delay: 0.18)
        badge = 2 * sine(2, delay: 0.25)
        switch mood {
        case .resting:
            eyes = 0
            let breath = sine(1)
            nod = 4 + 3.8 * breath
            tilt = -4 - 3 * sine(1, delay: 0.3)
            leftEar = -18 * twitch
            rightEar = -8 - 3 * breath
            tail = 7 + 7 * sine(1, delay: 0.4)
            badge = 5 * sine(1, delay: 0.35)
        case .working:
            laptop = 1
            let typing = 1 - beat(1.35, 0.14, 0.48, 0.12) - beat(3.36, 0.15, 0.28, 0.18)
            tap = typing * sine(12)
            gaze = 2.8 * sine(2)
            turn = gaze * 0.8
            nod = 0.8 + typing * (1.6 + 1.35 * sine(12, delay: 0.08)) - 2 * (1 - typing)
            tilt = 3 * sine(2, delay: 0.18)
            rightEar = -17 * twitch
            tail = 9 * sine(3)
        case .waiting:
            let ask = beat(0.25, 0.4, 1.12, 0.42)
            raisedPaw = ask
            wave = ask * sine(8, delay: 0.55)
            eyes = 1 - beat(2.0, 0.07, 0.06, 0.12)
            tilt = -7 + 14 * ask + 2.5 * sine(1)
            turn = 3 * ask
            gaze = 2.6 * beat(2.15, 0.18, 0.72, 0.35)
            leftEar = -10 * ask
            rightEar = -15 * twitch
            badge -= 6 * beat(0.4, 0.15, 0.08, 0.35)
            tail = 11 * sine(3, delay: 0.1)
        case .happy:
            // Push off, follow a ballistic arc, then compress on each landing.
            func arc(_ start: CGFloat, _ duration: CGFloat) -> CGFloat {
                let x = (t - start) / duration
                return max(0, 4 * x * (1 - x))
            }
            if seconds < 4 {
                jump = 13 * arc(0.35, 0.54) + 9 * arc(1.12, 0.43)
                crouch = 7 * beat(0.05, 0.19, 0, 0.11) + 6 * beat(0.89, 0.08, 0, 0.15)
                    + 4 * beat(1.55, 0.09, 0, 0.22)
                cheer = beat(0.24, 0.2, 0.29, 0.21) + beat(1.02, 0.19, 0.24, 0.25)
            }
            smile = 1
            nod = 1 + sine(2)
            tilt = 2.5 * sine(2)
            leftEar = -0.8 * jump
            rightEar = leftEar
            tail = 10 * sine(6)
        case .failed:
            let startle: CGFloat = seconds < 4 ? beat(0.1, 0.14, 0.05, 0.23) : 0
            let shake = beat(0.55, 0.2, 0.7, 0.3) * sine(7)
            eyes = 1 - beat(0.59, 0.1, 0.83, 0.14) - beat(3.15, 0.09, 0.04, 0.12)
            turn = 5 * shake
            tilt = 4 + 5 * shake
            nod = 4 - 9 * startle + sine(1)
            leftEar = -24 + 23 * startle
            rightEar = leftEar - 3 * sine(1)
            smile = -1
            badge -= 6 * startle
            tail = 14 + 2 * sine(2)
        case .offline:
            let search = beat(0.25, 0.43, 0.94, 0.4) - beat(2.05, 0.47, 0.81, 0.54)
            eyes = 1 - beat(1.85, 0.08, 0.06, 0.13)
            turn = 5 * search
            gaze = 3.6 * search
            tilt = 6 * search
            leftEar = -9 * (1 + search)
            rightEar = -9 * (1 - search)
            tail = 5 * sine(1)
        }
    }

    mutating func blend(from old: Pose, progress: CGFloat) {
        let amount = smooth(progress)
        for key in [\Pose.nod, \.tilt, \.turn, \.leftEar, \.rightEar, \.tail, \.eyes, \.gaze,
                    \.smile, \.laptop, \.tap, \.raisedPaw, \.wave, \.jump, \.crouch, \.cheer, \.badge] {
            self[keyPath: key] = old[keyPath: key] * (1 - amount) + self[keyPath: key] * amount
        }
    }
}

func smooth(_ value: CGFloat) -> CGFloat {
    let x = max(0, min(1, value))
    return x * x * (3 - 2 * x)
}

struct PetAnimation {
    private(set) var mood = Mood.resting
    private var start: TimeInterval = 0
    private var previous: Pose?

    mutating func change(to next: Mood, at now: TimeInterval) {
        guard mood != next else { return }
        previous = sample(at: now)
        mood = next
        start = now
    }

    func phase(at now: TimeInterval) -> TimeInterval {
        max(0, now - start).truncatingRemainder(dividingBy: 4)
    }

    func sample(at now: TimeInterval, reducedMotion: Bool = false) -> Pose {
        if reducedMotion { return Pose(mood, at: 0) }
        let elapsed = max(0, now - start)
        var pose = Pose(mood, at: elapsed)
        if let previous, elapsed < 0.24 {
            pose.blend(from: previous, progress: CGFloat(elapsed / 0.24))
        }
        return pose
    }
}
