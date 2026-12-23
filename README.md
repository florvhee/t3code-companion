# T3 Code Companion

**Pico the fox** and **Moka the cat** live on your Mac desktop. They type while your agents work, wave when [T3 Code](https://t3.codes/) needs a decision, and celebrate when a task finishes.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/companion.png">
    <img src="docs/companion.gif" width="768" alt="Pico typing, Moka waving with one pending request, and Pico jumping when a task finishes">
  </picture>
</p>

An independent community project by [Galaadh](https://www.galaadh.com/). The app interface is in French. [Lire le guide en français](README.fr.md) · [MIT license](LICENSE)

## Try it on your Mac

You need macOS 13 or later and the Apple Command Line Tools with Swift 5.7 or later. Run `xcode-select --install` if you need the tools. For live activity, open the T3 Code desktop app on the same Mac.

```sh
git clone https://github.com/florvhee/t3code-companion.git
cd t3code-companion
./build.sh
```

The build uses Apple frameworks and signs the app locally. Quit any running copy of Pico or Galaadh Pet first, then choose one way to start.

- **Live activity** — Run `open .build/Pico.app` to follow your local T3 Code sessions.
- **Demo** — Run `open .build/Pico.app --args --demo` to try Pico with sample activity, without reading the T3 database. Click the mascot to pause on a sample panel. Close the panel to resume.

Already running Pico? Right-click it and choose **Voir les animations** to switch to the demo. To install Pico permanently, quit it from the menu bar and drag `.build/Pico.app` into Applications. The companion and position you chose in Galaadh Pet carry over.

## Your first minute with Pico

| Gesture | What happens |
| --- | --- |
| Click | See activity counts, wait times and recent results. The ears, nose and tail each react differently. |
| **⌥ Option + click** | Return to T3 Code. If exactly one thread needs you, jump straight to it. Multiple threads or a workflow decision open the activity panel. |
| Right-click or Control-click | Choose Pico or Moka, reposition the mascot, or select **Voir les animations** to try the demo. |
| Drag and release | Move the mascot to another spot or display. It remembers where you left it. |

To bring back a hidden companion, choose **Afficher Pico** or **Afficher Moka** from its menu bar icon. Use **Revenir à T3** to leave the demo.

### What counts as a request?

The badge counts threads and workflows waiting for your input. Two prompts in the same thread count once. Approvals and explicit input requests count. A question in an ordinary chat message stays private and never triggers the badge.

If a thread is waiting on two subagents, the mascot keeps typing. The panel shows one waiting thread and two active subagents. Finished and failed items stay in the panel for up to 24 hours.

<details>
<summary>See the activity panel with sample titles</summary>

<p><img src="docs/activity.png" width="336" alt="A sample activity panel showing a request, a waiting thread with two active subagents, and a completed task"></p>

**À toi** means T3 needs your input. **En cours** means work is running. **En attente** means a technical wait. **Nouveau** marks a result since your last visit. Use the arrow beside a thread to open it in T3 Code. Workflow decisions live in T3 Code’s Workflows view.

</details>

<details>
<summary>Coffee, lunch, tea and a little dance</summary>

<p><img src="docs/moments.gif" width="540" alt="Pico and Moka take a coffee break, eat a sandwich, sip tea, yawn and dance"></p>

Pico and Moka follow your Mac’s clock. Look for a nightcap after 10 pm and a dance after at least 25 minutes of continuous work. Requests take priority. The app respects Reduce Motion, and hiding the mascot stops its animation loop.

</details>

## Privacy and limits

- Every three seconds, Pico reads status metadata from `~/.t3/userdata/statev2.sqlite` in read-only mode. [The SQLite access rules](Sources/LocalStatus.swift) restrict the tables and columns it can read.
- Titles are off by default. **Afficher les titres** temporarily enables thread and workflow titles. Closing the panel hides them again. Titles can contain sensitive information, so leave them hidden when sharing your screen.
- Option-click checks for requests again without reading titles. To open a thread, Pico passes a local environment ID and thread ID to T3 Code. It never reads chat messages, prompt text or tool results.
- Pico makes no network requests and needs no API keys or screen recording access. It stores only the mascot choice, its position and the last activity visit time in macOS preferences.

Pico relies on T3 Code’s internal database layout. After T3 closes, the last status may be stale or unavailable. Three dots mean Pico cannot read the local state. It retries automatically. A visible badge reflects the last successful read, and simultaneous changes can cancel out a completion animation.

## Develop

```sh
./test.sh
./build.sh
.build/Pico.app/Contents/MacOS/Pico --status
```

The tests use temporary SQLite fixtures and offscreen AppKit views. The optional `--status` command reads your local activity and prints counts without titles. [Motion.swift](Sources/Motion.swift) defines the poses, [Gestures.swift](Sources/Gestures.swift) schedules the small interactions, and [PetArt.swift](Sources/PetArt.swift) draws both mascots.

This project is maintained independently of the T3 Code team. [Report an issue](https://github.com/florvhee/t3code-companion/issues) using sample data and hide private titles in screenshots.
