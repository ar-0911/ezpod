<script lang="ts">
  import { store, act, patch } from '../lib/store.svelte'
  import FillSlider from './FillSlider.svelte'
  import TogglePill from './TogglePill.svelte'

  const a = $derived(store.topics.audio)
  const d = $derived(store.topics.display)
  const f = $derived(store.topics.focus)
  const focusMode = $derived(f?.modes[0]?.label ?? 'Do Not Disturb')

  function toggleFocus() {
    const next = f?.current ? null : focusMode
    patch('focus', { current: next })
    act('focus.set', { mode: next }).catch(() => {})
  }
  function toggleMic() {
    if (!a) return
    patch('audio', { mic: { ...a.mic, muted: !a.mic.muted } })
    act('audio.toggleMic', { muted: !a.mic.muted }).catch(() => {})
  }
</script>

<section class="card quick">
  <FillSlider height={40} icon={a?.muted || (a?.volume ?? 0) === 0 ? 'volumeX' : 'volume'} label="Volume" value={a?.muted ? 0 : (a?.volume ?? 0)}
    disabled={!a} onchange={(v) => { patch('audio', { volume: v, muted: false }); act('audio.setVolume', { value: v }).catch(() => {}) }} />
  <FillSlider height={40} icon="sun" label="Brightness" value={d?.brightness ?? 0} disabled={d?.brightness == null}
    onchange={(v) => { patch('display', { brightness: v }); act('display.setBrightness', { value: v }).catch(() => {}) }} />
  <div class="toggles">
    <TogglePill icon={a?.mic.muted ? 'micOff' : 'mic'} label="Mic" sub={a?.mic.muted ? 'Muted' : 'On'} on={a?.mic.muted} color="var(--orange)"
      disabled={!a?.mic.available} onclick={toggleMic} />
    <TogglePill icon="moon" label="Focus" sub={f?.current ?? 'Off'} on={!!f?.current} color="var(--purple)" onclick={toggleFocus} />
  </div>
</section>

<style>
  .quick { display: flex; flex-direction: column; gap: 7px; padding: 12px; }
  .toggles { display: grid; grid-template-columns: 1fr 1fr; gap: 7px; flex: 1; }
</style>
