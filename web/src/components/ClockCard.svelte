<script lang="ts">
  import { store } from '../lib/store.svelte'
  import { clock, dayDate, countdown, eventTime } from '../lib/format'
  import Icon from './Icon.svelte'

  const now = $derived(new Date(store.now))
  const w = $derived(store.topics.weather)
  const cal = $derived(store.topics.calendar)
  const ev = $derived(cal?.current ?? cal?.next)
  const wIcon: Record<string, string> = { sun: 'sun', 'cloud-sun': 'cloudSun', cloud: 'cloud', rain: 'rain', snow: 'snow', storm: 'storm', fog: 'fog', drizzle: 'drizzle' }
</script>

<section class="card clock">
  <div class="top">
    <div class="date ellipsis">{dayDate(now)}</div>
    {#if w}
      <div class="weather" title={w.condition}>
        <Icon name={w.isDay || w.icon !== 'sun' ? (wIcon[w.icon] ?? 'cloud') : 'moon'} size={18} stroke={1.8} />
        {w.temp}°
      </div>
    {/if}
  </div>
  <div class="time">{clock(now)}</div>
  <div class="event">
    {#if ev}
      <span class="bar" style="background:{ev.color ?? 'var(--accent)'}"></span>
      <span class="ev-title ellipsis">{ev.title}</span>
      <span class="when">{cal?.current === ev ? `ends ${countdown(ev.end - store.now)}` : `${eventTime(ev.start)} · ${countdown(ev.start - store.now)}`}</span>
    {:else if cal?.access && cal.access !== 'granted'}
      <span class="muted">Calendar access not granted on the Mac</span>
    {:else}
      <span class="muted">No more events today</span>
    {/if}
  </div>
</section>

<style>
  .clock { display: flex; flex-direction: column; justify-content: space-between; }
  .top { display: flex; justify-content: space-between; align-items: center; gap: 10px; }
  .date { font-size: 14px; font-weight: 600; color: var(--text-2); }
  .weather { flex: none; display: flex; align-items: center; gap: 6px; font-size: 15px; font-weight: 500; color: var(--text); }
  .weather :global(svg) { color: var(--text-2); }
  .time { font-size: 64px; font-weight: 200; letter-spacing: -0.03em; line-height: 1; }
  .event { display: flex; gap: 8px; align-items: center; font-size: 13px; min-width: 0; height: 20px; }
  .bar { width: 3px; height: 16px; border-radius: 2px; flex: none; }
  .ev-title { font-weight: 600; flex: 1; }
  .when { color: var(--text-2); flex: none; }
</style>
