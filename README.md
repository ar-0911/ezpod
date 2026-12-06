# ezpod

ezpod turns a spare Android phone (built for a **Samsung Galaxy F41**, Android 12, Chrome) into a Stream Deck–style control pod for a Mac. The phone sits docked in landscape and shows a 892×412 dark UI. The Mac runs a small menu-bar agent that the phone talks to over USB.

```
┌──────────── phone (Chrome, PWA) ────────────┐        ┌──────────────── Mac ────────────────┐
│  Svelte UI  ── WebSocket ws://localhost:8765/ws ──▶  │  ezpod.app (menu bar)                │
│                (adb reverse tcp:8765 over USB)       │  HTTP + WS on 127.0.0.1:8765         │
└──────────────────────────────────────────────┘       │  CoreAudio · AppleScript · EventKit… │
                                                        └──────────────────────────────────────┘
```

* `agent/` — Swift package. `EzpodCore` (protocol, config, process filter, timer; unit-tested) and `EzpodAgent` (the macOS 14+ menu-bar app: Hummingbird 2 server, adb watcher, feature modules).
* `web/` — Vite + Svelte 5 + TypeScript UI, built into `ezpod.app/Contents/Resources/web`. Inter is bundled (no CDN).
* `scripts/build.sh` — builds both and packages `build/ezpod.app`.

## What's on the pod

| Tab | What it does |
| --- | --- |
| **Home** | Four cards: Spotify now playing (art, progress, prev, play/pause, next) · clock with weather and the next calendar event · 8 launchers · volume and brightness sliders with mic and Focus toggles |
| **Media** | Big Spotify player with scrubber, shuffle, repeat and like · audio output switch (MacBook Air ↔ WH-1000XM5) · YouTube in Dia (title, state, time, −10 s, play/pause, +10 s, fullscreen) |
| **Processes** | Your apps and background processes with CPU and memory, All/Apps/Background filter, sort menu. Each row has a quiet ×: tap it once to turn it into a red **Quit**, tap again to quit. Hold it to arm **Force quit** (the row turns red with Cancel / Force quit) |
| **System** | CPU, memory, battery, network with sparklines · one row each for Focus, Display (Night Shift, keep awake, lock) and Shortcuts, with **More** for the rest (display off, other Focus modes, every Shortcut on the Mac) |
| **Dev** | Your GitHub PRs with check status · start/stop local services and Docker containers · Focus / Timer / Stopwatch with a progress ring |

Plus two overlays:

* **Meeting** opens by itself when the Mac's camera or mic goes live: red edge glow, Mute / Camera off / Share screen / Leave (hold), a big ON AIR card, output switch and call volume. **Hide** tucks it away; the ON AIR pill in the top bar brings it back.
* **Ambient** after the Mac and the pod have both been idle (3 min by default): a huge thin clock, date, weather, next event, running timer and the current track. It drifts a few pixels every minute against burn-in. Touching the pod or using the Mac's keyboard/mouse wakes it.

## Build and install on the Mac

Requirements: macOS 14+, Xcode 16+ (Swift 6), Node 20+, and for the phone `adb` (`brew install android-platform-tools`). `gh` is optional (Dev tab PRs), `docker` optional.

```bash
scripts/build.sh --install
```

That builds the web UI and a release agent, packages `ezpod.app`, copies it to `/Applications` (or `~/Applications`) and starts it. A grid icon appears in the menu bar. The menu shows whether a pod is connected and which phone is on USB, and has **Open UI in Browser**, **Open Config…**, **Reload Config**, **Show Log**, **Grant Accessibility…**, **Launch at Login** and **Quit**.

The script signs the app with your first *Apple Development* certificate if you have one (override with `EZPOD_SIGN_IDENTITY`). A stable signature matters: macOS ties Accessibility and Automation grants to it, so an ad-hoc signed build loses them on every rebuild.

### Permissions to grant on the Mac

| Permission | Where | Needed for |
| --- | --- | --- |
| **Accessibility** | System Settings → Privacy & Security → Accessibility → enable **ezpod** (menu → *Grant Accessibility…* opens it) | Meeting buttons (they send each app's shortcuts), Spotify **Like** (⌥⇧B), YouTube keyboard fallback and fullscreen |
| **Automation** | Prompts the first time ezpod talks to each app; review under Privacy & Security → Automation | Spotify (player state and controls), Dia (YouTube tabs, Google Meet buttons), System Events |
| **Calendars** | Prompt on first launch; Privacy & Security → Calendars → ezpod → *Full Access* | Next event and countdown, meeting name in the overlay |
| **Dia: Allow JavaScript from Apple Events** | In Dia's developer menu/settings (same switch as Chrome's *View → Developer → Allow JavaScript from Apple Events*) | Exact YouTube state, position, play/pause and ±10 s without stealing focus, and clicking Meet's buttons. Without it, ezpod falls back to YouTube's keyboard shortcuts (k, j, l, f) and only shows the tab title |

