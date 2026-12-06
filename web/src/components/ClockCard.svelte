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
    <div>
      <div class="date">{dayDate(now)}</div>
      <div class="time">{clock(now)}</div>
    </div>
    {#if w}
      <div class="weather">
        <Icon name={w.isDay || w.icon !== 'sun' ? (wIcon[w.icon] ?? 'cloud') : 'moon'} size={26} stroke={1.8} />
        <div class="temp">{w.temp}°</div>
        <div class="cond">{w.condition}</div>
        <div class="hl">H {w.high}° L {w.low}°</div>
      </div>
    {/if}
  </div>
  <div class="event">
    {#if ev}
      <span class="bar" style="background:{ev.color ?? 'var(--accent)'}"></span>
      <div class="ev-text">
        <div class="ev-title ellipsis">{ev.title}</div>
        <div class="ev-time">
          {eventTime(ev.start)}–{eventTime(ev.end)} ·
          <b>{cal?.current === ev ? `ends ${countdown(ev.end - store.now)}` : countdown(ev.start - store.now)}</b>
        </div>
      </div>
    {:else if cal?.access && cal.access !== 'granted'}
      <span class="muted small">Calendar access not granted on the Mac</span>
    {:else}
      <span class="muted small">No more events today</span>
    {/if}
  </div>
</section>

<style>
  .clock { display: flex; flex-direction: column; justify-content: space-between; padding: 12px 14px; }
  .top { display: flex; justify-content: space-between; align-items: flex-start; }
  .date { font-size: 13px; font-weight: 600; color: var(--text-2); }
  .time { font-size: 60px; font-weight: 200; letter-spacing: -0.03em; line-height: 1; margin-top: 4px; }
  .weather { display: grid; justify-items: end; color: var(--text); gap: 1px; }
  .weather :global(svg) { color: var(--orange); }
  .temp { font-size: 22px; font-weight: 500; }
  .cond, .hl { font-size: 11px; color: var(--text-3); }
  .event { display: flex; gap: 10px; align-items: center; background: var(--card-2); border-radius: 14px; padding: 8px 10px; min-height: 46px; }
  .bar { width: 4px; align-self: stretch; border-radius: 2px; flex: none; }
  .ev-text { min-width: 0; }
  .ev-title { font-size: 13px; font-weight: 600; }
  .ev-time { font-size: 12px; color: var(--text-2); }
  .ev-time b { color: var(--orange); font-weight: 600; }
  .small { font-size: 12px; }
</style>
