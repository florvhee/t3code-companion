import Foundation

func linuxChecks() {
    var monitor = Monitor()
    monitor.local.path = "/missing/pico-test.sqlite"
    monitor.linked = LinkedMachines(cache: DesktopCache(folder: URL(fileURLWithPath: "/missing")))
    precondition(monitor.snapshot(Poll()).mood == "offline")
    let hidden = monitor.snapshot(Poll(demo: 2))
    precondition(hidden.count == 2 && hidden.mood == "waiting" && hidden.readAt == nil)
    precondition(hidden.groups.allSatisfy { $0.items.isEmpty })
    let visible = monitor.snapshot(Poll(titles: true, demo: 2))
    precondition(visible.groups[0].items.count == 2 && visible.groups[0].items[0].link == nil)
    precondition(monitor.snapshot(Poll(demo: 7)).gesture == "coffee")
    precondition(monitor.snapshot(Poll()).mood == "offline")

    var portraits: [Data] = []
    for mascot in Mascot.allCases {
        for mood in Mood.allCases {
            var clip = Clip(mascot: mascot.rawValue, mood: mood.rawValue, count: 2, nightcap: false,
                            scale: 1, reduced: true)
            var stills: [Data] = []
            clip.render { stills.append($0) }
            precondition(stills.count == 1 && stills[0].count == 120 * 108 * 4)
            precondition(stills[0][3] == 0 && stills[0][(54 * 120 + 60) * 4 + 3] == 255)
            portraits.append(stills[0])
            clip.reduced = false
            var count = 0
            var changed = false
            clip.render { frame in
                count += 1
                if frame != stills[0] { changed = true }
            }
            precondition(changed && count == (mood == .resting ? 48 : 96))
        }
    }
    precondition(Set(portraits).count == 12)
    var touch = Clip(mascot: "Pico", mood: "working", count: 0, nightcap: false, scale: 1,
                     reduced: false, gesture: "touch", x: 0.1, y: 0.15)
    precondition(touch.action == .ear(right: false))
    touch.gesture = "coffee"
    var frames = 0
    touch.render { _ in frames += 1 }
    precondition(frames == 78)
}