Nothing else needs a permission. Brightness, Night Shift, volume, mic, stats, processes, on-air detection and adb work without prompts. Camera/mic on-air detection only reads whether a device is in use; it never opens the camera or records audio.

### Focus modes (one-time Shortcuts setup)

macOS has no public API to set a Focus, so ezpod runs Shortcuts with fixed names. In the Shortcuts app create:

| Shortcut name | Action |
| --- | --- |
| `ezpod Focus Do Not Disturb` | *Set Focus* → Do Not Disturb → **On** |
| `ezpod Focus Work` | *Set Focus* → Work → **On** |
| `ezpod Focus Personal` | *Set Focus* → Personal → **On** |
| `ezpod Focus Sleep` | *Set Focus* → Sleep → **On** |
| `ezpod Focus Off` | *Set Focus* → Do Not Disturb → **Off** (turning DND off ends any Focus) |

The pod shows "Shortcut missing" under a mode until its Shortcut exists. ezpod tracks the mode it last set; a Focus changed on the Mac itself isn't read back (reading it needs Full Disk Access, which ezpod doesn't ask for).

## Put it on the phone (Galaxy F41)

1. **Developer options**: Settings → About phone → Software information → tap **Build number** 7 times, enter your PIN.
2. **USB debugging**: Settings → Developer options → turn on **USB debugging**. While there, optionally turn on **Stay awake** (ezpod also runs `svc power stayon usb`).
3. Make sure ezpod is running on the Mac, then plug the phone in with a data cable. Accept **Allow USB debugging?** on the phone and tick **Always allow from this computer**.
4. Install the pod app (once, and after changes to `android/`):

   ```sh
   cd android && ./gradlew assembleDebug   # JDK 17+, Android SDK with platform 35
   adb install -r app/build/outputs/apk/debug/app-debug.apk
   ```

