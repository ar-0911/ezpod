import type { Topics } from './types'

/** Demo mode (`?demo`): a fake Mac so the UI can be previewed and tested without the agent.
 *  `?demo&overlay=meeting` starts a call; `?demo&overlay=ambient` starts idle; `&tab=media` picks a tab. */

const art = (a: string, b: string) =>
  'data:image/svg+xml,' + encodeURIComponent(
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 300 300"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs><rect width="300" height="300" fill="url(#g)"/><circle cx="210" cy="95" r="58" fill="rgba(255,255,255,.18)"/><path d="M0 230 Q90 170 170 220 T300 200 V300 H0Z" fill="rgba(0,0,0,.28)"/></svg>`)

function hist(n: number, base: number, amp: number) {
  return Array.from({ length: n }, (_, i) => Math.max(0, base + Math.sin(i / 4) * amp + (Math.random() - 0.5) * amp))
}

export function startDemo(store: { topics: Topics; now: number; tab: string; lastTouch: number }, params: URLSearchParams) {
  const now = Date.now()
  const t = store.topics
  t.agent = { version: 'demo', accessibility: 'granted' }
  t.link = { adb: true, device: 'SM F415F', serial: 'demo', deviceState: 'device', wifiEnabled: false, clients: 1 }
  t.battery = { present: true, percent: 82, charging: false, pluggedIn: true, minutesLeft: null }
  t.audio = {
    volume: 0.56, muted: false, mic: { muted: false, available: true, name: 'MacBook Air Microphone', live: false },
    outputs: [{ id: 75, name: 'MacBook Air Speakers', kind: 'laptop' }, { id: 99, name: 'WH-1000XM5', kind: 'headphones', battery: null }],
    output: 99, outputName: 'WH-1000XM5',
  }
  t.spotify = {
    running: true, state: 'playing', title: 'Midnight Signals', artist: 'Lumen Drive', album: 'Night Transit',
    art: art('#5E5CE6', '#FF9F0A'), duration: 214, position: 71, positionAt: now, shuffle: true, repeating: false,
    liked: true, id: 'demo:1',
    history: [
      { title: 'Low Orbit', artist: 'Sea of Glass', art: art('#30D158', '#0A84FF') },
      { title: 'Paper Lanterns', artist: 'Kite Season', art: art('#FF453A', '#FF9F0A') },
    ],
  }
  const icon = (c: string) => 'data:image/svg+xml,' + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect x="4" y="4" width="56" height="56" rx="14" fill="${c}"/></svg>`)
  const apps = [
    ['Dia', 18.2, 2.1e9, '#5E5CE6'], ['Spotify', 6.4, 6.2e8, '#1DB954'], ['Slack', 3.1, 7.4e8, '#E01E5A'],
    ['Ghostty', 1.2, 2.2e8, '#3A3A3C'], ['WhatsApp', 0.6, 3.1e8, '#30D158'], ['Obsidian', 0.3, 4.4e8, '#7C3AED'],
  ] as const
  t.processes = {
    apps: apps.map(([name, cpu, mem, c], i) => ({ pid: 500 + i, name, kind: 'App', icon: icon(c), cpu, mem })),
    background: [
      { pid: 901, name: 'node', kind: 'Background', cpu: 12.4, mem: 3.4e8, path: '/opt/homebrew/bin/node' },
      { pid: 902, name: 'esbuild', kind: 'Background', cpu: 2.2, mem: 6.1e7, path: '/Users/me/code/site/node_modules/.bin/esbuild' },
      { pid: 903, name: 'python3', kind: 'Background', cpu: 0.4, mem: 4.2e7, path: '/opt/homebrew/bin/python3' },
    ],
    top: [],
  }
  const refreshTop = () => {
    const p = t.processes!
    p.top = [...p.apps, ...p.background].sort((a, b) => b.cpu - a.cpu).slice(0, 3)
  }
  refreshTop()
  t.stats = {
    cpu: 23, cpuHistory: hist(60, 22, 10), memUsed: 11.4e9, memTotal: 17179869184, memHistory: hist(60, 68, 2),
    netDown: 1.3e6, netUp: 2.1e5, downHistory: hist(60, 9e5, 6e5), upHistory: hist(60, 1.5e5, 1e5), cores: 10,
  }
  t.display = { brightness: 0.62, nightShift: false, keepAwake: false }
  t.focus = {
    modes: [
      { label: 'Do Not Disturb', icon: 'moon', available: true }, { label: 'Work', icon: 'briefcase', available: true },
      { label: 'Personal', icon: 'person', available: true }, { label: 'Sleep', icon: 'bed', available: true },
    ], current: null, offAvailable: true,
  }
  t.shortcuts = {
    all: ['Start my day', 'Clean Downloads', 'Resize Window', 'Log water', 'Open project'],
    pinned: [
      { label: 'Start my day', shortcut: 'Start my day', icon: 'sun', available: true },
      { label: 'Clean Downloads', shortcut: 'Clean Downloads', icon: 'bolt', available: true },
      { label: 'Resize Window', shortcut: 'Resize Window', icon: 'maximize', available: true },
      { label: 'Log water', shortcut: 'Log water', icon: 'bolt', available: true },
    ],
  }
  t.launchers = [
    { id: 'spotify', label: 'Spotify', kind: 'app', target: '', color: '#1DB954', installed: true },
    { id: 'youtube', label: 'YouTube', kind: 'url', target: '', color: '#FF0033', installed: true },
    { id: 'dia', label: 'Dia', kind: 'app', target: '', color: '#5E5CE6', installed: true },
    { id: 'terminal', label: 'Terminal', kind: 'app', target: '', color: '#3A3A3C', installed: true },
    { id: 'vscode', label: 'VS Code', kind: 'app', target: '', color: '#0A84FF', installed: true },
    { id: 'shortcut', label: 'Shortcut', kind: 'shortcut', target: '', color: '#FF9F0A', installed: true },
    { id: 'whatsapp', label: 'WhatsApp', kind: 'app', target: '', color: '#30D158', installed: true },
    { id: 'add', label: 'Add', kind: 'add', target: '', installed: true },
  ]
  t.calendar = {
    access: 'granted', current: null,
    next: { title: 'Design review', start: now + 23 * 60000, end: now + 53 * 60000, color: '#0A84FF', joinUrl: 'https://meet.google.com/abc-defg-hij' },
  }
  t.weather = { temp: 27, high: 29, low: 19, code: 2, condition: 'Partly cloudy', icon: 'cloud-sun', isDay: true, location: 'Bengaluru', units: 'celsius', updatedAt: now }
  t.browser = { app: 'Dia', running: true, jsAllowed: true, tab: { title: 'How a Stream Deck works — teardown', playing: false, position: 312, duration: 1104, positionAt: now, url: 'https://www.youtube.com/watch?v=demo' } }
  t['dev.prs'] = {
    updatedAt: now, items: [
      { repo: 'ar-0911/ezpod', number: 4, title: 'Meeting overlay with hold-to-leave', status: 'running', url: '#', updatedAt: new Date(now - 6e5).toISOString(), draft: false, additions: 312, deletions: 40 },
      { repo: 'ar-0911/saswatch', number: 2, title: 'iPhone pairing, notifications, calls, media', status: 'passing', url: '#', updatedAt: new Date(now - 3.6e6 * 5).toISOString(), draft: false, review: 'APPROVED', additions: 10274, deletions: 123 },
      { repo: 'ar-0911/ezpod', number: 3, title: 'Processes table: sort menu', status: 'failed', url: '#', updatedAt: new Date(now - 3.6e6 * 26).toISOString(), draft: false, additions: 88, deletions: 12 },
      { repo: 'ar-0911/saswatch', number: 1, title: 'Watch icon and playlist status', status: 'merged', url: '#', updatedAt: new Date(now - 3.6e6 * 50).toISOString(), draft: false, additions: 54, deletions: 28 },
    ],
  }
  t['dev.services'] = {
    docker: 'ok', items: [
      { id: 'web', name: 'site dev server', kind: 'command', running: true, detail: 'npm run dev' },
      { id: 'api', name: 'api worker', kind: 'command', running: false, detail: 'make worker' },
      { id: 'docker:postgres', name: 'postgres', kind: 'docker', running: true, detail: 'postgres:16 · Up 3 hours' },
      { id: 'docker:redis', name: 'redis', kind: 'docker', running: false, detail: 'redis:7 · Exited (0)' },
    ],
  }
  t.timer = { mode: 'focus', running: true, duration: 1500, elapsed: 1500 - 1122, at: now }
  t.onair = { active: false, camera: false, mic: false, supports: { mute: true, camera: true, share: true, leave: true }, micMuted: false }
  t.presence = { active: true, idleSeconds: 0, ambientAfter: 180, lastActive: now }

  const overlay = params.get('overlay')
  const tab = params.get('tab')
  if (tab) store.tab = tab
  const meeting = () => Object.assign(t.onair!, { active: true, camera: true, mic: true, since: Date.now() - 754000, app: 'Google Meet', title: 'Design review' })
  if (overlay === 'meeting') meeting()
  if (overlay === 'ambient') { t.presence!.active = false; store.lastTouch = 0 }

  // Keep it alive: stats tick, track advances.
  setInterval(() => {
    const s = t.stats!
    const next = Math.max(3, Math.min(95, s.cpu + (Math.random() - 0.5) * 8))
    s.cpu = Math.round(next * 10) / 10
    s.cpuHistory = [...s.cpuHistory.slice(1), s.cpu]
    s.netDown = Math.max(0, s.netDown + (Math.random() - 0.5) * 4e5)
    s.downHistory = [...s.downHistory.slice(1), s.netDown]
    s.upHistory = [...s.upHistory.slice(1), s.netUp]
    s.memHistory = [...s.memHistory.slice(1), (s.memUsed / s.memTotal) * 100]
  }, 1000)

  const sp = t.spotify!
  const pos = () => sp.position + (sp.state === 'playing' ? (Date.now() - sp.positionAt) / 1000 : 0)
  const tm = t.timer!
  const elapsed = () => tm.elapsed + (tm.running ? (Date.now() - tm.at) / 1000 : 0)

  return (name: string, a: Record<string, any>): unknown => {
    const n = Date.now()
    switch (name) {
      case 'audio.setVolume': t.audio!.volume = a.value; t.audio!.muted = false; break
      case 'audio.toggleMute': t.audio!.muted = !t.audio!.muted; break
      case 'audio.toggleMic': t.audio!.mic.muted = a.muted ?? !t.audio!.mic.muted; t.onair!.micMuted = t.audio!.mic.muted; break
      case 'audio.setOutput': t.audio!.output = a.id; t.audio!.outputName = t.audio!.outputs.find((o) => o.id === a.id)?.name; break
      case 'spotify.playpause': sp.position = pos(); sp.positionAt = n; sp.state = sp.state === 'playing' ? 'paused' : 'playing'; break
      case 'spotify.next': case 'spotify.previous': sp.position = 0; sp.positionAt = n; break
      case 'spotify.seek': sp.position = a.position; sp.positionAt = n; break
      case 'spotify.shuffle': sp.shuffle = !sp.shuffle; break
      case 'spotify.repeat': sp.repeating = !sp.repeating; break
      case 'spotify.like': sp.liked = !sp.liked; break
      case 'display.setBrightness': t.display!.brightness = a.value; break
      case 'display.nightShift': t.display!.nightShift = !t.display!.nightShift; break
      case 'display.keepAwake': t.display!.keepAwake = !t.display!.keepAwake; break
      case 'focus.set': t.focus!.current = a.mode ?? null; break
      case 'timer.toggle': tm.elapsed = elapsed(); tm.at = n; tm.running = !tm.running; break
      case 'timer.start': tm.elapsed = elapsed(); tm.at = n; tm.running = true; break
      case 'timer.pause': tm.elapsed = elapsed(); tm.at = n; tm.running = false; break
      case 'timer.reset': tm.elapsed = 0; tm.at = n; tm.running = false; break
      case 'timer.mode': tm.mode = a.mode; tm.duration = a.mode === 'focus' ? 1500 : a.mode === 'timer' ? 300 : 0; tm.elapsed = 0; tm.running = false; tm.at = n; break
      case 'timer.set': tm.duration = a.seconds; tm.elapsed = 0; tm.running = false; tm.at = n; if (tm.mode === 'stopwatch') tm.mode = 'timer'; break
      case 'service.toggle': { const s = t['dev.services']!.items.find((x) => x.id === a.id); if (s) s.running = !s.running; break }
      case 'process.quit': case 'process.forceQuit': {
        const p = t.processes!
        p.apps = p.apps.filter((x) => x.pid !== a.pid); p.background = p.background.filter((x) => x.pid !== a.pid); refreshTop(); break
      }
      case 'browser.media': {
        const tab = t.browser!.tab!
        const cur = (tab.position ?? 0) + (tab.playing ? (n - tab.positionAt) / 1000 : 0)
        if (a.cmd === 'playpause') { tab.position = cur; tab.positionAt = n; tab.playing = !tab.playing }
        if (a.cmd === 'back10') { tab.position = Math.max(0, cur - 10); tab.positionAt = n }
        if (a.cmd === 'fwd10') { tab.position = cur + 10; tab.positionAt = n }
        break
      }
      case 'meeting.mute': t.onair!.micMuted = !t.onair!.micMuted; break
      case 'meeting.camera': t.onair!.camera = !t.onair!.camera; break
      case 'meeting.leave': Object.assign(t.onair!, { active: false, camera: false, mic: false, since: null }); break
      case 'demo.meeting': meeting(); break
      default: break
    }
    return null
  }
}
