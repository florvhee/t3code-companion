import Foundation

struct Activity: Equatable {
    var working = 0
    var waiting = 0
    var questions = 0
    var decisions = 0
    var completed = 0
    var failed = 0
    var agents = 0
    var inputCount: Int { questions + decisions }
    var isWorking: Bool { working > 0 || agents > 0 }

    static func agentLabel(_ count: Int) -> String {
        count == 1 ? "1 sous-agent actif" : "\(count) sous-agents actifs"
    }
}

enum Mood: String, CaseIterable {
    case resting, working, waiting, happy, failed, offline

    var label: String {
        switch self {
        case .resting: return "Au repos"
        case .working: return "En cours"
        case .waiting: return "Une réponse est attendue"
        case .happy: return "Travail terminé"
        case .failed: return "Une tâche a échoué"
        case .offline: return "État local indisponible"
        }
    }
}

struct Reactions {
    private var previous: Activity?
    private var recent: Mood = .resting
    private var expires: TimeInterval = 0

    mutating func update(_ activity: Activity?, now: TimeInterval) -> Mood {
        guard let activity else {
            previous = nil
            expires = 0
            return .offline
        }
        if let old = previous {
            if activity.failed > old.failed {
                recent = .failed
                expires = now + 15
            } else if activity.completed > old.completed && (recent != .failed || expires <= now) {
                recent = .happy
                expires = now + 6
            }
        }
        previous = activity
        if activity.inputCount > 0 { return .waiting }
        if now < expires { return recent }
        return activity.isWorking ? .working : .resting
    }
}
