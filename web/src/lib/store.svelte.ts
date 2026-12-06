import type { Topics } from './types'
import { startDemo } from './demo'

export type ConnState = 'connecting' | 'open' | 'closed'
export type Tab = 'home' | 'media' | 'processes' | 'system' | 'dev'

/** Everything the UI renders. `topics` mirrors the agent's state; the rest is local UI state. */
export const store = $state({
  topics: {} as Topics,
  conn: 'connecting' as ConnState,
  demo: false,
  host: '',
  now: Date.now(),
  skew: 0,              // agent clock minus pod clock, ms
  tab: 'home' as Tab,
  lastTouch: Date.now(),
  ambient: false,
  meetingDismissed: false,
  // Phone sensors, from the native ezpod app (null in a plain browser).
  near: null as boolean | null,
  lux: null as number | null,
  toasts: [] as { id: number; text: string; kind: 'error' | 'info' }[],
})

type Pending = { resolve: (v: any) => void; reject: (e: Error) => void; timer: number }
let ws: WebSocket | null = null
let seq = 0
const pending = new Map<string, Pending>()
let demoHandler: ((name: string, args: Record<string, unknown>) => unknown) | null = null
let backoff = 500
let lastPong = Date.now()
let lostTimer = 0

/** The native Android wrapper's bridge, when the UI runs inside it. */
export function native(): { agentLost(): void; log(m: string): void; setDim?(dim: boolean): void } | null {
  return (window as any).EzpodNative ?? null
}
export const isNative = typeof window !== 'undefined' && 'EzpodNative' in window

// Proximity and light readings from the native app. A hand near the phone counts as a touch.
if (typeof window !== 'undefined') {
  window.addEventListener('ezpod:sensor', (e) => {
    const d = (e as CustomEvent).detail
    if (d?.type === 'proximity') {
      store.near = !!d.near
      if (d.near) { store.lastTouch = Date.now(); store.ambient = false }
    } else if (d?.type === 'light') store.lux = d.lux
    native()?.log(`got ${JSON.stringify(d)}`)
  })
}

export function toast(text: string, kind: 'error' | 'info' = 'error') {
  const id = ++seq
  store.toasts.push({ id, text, kind })
  setTimeout(() => { store.toasts = store.toasts.filter((t) => t.id !== id) }, 3500)
}

/** Sends an action to the Mac. Resolves with its data; rejects (and shows a toast) on failure. */
export function act(name: string, args: Record<string, unknown> = {}, opts: { quiet?: boolean } = {}): Promise<any> {
  if (demoHandler) {
    try { return Promise.resolve(demoHandler(name, args)) } catch (e) {
      if (!opts.quiet) toast(String((e as Error).message ?? e)); return Promise.reject(e)
    }
  }
  return new Promise((resolve, reject) => {
    if (!ws || ws.readyState !== WebSocket.OPEN) {
      const err = new Error('Not connected to the Mac')
      if (!opts.quiet) toast(err.message)
      return reject(err)
    }
    const id = String(++seq)
    const timer = window.setTimeout(() => {
      pending.delete(id)
      const err = new Error(`${name} timed out`)
      if (!opts.quiet) toast(err.message)
      reject(err)
    }, 65000)
    pending.set(id, {
      resolve, timer,
      reject: (e) => { if (!opts.quiet) toast(e.message); reject(e) },
    })
    ws.send(JSON.stringify({ type: 'action', id, name, args }))
  })
}

/** Applies an optimistic local change to a topic so sliders and toggles feel instant. */
export function patch<K extends keyof Topics>(topic: K, change: Partial<NonNullable<Topics[K]>>) {
  const cur = store.topics[topic]
  if (cur && typeof cur === 'object' && !Array.isArray(cur)) Object.assign(cur, change)
}

function onMessage(raw: string) {
  let m: any
  try { m = JSON.parse(raw) } catch { return }
  switch (m.type) {
    case 'hello':
      store.host = m.host
      if (typeof m.now === 'number') store.skew = m.now - Date.now()
      break
    case 'state':
      ;(store.topics as any)[m.topic] = m.data
      break
    case 'result': {
      const p = pending.get(m.id)
      if (!p) return
      pending.delete(m.id)
      clearTimeout(p.timer)
      if (m.ok) p.resolve(m.data)
      else p.reject(new Error(m.error || 'Action failed'))
      break
    }
    case 'pong':
      lastPong = Date.now()
      break
  }
}

function wsURL(): string {
  const proto = location.protocol === 'https:' ? 'wss:' : 'ws:'
  const token = new URLSearchParams(location.search).get('token') ?? localStorage.getItem('ezpod.token')
  if (token) localStorage.setItem('ezpod.token', token)
  return `${proto}//${location.host}/ws${token ? `?token=${encodeURIComponent(token)}` : ''}`
}

function connect() {
  store.conn = 'connecting'
  const sock = new WebSocket(wsURL())
  ws = sock
  sock.onopen = () => {
    store.conn = 'open'
    clearTimeout(lostTimer); lostTimer = 0
    backoff = 500
    lastPong = Date.now()
  }
  sock.onmessage = (e) => onMessage(e.data)
  sock.onclose = () => {
    if (ws !== sock) return
    store.conn = 'closed'
    if (!lostTimer) lostTimer = setTimeout(() => native()?.agentLost(), 10000)
    for (const [, p] of pending) { clearTimeout(p.timer); p.reject(new Error('Connection lost')) }
    pending.clear()
    setTimeout(connect, backoff)
    backoff = Math.min(backoff * 2, 5000)
  }
  sock.onerror = () => sock.close()
}

export function start() {
  const params = new URLSearchParams(location.search)
  if (params.has('demo')) {
    store.demo = true
    store.conn = 'open'
    demoHandler = startDemo(store, params)
  } else {
    connect()
    // Heartbeat: a socket that stops answering (phone slept, cable pulled) is torn down and rebuilt.
    setInterval(() => {
      if (ws?.readyState === WebSocket.OPEN) {
        if (Date.now() - lastPong > 25000) { ws.close(); return }
        ws.send('{"type":"ping"}')
      }
    }, 10000)
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible' && ws?.readyState !== WebSocket.OPEN) { ws?.close(); connect() }
    })
  }
  setInterval(() => { store.now = Date.now() + store.skew }, 250)
}

/** Seconds elapsed in a running media item, extrapolated from the last report. */
export function livePosition(position: number | null | undefined, at: number, playing: boolean, duration?: number | null): number {
  const p = (position ?? 0) + (playing ? Math.max(0, store.now - at) / 1000 : 0)
  return duration ? Math.min(p, duration) : p
}
