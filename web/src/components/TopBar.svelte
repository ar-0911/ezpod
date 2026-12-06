<script lang="ts">
  import { store } from '../lib/store.svelte'
  import type { Tab } from '../lib/store.svelte'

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
    {#if link.cls === 'bad' || link.label === 'Wi-Fi'}<span class="state {link.cls}">{link.label}</span>{/if}
    <span class="conn {link.cls}" title={`${link.label}${t.link?.device ? ' · ' + t.link.device : ''}`}></span>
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
  .right { display: flex; align-items: center; gap: 10px; padding-right: 6px; }
  .conn { width: 9px; height: 9px; border-radius: 50%; }
  .conn.ok { background: var(--green); box-shadow: 0 0 0 4px rgba(48, 209, 88, 0.14); }
  .conn.bad { background: var(--orange); animation: pulse 1.2s infinite; }
  .state { font-size: 12px; font-weight: 600; color: var(--orange); }
  .state.ok { color: var(--text-3); }
  .onair {
    display: inline-flex; align-items: center; gap: 6px; height: 24px; padding: 0 10px; border-radius: 12px;
    background: var(--red); color: #fff; font-size: 11px; font-weight: 800; letter-spacing: 0.08em;
  }
  .onair .dot { width: 7px; height: 7px; border-radius: 50%; background: #fff; animation: pulse 1.4s infinite; }
  @keyframes pulse { 50% { opacity: 0.3; } }
</style>
