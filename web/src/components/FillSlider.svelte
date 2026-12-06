<script lang="ts">
  import Icon from './Icon.svelte'
  // A large touch slider whose fill shows the value (like Control Center). Sends while dragging, throttled.
  let { value = 0, icon = 'volume', label = '', disabled = false, color = '#f5f5f7', height = 48, onchange }:
    { value?: number; icon?: string; label?: string; disabled?: boolean; color?: string; height?: number; onchange: (v: number) => void } = $props()

  let el: HTMLDivElement
  let dragging = $state(false)
  let local = $state(0)
  let last = 0
  let pendingSend: number | null = null
  const shown = $derived(dragging ? local : value)

  function at(e: PointerEvent) {
    const r = el.getBoundingClientRect()
    return Math.max(0, Math.min(1, (e.clientX - r.left) / r.width))
  }
  function send(v: number, force = false) {
    const now = performance.now()
    if (force || now - last > 80) { last = now; onchange(Math.round(v * 100) / 100); pendingSend = null }
    else pendingSend = v
  }
  function down(e: PointerEvent) {
    if (disabled) return
    el.setPointerCapture(e.pointerId)
    dragging = true; local = at(e); send(local)
  }
  function move(e: PointerEvent) { if (dragging) { local = at(e); send(local) } }
  function up() {
    if (!dragging) return
    send(pendingSend ?? local, true)
    // Hold the local value briefly so the thumb doesn't jump back before the Mac reports the new level.
    setTimeout(() => (dragging = false), 600)
  }
</script>

<div class="slider" class:disabled bind:this={el} style="height:{height}px" role="slider" aria-label={label}
  aria-valuenow={Math.round(shown * 100)} tabindex="0"
  onpointerdown={down} onpointermove={move} onpointerup={up} onpointercancel={up}>
  <div class="fill" style="width:{Math.max(shown * 100, 0)}%; background:{color}"></div>
  <span class="icon"><Icon name={icon} size={20} /></span>
  {#if label}<span class="label">{label}</span>{/if}
  <span class="pct">{Math.round(shown * 100)}</span>
</div>

<style>
  .slider {
    position: relative; border-radius: 16px; background: var(--card-2); overflow: hidden; touch-action: none;
    display: flex; align-items: center; gap: 8px; padding: 0 14px; cursor: pointer;
  }
  .slider.disabled { opacity: 0.35; }
  .fill { position: absolute; inset: 0 auto 0 0; border-radius: 0; transition: width 0.12s; }
  .icon, .label, .pct { position: relative; mix-blend-mode: difference; color: #fff; }
  .label { font-size: 14px; font-weight: 600; flex: 1; }
  .pct { font-size: 13px; font-weight: 600; margin-left: auto; }
  .icon { display: grid; place-items: center; }
</style>
