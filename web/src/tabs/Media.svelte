<script lang="ts">
  import { store, act, patch, livePosition } from '../lib/store.svelte'
  import { mmss } from '../lib/format'
  import Icon from '../components/Icon.svelte'
  import OutputSwitch from '../components/OutputSwitch.svelte'

  const sp = $derived(store.topics.spotify)
  const playing = $derived(sp?.state === 'playing')
  let scrub = $state<number | null>(null)
  const pos = $derived(scrub ?? (sp ? livePosition(sp.position, sp.positionAt, playing, sp.duration) : 0))
  const pct = $derived(sp?.duration ? Math.min(100, (pos / sp.duration) * 100) : 0)

  let bar = $state<HTMLDivElement>()!
  function at(e: PointerEvent) {
    const r = bar.getBoundingClientRect()
    return Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)) * (sp?.duration ?? 0)
  }
  function down(e: PointerEvent) { if (!sp?.duration) return; bar.setPointerCapture(e.pointerId); scrub = at(e) }
  function move(e: PointerEvent) { if (scrub != null) scrub = at(e) }
  function up() {
    if (scrub == null) return
    const p = scrub
    patch('spotify', { position: p, positionAt: store.now })
    act('spotify.seek', { position: p }).catch(() => {})
    scrub = null
  }
  function playpause() {
    if (!sp) return
    patch('spotify', { state: playing ? 'paused' : 'playing', position: pos, positionAt: store.now })
    act('spotify.playpause').catch(() => {})
  }

  const b = $derived(store.topics.browser)
  const tab = $derived(b?.tab)
  const ytPos = $derived(tab ? livePosition(tab.position, tab.positionAt, !!tab.playing, tab.duration) : 0)
  function yt(cmd: string) {
    if (tab && cmd === 'playpause' && tab.playing != null) patch('browser', { tab: { ...tab, playing: !tab.playing, position: ytPos, positionAt: store.now } })
    act('browser.media', { cmd }).catch(() => {})
  }
</script>

