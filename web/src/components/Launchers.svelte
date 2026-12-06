<script lang="ts">
  import { store, act } from '../lib/store.svelte'
  import type { Launcher } from '../lib/types'
  import AppGlyph from './AppGlyph.svelte'
  import Sheet from './Sheet.svelte'
  import Icon from './Icon.svelte'

  const tiles = $derived((store.topics.launchers ?? []).slice(0, 8))
  let sheet = $state<'shortcut' | 'add' | null>(null)
  let flash = $state<string | null>(null)
  const glyphs: Record<string, string> = { youtube: 'youtube', terminal: 'terminal', vscode: 'code', whatsapp: 'message', shortcut: 'bolt', spotify: 'music', dia: 'globe' }

  async function open(l: Launcher) {
    if (l.kind === 'add') { sheet = 'add'; return }
    if (l.kind === 'shortcut' && !l.target) { sheet = 'shortcut'; return }
    flash = l.id
    setTimeout(() => (flash = null), 600)
    await act('launcher.open', { id: l.id }).catch(() => {})
  }
  async function runShortcut(name: string) {
    sheet = null
    await act('shortcut.run', { name }).catch(() => {})
  }
</script>

<section class="card launchers">
  <div class="grid">
    {#each tiles as l (l.id)}
      <button class="tile tap" class:flash={flash === l.id} class:disabled={!l.installed} onclick={() => open(l)}>
        {#if l.kind === 'add'}
          <span class="add"><Icon name="plus" size={22} /></span>
        {:else}
          <AppGlyph src={l.icon} color={l.color} glyph={glyphs[l.id] ?? 'globe'} size={44} />
        {/if}
        <span class="label ellipsis">{l.label}</span>
      </button>
    {/each}
  </div>
</section>

{#if sheet === 'shortcut'}
  <Sheet title="Run a Shortcut" onclose={() => (sheet = null)}>
    {#if (store.topics.shortcuts?.all ?? []).length === 0}
      <div class="empty">No Shortcuts found on the Mac.</div>
    {:else}
      <div class="list">
        {#each store.topics.shortcuts?.all ?? [] as name}
          <button class="row tap" onclick={() => runShortcut(name)}><Icon name="bolt" size={16} /> <span class="ellipsis">{name}</span></button>
        {/each}
      </div>
    {/if}
  </Sheet>
{/if}

{#if sheet === 'add'}
  <Sheet title="Add a launcher" onclose={() => (sheet = null)}>
    <p class="help">Launchers live in <b>config.json</b> on the Mac (ezpod menu → Open Config…). Add an entry to <code>launchers</code>, e.g.</p>
    <pre>{`{ "id": "notes", "label": "Notes", "kind": "app",
  "target": "com.apple.Notes" }`}</pre>
    <p class="help">Kinds: <b>app</b> (bundle id), <b>url</b> (optional <code>app</code> bundle id), <b>shortcut</b> (Shortcut name). Then choose Reload Config.</p>
    <button class="cfg tap" onclick={() => act('config.open')}>Open config on the Mac</button>
  </Sheet>
{/if}

<style>
  .launchers { padding: 10px 10px; }
  .grid { display: grid; grid-template-columns: repeat(4, 1fr); grid-template-rows: repeat(2, 1fr); gap: 4px; height: 100%; }
  .tile { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 6px; border-radius: 16px; min-width: 0; padding: 2px; }
  .tile.flash { background: var(--card-2); }
  .label { font-size: 11px; font-weight: 500; color: var(--text-2); max-width: 100%; }
  .add { width: 44px; height: 44px; border-radius: 11px; border: 1.5px dashed #48484a; display: grid; place-items: center; color: var(--text-3); }
  .list { display: grid; grid-template-columns: 1fr 1fr; gap: 6px; }
  .row { display: flex; align-items: center; gap: 8px; height: 44px; padding: 0 12px; border-radius: 12px; background: var(--card-2); font-size: 14px; color: var(--text); text-align: left; min-width: 0; }
  .row :global(svg) { color: var(--orange); flex: none; }
  .help { font-size: 13px; color: var(--text-2); line-height: 1.45; margin: 0 0 8px; }
  pre { background: var(--card-2); border-radius: 10px; padding: 10px; font-size: 12px; margin: 0 0 8px; color: var(--text); }
  code { font-size: 12px; }
  .cfg { height: 44px; padding: 0 16px; border-radius: 12px; background: var(--accent); font-weight: 600; font-size: 14px; }
</style>
