<script lang="ts">
  import { store, start, isNative, native } from './lib/store.svelte'
  import TopBar from './components/TopBar.svelte'
  import Toasts from './components/Toasts.svelte'
  import Home from './tabs/Home.svelte'
  import Media from './tabs/Media.svelte'
  import Processes from './tabs/Processes.svelte'
  import System from './tabs/System.svelte'
  import Dev from './tabs/Dev.svelte'
  import Meeting from './overlays/Meeting.svelte'
  import Ambient from './overlays/Ambient.svelte'

  start()

  const t = $derived(store.topics)
  const meetingOpen = $derived(!!t.onair?.active && !store.meetingDismissed)

  // A new call re-opens the overlay even if the last one was hidden.
  let wasLive = false
  $effect(() => {
    const live = !!t.onair?.active
    if (live && !wasLive) store.meetingDismissed = false
    wasLive = live
  })

  // Ambient: the Mac has been idle for `ambientAfter` seconds and nobody has touched the pod for as long.
  $effect(() => {
    const p = t.presence
    const after = (p?.ambientAfter ?? 180) * 1000
    const podIdle = store.now - store.lastTouch > after
    if (!store.ambient && p && !p.active && podIdle && !t.onair?.active) store.ambient = true
    if (store.ambient && (p?.active || t.onair?.active)) wake()
  })

  // In the pod app the screen dims itself while ambient (works over Wi-Fi, where adb brightness can't).
  $effect(() => { native()?.setDim?.(store.ambient) })

  function wake() {
    store.ambient = false
    store.lastTouch = Date.now()
  }

  // Screen Wake Lock (needs a secure context: http://localhost over adb counts). Re-acquire after visibility changes.
  let lock: any = null
  async function keepAwake() {
    try { if ('wakeLock' in navigator && document.visibilityState === 'visible') lock = await (navigator as any).wakeLock.request('screen') } catch {}
  }
  keepAwake()
  document.addEventListener('visibilitychange', keepAwake)

  function touched() {
    store.lastTouch = Date.now()
    if (!lock) keepAwake()
  }

  // Go fullscreen on a tap when not installed as a PWA. Must run on pointerup: for touch input Chrome only
  // grants the user activation that requestFullscreen needs on pointerup/click, not pointerdown.
  function released() {
    if (!isNative && /Android/i.test(navigator.userAgent) && !document.fullscreenElement && !matchMedia('(display-mode: fullscreen)').matches) {
      document.documentElement.requestFullscreen?.({ navigationUI: 'hide' } as FullscreenOptions).catch(() => {})
    }
  }
</script>

<div class="app" onpointerdown={touched} onpointerup={released} role="presentation">
  <TopBar />
  <main>
    {#if store.tab === 'home'}<Home />
    {:else if store.tab === 'media'}<Media />
    {:else if store.tab === 'processes'}<Processes />
    {:else if store.tab === 'system'}<System />
    {:else}<Dev />{/if}
  </main>
  {#if store.conn !== 'open' && !store.demo}
    <div class="offline">
      <div class="spinner"></div>
      <div>{store.conn === 'connecting' ? 'Connecting to the Mac…' : 'Reconnecting to the Mac…'}</div>
      <div class="sub">Is ezpod running and the cable plugged in?</div>
    </div>
  {/if}
</div>

{#if meetingOpen}<Meeting />{/if}
{#if store.ambient && !meetingOpen}<Ambient onwake={wake} />{/if}
<Toasts />

<style>
  .app { height: 100vh; height: 100dvh; display: flex; flex-direction: column; gap: 14px; padding: 14px 20px 20px; position: relative; }
  main { flex: 1; min-height: 0; animation: tab 0.3s ease; }
  .offline {
    position: absolute; inset: 60px 20px 20px; border-radius: var(--radius); background: rgba(0,0,0,0.82); backdrop-filter: blur(6px);
    display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; font-size: 16px; font-weight: 600; z-index: 20;
  }
  .offline .sub { font-size: 13px; color: var(--text-3); font-weight: 400; }
  .spinner { width: 28px; height: 28px; border-radius: 50%; border: 3px solid #3a3a3c; border-top-color: var(--accent); animation: rot 0.9s linear infinite; }
  @keyframes rot { to { transform: rotate(360deg); } }
</style>
