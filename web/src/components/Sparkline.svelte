<script lang="ts">
  let { data = [], color = '#0a84ff', max, height = 36, fill = true }:
    { data?: number[]; color?: string; max?: number; height?: number; fill?: boolean } = $props()
  const W = 120
  const path = $derived.by(() => {
    if (data.length < 2) return { line: '', area: '' }
    const m = max ?? Math.max(1, ...data) * 1.15
    const step = W / (data.length - 1)
    const pts = data.map((v, i) => [i * step, height - (Math.min(v, m) / m) * (height - 2) - 1])
    const line = pts.map(([x, y], i) => `${i ? 'L' : 'M'}${x.toFixed(1)} ${y.toFixed(1)}`).join(' ')
    return { line, area: `${line} L${W} ${height} L0 ${height} Z` }
  })
  const id = `g${Math.random().toString(36).slice(2, 8)}`
</script>

<svg viewBox="0 0 {W} {height}" preserveAspectRatio="none" style="height:{height}px">
  <defs>
    <linearGradient {id} x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color={color} stop-opacity="0.35" />
      <stop offset="1" stop-color={color} stop-opacity="0" />
    </linearGradient>
  </defs>
  {#if fill}<path d={path.area} fill="url(#{id})" />{/if}
  <path d={path.line} fill="none" stroke={color} stroke-width="1.6" vector-effect="non-scaling-stroke" stroke-linejoin="round" />
</svg>

<style>svg { width: 100%; display: block; }</style>
