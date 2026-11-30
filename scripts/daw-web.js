// Browser services for Pocket Studio, separate from the LUI library runtime.
var DawWeb = (() => {
  let context, nextDevice = 0, picker, fileStatus = 0;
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
  function finishFile(status, result = '') {
    fileStatus = status; api.result = result;
    if (picker) { picker.remove(); picker = null; }
  }
  function chooseFile(open, path) {
    fileStatus = 0;
    if (!open) {
      const name = path.split('/').pop().replace(/[^a-zA-Z0-9._-]/g, '_') || 'Untitled.lisp';
      FS.mkdirTree('/downloads');
      finishFile(1, '/downloads/' + name);
      return;
    }
    picker = document.createElement('input');
    picker.type = 'file'; picker.accept = '.lisp'; picker.hidden = true;
    picker.addEventListener('cancel', () => finishFile(2), {once: true});
    picker.addEventListener('change', async event => {
      const file = event.target.files[0];
      if (!file) { finishFile(2); return; }
      try {
        if (file.size > 8 * 1024 * 1024) throw new Error('Project files must be under 8 MB.');
        const bytes = new Uint8Array(await file.arrayBuffer());
        const name = file.name.replace(/[^a-zA-Z0-9._-]/g, '_');
        FS.mkdirTree('/projects');
        const target = '/projects/' + (name || 'project.lisp');
        FS.writeFile(target, bytes);
        finishFile(1, target);
      } catch (error) { finishFile(3, String(error.message || error)); }
    }, {once: true});
    document.body.appendChild(picker);
    picker.click();
  }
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
        case 4: chooseFile(value !== 0, text); return 0;
        case 5: return fileStatus;
        case 6: {
          const bytes = FS.readFile(text);
          const url = URL.createObjectURL(new Blob([bytes], {
            type: text.endsWith('.wav') ? 'audio/wav' : 'text/plain;charset=utf-8'
          }));
          const link = document.createElement('a');
          link.href = url; link.download = text.split('/').pop();
          document.body.appendChild(link); link.click(); link.remove();
          setTimeout(() => URL.revokeObjectURL(url), 30000);
          return 0;
        }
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
