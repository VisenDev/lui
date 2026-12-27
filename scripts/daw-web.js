// Browser services for Pocket Studio, separate from the LUI library runtime.
var DawWeb = (() => {
  let context, nextDevice = 0;
  const players = new Map();
  const api = {result: '', queuedBlocks: 0, peak: 0};
  function unlock() {
    try {
      if (!context || context.state === 'closed')
        context = new AudioContext({latencyHint: 'interactive'});
      if (context.state === 'suspended') context.resume().catch(fail);
    } catch (error) { fail(error); }
  }
  function fail(error) { api.result = String(error.message || error); return -1; }
  document.addEventListener('pointerdown', unlock, {capture: true});
  document.addEventListener('keydown', unlock, {capture: true});
  function stop(id) {
    const player = players.get(id);
    if (!player) return;
    for (const source of player.sources) { source.stop(); source.disconnect(); }
    player.sources.clear();
    players.delete(id);
  }
  window.addEventListener('pagehide', () => {
    for (const id of players.keys()) stop(id);
    if (context) context.close();
  });
  api.operation = (code, value, text) => {
    try {
      switch (code) {
        case 0: {
          unlock();
          if (!context || context.state === 'closed') {
            api.result = 'Audio is locked. Click Play again to enable sound.'; return 0;
          }
          const id = ++nextDevice;
          players.set(id, {rate: value, end: context.currentTime, sources: new Set()});
          return id;
        }
        case 1: {
          const player = players.get(value);
          return player ? Math.round(Math.max(0, player.end - context.currentTime) * player.rate) * 4 : 0;
        }
        case 2: stop(value); return 0;
        default: throw new Error('Unknown DAW browser operation');
      }
    } catch (error) { return fail(error); }
  };
  api.queue = (id, samples) => {
    try {
      const player = players.get(id);
      if (!player) throw new Error('Audio player is closed.');
      const buffer = context.createBuffer(1, samples.length, player.rate);
      buffer.copyToChannel(samples, 0);
      const source = context.createBufferSource(); source.buffer = buffer;
      source.connect(context.destination);
      source.onended = () => { player.sources.delete(source); source.disconnect(); };
      const start = Math.max(player.end, context.currentTime + 0.01);
      source.start(start); player.end = start + buffer.duration;
      player.sources.add(source);
      api.queuedBlocks++;
      for (const sample of samples) api.peak = Math.max(api.peak, Math.abs(sample));
      return 0;
    } catch (error) { return fail(error); }
  };
  api.snapshot = () => ({state: context?.state, players: players.size,
                         blocks: api.queuedBlocks, peak: api.peak});
  return api;
})();
