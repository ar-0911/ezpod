<script lang="ts">
  let { options, value, onchange, size = 'md' }:
    { options: { value: string; label: string }[]; value: string; onchange: (v: string) => void; size?: 'sm' | 'md' } = $props()
  const idx = $derived(Math.max(0, options.findIndex((o) => o.value === value)))
</script>

<div class="seg {size}" style="--n:{options.length}; --i:{idx}">
  <div class="thumb"></div>
  {#each options as o (o.value)}
    <button class="opt" class:on={o.value === value} onclick={() => onchange(o.value)}>{o.label}</button>
  {/each}
</div>

<style>
  .seg {
    position: relative; display: grid; grid-template-columns: repeat(var(--n), 1fr);
    background: var(--card-2); border-radius: 10px; padding: 2px; height: 32px;
  }
  .seg.sm { height: 28px; }
  .thumb {
    position: absolute; top: 2px; bottom: 2px; left: 2px; width: calc((100% - 4px) / var(--n));
    transform: translateX(calc(var(--i) * 100%)); background: #636366; border-radius: 8px;
    transition: transform 0.35s var(--spring);
  }
  .opt { position: relative; font-size: 13px; font-weight: 600; color: var(--text-2); padding: 0 10px; white-space: nowrap; }
  .opt.on { color: var(--text); }
  .sm .opt { font-size: 12px; }
</style>
