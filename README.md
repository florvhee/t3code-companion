# T3 Code Companion

**Pico the fox** and **Moka the cat** live on your desktop on macOS and Debian 13 (GNOME 48). They type while your agents work, wave when [T3 Code](https://t3.codes/) needs a decision, and celebrate when a task finishes.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/companion.png">
    <img src="docs/companion.gif" width="768" alt="Pico typing, Moka waving with one pending request, and Pico jumping when a task finishes">
  </picture>
</p>

An independent community project by [Galaadh](https://www.galaadh.com/). The app interface is in French. [Lire le guide en français](README.fr.md) · [MIT license](LICENSE)

## Install on Debian 13

This experimental port targets GNOME Shell 48 on Wayland (amd64 and arm64). It uses the same Swift code for T3 activity, both characters, poses and gestures. GNOME draws the floating companion. Install [T3 Code for Debian](https://t3.codes/docs/install) on the same machine for live activity.

With Docker and this repository checked out, run these commands from its root on the target machine. The build runs the shared tests and produces a package with its own Swift runtime.

```sh
gnome-shell --version
docker build -f linux/Dockerfile --output type=local,dest=.build/debian .
sudo apt install ./.build/debian/t3code-companion_*_$(dpkg --print-architecture).deb
```

Sign out and back in so GNOME discovers the extension. Enable **Pico** in Extensions or run `gnome-extensions enable pico@florvhee.github.io`. Your desktop must allow extensions. On a managed computer, check with your administrator before installing. The package installs system-wide and activation is per user.

- **Alt + click** is the Linux equivalent of Option + click. The shortcut targets T3 Code's desktop launcher and falls back to activity if unavailable.
- The top bar icon works even when the mascot is hidden. **Quitter Pico** disables the extension. Enable it again to restart it.
- Turning animations off in GNOME displays a still pose. The helper reads SQLite outside GNOME Shell. The extension caches the current animation and stops playback when hidden.
- To remove Pico, run `gnome-extensions disable pico@florvhee.github.io` followed by `sudo apt remove t3code-companion`.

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

### More than one machine

If T3 Code's desktop app shows threads from your other machines, Pico counts them too. It wakes up on your laptop while the work runs on your desktop. There is nothing to set up.

- Keep T3 Code open. Pico reads the copy the app saves on this machine and never contacts the others.
- T3 does not record a lost connection. When a machine has running threads but no update for 30 minutes, Pico lists it as **Indisponible** and stops counting that work. Always-on servers get 2 hours, because they do not go to sleep like a laptop. Pico reads the kind of machine from T3, so there is nothing to choose. A single command that runs longer than the limit can look the same, until its next step. Pending requests stay visible until T3 clears them.
- Workflows on other machines are not included. Their titles stay hidden even with **Afficher les titres**.

<details>
<summary>See the activity panel with sample titles</summary>

<p><img src="docs/activity.png" width="336" alt="A sample activity panel showing a request, a waiting thread with two active subagents, and a completed task"></p>

**À toi** means T3 needs your input. **En cours** means work is running. **En attente** means a technical wait. **Nouveau** marks a result since your last visit. Use the arrow beside a thread to open it in T3 Code. Workflow decisions live in T3 Code’s Workflows view.

</details>

<details>
<summary>Coffee, lunch, tea and a little dance</summary>

<p><img src="docs/moments.gif" width="540" alt="Pico and Moka take a coffee break, eat a sandwich, sip tea, yawn and dance"></p>

Pico and Moka follow your local clock. Look for a nightcap after 10 pm and a dance after at least 25 minutes of continuous work. Requests take priority. The app respects Reduce Motion, and hiding the mascot stops its animation loop.

</details>

## Privacy and limits

- Every three seconds, Pico reads status metadata from `~/.t3/userdata/statev2.sqlite` in read-only mode. [The SQLite access rules](Sources/LocalStatus.swift) restrict the tables and columns it can read.
- For other machines, it reads the thread list that T3 Code's desktop app caches in its `t3code-v2/IndexedDB` folder. It never locks or changes these files. That list also contains titles and message excerpts. Pico loads the file in memory, [decodes only status fields](Sources/LinkedMachines.swift) and discards the rest.
- Titles are off by default. **Afficher les titres** temporarily enables thread and workflow titles. Closing the panel hides them again. Titles can contain sensitive information, so leave them hidden when sharing your screen.
- Option-click checks for requests again without reading titles. To open a thread, Pico passes the environment ID and thread ID to T3 Code. It never uses, shows or stores chat messages, prompt text or tool results.
- Pico makes no network requests and needs no API keys or screen recording access. Preferences store the mascot, position and last activity visit time. GNOME also remembers whether the mascot is hidden.

Pico relies on T3 Code’s internal database and cache layouts. If a T3 update changes the cache, Pico goes back to this machine only. After T3 closes, the last status may be stale or unavailable. Three dots mean Pico cannot read the local state. It retries automatically. A visible badge reflects the last successful read, and simultaneous changes can cancel out a completion animation.

## Develop

The macOS build and test commands are below. On Linux the Docker build runs the shared checks, exercises Cairo rendering and assembles the Debian package. To run these steps directly in the Swift build environment, use `./linux/build.sh`. The two platforms share the SQLite reader and artwork, with AppKit and Cairo providing the drawing operations.

```sh
./test.sh
./build.sh
.build/Pico.app/Contents/MacOS/Pico --status
```

The tests use temporary SQLite fixtures and offscreen AppKit views. The optional `--status` command reads your local activity and prints counts without titles. [Motion.swift](Sources/Motion.swift) defines the poses, [Gestures.swift](Sources/Gestures.swift) schedules the small interactions, and [PetArt.swift](Sources/PetArt.swift) draws both mascots.

This project is maintained independently of the T3 Code team. [Report an issue](https://github.com/florvhee/t3code-companion/issues) using sample data and hide private titles in screenshots.
