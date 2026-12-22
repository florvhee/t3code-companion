import AppKit

if CommandLine.arguments.contains("--status") {
    guard let snapshot = LocalStatus.read() else {
        print(Mood.offline.label)
        exit(1)
    }
    print("En cours \(snapshot.working) · Demandes \(snapshot.questions) · Décisions \(snapshot.decisions)")
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let companion = Companion()
app.delegate = companion
app.run()
