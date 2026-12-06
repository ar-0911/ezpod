<script lang="ts">
  import { store } from '../lib/store.svelte'
</script>

<div class="toasts">
  {#each store.toasts as t (t.id)}
    <div class="toast {t.kind}">{t.text}</div>
  {/each}
</div>

<style>
  .toasts { position: fixed; left: 50%; bottom: 16px; transform: translateX(-50%); display: flex; flex-direction: column; gap: 6px; z-index: 100; pointer-events: none; align-items: center; }
  .toast {
    background: rgba(44, 44, 46, 0.96); border: 1px solid var(--border); color: var(--text); font-size: 13px; font-weight: 500;
    padding: 9px 14px; border-radius: 14px; max-width: 600px; box-shadow: 0 8px 30px rgba(0, 0, 0, 0.6);
    animation: in 0.35s var(--spring);
  }
  .toast.error { border-color: rgba(255, 69, 58, 0.4); }
  @keyframes in { from { transform: translateY(12px) scale(0.96); opacity: 0; } }
</style>