5. Within ~3 s ezpod sees the phone, runs `adb reverse tcp:8765 tcp:8765`, keeps the screen on while on USB power, and opens the pod app (Chrome at `http://localhost:8765` if the app isn't installed). The menu shows *USB: SM F415F*.

If the pod shows *Waiting for Mac*, check `adb devices` shows the phone as `device` (not `unauthorized`), and use the ezpod menu → the phone line, or unplug/replug. The pod reconnects by itself and reloads when the agent comes back; the dot in the top bar is green when connected.

### The pod app (android/)

A small Kotlin app, no dependencies: one fullscreen, landscape-locked WebView of `http://localhost:8765` with the system bars hidden and the screen kept on. While the agent is unreachable it shows **Waiting for Mac** and retries every few seconds. It starts after boot, and registers as a Home app so it can be the phone's launcher. It also feeds the phone's proximity and light sensors to the page as `ezpod:sensor` events.

**Keep it on screen** (pick one):

* **Pin it** (simplest): Settings → Biometrics and security → Other security settings → **Pin windows** → on. Open ezpod, tap Recents (|||), tap the ezpod icon above its card → **Pin this app**. To unpin, hold Back and Recents together.
* **Make it the Home app**: press Home, choose **ezpod** → **Always**. Home and boot then always land on ezpod. Undo in Settings → Apps → Choose default apps → Home app.
* **Kiosk (lock task)**: only on a phone with no accounts signed in. Run `adb shell dpm set-device-owner dev.ezpod.pod/.AdminReceiver` and ezpod locks itself in on launch. Undo with `adb shell dpm remove-active-admin dev.ezpod.pod/.AdminReceiver` (debug build).

For starting after a reboot when ezpod isn't the Home app, allow it to draw over other apps once: `adb shell appops set dev.ezpod.pod SYSTEM_ALERT_WINDOW allow`.

### Wake on approach

ezpod watches the Mac: any keyboard or mouse input wakes the pod and sets the phone's brightness to `pod.brightnessActive` over adb. After `pod.idleSeconds` without input on the Mac **and** no touch on the pod, it goes ambient and dims to `pod.brightnessIdle`. In the pod app, a hand near the phone (proximity sensor) also wakes it, and in a dark room (under 5 lux) the ambient clock fades further down.

## Configuration

`~/Library/Application Support/ezpod/config.json` is created with defaults on first launch. Every key is optional; missing keys keep their defaults. Edit it (menu → *Open Config…*), then *Reload Config* (launchers and Shortcuts refresh within 30 s; `port` and `wifi` need a restart).

```jsonc
{
  "port": 8765,
  "launchers": [                      // Home grid, first 8 shown
    { "id": "spotify", "label": "Spotify", "kind": "app", "target": "com.spotify.client", "color": "#1DB954" },
    { "id": "youtube", "label": "YouTube", "kind": "url", "target": "https://www.youtube.com", "app": "company.thebrowser.dia" },
    { "id": "shortcut", "label": "Shortcut", "kind": "shortcut", "target": "" },   // empty: pick from a list
    { "id": "add", "label": "Add", "kind": "add", "target": "" }
  ],
  "shortcuts": [ { "label": "Start my day", "shortcut": "Start my day", "icon": "sun" } ],   // System tab, 4 slots
  "focusModes": [ { "label": "Work", "shortcut": "ezpod Focus Work", "icon": "briefcase" } ],
  "focusOffShortcut": "ezpod Focus Off",
  "services": [                       // Dev tab switches; run with zsh -lc in their own process group
    { "id": "site", "name": "site dev server", "command": "npm run dev", "cwd": "~/code/site" }
  ],
  "docker": { "enabled": true, "containers": [] },          // [] = every container
  "weather": { "latitude": 12.9716, "longitude": 77.5946, "name": "Bengaluru", "units": "celsius" },
  "meetingApps": [                    // keyboard shortcuts sent for Mute / Camera / Share / Leave
    { "name": "Zoom", "bundleId": "us.zoom.xos", "mute": "cmd+shift+a", "camera": "cmd+shift+v", "share": "cmd+shift+s", "leave": "cmd+w" },
    { "name": "Google Meet", "bundleId": "", "urlContains": "meet.google.com", "mute": "cmd+d", "camera": "cmd+e", "share": "", "leave": "" }
  ],
  "github": { "author": "ar-0911", "repos": [], "refreshSeconds": 120 },
  "pod": { "launchChrome": true, "stayAwake": true, "brightnessActive": 160, "brightnessIdle": 10, "idleSeconds": 180,
           "serial": "" },                  // adb serial of the pod; empty = first phone on USB (network adb devices are ignored)
  "wifi": { "enabled": false, "token": "" },
  "browser": { "appName": "Dia", "bundleId": "company.thebrowser.dia" }
}
```

Launcher icons come from the Mac's own app icons. The weather location defaults to Bengaluru (the Mac's time zone is Asia/Kolkata); set your own coordinates. Logs: `~/Library/Logs/ezpod/agent.log`, and `service-<id>.log` for each service.

### Wi-Fi fallback (off by default)

USB stays the main link. With Wi-Fi on, the pod app falls back to the Mac over your home network whenever USB is down (say the phone is on a wall charger), and switches back as soon as the cable is plugged in again.

1. Menu → **Pair Phone over Wi-Fi…**. The first time, ezpod asks to turn Wi-Fi on, generates a pairing token, and restarts. It then listens on all interfaces and advertises `_ezpod._tcp` over Bonjour.
2. Pair the phone, either way:
   * plug it in over USB once: ezpod hands the pairing to the app automatically, or
   * scan the QR code in the pairing window with the phone's camera and open the link in ezpod.
3. That's it. If the Mac's IP changes, the app finds it again over Bonjour.

Over the LAN the socket and icons need the token. The pod app keeps the screen on and dims itself while ambient, so this also works without adb; only the adb brightness levels (`pod.brightnessActive` / `pod.brightnessIdle`) need USB. **Copy Wi-Fi Pod URL** still gives a `http://<mac>.local:8765/?token=…` link for a plain browser.

## Development

```bash
cd agent && swift build && swift test          # agent + unit tests
cd web && npm install && npm run build         # web UI → web/dist
agent/.build/debug/ezpod --open                # serves web/dist on :8765 and opens a browser
cd web && npm run dev                          # hot reload on :5173, proxies /ws to the agent
```

**Demo mode**: open `http://localhost:8765/?demo` (or the Vite dev server with `?demo`) for a fake Mac with sample data — useful for design work without the agent. Add `&tab=media|processes|system|dev`, `&overlay=meeting` or `&overlay=ambient`. Use a 892×412 viewport to match the F41.

