<script lang="ts">
  import { store } from '../lib/store.svelte'
  import type { Tab } from '../lib/store.svelte'
  import { clock } from '../lib/format'
  import Icon from './Icon.svelte'

  const tabs: { value: Tab; label: string }[] = [
    { value: 'home', label: 'Home' }, { value: 'media', label: 'Media' }, { value: 'processes', label: 'Processes' },
    { value: 'system', label: 'System' }, { value: 'dev', label: 'Dev' },
  ]
  const idx = $derived(tabs.findIndex((t) => t.value === store.tab))
  const t = $derived(store.topics)
  const isAndroid = /Android/i.test(navigator.userAgent)
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(location.hostname)

  const link = $derived.by(() => {
    if (store.conn !== 'open') return { label: store.conn === 'connecting' ? 'Connecting' : 'Offline', icon: 'usb', cls: 'bad' }
    if (store.demo) return { label: 'Demo', icon: 'usb', cls: 'ok' }
    if (!local) return { label: 'Wi-Fi', icon: 'wifi', cls: 'ok' }
    if (isAndroid) return { label: 'USB', icon: 'usb', cls: 'ok' }
    return { label: 'Mac', icon: 'laptop', cls: 'ok' }
  })
</script>

<header>
  <nav style="--n:{tabs.length}; --i:{idx}">
    <div class="thumb"></div>
    {#each tabs as tab (tab.value)}
      <button class:on={store.tab === tab.value} onclick={() => (store.tab = tab.value)}>{tab.label}</button>
    {/each}
  </nav>

  <div class="right">
    {#if t.onair?.active}
      <button class="onair tap" onclick={() => (store.meetingDismissed = false)}><span class="dot"></span>ON AIR</button>
    {/if}
    <span class="pill {link.cls}" title={t.link?.device ?? ''}>
      {#if link.cls === 'bad'}<span class="spin"></span>{:else}<Icon name={link.icon} size={13} stroke={2.2} />{/if}
      {link.label}
    </span>
    {#if t.battery?.present}
      <span class="batt" class:low={t.battery.percent <= 20 && !t.battery.pluggedIn}>
        <svg width="24" height="12" viewBox="0 0 24 12" aria-hidden="true">
          <rect x="0.5" y="0.5" width="20" height="11" rx="3" fill="none" stroke="currentColor" stroke-opacity="0.5" />
          <rect x="2" y="2" width={Math.max(1.5, 17 * t.battery.percent / 100)} height="8" rx="1.6" fill="currentColor" />
          <path d="M22 4v4" stroke="currentColor" stroke-opacity="0.5" stroke-width="1.5" stroke-linecap="round" />
        </svg>
        {t.battery.percent}%
        {#if t.battery.charging}<Icon name="bolt" size={11} stroke={2.4} />{/if}
      </span>
    {/if}
    <span class="time">{clock(new Date(store.now))}</span>
  </div>
</header>

<style>
  header { height: 32px; display: flex; align-items: center; justify-content: space-between; gap: 10px; }
  nav {
    position: relative; display: grid; grid-template-columns: repeat(var(--n), 1fr); height: 32px; width: 430px;
    background: var(--card); border: 1px solid var(--border); border-radius: 16px; padding: 2px;
  }
  .thumb {
    position: absolute; top: 2px; bottom: 2px; left: 2px; width: calc((100% - 4px) / var(--n));
    transform: translateX(calc(var(--i) * 100%)); background: var(--card-3); border-radius: 13px;
    transition: transform 0.4s var(--spring);
  }
  nav button { position: relative; font-size: 13px; font-weight: 600; color: var(--text-3); transition: color 0.2s; }
  nav button.on { color: var(--text); }
  .right { display: flex; align-items: center; gap: 12px; font-size: 13px; font-weight: 600; color: var(--text-2); }
  .pill.ok { color: var(--green); background: rgba(48, 209, 88, 0.12); }
  .pill.bad { color: var(--orange); background: rgba(255, 159, 10, 0.14); }
  .onair {
    display: inline-flex; align-items: center; gap: 6px; height: 24px; padding: 0 10px; border-radius: 12px;
    background: var(--red); color: #fff; font-size: 11px; font-weight: 800; letter-spacing: 0.08em;
  }
  .onair .dot { width: 7px; height: 7px; border-radius: 50%; background: #fff; animation: pulse 1.4s infinite; }
  .batt { display: inline-flex; align-items: center; gap: 5px; color: var(--text); }
  .batt.low { color: var(--red); }
  .time { color: var(--text); min-width: 40px; text-align: right; }
  .spin { width: 10px; height: 10px; border-radius: 50%; border: 2px solid currentColor; border-right-color: transparent; animation: rot 0.8s linear infinite; }
  @keyframes pulse { 50% { opacity: 0.3; } }
  @keyframes rot { to { transform: rotate(360deg); } }
</style>
