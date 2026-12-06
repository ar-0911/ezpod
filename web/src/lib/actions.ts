/** Long-press: calls `onhold` after `ms`, or `ontap` on a short press. Adds `.holding` while held. */
export function hold(node: HTMLElement, opts: { ms?: number; onhold: () => void; ontap?: () => void }) {
  let timer = 0, held = false, start = { x: 0, y: 0 }, active = false
  let o = opts
  const down = (e: PointerEvent) => {
    active = true; held = false; start = { x: e.clientX, y: e.clientY }
    node.classList.add('holding')
    node.style.setProperty('--hold-ms', `${o.ms ?? 600}ms`)
    timer = window.setTimeout(() => { held = true; node.classList.remove('holding'); navigator.vibrate?.(30); o.onhold() }, o.ms ?? 600)
  }
  const cancel = () => { active = false; clearTimeout(timer); node.classList.remove('holding') }
  const up = () => {
    if (!active) return
    cancel()
    if (!held) o.ontap?.()
  }
  const move = (e: PointerEvent) => { if (active && Math.hypot(e.clientX - start.x, e.clientY - start.y) > 12) cancel() }
  node.addEventListener('pointerdown', down)
  node.addEventListener('pointerup', up)
  node.addEventListener('pointerleave', cancel)
  node.addEventListener('pointercancel', cancel)
  node.addEventListener('pointermove', move)
  node.addEventListener('contextmenu', (e) => e.preventDefault())
  return {
    update(n: typeof opts) { o = n },
    destroy() { clearTimeout(timer) },
  }
}
