import AppKit

if CommandLine.arguments.contains("--status") {
    guard let snapshot = ActivityReport(sources: [LocalStatus()] + LinkedMachines().sources(), showTitles: false).activity else {
        print(Mood.offline.label)
        exit(1)
    }
    print([
        "En cours \(snapshot.working)", "En attente \(snapshot.waiting)", "Sous-agents \(snapshot.agents)",
        "Demandes \(snapshot.questions)", "Décisions \(snapshot.decisions)",
        "Terminés (24 h) \(snapshot.completed)", "Échecs (24 h) \(snapshot.failed)"
    ].joined(separator: " · "))
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let companion = Companion()
app.delegate = companion
app.run()
