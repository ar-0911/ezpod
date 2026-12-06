<script lang="ts">
  import Icon from './Icon.svelte'
  // App icon from the Mac when we have one, else a colored rounded tile with a glyph.
  let { src, color = '#3a3a3c', glyph = 'globe', size = 46 }: { src?: string | null; color?: string; glyph?: string; size?: number } = $props()
  let broken = $state(false)
</script>

{#if src && !broken}
  <img {src} alt="" width={size} height={size} style="width:{size}px;height:{size}px" onerror={() => (broken = true)} draggable="false" />
{:else}
  <span class="g" style="width:{size}px;height:{size}px;background:{color};border-radius:{size * 0.24}px">
    <Icon name={glyph} size={size * 0.5} stroke={2} />
  </span>
{/if}

<style>
  img { display: block; object-fit: contain; }
  .g { display: grid; place-items: center; color: #fff; flex: none; }
</style>
