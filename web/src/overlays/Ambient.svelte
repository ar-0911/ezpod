<script lang="ts">
  import { store, livePosition } from '../lib/store.svelte'
  import { clock, dayDate, countdown, eventTime, mmss } from '../lib/format'
  import Icon from '../components/Icon.svelte'

  let { onwake }: { onwake: () => void } = $props()
  const now = $derived(new Date(store.now))
  const t = $derived(store.topics)
  const ev = $derived(t.calendar?.current ?? t.calendar?.next)
  const sp = $derived(t.spotify)
  const tm = $derived(t.timer)
  const tmShown = $derived.by(() => {
    if (!tm?.running) return null
    const el = tm.elapsed + Math.max(0, store.now - tm.at) / 1000
    return tm.mode === 'stopwatch' ? el : Math.max(0, tm.duration - el)
  })
  const wIcon: Record<string, string> = { sun: 'sun', 'cloud-sun': 'cloudSun', cloud: 'cloud', rain: 'rain', snow: 'snow', storm: 'storm', fog: 'fog', drizzle: 'drizzle' }

  // Burn-in protection: drift the whole layout a few pixels every minute.
  let shift = $state({ x: 0, y: 0 })
  $effect(() => {
    const id = setInterval(() => { shift = { x: Math.round((Math.random() - 0.5) * 24), y: Math.round((Math.random() - 0.5) * 16) } }, 60000)
    return () => clearInterval(id)
  })
</script>

<div class="ambient" class:dark={store.lux != null && store.lux < 5} role="button" tabindex="0" onpointerdown={onwake}>
  <div class="inner" style="transform: translate({shift.x}px, {shift.y}px)">
    <div class="left">
      <div class="time">{clock(now)}</div>
      <div class="date">{dayDate(now)}</div>
      <div class="row">
        {#if t.weather}
          <span class="w"><Icon name={wIcon[t.weather.icon] ?? 'cloud'} size={18} stroke={1.6} /> {t.weather.temp}° {t.weather.condition}</span>
        {/if}
        {#if ev}
          <span class="ev"><span class="bar" style="background:{ev.color ?? 'var(--accent)'}"></span>{ev.title} · {eventTime(ev.start)} · {t.calendar?.current === ev ? 'now' : countdown(ev.start - store.now)}</span>
        {/if}
      </div>
      {#if tmShown != null}
        <span class="timer"><Icon name="timer" size={14} /> {tm?.mode === 'focus' ? 'Focus' : tm?.mode === 'timer' ? 'Timer' : 'Stopwatch'} {mmss(tmShown)}</span>
      {/if}
    </div>
    {#if sp?.running && sp.title}
      <div class="right">
        {#if sp.art}<img src={sp.art} alt="" />{/if}
        <div class="tt ellipsis">{sp.title}</div>
        <div class="ta ellipsis">{sp.artist}{sp.state === 'playing' ? '' : ' · Paused'}</div>
        <div class="tp"><div style="width:{sp.duration ? (livePosition(sp.position, sp.positionAt, sp.state === 'playing', sp.duration) / sp.duration) * 100 : 0}%"></div></div>
      </div>
    {/if}
  </div>
  <div class="wake">Tap anywhere to wake</div>
</div>

<style>
  .ambient { position: fixed; inset: 0; background: #000; z-index: 30; display: flex; flex-direction: column; justify-content: center; padding: 24px 44px; cursor: pointer; animation: fade 1.2s ease; }
  /* A dark room: fade the ambient clock way down so it doesn't light the desk. */
  .ambient.dark .inner { opacity: 0.45; }
  .inner { display: flex; align-items: center; justify-content: space-between; gap: 40px; transition: transform 4s ease-in-out; }
  .left { min-width: 0; }
  .time { font-size: 148px; font-weight: 100; letter-spacing: -0.04em; line-height: 0.95; color: #e5e5ea; }
  .date { font-size: 22px; font-weight: 300; color: var(--text-2); margin-top: 6px; }
  .row { display: flex; flex-wrap: wrap; gap: 8px 22px; margin-top: 16px; font-size: 15px; color: var(--text-3); }
  .w, .ev { display: inline-flex; align-items: center; gap: 8px; }
  .bar { width: 3px; height: 16px; border-radius: 2px; }
  .timer { display: inline-flex; align-items: center; gap: 6px; margin-top: 14px; height: 30px; padding: 0 12px; border-radius: 15px; background: rgba(255, 159, 10, 0.14); color: var(--orange); font-size: 14px; font-weight: 600; }
  .right { width: 190px; flex: none; opacity: 0.85; }
  .right img { width: 190px; height: 190px; border-radius: 18px; object-fit: cover; }
  .tt { font-size: 16px; font-weight: 600; margin-top: 10px; color: #d1d1d6; }
  .ta { font-size: 13px; color: var(--text-3); }
  .tp { height: 3px; border-radius: 2px; background: #1c1c1e; margin-top: 8px; overflow: hidden; }
  .tp div { height: 100%; background: #636366; }
  .wake { position: absolute; bottom: 14px; left: 0; right: 0; text-align: center; font-size: 12px; color: #48484a; }
  @keyframes fade { from { opacity: 0; } }
</style>
