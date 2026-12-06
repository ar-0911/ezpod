<script lang="ts">
  import { store, act, patch, livePosition } from '../lib/store.svelte'
  import { mmss } from '../lib/format'
  import Icon from './Icon.svelte'

  const sp = $derived(store.topics.spotify)
  const playing = $derived(sp?.state === 'playing')
  const pos = $derived(sp ? livePosition(sp.position, sp.positionAt, playing, sp.duration) : 0)
  const pct = $derived(sp && sp.duration ? (pos / sp.duration) * 100 : 0)

  function playpause() {
    if (!sp) return
    patch('spotify', { state: playing ? 'paused' : 'playing', position: pos, positionAt: store.now })
    act('spotify.playpause')
  }
  function seek(e: PointerEvent) {
    if (!sp?.duration) return
    const r = (e.currentTarget as HTMLElement).getBoundingClientRect()
    const p = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)) * sp.duration
    patch('spotify', { position: p, positionAt: store.now })
    act('spotify.seek', { position: p })
  }
</script>

<section class="card np">
  {#if sp?.art}<div class="bg" style="background-image:url({sp.art})"></div>{/if}
  {#if !sp?.running}
    <div class="art empty-art"><Icon name="music" size={44} stroke={1.5} /></div>
    <div class="meta">
      <div class="title">Spotify isn't running</div>
      <div class="artist muted">Open it to see what's playing</div>
    </div>
    <button class="open tap" onclick={() => act('spotify.open')}>Open Spotify</button>
  {:else}
    <img class="art" src={sp.art} alt="" draggable="false" />
    <div class="meta">
      <div class="title ellipsis">{sp.title || 'Nothing playing'}</div>
      <div class="artist ellipsis">{sp.artist}</div>
      <div class="album ellipsis">{sp.album}</div>
    </div>
    <div class="progress" role="presentation" onpointerdown={seek}>
      <div class="bar"><div class="fill" style="width:{pct}%"></div></div>
      <div class="times"><span>{mmss(pos)}</span><span>-{mmss((sp.duration ?? 0) - pos)}</span></div>
    </div>
    <div class="controls">
      <button class="icon-btn tap" class:on={sp.shuffle} onclick={() => { patch('spotify', { shuffle: !sp.shuffle }); act('spotify.shuffle') }} aria-label="Shuffle"><Icon name="shuffle" size={19} /></button>
      <button class="icon-btn tap" onclick={() => act('spotify.previous')} aria-label="Previous"><Icon name="prev" size={22} /></button>
      <button class="play tap" onclick={playpause} aria-label="Play or pause"><Icon name={playing ? 'pause' : 'play'} size={24} /></button>
      <button class="icon-btn tap" onclick={() => act('spotify.next')} aria-label="Next"><Icon name="next" size={22} /></button>
      <button class="icon-btn tap" class:liked={sp.liked} onclick={() => { patch('spotify', { liked: !sp.liked }); act('spotify.like') }} aria-label="Like">
        <Icon name={sp.liked ? 'heartFill' : 'heart'} size={19} />
      </button>
    </div>
  {/if}
</section>

<style>
  .np { display: flex; flex-direction: column; align-items: stretch; padding: 14px; }
  .bg { position: absolute; inset: -40px; background-size: cover; background-position: center; filter: blur(40px) saturate(1.4); opacity: 0.28; }
  .np > :not(.bg) { position: relative; }
  .art { width: 150px; height: 150px; border-radius: 14px; object-fit: cover; align-self: center; box-shadow: 0 10px 30px rgba(0,0,0,0.5); background: var(--card-2); }
  .empty-art { display: grid; place-items: center; color: var(--text-3); }
  .meta { margin-top: 12px; min-width: 0; }
  .title { font-size: 16px; font-weight: 700; letter-spacing: -0.01em; }
  .artist { font-size: 14px; color: var(--text-2); margin-top: 2px; }
  .album { font-size: 12px; color: var(--text-3); margin-top: 1px; }
  .progress { margin-top: 10px; padding: 6px 0 0; cursor: pointer; }
  .bar { height: 4px; border-radius: 2px; background: rgba(255,255,255,0.18); overflow: hidden; }
  .fill { height: 100%; background: var(--text); border-radius: 2px; transition: width 0.25s linear; }
  .times { display: flex; justify-content: space-between; font-size: 11px; color: var(--text-3); margin-top: 4px; font-weight: 500; }
  .controls { display: flex; justify-content: space-between; align-items: center; margin-top: auto; }
  .play { width: 52px; height: 52px; border-radius: 50%; background: #fff; color: #000; display: grid; place-items: center; }
  .liked { color: var(--green); }
  .open { margin-top: auto; height: 44px; border-radius: 14px; background: var(--card-2); font-weight: 600; font-size: 14px; }
</style>
