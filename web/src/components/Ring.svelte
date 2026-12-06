<script lang="ts">
  let { progress = 0, size = 150, stroke = 10, color = '#ff9f0a', children }:
    { progress?: number; size?: number; stroke?: number; color?: string; children?: import('svelte').Snippet } = $props()
  const r = $derived((size - stroke) / 2)
  const c = $derived(2 * Math.PI * r)
</script>

<div class="ring" style="width:{size}px;height:{size}px">
  <svg width={size} height={size}>
    <circle cx={size / 2} cy={size / 2} r={r} stroke="#2c2c2e" stroke-width={stroke} fill="none" />
    <circle cx={size / 2} cy={size / 2} r={r} stroke={color} stroke-width={stroke} fill="none" stroke-linecap="round"
      stroke-dasharray={c} stroke-dashoffset={c * (1 - Math.max(0, Math.min(1, progress)))}
      transform="rotate(-90 {size / 2} {size / 2})" style="transition: stroke-dashoffset 0.4s linear" />
  </svg>
  <div class="center">{@render children?.()}</div>
</div>

<style>
  .ring { position: relative; flex: none; }
  .center { position: absolute; inset: 0; display: grid; place-items: center; text-align: center; }
</style>
