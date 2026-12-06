<script lang="ts">
  import NowPlaying from '../components/NowPlaying.svelte'
  import Launchers from '../components/Launchers.svelte'
  import ClockCard from '../components/ClockCard.svelte'
  import QuickControls from '../components/QuickControls.svelte'
</script>

<!-- Four calm cards: music on the left, time and apps in the middle, the everyday controls on the right. -->
<div class="home">
  <div class="np"><NowPlaying /></div>
  <div class="clk"><ClockCard /></div>
  <div class="apps"><Launchers /></div>
  <div class="qc"><QuickControls /></div>
</div>

<style>
  .home { display: grid; grid-template-columns: 250px 1fr 236px; grid-template-rows: 1fr 1fr; gap: var(--gap); height: 100%; }
  .np, .qc, .clk, .apps { display: grid; min-height: 0; min-width: 0; }
  .np { grid-column: 1; grid-row: 1 / 3; }
  .clk { grid-column: 2; grid-row: 1; }
  .apps { grid-column: 2; grid-row: 2; }
  .qc { grid-column: 3; grid-row: 1 / 3; }
</style>
