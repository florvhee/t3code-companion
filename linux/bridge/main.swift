import Foundation

let decoder = JSONDecoder()
let args = CommandLine.arguments
if args.count == 3, args[1] == "--frames" {
    let clip = try decoder.decode(Clip.self, from: Data(args[2].utf8))
    clip.render { FileHandle.standardOutput.write($0) }
} else if args.dropFirst() == ["--shortcut"] {
    switch LocalStatus().shortcutDestination(linked: LinkedMachines().items()) {
    case .application: print("app")
    case .thread(let link): print(link.absoluteString)
    case nil: print("panel")
    }
} else if args.count == 3, args[1] == "--portraits" {
    for mascot in Mascot.allCases { portrait(mascot, to: args[2] + "/" + mascot.rawValue + ".png") }
} else if args.count == 1 {
    let encoder = JSONEncoder()
    var monitor = Monitor()
    while let line = readLine() {
        let request = try decoder.decode(Poll.self, from: Data(line.utf8))
        var data = try encoder.encode(monitor.snapshot(request))
        data.append(10)
        FileHandle.standardOutput.write(data)
    }
} else {
    exit(2)
}
