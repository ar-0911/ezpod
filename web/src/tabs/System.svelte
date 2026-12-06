<script lang="ts">
  import { store, act, patch } from '../lib/store.svelte'
  import { bytes, rate } from '../lib/format'
  import Sparkline from '../components/Sparkline.svelte'
  import TogglePill from '../components/TogglePill.svelte'
  import Icon from '../components/Icon.svelte'
  import Sheet from '../components/Sheet.svelte'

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
  let more = $state<'focus' | 'display' | 'shortcuts' | null>(null)
  // The rows show the most-used three; "More" opens the rest.
  const modes = $derived(f?.modes ?? [])
  const pinned = $derived((sc?.pinned ?? []).map((p, i) => ({ ...p, i })).filter((p) => p.shortcut))
  const toggleNight = () => { patch('display', { nightShift: !d?.nightShift }); act('display.nightShift', { on: !d?.nightShift }) }
  const toggleAwake = () => { patch('display', { keepAwake: !d?.keepAwake }); act('display.keepAwake', { on: !d?.keepAwake }) }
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

  <section class="card groups">
    <div class="row">
      <span class="rl">Focus</span>
      {#each modes.slice(0, 3) as m (m.label)}
        <TogglePill icon={focusIcon[m.label] ?? m.icon ?? 'moon'} label={m.label} on={f?.current === m.label} onclick={() => setFocus(m.label)} />
      {/each}
      <button class="more tap" onclick={() => (more = 'focus')} disabled={modes.length <= 3}>More</button>
    </div>
    <div class="row">
      <span class="rl">Display</span>
      <TogglePill icon="sun" label="Night Shift" on={!!d?.nightShift} disabled={d?.nightShift == null} onclick={toggleNight} />
      <TogglePill icon="coffee" label="Keep awake" on={!!d?.keepAwake} onclick={toggleAwake} />
      <TogglePill icon="lock" label={flash === 'confirm-lock' ? 'Tap to lock' : 'Lock'} on={flash === 'confirm-lock'}
        onclick={() => confirmThen('lock', () => act('display.lock'))} />
      <button class="more tap" onclick={() => (more = 'display')}>More</button>
    </div>
    <div class="row">
      <span class="rl">Shortcuts</span>
      {#each pinned.slice(0, 3) as p (p.i)}
        <TogglePill icon={p.icon ?? 'bolt'} label={p.label} on={flash === `sc${p.i}`} onclick={() => run(p.shortcut, `sc${p.i}`)} />
      {:else}
        <span class="none">Pin Shortcuts under <b>shortcuts.pinned</b> in config.json</span>
      {/each}
      {#each Array(Math.max(0, pinned.length ? 3 - pinned.length : 0)) as _}<span></span>{/each}
      <button class="more tap" onclick={() => (more = 'shortcuts')}>More</button>
    </div>
  </section>
</div>

{#if more === 'focus'}
  <Sheet title="Focus" onclose={() => (more = null)}>
    <div class="sheet-grid">
      {#each modes.slice(3) as m (m.label)}
        <TogglePill icon={focusIcon[m.label] ?? m.icon ?? 'moon'} label={m.label} on={f?.current === m.label} onclick={() => setFocus(m.label)} />
      {/each}
    </div>
  </Sheet>
{:else if more === 'display'}
  <Sheet title="Display" onclose={() => (more = null)}>
    <div class="sheet-grid">
      <TogglePill icon="monitorOff" label={flash === 'confirm-sleep' ? 'Tap to turn off' : 'Display off'} on={flash === 'confirm-sleep'}
        onclick={() => confirmThen('sleep', () => { more = null; act('display.sleep') })} />
    </div>
  </Sheet>
{:else if more === 'shortcuts'}
  <Sheet title="Shortcuts" onclose={() => (more = null)}>
    <div class="sheet-grid">
      {#each pinned.slice(3) as p (p.i)}
        <TogglePill icon={p.icon ?? 'bolt'} label={p.label} on={flash === `sc${p.i}`} onclick={() => run(p.shortcut, `sc${p.i}`)} />
      {/each}
      {#each (sc?.all ?? []).filter((n) => !pinned.some((p) => p.shortcut === n)) as name (name)}
        <TogglePill icon="bolt" label={name} on={flash === `all-${name}`} onclick={() => run(name, `all-${name}`)} />
      {:else}
        {#if pinned.length <= 3}<div class="none">No other Shortcuts on the Mac.</div>{/if}
      {/each}
    </div>
  </Sheet>
{/if}

<style>
  .system { display: grid; grid-template-rows: 124px 1fr; gap: var(--gap); height: 100%; }
  .stats { display: grid; grid-template-columns: repeat(4, 1fr); gap: var(--gap); }
  .stat { display: flex; flex-direction: column; padding: 16px 18px 12px; }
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
  .groups { display: grid; grid-template-rows: repeat(3, 1fr); gap: 10px; padding: 14px 18px; min-height: 0; }
  .row { display: grid; grid-template-columns: 84px repeat(3, 1fr) 64px; gap: 10px; align-items: stretch; min-height: 0; }
  .rl { align-self: center; font-size: 13px; font-weight: 600; color: var(--text-3); }
  .none { grid-column: 2 / 5; align-self: center; font-size: 13px; color: var(--text-3); }
  .more { border-radius: 14px; font-size: 13px; font-weight: 600; color: var(--accent); }
  .more:disabled { color: var(--text-3); opacity: 0.4; }
  .sheet-grid { display: grid; grid-template-columns: 1fr 1fr; grid-auto-rows: 48px; gap: 8px; }
</style>
