# ezpod

Turn a spare Android phone into a Stream Deck–style control pod for your Mac. The phone sits docked in landscape next to your keyboard, always on. It shows what's playing, the time and your next meeting, your apps, and volume and brightness sliders. It also has a process list with Quit, system stats, Focus modes, Shortcuts, your GitHub pull requests and a focus timer. When a call starts it turns into a big mute/camera/leave panel, and when you step away it fades to a dim clock. A small menu-bar app on the Mac does the work. The phone talks to it over USB, or over Wi-Fi if you want.

![ezpod Home on the phone](docs/screens/after-home.png)

- [Features](#features)
- [Design](#design)
- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Build and run](#build-and-run)
- [Permissions on the Mac](#permissions-on-the-mac)
- [Configuration](#configuration)
- [Wi-Fi mode](#wi-fi-mode)
- [Demo mode and development](#demo-mode-and-development)
- [Troubleshooting](#troubleshooting)
- [Known limitations](#known-limitations)
- [Contributing and license](#contributing-and-license)

## Features

The UI is built for a 6.4" phone in landscape (892 × 412 CSS px): dark, true black, macOS-style widgets, large touch targets.

**Home**
- Spotify now playing: art, title, artist, progress, previous / play-pause / next
- Clock with date, weather and the next calendar event with a countdown
- Eight app launchers (Mac apps, URLs or Shortcuts)
- Volume and brightness sliders, mic mute and Focus toggles

**Media**
- Big Spotify player with a scrubber, shuffle, repeat and like
- Audio output switch (built-in speakers ↔ headphones, with the headphones' battery level when macOS reports it)
- YouTube in your browser: title, position, −10 s, play/pause, +10 s, fullscreen

**Processes**
- Your apps and background processes with CPU and memory; All / Apps / Background filter and a sort menu
- A quiet × on each row: tap once to arm **Quit**, tap again to quit; hold for **Force quit**. System processes and ezpod itself are never listed.

**System**
- CPU, memory, battery and network with sparklines
- One row each for Focus modes, Display (Night Shift, keep awake, lock) and pinned Shortcuts, with **More** for the rest (display off, every Shortcut on the Mac)

**Dev**
- Your open GitHub pull requests with check status (via `gh`)
- Switches to start and stop local dev servers and Docker containers
- Focus / Timer / Stopwatch with a progress ring

**Overlays**
- **Meeting** opens by itself when the camera or mic goes live: Mute, Camera off, Share screen, hold-to-Leave, a big ON AIR card, output switch and call volume. Works with Zoom, Teams, Slack huddles and Google Meet.
- **Ambient** after the Mac and the pod have been idle (3 min by default): a large thin clock, date, weather, next event, running timer and the current track. It drifts a few pixels every minute against burn-in and wakes on touch, on Mac input, or when a hand comes near the phone.

## Design

The screens were designed first as a set of mockups, then built and later decluttered on the real phone. The original designs (with their standalone HTML sources) are in [docs/design](docs/design/README.md). Screenshots of the shipping app on a Galaxy F41 are in [docs/screens](docs/screens).

| | Original design | The app on the phone |
| --- | --- | --- |
| Home | ![](docs/design/home.png) | ![](docs/screens/after-home.png) |
| Media | ![](docs/design/media.png) | ![](docs/screens/after-media.png) |
| Processes | ![](docs/design/processes.png) | ![](docs/screens/after-processes.png) |
| System | ![](docs/design/system.png) | ![](docs/screens/after-system.png) |
| Dev | ![](docs/design/dev.png) | ![](docs/screens/after-dev.png) |
| Meeting | ![](docs/design/meeting.png) | |
| Ambient | ![](docs/design/ambient.png) | |

Design language: true black background, cards `#1C1C1E` with a 22 px radius, one accent (macOS blue `#0A84FF`), red only for quit, leave and on-air, Inter as a stand-in for SF Pro with tabular numbers, and touch targets of 44 px or more.

## How it works

```
 Android phone                                    Mac
┌──────────────────────────────┐            ┌─────────────────────────────────────────┐
│ ezpod pod app (Kotlin)       │            │ ezpod.app (Swift, menu bar)             │
│  fullscreen WebView          │   USB      │  Hummingbird HTTP + WebSocket :8765     │
│  ├─ Svelte UI  ──── ws ──────┼─ adb ──────┼▶ /ws  state topics ⇄ actions           │
│  ├─ proximity / light        │  reverse   │  serves the web UI                      │
│  └─ screen on, dims itself   │            │  modules: CoreAudio, AppleScript,       │
│                              │   Wi-Fi    │   EventKit, IOKit, CGEvent, gh, docker  │
│        (fallback) ───────────┼─ token ────┼▶ LAN listener + Bonjour (optional)      │
└──────────────────────────────┘            │  adb watcher: reverse, stay-on, launch  │
                                            └─────────────────────────────────────────┘
```

- **`agent/`**: a Swift package. `EzpodCore` holds the protocol, config, process filter, pairing and timer logic, and is unit-tested. `EzpodAgent` is the macOS 14+ menu-bar app: a [Hummingbird 2](https://github.com/hummingbird-project/hummingbird) server and one module per feature. It also runs an adb watcher, which runs `adb reverse tcp:8765 tcp:8765` when a phone is plugged in and opens the pod app.
- **`web/`**: the UI, built with Vite, Svelte 5 and TypeScript. The agent serves it, so a UI change never needs a new phone build. Inter is bundled (no CDN).
- **`android/`**: the pod app. It's a small Kotlin app with no dependencies: one fullscreen, landscape-locked WebView that keeps the screen on, starts at boot and can be the phone's Home app. It loads `http://localhost:8765` over USB. If USB is down and the phone is paired, it falls back to the Mac over Wi-Fi, and it switches back when the cable returns. It also passes the proximity and light sensors to the page.
- **Protocol**: one WebSocket, JSON frames. The Mac pushes `{type:"state", topic, data}`, the pod sends `{type:"action", id, name, args}`, and the Mac answers with `{type:"result", id, ok, error}`. On connect the pod gets the latest value of every topic.

## Requirements

**Mac**
- macOS 14 (Sonoma) or later; built and tested on an Apple-silicon MacBook Air
- Xcode 16+ or the Swift 6 toolchain (`xcode-select --install` is enough to build)
- Node.js 20+
- `adb`: `brew install android-platform-tools`
- Optional: `gh` (GitHub CLI, logged in) for the Dev tab's pull requests, and Docker for container switches
- Optional: Spotify, and a Chromium browser (Dia, Chrome, Brave) for the YouTube controls

**Phone**
- Android 12 or later (minSdk 31), ideally one you can leave docked and charging. Built on a Samsung Galaxy F41 (2340 × 1080).
- A USB data cable

**To build the phone app**
- JDK 17+ (Temurin, or the JDK bundled with Android Studio)
- Android SDK with platform 35 and build-tools (Android Studio installs these; or `sdkmanager "platforms;android-35" "build-tools;35.0.0"`)

## Build and run

### 1. The Mac app

```bash
git clone https://github.com/ar-0911/ezpod.git
cd ezpod
scripts/build.sh --install
```

This builds the web UI and a release agent and packages `build/ezpod.app`. It then copies the app to `/Applications` (or `~/Applications`) and starts it. A grid icon appears in the menu bar. The menu shows whether a pod is connected and which phone is on USB. It also has **Pair Phone over Wi-Fi…**, **Open UI in Browser**, **Open Config…**, **Reload Config**, **Show Log**, **Grant Accessibility…**, **Launch at Login** and **Quit**.

**Signing.** macOS ties Accessibility and Automation grants to the app's code signature, so give it a stable one. `build.sh` uses `$EZPOD_SIGN_IDENTITY` if set, else your first *Apple Development* certificate, else an ad-hoc signature. With an ad-hoc signature you have to re-grant permissions after every rebuild. A free Apple ID in Xcode (Settings → Accounts → Manage Certificates → +) gives you an Apple Development certificate. To pick a specific one:

```bash
security find-identity -v -p codesigning           # list your identities
EZPOD_SIGN_IDENTITY="Apple Development: you@example.com (TEAMID)" scripts/build.sh --install
```

Turn on **Launch at Login** from the menu so the pod comes back after a restart.

### 2. Get the phone ready

1. **Developer options**: Settings → About phone → Software information → tap **Build number** 7 times (the path varies by brand).
2. **USB debugging**: Settings → Developer options → **USB debugging** on. Optionally turn on **Stay awake** as well (ezpod also keeps the screen on while charging).
3. Plug the phone into the Mac. Accept **Allow USB debugging?** on the phone and tick **Always allow from this computer**.
4. Check that it shows up as `device`:

   ```bash
   adb devices
   ```

### 3. The phone app

```bash
cd android
./gradlew assembleDebug                       # needs JAVA_HOME (JDK 17+) and the Android SDK
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

If Gradle can't find the SDK, create `android/local.properties` with `sdk.dir=/path/to/Android/sdk`. On a Mac with Android Studio, that's `~/Library/Android/sdk`.

Within about 3 seconds ezpod sees the phone. It reverse-forwards port 8765, keeps the screen on while on USB power and opens the pod app. If the app isn't installed, it opens Chrome at `http://localhost:8765` instead.

If more than one Android device is attached over adb, set `pod.serial` in the config to your phone's serial (from `adb devices`). Devices connected over network adb, such as a TV, are never picked automatically.

### 4. Keep ezpod on screen

Pick one:

- **Make it the Home app** (recommended for a dedicated phone): press Home, choose **ezpod** → **Always**. Home and boot then always land on ezpod. To undo, go to Settings → Apps → Default apps → Home app.
- **Pin it**: turn on screen pinning (Samsung: Settings → Security → Other security settings → **Pin windows**; stock Android: Settings → Security → **App pinning**). Then open ezpod, open Recents, tap the ezpod icon on its card → **Pin**.
- **Kiosk (lock task)**: only on a phone with no accounts signed in. Run `adb shell dpm set-device-owner dev.ezpod.pod/.AdminReceiver`, and ezpod locks itself in on launch.

If ezpod isn't your Home app, also let it start itself after a reboot:

```bash
adb shell appops set dev.ezpod.pod SYSTEM_ALERT_WINDOW allow
```

### 5. Optional: Focus modes

macOS has no public API to set a Focus, so ezpod runs Shortcuts with fixed names. Create these in the Shortcuts app:

| Shortcut name | Action |
| --- | --- |
| `ezpod Focus Do Not Disturb` | *Set Focus* → Do Not Disturb → On |
| `ezpod Focus Work` | *Set Focus* → Work → On |
| `ezpod Focus Personal` | *Set Focus* → Personal → On |
| `ezpod Focus Sleep` | *Set Focus* → Sleep → On |
| `ezpod Focus Off` | *Set Focus* → Do Not Disturb → Off |

## Permissions on the Mac

| Permission | Where | Needed for |
| --- | --- | --- |
| **Accessibility** | System Settings → Privacy & Security → Accessibility → **ezpod** (menu → *Grant Accessibility…*) | Meeting buttons (they send each app's shortcuts), Spotify **Like**, YouTube keyboard fallback and fullscreen |
| **Automation** | Asked the first time ezpod talks to each app; review under Privacy & Security → Automation | Spotify, your browser (YouTube tabs, Google Meet buttons), System Events |
| **Calendars** | Asked on first launch; Privacy & Security → Calendars → ezpod → *Full Access* | Next event and countdown, meeting name in the overlay |
| **Local Network** | Asked when Wi-Fi mode is turned on | The Wi-Fi fallback |
| **Browser: Allow JavaScript from Apple Events** | Chrome/Brave: *View → Developer → Allow JavaScript from Apple Events*; Dia: the same switch in its developer settings | Exact YouTube state and ±10 s without stealing focus, and clicking Meet's buttons. Without it ezpod falls back to YouTube's keyboard shortcuts. |

Nothing else needs a permission. On-air detection only reads whether a camera or mic is in use; it never opens the camera or records audio.

## Configuration

`~/Library/Application Support/ezpod/config.json` is created with defaults on first launch. Every key is optional at any depth: missing keys keep their defaults. Edit it with menu → *Open Config…*, then choose *Reload Config*. `port` and `wifi` changes need a restart.

```jsonc
{
  "port": 8765,
  "launchers": [                      // Home grid, first 8 shown
    { "id": "spotify", "label": "Spotify", "kind": "app", "target": "com.spotify.client", "color": "#1DB954" },
    { "id": "youtube", "label": "YouTube", "kind": "url", "target": "https://www.youtube.com", "app": "com.google.Chrome" },
    { "id": "shortcut", "label": "Shortcut", "kind": "shortcut", "target": "" },   // empty target: pick from a list
    { "id": "add", "label": "Add", "kind": "add", "target": "" }
  ],
  "shortcuts": [ { "label": "Start my day", "shortcut": "Start my day", "icon": "sun" } ],   // pinned on the System tab
  "focusModes": [ { "label": "Work", "shortcut": "ezpod Focus Work", "icon": "briefcase" } ],
  "focusOffShortcut": "ezpod Focus Off",
  "services": [                       // Dev tab switches; each runs with zsh -lc in its own process group
    { "id": "site", "name": "site dev server", "command": "npm run dev", "cwd": "~/code/site" }
  ],
  "docker": { "enabled": true, "containers": [] },          // [] = every container
  "weather": { "latitude": 51.5072, "longitude": -0.1276, "name": "London", "units": "celsius" },
  "meetingApps": [                    // shortcuts sent for Mute / Camera / Share / Leave
    { "name": "Zoom", "bundleId": "us.zoom.xos", "mute": "cmd+shift+a", "camera": "cmd+shift+v", "share": "cmd+shift+s", "leave": "cmd+w" }
  ],
  "github": { "author": "@me", "repos": [], "refreshSeconds": 120 },   // "@me" = whoever gh is logged in as
  "pod": {
    "launchChrome": true,             // open the pod app (or Chrome) when the phone connects
    "stayAwake": true,                // svc power stayon usb
    "brightnessActive": 160,          // 0–255, set over adb when you use the Mac
    "brightnessIdle": 10,             // 0–255, when ambient
    "idleSeconds": 180,
    "serial": ""                      // adb serial of the pod; empty = first phone on USB
  },
  "wifi": { "enabled": false, "token": "" },               // see Wi-Fi mode; the token is generated for you
  "browser": { "appName": "Google Chrome", "bundleId": "com.google.Chrome" }   // for YouTube and Meet
}
```

Set your own weather coordinates (the built-in default is Bengaluru). Launcher icons come from the Mac's own app icons. Logs are in `~/Library/Logs/ezpod/agent.log`, plus `service-<id>.log` for each service.

## Wi-Fi mode

USB stays the main link, and Wi-Fi is off by default. With it on, the pod app falls back to the Mac over your home network whenever USB is down (say the phone is on a wall charger), and switches back within a few seconds once the cable is plugged in again.

1. Menu → **Pair Phone over Wi-Fi…**. The first time, ezpod asks to turn Wi-Fi on, generates a pairing token and restarts. It then also listens on your network and advertises `_ezpod._tcp` over Bonjour. Allow the Local Network prompt.
2. Pair the phone, either way:
   - plug it in over USB once: ezpod hands the pairing to the app automatically, or
   - scan the QR code in the pairing window with the phone's camera and open the link in ezpod.

Over the network, the WebSocket and icons need the token. If the Mac's IP changes, the app finds it again over Bonjour. The pod app keeps its screen on and dims itself while ambient, so this works without adb. Only the adb brightness levels need USB. **Copy Wi-Fi Pod URL** gives a `http://<mac>.local:8765/?token=…` link for use in a plain browser.

## Demo mode and development

**Demo mode** runs the UI against a fake Mac with sample data, so you can work on the design without the agent or a phone. Open `http://localhost:8765/?demo`, or the Vite dev server with `?demo`. Add `&tab=media|processes|system|dev`, `&overlay=meeting` or `&overlay=ambient`, and use an 892 × 412 viewport.

```bash
cd agent && swift build && swift test           # agent and unit tests
cd web && npm install && npm run build          # web UI → web/dist
cd web && npm run check                         # svelte-check
cd agent && swift run ezpod --open              # serves web/dist on :8765 and opens a browser
cd web && npm run dev                           # hot reload on :5173, proxies /ws to the agent
```

Agent flags: `--port N`, `--web <dir>`, `--config <file>`, `--open`, `--pair`. `EZPOD_NO_PROMPTS=1` skips permission prompts (for automated runs).

Protocol topics: `audio spotify processes stats battery display focus shortcuts launchers calendar weather browser dev.prs dev.services timer onair presence link agent`. Action names are registered in each module under `agent/Sources/EzpodAgent/Modules`.

## Troubleshooting

- **The phone says "Waiting for Mac".** Check that ezpod is running (menu-bar icon), that `adb devices` lists the phone as `device` (not `unauthorized`), and that the cable carries data. Unplugging and replugging re-runs the setup. The app retries by itself.
- **`adb devices` shows `unauthorized`.** Unlock the phone and accept the USB debugging prompt. If it never appears, revoke the USB debugging authorisations in Developer options and replug.
- **The Mac app picks the wrong device** (for example a TV on network adb). Set `pod.serial` to the phone's serial.
- **Meeting buttons, Spotify Like or YouTube fullscreen do nothing.** Grant Accessibility. If you rebuilt with an ad-hoc signature, remove ezpod from the Accessibility list and add it again, then set a stable signing identity.
- **No calendar events.** Give ezpod Full Access under Privacy & Security → Calendars.
- **Focus shows nothing happening.** Create the `ezpod Focus …` Shortcuts (step 5).
- **Brightness slider is greyed out.** The built-in display's brightness can't be read with the lid closed or on external displays only.
- **Port 8765 is in use.** Set another `port` in the config and restart. The adb reverse follows it.
- **Gradle can't find the SDK or Java.** Set `JAVA_HOME` to a JDK 17+ and add `sdk.dir` to `android/local.properties`.
- Logs: menu → **Show Log**, or `adb logcat -s ezpod` on the phone side.

## Known limitations

- Mac only (macOS 14+), and the phone app is Android only.
- Some controls use private macOS frameworks (built-in display brightness, Night Shift, lock screen). They work on current macOS but could break in a future release.
- Spotify's desktop app doesn't expose the queue or whether a track is liked, so the heart shows what you pressed on the pod.
- Meeting apps don't report their own mute state; the Mute button shows what was last pressed. Any app using the mic (dictation included) counts as on air.
- A Focus changed on the Mac itself isn't read back (that would need Full Disk Access).
- Headphone battery appears only when macOS reports it (e.g. Sony WH-1000XM5, AirPods), in the steps the headphones report.
- No CPU temperature: Apple silicon only exposes it through private sensors.
- Over Wi-Fi the Mac can't set the phone's system brightness; the app dims its own window instead.

## Contributing and license

Issues and pull requests are welcome. Run `swift test` in `agent/` and `npm run check && npm run build` in `web/` before opening a PR, and keep new UI within the design language above.

There's no license yet. Until one is added, all rights are reserved by the author.