<div class="media">
  <section class="card player">
    {#if sp?.art}<div class="bg" style="background-image:url({sp.art})"></div>{/if}
    {#if !sp?.running}
      <div class="empty">
        <Icon name="music" size={40} stroke={1.5} />
        <p>Spotify isn't running.</p>
        <button class="open tap" onclick={() => act('spotify.open')}>Open Spotify</button>
      </div>
    {:else}
      <div class="top">
        <img class="art" src={sp.art} alt="" draggable="false" />
        <div class="info">
          <div class="title">{sp.title}</div>
          <div class="artist ellipsis">{sp.artist}</div>
        </div>
      </div>
      <div class="scrubber">
        <div class="track" bind:this={bar} role="slider" aria-label="Position" aria-valuenow={Math.round(pos)} tabindex="0"
          onpointerdown={down} onpointermove={move} onpointerup={up} onpointercancel={up}>
          <div class="rail"><div class="fill" style="width:{pct}%"></div></div>
          <div class="knob" class:active={scrub != null} style="left:{pct}%"></div>
        </div>
        <div class="times"><span>{mmss(pos)}</span><span>-{mmss((sp.duration ?? 0) - pos)}</span></div>
      </div>
      <div class="transport">
        <button class="small tap" class:on={sp.shuffle} onclick={() => { patch('spotify', { shuffle: !sp.shuffle }); act('spotify.shuffle') }} aria-label="Shuffle"><Icon name="shuffle" size={20} /></button>
        <button class="big tap" onclick={() => act('spotify.previous')} aria-label="Previous"><Icon name="prev" size={30} /></button>
        <button class="play tap" onclick={playpause} aria-label="Play or pause"><Icon name={playing ? 'pause' : 'play'} size={30} /></button>
        <button class="big tap" onclick={() => act('spotify.next')} aria-label="Next"><Icon name="next" size={30} /></button>
        <button class="small tap" class:on={sp.repeating} onclick={() => { patch('spotify', { repeating: !sp.repeating }); act('spotify.repeat') }} aria-label="Repeat"><Icon name="repeat" size={20} /></button>
        <button class="small like tap" class:on={sp.liked} onclick={() => { patch('spotify', { liked: !sp.liked }); act('spotify.like') }} aria-label="Like"><Icon name={sp.liked ? 'heartFill' : 'heart'} size={20} /></button>
      </div>
    {/if}
  </section>

  <div class="side">
    <section class="card out">
      <OutputSwitch />
    </section>

    <section class="card yt">
      <div class="card-title"><Icon name="youtube" size={15} /> YouTube
        {#if tab?.duration}<span class="yt-state">{mmss(ytPos)} / {mmss(tab.duration)}</span>{/if}
      </div>
      {#if tab}
        <div class="yt-title ellipsis">{tab.title}</div>
        <div class="yt-ctl">
          <button class="yb tap" onclick={() => yt('back10')} aria-label="Back 10 seconds"><Icon name="back10" size={22} /></button>
          <button class="yb main tap" onclick={() => yt('playpause')} aria-label="Play or pause"><Icon name={tab.playing ? 'pause' : 'play'} size={20} /></button>
          <button class="yb tap" onclick={() => yt('fwd10')} aria-label="Forward 10 seconds"><Icon name="fwd10" size={22} /></button>
          <button class="yb tap" onclick={() => yt('fullscreen')} aria-label="Fullscreen"><Icon name="maximize" size={20} /></button>
        </div>
      {:else}
        <div class="hint">{b?.running ? 'No YouTube tab open.' : `${b?.app ?? 'Dia'} isn't running.`}</div>
      {/if}
    </section>
  </div>
</div>

<style>
  .media { display: grid; grid-template-columns: 1fr 320px; gap: var(--gap); height: 100%; }
  .player { display: flex; flex-direction: column; padding: 20px; }
  .player > :not(.bg) { position: relative; }
  .bg { position: absolute; inset: -60px; background-size: cover; background-position: center; filter: blur(50px) saturate(1.5); opacity: 0.3; }
  .top { display: flex; gap: 20px; align-items: flex-end; }
  .art { width: 176px; height: 176px; border-radius: 16px; object-fit: cover; box-shadow: 0 14px 40px rgba(0,0,0,0.55); flex: none; background: var(--card-2); }
  .info { min-width: 0; display: flex; flex-direction: column; padding-bottom: 6px; }
  .title { font-size: 24px; font-weight: 700; letter-spacing: -0.02em; line-height: 1.15; display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
  .artist { font-size: 16px; color: var(--text-2); margin-top: 4px; }
  .scrubber { margin-top: 16px; }
  .track { position: relative; height: 24px; display: flex; align-items: center; touch-action: none; cursor: pointer; }
  .rail { width: 100%; height: 6px; border-radius: 3px; background: rgba(255,255,255,0.18); overflow: hidden; }
  .fill { height: 100%; background: var(--text); }
  .knob { position: absolute; top: 50%; width: 16px; height: 16px; border-radius: 50%; background: #fff; transform: translate(-50%, -50%); box-shadow: 0 2px 8px rgba(0,0,0,0.5); transition: width 0.2s var(--spring), height 0.2s var(--spring); }
  .knob.active { width: 24px; height: 24px; }
  .times { display: flex; justify-content: space-between; font-size: 12px; color: var(--text-3); font-weight: 500; }
  .transport { display: flex; justify-content: center; align-items: center; gap: 22px; margin-top: auto; }
  .small { width: 44px; height: 44px; display: grid; place-items: center; border-radius: 22px; color: var(--text-3); }
  .small.on { color: var(--accent); }
  .big { width: 56px; height: 56px; display: grid; place-items: center; border-radius: 28px; }
  .play { width: 68px; height: 68px; border-radius: 50%; background: #fff; color: #000; display: grid; place-items: center; }
  .empty p { margin: 8px 0 12px; }
  .open { height: 44px; padding: 0 18px; border-radius: 14px; background: var(--card-2); font-weight: 600; color: var(--text); }

  .side { display: grid; grid-template-rows: auto minmax(0, 1fr); gap: var(--gap); min-height: 0; }
  .hint { font-size: 12px; color: var(--text-3); line-height: 1.4; }
  .yt { display: flex; flex-direction: column; }
  .yt .card-title :global(svg) { color: #ff0033; }
  .yt-title { font-size: 14px; font-weight: 600; }
  .yt-state { font-size: 12px; color: var(--text-3); font-weight: 500; margin-left: auto; }
  .yt-ctl { display: grid; grid-template-columns: repeat(4, 1fr); gap: 6px; margin-top: auto; padding-top: 6px; }
  .yb { height: 44px; border-radius: 14px; background: var(--card-2); display: grid; place-items: center; }
  .yb.main { background: #fff; color: #000; }
</style>
