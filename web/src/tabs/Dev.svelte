<script lang="ts">
  import { store, act, patch } from '../lib/store.svelte'
  import { ago, mmss } from '../lib/format'
  import Segmented from '../components/Segmented.svelte'
  import Ring from '../components/Ring.svelte'
  import Icon from '../components/Icon.svelte'

  const prs = $derived(store.topics['dev.prs'])
  const svc = $derived(store.topics['dev.services'])
  const tm = $derived(store.topics.timer)

  const label: Record<string, string> = { passing: 'Passing', running: 'Running', failed: 'Failed', merged: 'Merged', closed: 'Closed', open: 'Open' }
  const color: Record<string, string> = { passing: 'var(--green)', running: 'var(--orange)', failed: 'var(--red)', merged: 'var(--purple)', closed: 'var(--text-3)', open: 'var(--accent)' }

  const elapsed = $derived(tm ? tm.elapsed + (tm.running ? Math.max(0, store.now - tm.at) / 1000 : 0) : 0)
  const shown = $derived(!tm ? 0 : tm.mode === 'stopwatch' ? elapsed : Math.max(0, tm.duration - elapsed))
  const progress = $derived(!tm ? 0 : tm.mode === 'stopwatch' ? (elapsed % 60) / 60 : tm.duration ? Math.min(1, elapsed / tm.duration) : 0)
  const presets = $derived(tm?.mode === 'focus' ? [15, 25, 50] : [1, 5, 10])

  let refreshing = $state(false)
  async function refresh() {
    refreshing = true
    await act('dev.refresh').catch(() => {})
    refreshing = false
  }
  function toggleTimer() {
    if (!tm) return
    patch('timer', { running: !tm.running, elapsed, at: store.now })
    act('timer.toggle').catch(() => {})
  }
</script>

