<script lang="ts">
  import { store, act } from '../lib/store.svelte'
  import { bytes } from '../lib/format'
  import { hold } from '../lib/actions'
  import type { Proc } from '../lib/types'
  import Segmented from '../components/Segmented.svelte'
  import AppGlyph from '../components/AppGlyph.svelte'
  import Icon from '../components/Icon.svelte'

  let filter = $state('all')
  let sort = $state<'cpu' | 'mem' | 'name'>('cpu')
  let sortOpen = $state(false)
  let armed = $state<number | null>(null)
  // Quit shows as a quiet icon; the first tap turns it into a red Quit, the second quits. Hold to force quit.
  let ready = $state<number | null>(null)
  let readyTimer = 0
  function tapQuit(r: Proc) {
    if (ready === r.pid) { ready = null; quit(r, false); return }
    ready = r.pid
    clearTimeout(readyTimer)
    readyTimer = window.setTimeout(() => (ready = null), 3000)
  }
  let busy = $state<number | null>(null)

  const p = $derived(store.topics.processes)
  const rows = $derived.by(() => {
    const list: Proc[] = filter === 'apps' ? (p?.apps ?? []) : filter === 'background' ? (p?.background ?? []) : [...(p?.apps ?? []), ...(p?.background ?? [])]
    const s = [...list]
    if (sort === 'cpu') s.sort((a, b) => b.cpu - a.cpu)
    else if (sort === 'mem') s.sort((a, b) => b.mem - a.mem)
    else s.sort((a, b) => a.name.localeCompare(b.name))
    return s
  })
  const sortLabel = { cpu: 'CPU', mem: 'Memory', name: 'Name' }

  async function quit(r: Proc, force: boolean) {
    armed = null
    busy = r.pid
    await act(force ? 'process.forceQuit' : 'process.quit', { pid: r.pid }).catch(() => {})
    busy = null
  }
</script>

<div class="procs">
  <div class="bar">
    <div class="seg">
      <Segmented options={[{ value: 'all', label: 'All' }, { value: 'apps', label: 'Apps' }, { value: 'background', label: 'Background' }]}
        value={filter} onchange={(v) => (filter = v)} />
    </div>
    <span class="hint"></span>
    <div class="sort">
      <button class="sortbtn tap" onclick={() => (sortOpen = !sortOpen)}><Icon name="sort" size={15} /> {sortLabel[sort]} <Icon name="chevronDown" size={14} /></button>
      {#if sortOpen}
        <div class="menu">
          {#each ['cpu', 'mem', 'name'] as const as k}
            <button class="mi" onclick={() => { sort = k; sortOpen = false }}>
              <span>{sortLabel[k]}</span>{#if sort === k}<Icon name="check" size={15} />{/if}
            </button>
          {/each}
        </div>
      {/if}
    </div>
  </div>

  <section class="card table">
    <div class="th"><span></span><span>Name</span><span>Kind</span><span class="r">CPU</span><span class="r">Memory</span><span></span></div>
    <div class="body scroll">
      {#each rows as r (r.pid)}
        <div class="tr" class:armed={armed === r.pid} class:busy={busy === r.pid}>
          <AppGlyph src={r.icon} color="#2c2c2e" glyph="terminal" size={28} />
          <span class="name ellipsis" title={r.path}>{r.name}</span>
          <span class="kind">{r.kind}</span>
          {#if armed === r.pid}
            <span class="confirm">
              <button class="cancel tap" onclick={() => (armed = null)}>Cancel</button>
              <button class="force tap" onclick={() => quit(r, true)}>Force quit</button>
            </span>
          {:else}
            <span class="r num" class:hot={r.cpu >= 50}>{r.cpu.toFixed(1)}%</span>
            <span class="r num">{bytes(r.mem)}</span>
            <button class="quit" class:ready={ready === r.pid} disabled={r.kind === 'System'} aria-label="Quit {r.name}"
              use:hold={{ ms: 600, onhold: () => { ready = null; armed = r.pid }, ontap: () => tapQuit(r) }}>
              {#if ready === r.pid}Quit{:else}<Icon name="x" size={15} stroke={2.2} />{/if}
            </button>
          {/if}
        </div>
      {:else}
        <div class="empty">Nothing to show</div>
      {/each}
    </div>
  </section>
</div>

<style>
  .procs { display: flex; flex-direction: column; gap: var(--gap); height: 100%; }
  .bar { display: flex; align-items: center; gap: 14px; }
  .seg { width: 300px; }
  .hint { flex: 1; font-size: 12px; color: var(--text-3); }
  .sort { position: relative; }
  .sortbtn { display: inline-flex; align-items: center; gap: 6px; height: 36px; padding: 0 12px; border-radius: 10px; background: var(--card); border: 1px solid var(--border); font-size: 13px; font-weight: 600; color: var(--text-2); }
  .menu { position: absolute; right: 0; top: 40px; background: #2c2c2e; border: 1px solid var(--border); border-radius: 12px; padding: 4px; z-index: 10; width: 160px; box-shadow: 0 10px 30px rgba(0,0,0,0.6); }
  .mi { display: flex; justify-content: space-between; align-items: center; width: 100%; height: 40px; padding: 0 10px; border-radius: 8px; font-size: 14px; }
  .mi:active { background: var(--card-3); }
  .mi :global(svg) { color: var(--accent); }
  .table { flex: 1; display: flex; flex-direction: column; padding: 8px 10px 8px 18px; min-height: 0; }
  .th, .tr { display: grid; grid-template-columns: 30px 1fr 100px 70px 90px 72px; gap: 12px; align-items: center; }
  .th { font-size: 11px; font-weight: 600; color: var(--text-3); text-transform: uppercase; letter-spacing: 0.05em; height: 28px; }
  .r { text-align: right; }
  .body { flex: 1; min-height: 0; }
  .tr { height: 56px; transition: background 0.25s; border-radius: 14px; padding-right: 4px; }
  .tr.armed { background: rgba(255, 69, 58, 0.22); }
  .tr.busy { opacity: 0.5; }
  .name { font-size: 14px; font-weight: 500; }
  .kind { font-size: 12px; color: var(--text-3); }
  .num { font-size: 13px; color: var(--text-2); font-weight: 500; }
  .num.hot { color: var(--orange); }
  .quit {
    position: relative; height: 34px; border-radius: 17px; background: transparent; color: var(--text-3);
    display: grid; place-items: center; justify-self: end; width: 34px;
    font-size: 13px; font-weight: 600; overflow: hidden; transition: transform 0.35s var(--spring), width 0.25s var(--spring), background 0.2s, color 0.2s;
  }
  .quit:disabled { opacity: 0; }
  .quit.ready { width: 64px; background: rgba(255, 69, 58, 0.18); color: var(--red); }
  .quit:active { transform: scale(0.94); }
  .quit::before { content: ''; position: absolute; inset: 0; background: rgba(255, 69, 58, 0.3); transform-origin: left; transform: scaleX(0); }
  .quit:global(.holding)::before { transform: scaleX(1); transition: transform var(--hold-ms) linear; }
  .confirm { grid-column: 4 / 7; display: flex; gap: 8px; justify-content: flex-end; }
  .cancel, .force { height: 36px; padding: 0 16px; border-radius: 18px; font-size: 13px; font-weight: 600; }
  .cancel { background: var(--card-3); }
  .force { background: var(--red); color: #fff; }
</style>
