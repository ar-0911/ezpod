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
  <FillSlider height={56} icon={a?.muted || (a?.volume ?? 0) === 0 ? 'volumeX' : 'volume'} label="Volume" value={a?.muted ? 0 : (a?.volume ?? 0)}
    disabled={!a} onchange={(v) => { patch('audio', { volume: v, muted: false }); act('audio.setVolume', { value: v }).catch(() => {}) }} />
  <FillSlider height={56} icon="sun" label="Brightness" value={d?.brightness ?? 0} disabled={d?.brightness == null}
    onchange={(v) => { patch('display', { brightness: v }); act('display.setBrightness', { value: v }).catch(() => {}) }} />
  <div class="toggles">
    <TogglePill stack icon={a?.mic.muted ? 'micOff' : 'mic'} label={a?.mic.muted ? 'Muted' : 'Mic'} on={a?.mic.muted}
      disabled={!a?.mic.available} onclick={toggleMic} />
    <TogglePill stack icon="moon" label={f?.current ?? 'Focus'} on={!!f?.current} onclick={toggleFocus} />
  </div>
</section>

<style>
  .quick { display: flex; flex-direction: column; gap: 10px; }
  .toggles { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; flex: 1; }
</style>