<div class="dev">
  <section class="card prs">
    <div class="head">
      <span class="card-title"><Icon name="pr" size={14} /> Pull requests</span>
      <button class="refresh tap" class:spin={refreshing} onclick={refresh} aria-label="Refresh"><Icon name="refresh" size={15} /></button>
    </div>
    <div class="list scroll">
      {#each prs?.items ?? [] as pr (pr.repo + pr.number)}
        <div class="pr">
          <span class="dot" style="background:{color[pr.status]}" class:pulse={pr.status === 'running'}></span>
          <div class="pt">
            <div class="title ellipsis">{pr.draft ? '[Draft] ' : ''}{pr.title}</div>
            <div class="meta ellipsis">{pr.repo.split('/')[1]}#{pr.number} · {ago(pr.updatedAt)} · <span class="add">+{pr.additions}</span> <span class="del">−{pr.deletions}</span>{pr.review === 'APPROVED' ? ' · Approved' : pr.review === 'CHANGES_REQUESTED' ? ' · Changes requested' : ''}</div>
          </div>
          <span class="status" style="color:{color[pr.status]}">{label[pr.status]}</span>
        </div>
      {:else}
        <div class="empty">{prs?.error ?? (prs ? 'No pull requests' : 'Loading…')}</div>
      {/each}
    </div>
  </section>

  <section class="card services">
    <div class="card-title"><Icon name="server" size={14} /> Services</div>
    <div class="list scroll">
      {#each svc?.items ?? [] as s (s.id)}
        <div class="svc">
          <span class="sic"><Icon name={s.kind === 'docker' ? 'box' : 'terminal'} size={16} /></span>
          <div class="st"><div class="name ellipsis">{s.name}</div><div class="meta ellipsis">{s.detail ?? ''}</div></div>
          <button class="switch" class:on={s.running} aria-label="Toggle {s.name}" role="switch" aria-checked={s.running}
            onclick={() => { const items = svc!.items.map((x) => x.id === s.id ? { ...x, running: !x.running } : x); patch('dev.services', { items }); act('service.toggle', { id: s.id, on: !s.running }) }}>
            <span class="knob"></span>
          </button>
        </div>
      {:else}
        <div class="empty"><span>Add local commands under <b>services</b> in config.json.{svc?.docker === 'notRunning' ? ' Docker is not running.' : ''}</span></div>
      {/each}
      {#if (svc?.items.length ?? 0) > 0 && svc?.docker === 'notRunning'}<div class="note">Docker is not running</div>{/if}
    </div>
  </section>

  <section class="card timers">
    <Segmented size="sm" options={[{ value: 'focus', label: 'Focus' }, { value: 'timer', label: 'Timer' }, { value: 'stopwatch', label: 'Stopwatch' }]}
      value={tm?.mode ?? 'focus'} onchange={(m) => act('timer.mode', { mode: m })} />
    <div class="ringwrap">
      <Ring progress={progress} size={150} stroke={9} color="var(--orange)">
        <div>
          <div class="ttime">{mmss(shown)}</div>
          <div class="tlabel">{tm?.running ? (tm.mode === 'stopwatch' ? 'Running' : 'Remaining') : tm?.finishedAt ? 'Done' : 'Paused'}</div>
        </div>
      </Ring>
    </div>
    {#if tm?.mode !== 'stopwatch' && !tm?.running}
      <div class="presets">
        {#each presets as m}<button class="pre tap" class:on={tm?.duration === m * 60} onclick={() => act('timer.set', { seconds: m * 60 })}>{m}m</button>{/each}
      </div>
    {/if}
    <div class="tbtns">
      <button class="tb tap" onclick={() => act('timer.reset')}>Reset</button>
      <button class="tb main tap" class:pause={tm?.running} onclick={toggleTimer}>{tm?.running ? 'Pause' : 'Start'}</button>
    </div>
  </section>
</div>

<style>
  .dev { display: grid; grid-template-columns: 1.3fr 1fr 236px; gap: var(--gap); height: 100%; }
  .prs, .services { display: flex; flex-direction: column; padding: 12px 14px; }
  .head { display: flex; justify-content: space-between; align-items: center; }
  .head .card-title { margin: 0; }
  .refresh { width: 36px; height: 36px; display: grid; place-items: center; color: var(--text-2); border-radius: 18px; }
  .refresh.spin :global(svg) { animation: rot 0.8s linear infinite; }
  .list { flex: 1; min-height: 0; margin-top: 4px; }
  .pr { display: flex; align-items: center; gap: 10px; height: 54px; border-top: 1px solid rgba(255,255,255,0.05); }
  .pr:first-child { border-top: 0; }
  .dot { width: 9px; height: 9px; border-radius: 50%; flex: none; }
  .dot.pulse { animation: pulse 1.4s infinite; }
  .pt { flex: 1; min-width: 0; }
  .title { font-size: 14px; font-weight: 600; }
  .meta { font-size: 12px; color: var(--text-3); margin-top: 1px; }
  .add { color: var(--green); } .del { color: var(--red); }
  .status { font-size: 12px; font-weight: 700; }
  .svc { display: flex; align-items: center; gap: 10px; height: 54px; border-top: 1px solid rgba(255,255,255,0.05); }
  .svc:first-child { border-top: 0; }
  .sic { width: 32px; height: 32px; border-radius: 10px; background: var(--card-2); display: grid; place-items: center; color: var(--text-2); flex: none; }
  .st { flex: 1; min-width: 0; }
  .name { font-size: 14px; font-weight: 600; }
  .note { font-size: 12px; color: var(--text-3); padding-top: 6px; }
  .switch { width: 51px; height: 31px; border-radius: 16px; background: #39393d; position: relative; flex: none; transition: background 0.25s; }
  .switch::after { content: ''; position: absolute; inset: -7px -2px; }
  .switch.on { background: var(--green); }
  .knob { position: absolute; top: 2px; left: 2px; width: 27px; height: 27px; border-radius: 50%; background: #fff; box-shadow: 0 2px 4px rgba(0,0,0,0.3); transition: transform 0.35s var(--spring); }
  .switch.on .knob { transform: translateX(20px); }
  .timers { display: flex; flex-direction: column; padding: 12px; gap: 8px; }
  .ringwrap { display: grid; place-items: center; flex: 1; }
  .ttime { font-size: 32px; font-weight: 300; letter-spacing: -0.02em; }
  .tlabel { font-size: 11px; color: var(--text-3); font-weight: 600; text-transform: uppercase; letter-spacing: 0.06em; }
  .presets { display: grid; grid-template-columns: repeat(3, 1fr); gap: 6px; }
  .pre { height: 30px; border-radius: 10px; background: var(--card-2); font-size: 12px; font-weight: 600; color: var(--text-2); }
  .pre.on { color: var(--orange); background: rgba(255, 159, 10, 0.16); }
  .tbtns { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
  .tb { height: 44px; border-radius: 14px; background: var(--card-2); font-weight: 600; font-size: 14px; }
  .tb.main { background: var(--orange); color: #000; }
  .tb.main.pause { background: rgba(255, 159, 10, 0.2); color: var(--orange); }
  @keyframes rot { to { transform: rotate(360deg); } }
  @keyframes pulse { 50% { opacity: 0.35; } }
</style>
