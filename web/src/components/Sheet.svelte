<script lang="ts">
  // A centered modal sheet. Tap outside to close.
  let { title, onclose, children }: { title: string; onclose: () => void; children: import('svelte').Snippet } = $props()
</script>

<div class="backdrop" role="presentation" onclick={(e) => { if (e.target === e.currentTarget) onclose() }}>
  <div class="sheet card">
    <div class="head"><span>{title}</span><button class="close tap" onclick={onclose} aria-label="Close">Done</button></div>
    <div class="body scroll">{@render children()}</div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.6); display: grid; place-items: center; z-index: 50; animation: fade 0.2s; }
  .sheet { width: 520px; max-height: 360px; display: flex; flex-direction: column; padding: 14px 14px 10px; animation: pop 0.35s var(--spring); }
  .head { display: flex; justify-content: space-between; align-items: center; font-weight: 700; font-size: 15px; margin-bottom: 8px; }
  .close { color: var(--accent); font-weight: 600; font-size: 14px; height: 36px; padding: 0 8px; }
  .body { flex: 1; min-height: 0; }
  @keyframes fade { from { opacity: 0; } }
  @keyframes pop { from { transform: scale(0.94); opacity: 0; } }
</style>
