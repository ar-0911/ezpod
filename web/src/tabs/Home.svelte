<script lang="ts">
  import NowPlaying from '../components/NowPlaying.svelte'
  import Launchers from '../components/Launchers.svelte'
  import ClockCard from '../components/ClockCard.svelte'
  import TopCpu from '../components/TopCpu.svelte'
  import QuickControls from '../components/QuickControls.svelte'
</script>

<div class="home">
  <div class="np"><NowPlaying /></div>
  <Launchers />
  <ClockCard />
  <TopCpu />
  <QuickControls />
</div>

<style>
  .home { display: grid; grid-template-columns: 262px 1fr 1fr; grid-template-rows: 1fr 1fr; gap: var(--gap); height: 100%; }
  .np { grid-row: 1 / 3; display: grid; min-height: 0; }
</style>
