<script lang="ts">
  import { store, act } from '../lib/store.svelte'
  import AppGlyph from './AppGlyph.svelte'
  import Icon from './Icon.svelte'

  const top = $derived(store.topics.processes?.top ?? [])
  async function quit(pid: number) {
    await act('process.quit', { pid }).catch(() => {})
  }
</script>

<section class="card topcpu">
  <div class="head">
    <span class="card-title"><Icon name="cpu" size={14} /> Top CPU</span>
    <button class="see tap" onclick={() => (store.tab = 'processes')}>See all <Icon name="chevronRight" size={13} stroke={2.4} /></button>
  </div>
  <div class="rows">
    {#each top as p (p.pid)}
      <div class="row">
        <AppGlyph src={p.icon} color="#3a3a3c" glyph="terminal" size={26} />
        <span class="name ellipsis">{p.name}</span>
        <span class="cpu">{p.cpu.toFixed(1)}%</span>
        <button class="x tap" onclick={() => quit(p.pid)} aria-label="Quit {p.name}"><Icon name="x" size={14} stroke={2.6} /></button>
      </div>
    {:else}
      <div class="empty">Waiting for the Mac…</div>
    {/each}
  </div>
</section>

<style>
  .topcpu { padding: 10px 12px 8px 14px; display: flex; flex-direction: column; }
  .head { display: flex; justify-content: space-between; align-items: center; }
  .head .card-title { margin: 0; }
  .see { font-size: 12px; color: var(--accent); font-weight: 600; display: inline-flex; align-items: center; gap: 2px; height: 30px; padding-left: 10px; }
  .rows { flex: 1; display: flex; flex-direction: column; justify-content: space-around; }
  .row { display: flex; align-items: center; gap: 10px; height: 40px; }
  .name { flex: 1; font-size: 14px; font-weight: 500; }
  .cpu { font-size: 14px; font-weight: 600; color: var(--text-2); min-width: 46px; text-align: right; }
  .x { width: 32px; height: 32px; border-radius: 16px; background: rgba(255, 69, 58, 0.16); color: var(--red); display: grid; place-items: center; position: relative; flex: none; }
  .x::after { content: ''; position: absolute; inset: -6px; }
</style>
