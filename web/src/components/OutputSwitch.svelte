<script lang="ts">
  import { store, act, patch } from '../lib/store.svelte'
  import type { Output } from '../lib/types'
  import Icon from './Icon.svelte'

  // Segmented switch for the default output: the built-in speakers, headphones, and whichever output is
  // current. Other outputs (a monitor, AirPlay) appear here only while selected on the Mac.
  const a = $derived(store.topics.audio)
  const outs = $derived.by(() => {
    if (!a) return [] as Output[]
    const keep = a.outputs.filter((o) => o.id === a.output || o.kind === 'laptop' || o.kind === 'headphones')
    const rank = (o: Output) => (o.id === a.output ? 0 : o.kind === 'laptop' ? 1 : 2)
    const pick = keep.sort((x, y) => rank(x) - rank(y)).slice(0, 3)
    return pick.sort((x, y) => (x.kind === 'laptop' ? -1 : y.kind === 'laptop' ? 1 : x.name.localeCompare(y.name)))
  })
  const short = (o: Output) => o.kind === 'laptop' ? o.name.replace(/ Speakers$/, '') : o.name.replace(/^WH-1000/, '')
  function pick(o: Output) {
    if (o.id === a?.output) return
    patch('audio', { output: o.id, outputName: o.name })
    act('audio.setOutput', { id: o.id }).catch(() => {})
  }
</script>

<div class="outs" style="--n:{Math.max(1, outs.length)}">
  {#each outs as o (o.id)}
    <button class="o tap" class:on={o.id === a?.output} onclick={() => pick(o)}>
      <Icon name={o.kind} size={18} />
      <span class="n ellipsis">{short(o)}</span>
      {#if o.battery != null}<span class="b" class:low={o.battery <= 20}>· {o.battery}%</span>{/if}
    </button>
  {:else}
    <div class="muted">No outputs</div>
  {/each}
</div>

<style>
  .outs { display: grid; grid-template-columns: repeat(var(--n), 1fr); gap: 4px; background: var(--card-2); border-radius: 14px; padding: 3px; }
  .o { display: flex; align-items: center; justify-content: center; gap: 7px; height: 44px; border-radius: 11px; color: var(--text-2); min-width: 0; padding: 0 8px; }
  .o.on { background: #636366; color: var(--text); }
  .n { font-size: 13px; font-weight: 600; }
  .b { font-size: 12px; color: var(--text-2); font-weight: 600; margin-left: -3px; }
  .b.low { color: var(--red); }
</style>