Agent flags: `--port N`, `--web <dir>`, `--config <file>`, `--open`. `EZPOD_NO_PROMPTS=1` suppresses permission prompts (automated tests).

### Protocol

One WebSocket at `/ws`, JSON text frames:

```jsonc
// Mac → pod
{ "type": "hello", "protocol": 1, "version": "0.1.0", "host": "…", "now": 1765000000000 }
{ "type": "state", "topic": "audio", "data": { "volume": 0.37, "muted": false, … } }
{ "type": "result", "id": "7", "ok": false, "error": "Spotify is not running" }
// pod → Mac
{ "type": "action", "id": "7", "name": "spotify.playpause", "args": {} }
{ "type": "ping" }   // → { "type": "pong" }
```

On connect the pod gets `hello` and the latest value of every topic. Topics: `audio spotify processes stats battery display focus shortcuts launchers calendar weather browser dev.prs dev.services timer onair presence link agent`. Action names are registered in each module under `agent/Sources/EzpodAgent/Modules`.

## How each feature works, and its limits

* **Processes** — apps from `NSWorkspace` (helpers' CPU/memory summed into their app), background processes from `ps` with real paths via `proc_pidpath`. Only the current user's processes are listed; anything in `/System`, `/usr`, `/bin`, `/sbin`, `/Library/Apple`, plus loginwindow, Dock, Finder, WindowServer and ezpod itself are hidden and refused on quit. CPU is `ps`'s decaying average.
* **Spotify** — AppleScript. *Like* has no AppleScript command, so it sends Spotify's ⌥⇧B shortcut (briefly focusing Spotify, then returning focus). It toggles, and ezpod can't read whether a track is already liked, so the heart reflects what you pressed on the pod. *Up next* isn't exposed by the desktop app; the Media tab shows recently played tracks instead (the Spotify Web API could add the queue later).
* **Audio** — CoreAudio: output volume/mute, default output device, mic mute (hardware mute when the device has one, otherwise input volume to 0 and back). Headphone battery comes from IOKit's accessory power sources (the same data as `pmset -g accps` and Control Center), polled once a minute: the WH-1000XM5 reports its level there in 10 % steps, shown as "XM5 · 50%". `system_profiler` is a fallback for devices that only report there; with neither, no percentage is shown.
* **Stats** — `host_processor_info`, `vm_statistics64` (Activity Monitor's "Memory Used"), IOPowerSources, `getifaddrs` byte counters on `en*`. No temperature: Apple silicon only exposes it through private SMC sensors.
* **Display** — brightness of the built-in panel via the private DisplayServices framework (not available with the lid closed), Night Shift via the private CoreBrightness `CBBlueLightClient`, lock via `SACLockScreenImmediate` (falls back to ⌃⌘Q), display sleep via `pmset displaysleepnow`, keep awake via a `caffeinate -di -w <ezpod pid>` child.
* **YouTube in Dia** — Dia's AppleScript finds the first YouTube tab and runs JavaScript on its `<video>`. Fullscreen needs a real key press, so it always uses the `f` key. Works with Brave/Chrome too (`browser` in config). The open-source mediaremote-adapter wasn't needed because Dia is scriptable.
* **Calendar** — EventKit, refreshed every minute and on change; skips all-day, cancelled and declined events.
* **Weather** — Open-Meteo every 15 min, no key.
* **Dev** — `gh api graphql` with your local `gh` login (author `ar-0911`), every 2 min. Services are child processes in their own process group (stopping kills the whole tree; all are stopped when ezpod quits). Docker via the `docker` CLI when the daemon is running.
* **Timers** live in the agent so a reload doesn't lose them; a chime plays on the Mac when a countdown ends.
* **On air** — `kCMIODevicePropertyDeviceIsRunningSomewhere` (cameras) and `kAudioDevicePropertyDeviceIsRunningSomewhere` (mics). Any app using the mic counts, including dictation.
* **Meeting controls** — each app's own shortcuts sent with CGEvent (needs Accessibility): Zoom ⌘⇧A/⌘⇧V/⌘⇧S/⌘W(+Return), Teams ⌘⇧M/⌘⇧O/⌘⇧E/⌘⇧H, Slack huddles ⌘⇧Space…, Google Meet by clicking its buttons with JavaScript in Dia (⌘D/⌘E fallback). The apps don't report their own mute state, so the pod's Mute button shows what was last pressed.
