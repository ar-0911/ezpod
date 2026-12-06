// Shapes of the state topics the Mac agent pushes. Keep in sync with agent/Sources/EzpodAgent/Modules.

export interface Output { id: number; name: string; kind: 'laptop' | 'headphones' | 'display' | 'speaker' | 'airplay'; battery?: number | null }
export interface Audio {
  volume: number; muted: boolean
  mic: { muted: boolean; available: boolean; name?: string; live: boolean }
  outputs: Output[]; output?: number; outputName?: string
}
export interface SpotifyTrack { title: string; artist: string; art?: string }
export interface Spotify {
  running: boolean; state: 'playing' | 'paused' | 'stopped' | string
  title: string; artist: string; album: string; art?: string
  duration: number; position: number; positionAt: number
  shuffle: boolean; repeating: boolean; liked?: boolean | null; id: string; history: SpotifyTrack[]
}
export interface Proc { pid: number; name: string; kind: string; bundleId?: string; icon?: string; cpu: number; mem: number; path?: string }
export interface Processes { apps: Proc[]; background: Proc[]; top: Proc[] }
export interface Stats {
  cpu: number; cpuHistory: number[]; memUsed: number; memTotal: number; memHistory: number[]
  netDown: number; netUp: number; downHistory: number[]; upHistory: number[]; cores: number
}
export interface Battery { present: boolean; percent: number; charging: boolean; pluggedIn: boolean; minutesLeft?: number | null }
export interface Display { brightness?: number | null; nightShift?: boolean | null; keepAwake: boolean }
export interface Focus { modes: { label: string; icon?: string; available: boolean }[]; current?: string | null; offAvailable: boolean }
export interface Shortcuts { all: string[]; pinned: { label: string; shortcut: string; icon?: string; available: boolean }[] }
export interface Launcher { id: string; label: string; kind: 'app' | 'url' | 'shortcut' | 'add'; target: string; color?: string; icon?: string; installed: boolean }
export interface CalEvent { title: string; start: number; end: number; location?: string; color?: string; joinUrl?: string }
export interface Calendar { access: string; next?: CalEvent | null; current?: CalEvent | null }
export interface Weather { temp: number; high: number; low: number; code: number; condition: string; icon: string; isDay: boolean; location: string; units: string; updatedAt: number }
export interface Browser {
  app: string; running: boolean; jsAllowed?: boolean | null
  tab?: { title: string; playing?: boolean | null; position?: number | null; duration?: number | null; positionAt: number; url: string } | null
}
export interface PR { repo: string; number: number; title: string; status: 'passing' | 'running' | 'failed' | 'merged' | 'closed' | 'open'; url: string; updatedAt: string; draft: boolean; review?: string | null; additions: number; deletions: number }
export interface PRs { items: PR[]; error?: string | null; updatedAt: number }
export interface Service { id: string; name: string; kind: 'command' | 'docker'; running: boolean; detail?: string }
export interface Services { items: Service[]; docker: 'ok' | 'notRunning' | 'missing' | 'disabled' }
export interface Timer { mode: 'focus' | 'timer' | 'stopwatch'; running: boolean; duration: number; elapsed: number; at: number; finishedAt?: number | null }
export interface OnAir {
  active: boolean; camera: boolean; mic: boolean; since?: number | null; app?: string | null; title?: string | null
  supports: { mute: boolean; camera: boolean; share: boolean; leave: boolean }; micMuted: boolean
}
export interface Presence { active: boolean; idleSeconds: number; ambientAfter: number; lastActive: number }
export interface Link { adb: boolean; device?: string | null; serial?: string | null; deviceState?: string | null; wifiEnabled: boolean; clients: number }
export interface Agent { version: string; accessibility: 'granted' | 'missing' }

export interface Topics {
  audio?: Audio; spotify?: Spotify; processes?: Processes; stats?: Stats; battery?: Battery; display?: Display
  focus?: Focus; shortcuts?: Shortcuts; launchers?: Launcher[]; calendar?: Calendar; weather?: Weather
  browser?: Browser; 'dev.prs'?: PRs; 'dev.services'?: Services; timer?: Timer; onair?: OnAir
  presence?: Presence; link?: Link; agent?: Agent
}
