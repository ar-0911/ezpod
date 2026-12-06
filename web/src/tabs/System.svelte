<script lang="ts">
  import { store, act, patch } from '../lib/store.svelte'
  import { bytes, rate } from '../lib/format'
  import Sparkline from '../components/Sparkline.svelte'
  import TogglePill from '../components/TogglePill.svelte'
  import Icon from '../components/Icon.svelte'

  const s = $derived(store.topics.stats)
  const bat = $derived(store.topics.battery)
  const d = $derived(store.topics.display)
  const f = $derived(store.topics.focus)
  const sc = $derived(store.topics.shortcuts)

  const focusIcon: Record<string, string> = { 'Do Not Disturb': 'moon', Work: 'briefcase', Personal: 'person', Sleep: 'bed' }

  function setFocus(label: string) {
    const next = f?.current === label ? null : label
    patch('focus', { current: next })
    act('focus.set', { mode: next }).catch(() => {})
  }
  let flash = $state<string | null>(null)
  async function run(name: string, key: string) {
    flash = key
    await act('shortcut.run', { name }).catch(() => {})
    setTimeout(() => (flash = null), 400)
  }
  function confirmThen(key: string, fn: () => void) {
    if (flash === `confirm-${key}`) { flash = null; fn() } else { flash = `confirm-${key}`; setTimeout(() => { if (flash === `confirm-${key}`) flash = null }, 2500) }
  }
</script>

<div class="system">
  <div class="stats">
    <section class="card stat">
      <div class="card-title"><Icon name="cpu" size={14} /> CPU</div>
      <div class="big">{Math.round(s?.cpu ?? 0)}<small>%</small></div>
      <div class="sub">{s?.cores ?? '–'} cores</div>
      <Sparkline data={s?.cpuHistory ?? []} max={100} color="#0a84ff" />
    </section>
    <section class="card stat">
      <div class="card-title"><Icon name="memory" size={14} /> Memory</div>
      <div class="big">{((s?.memUsed ?? 0) / 1073741824).toFixed(1)}<small> GB</small></div>
      <div class="sub">of {bytes(s?.memTotal ?? 0, 0)}</div>
      <Sparkline data={s?.memHistory ?? []} max={100} color="#5e5ce6" />
    </section>
    <section class="card stat">
      <div class="card-title"><Icon name="battery" size={14} /> Battery</div>
      {#if bat?.present}
        <div class="big" class:low={bat.percent <= 20 && !bat.pluggedIn}>{bat.percent}<small>%</small></div>
        <div class="sub">{bat.charging ? 'Charging' : bat.pluggedIn ? 'On power adapter' : bat.minutesLeft ? `${Math.floor(bat.minutesLeft / 60)} h ${bat.minutesLeft % 60} min left` : 'On battery'}</div>
        <div class="batbar"><div style="width:{bat.percent}%; background:{bat.percent <= 20 && !bat.pluggedIn ? 'var(--red)' : 'var(--green)'}"></div></div>
      {:else}
        <div class="big">—</div><div class="sub">No battery</div>
      {/if}
    </section>
    <section class="card stat">
      <div class="card-title"><Icon name="wifi" size={14} /> Network</div>
      <div class="net">
        <span><Icon name="down" size={14} stroke={2.4} /> {rate(s?.netDown ?? 0)}</span>
        <span class="up"><Icon name="up" size={14} stroke={2.4} /> {rate(s?.netUp ?? 0)}</span>
      </div>
      <div class="spark2">
        <Sparkline data={s?.downHistory ?? []} color="#30d158" height={30} />
        <div class="overlay"><Sparkline data={s?.upHistory ?? []} max={Math.max(1, ...(s?.downHistory ?? [1]), ...(s?.upHistory ?? [1])) * 1.15} color="#ff9f0a" height={30} fill={false} /></div>
      </div>
    </section>
  </div>

  <div class="groups">
    <section class="card group">
      <div class="card-title">Focus</div>
      <div class="grid">
        {#each f?.modes ?? [] as m (m.label)}
          <TogglePill stack icon={focusIcon[m.label] ?? m.icon ?? 'moon'} label={m.label} on={f?.current === m.label} color="var(--purple)"
            sub={m.available ? '' : 'Shortcut missing'} onclick={() => setFocus(m.label)} />
        {/each}
      </div>
    </section>
    <section class="card group">
      <div class="card-title">Display</div>
      <div class="grid">
        <TogglePill stack icon="sun" label="Night Shift" on={!!d?.nightShift} color="var(--orange)" disabled={d?.nightShift == null}
          onclick={() => { patch('display', { nightShift: !d?.nightShift }); act('display.nightShift', { on: !d?.nightShift }) }} />
        <TogglePill stack icon="lock" label="Lock screen" sub={flash === 'confirm-lock' ? 'Tap again' : ''} on={flash === 'confirm-lock'}
          onclick={() => confirmThen('lock', () => act('display.lock'))} />
        <TogglePill stack icon="monitorOff" label="Display off" sub={flash === 'confirm-sleep' ? 'Tap again' : ''} on={flash === 'confirm-sleep'}
          onclick={() => confirmThen('sleep', () => act('display.sleep'))} />
        <TogglePill stack icon="coffee" label="Keep awake" on={!!d?.keepAwake} color="var(--green)"
          onclick={() => { patch('display', { keepAwake: !d?.keepAwake }); act('display.keepAwake', { on: !d?.keepAwake }) }} />
      </div>
    </section>
    <section class="card group">
      <div class="card-title">Shortcuts</div>
      <div class="grid">
        {#each sc?.pinned ?? [] as p, i (i)}
          <TogglePill stack icon={p.icon ?? 'bolt'} label={p.shortcut ? p.label : `Slot ${i + 1}`} color="var(--orange)" on={flash === `sc${i}`}
            disabled={!p.shortcut} sub={!p.shortcut ? 'Set in config' : p.available ? '' : 'Not found'} onclick={() => run(p.shortcut, `sc${i}`)} />
        {/each}
      </div>
    </section>
  </div>
</div>

<style>
  .system { display: grid; grid-template-rows: 136px 1fr; gap: var(--gap); height: 100%; }
  .stats { display: grid; grid-template-columns: repeat(4, 1fr); gap: var(--gap); }
  .stat { display: flex; flex-direction: column; padding: 12px 14px 10px; }
  .stat .card-title { margin-bottom: 2px; }
  .big { font-size: 34px; font-weight: 300; letter-spacing: -0.02em; line-height: 1.05; }
  .big small { font-size: 16px; color: var(--text-2); font-weight: 400; }
  .big.low { color: var(--red); }
  .sub { font-size: 12px; color: var(--text-3); margin-bottom: auto; }
  .batbar { height: 8px; border-radius: 4px; background: var(--card-2); overflow: hidden; margin-bottom: 8px; }
  .batbar div { height: 100%; border-radius: 4px; }
  .net { display: flex; flex-direction: column; gap: 2px; font-size: 15px; font-weight: 500; margin: 4px 0 auto; }
  .net span { display: flex; align-items: center; gap: 5px; color: var(--green); }
  .net .up { color: var(--orange); }
  .spark2 { position: relative; }
  .overlay { position: absolute; inset: 0; }
  .groups { display: grid; grid-template-columns: repeat(3, 1fr); gap: var(--gap); min-height: 0; }
  .group { display: flex; flex-direction: column; padding: 12px; }
  .grid { flex: 1; display: grid; grid-template-columns: 1fr 1fr; grid-template-rows: 1fr 1fr; gap: 7px; }
</style>
