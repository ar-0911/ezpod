<script lang="ts">
  import Icon from './Icon.svelte'
  // A 2x2-grid toggle: icon + label, colored when on.
  let { icon, label, on = false, color = 'var(--accent)', disabled = false, sub = '', stack = false, onclick }:
    { icon: string; label: string; on?: boolean; color?: string; disabled?: boolean; sub?: string; stack?: boolean; onclick: () => void } = $props()
</script>

<button class="tp tap" class:on class:disabled class:stack style="--c:{color}" {onclick}>
  <span class="ic"><Icon name={icon} size={18} /></span>
  <span class="txt">
    <span class="l ellipsis">{label}</span>
    {#if sub}<span class="s ellipsis">{sub}</span>{/if}
  </span>
</button>

<style>
  .tp {
    display: flex; align-items: center; gap: 9px; padding: 0 10px; min-height: 48px; height: 100%;
    border-radius: 16px; background: var(--card-2); text-align: left; min-width: 0;
  }
  .ic { width: 30px; height: 30px; border-radius: 15px; display: grid; place-items: center; background: var(--card-3); flex: none; color: var(--text); transition: background 0.2s, color 0.2s; }
  .on .ic { background: var(--c); color: #fff; }
  .on { background: color-mix(in srgb, var(--c) 18%, var(--card-2)); }
  .txt { display: flex; flex-direction: column; min-width: 0; }
  .l { font-size: 13px; font-weight: 600; }
  .s { font-size: 11px; color: var(--text-3); }
  .stack { flex-direction: column; align-items: flex-start; justify-content: space-between; padding: 9px 10px; gap: 4px; }
  .stack .l { white-space: normal; display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; line-height: 1.2; }
  .stack .txt { width: 100%; }
</style>
