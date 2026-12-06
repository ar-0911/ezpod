<script lang="ts">
  import { store, act, patch } from '../lib/store.svelte'
  import { mmss } from '../lib/format'
  import { hold } from '../lib/actions'
  import Icon from '../components/Icon.svelte'
  import OutputSwitch from '../components/OutputSwitch.svelte'
  import FillSlider from '../components/FillSlider.svelte'

  const o = $derived(store.topics.onair!)
  const a = $derived(store.topics.audio)
  const dur = $derived(o.since ? (store.now - o.since) / 1000 : 0)
  // The meeting app's own mute state isn't readable; track what we sent, seeded from the system mic.
  let muted = $state(false)
  let camOff = $state(false)
  $effect(() => { muted = o.micMuted })

  async function send(action: string) {
    if (action === 'mute') muted = !muted
    if (action === 'camera') camOff = !camOff
    await act(`meeting.${action}`).catch(() => {
      if (action === 'mute') muted = !muted
      if (action === 'camera') camOff = !camOff
    })
  }
  let leaving = $state(false)
</script>

<div class="meeting">
  <div class="glow"></div>
  <header>
    <div class="who">
      <span class="app">{o.app ?? 'Meeting'}</span>
      {#if o.title}<span class="title ellipsis">{o.title}</span>{/if}
    </div>
    <div class="right">
      <span class="dur">{mmss(dur)}</span>
      <button class="hide tap" onclick={() => (store.meetingDismissed = true)}><Icon name="chevronDown" size={16} /> Hide</button>
    </div>
  </header>

  <div class="body">
    <div class="buttons">
      <button class="b white tap" class:active={muted} onclick={() => send('mute')} disabled={!o.supports.mute}>
        <Icon name={muted ? 'micOff' : 'mic'} size={34} stroke={1.8} />
        <span>{muted ? 'Unmute' : 'Mute'}</span>
      </button>
      <button class="b tap" class:active={camOff} onclick={() => send('camera')} disabled={!o.supports.camera}>
        <Icon name={camOff ? 'video' : 'videoOff'} size={34} stroke={1.8} />
        <span>{camOff ? 'Camera on' : 'Camera off'}</span>
      </button>
      <button class="b tap" onclick={() => send('share')} disabled={!o.supports.share}>
        <Icon name="share" size={34} stroke={1.8} />
        <span>Share screen</span>
      </button>
      <button class="b red" class:leaving disabled={!o.supports.leave}
        use:hold={{ ms: 900, onhold: () => { leaving = true; send('leave').finally(() => (leaving = false)) } }}>
        <Icon name="phoneOff" size={34} stroke={1.8} />
        <span>Leave</span>
        <small>Hold</small>
      </button>
    </div>

    <div class="side">
      <section class="onair">
        <div class="oa"><span class="dot"></span>ON AIR</div>
        <div class="srcs">
          <span class:live={o.camera}><Icon name={o.camera ? 'video' : 'videoOff'} size={15} /> Camera</span>
          <span class:live={o.mic}><Icon name={o.mic ? 'mic' : 'micOff'} size={15} /> Mic</span>
        </div>
      </section>
      <section class="card mini">
        <div class="card-title">Audio output</div>
        <OutputSwitch />
      </section>
      <section class="card mini">
        <div class="card-title">Call volume</div>
        <FillSlider height={44} icon="volume" value={a?.muted ? 0 : (a?.volume ?? 0)} disabled={!a}
          onchange={(v) => { patch('audio', { volume: v, muted: false }); act('audio.setVolume', { value: v }).catch(() => {}) }} />
      </section>
    </div>
  </div>
</div>

<style>
  .meeting { position: fixed; inset: 0; background: #000; z-index: 40; padding: 12px 14px 14px; display: flex; flex-direction: column; gap: 10px; animation: in 0.35s var(--spring); }
  .glow { position: absolute; inset: 0; pointer-events: none; box-shadow: inset 0 0 0 2px rgba(255, 69, 58, 0.55), inset 0 0 70px rgba(255, 69, 58, 0.4); animation: breathe 3s ease-in-out infinite; }
  header { display: flex; justify-content: space-between; align-items: center; height: 36px; position: relative; }
  .who { display: flex; align-items: baseline; gap: 10px; min-width: 0; }
  .app { font-size: 17px; font-weight: 700; }
  .title { font-size: 15px; color: var(--text-2); max-width: 420px; }
  .right { display: flex; align-items: center; gap: 14px; }
  .dur { font-size: 17px; font-weight: 600; color: var(--red); }
  .hide { display: inline-flex; align-items: center; gap: 4px; height: 36px; padding: 0 12px; border-radius: 18px; background: var(--card-2); font-size: 13px; font-weight: 600; color: var(--text-2); }
  .body { flex: 1; display: grid; grid-template-columns: 1fr 300px; gap: 10px; min-height: 0; position: relative; }
  .buttons { display: grid; grid-template-columns: 1fr 1fr; grid-template-rows: 1fr 1fr; gap: 10px; }
  .b {
    position: relative; overflow: hidden; border-radius: 24px; background: var(--card); border: 1px solid var(--border);
    display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; font-size: 17px; font-weight: 600;
  }
  .b:disabled { opacity: 0.3; }
  .b.white { background: #fff; color: #000; }
  .b.white.active { background: var(--orange); }
  .b.active:not(.white) { background: var(--card-3); }
  .b.red { background: var(--red); color: #fff; transition: transform 0.35s var(--spring); }
  .b.red:active { transform: scale(0.97); }
  .b.red small { font-size: 11px; opacity: 0.8; font-weight: 600; letter-spacing: 0.06em; text-transform: uppercase; }
  .b.red::before { content: ''; position: absolute; inset: 0; background: rgba(0, 0, 0, 0.25); transform-origin: left; transform: scaleX(0); }
  .b.red:global(.holding)::before { transform: scaleX(1); transition: transform var(--hold-ms) linear; }
  .b.red.leaving { opacity: 0.6; }
  .side { display: grid; grid-template-rows: 1fr auto auto; gap: 10px; min-height: 0; }
  .onair { border-radius: 22px; background: var(--red); display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px; }
  .oa { font-size: 30px; font-weight: 800; letter-spacing: 0.1em; display: flex; align-items: center; gap: 12px; }
  .oa .dot { width: 14px; height: 14px; border-radius: 50%; background: #fff; animation: pulse 1.4s infinite; }
  .srcs { display: flex; gap: 14px; font-size: 13px; font-weight: 600; }
  .srcs span { display: inline-flex; align-items: center; gap: 5px; opacity: 0.55; }
  .srcs span.live { opacity: 1; }
  .mini { padding: 10px 12px; }
  .mini .card-title { margin-bottom: 6px; }
  @keyframes pulse { 50% { opacity: 0.3; } }
  @keyframes breathe { 50% { opacity: 0.65; } }
  @keyframes in { from { opacity: 0; transform: scale(1.03); } }
</style>
