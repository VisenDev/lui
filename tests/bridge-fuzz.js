// Deterministic reference/frame lifetime and Unicode transfer stress.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const seed = Number(process.env.FUZZ_SEED ?? 20261211);
const cases = Number(process.env.FUZZ_CASES ?? 10000);
assert(Number.isInteger(seed) && seed >= 0 && seed <= 0xffffffff);
assert(Number.isSafeInteger(cases) && cases > 0);
const root = path.join(__dirname, '..');
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(root, 'scripts/ecl-web.js'), 'utf8'), context);
const bridge = context.LuiECL;
const c = fs.readFileSync(path.join(root, 'scripts/ecl-web.c'), 'utf8');
const body = c.match(/EM_JS\(void, js_push,[\s\S]*?\{([\s\S]*?)\n\}\);/)[1];
context.HEAPU8 = new Uint8Array(8192);
context.HEAPU32 = new Uint32Array(context.HEAPU8.buffer);
vm.runInContext(`function push(frame, kind, number, data, length) {${body}}`, context);
for (let index = 0; index < cases; index++) {
  const caseSeed = (seed + index) >>> 0;
  let state = caseSeed;
  const pick = n => {
    state = (Math.imul(1664525, state) + 1013904223) >>> 0;
    return Math.floor(state * n / 0x100000000);
  };
  try {
    const objects = Array.from({length: 8}, () => ({}));
    const counts = Array(8).fill(0), ids = Array(8);
    for (let step = 0; step < 64; step++) {
      const slot = pick(8);
      if (!counts[slot] || pick(2)) {
        const id = bridge.retain(objects[slot]);
        if (ids[slot] !== undefined) assert.equal(id, ids[slot]);
        ids[slot] = id; counts[slot]++;
      } else {
        bridge.release([ids[slot]]); counts[slot]--;
      }
      if (counts[slot]) assert.equal(bridge.get(ids[slot]), objects[slot]);
      else assert.throws(() => bridge.get(ids[slot]));
    }
    for (let slot = 0; slot < 8; slot++)
      while (counts[slot] > 0) { bridge.release([ids[slot]]); counts[slot]--; }
    const outer = bridge.frame([caseSeed]);
    const inner = bridge.frame([() => { throw new Error('injected'); }]);
    assert.equal(bridge.execute(inner, 3), 21);
    bridge.finish(inner);
    assert.equal(bridge.frameValues(outer)[0], caseSeed);
    const length = pick(1500);
    const points = Array.from({length}, () => {
      const value = pick(0x110000 - 0x800);
      return value < 0xd800 ? value : value + 0x800;
    });
    context.HEAPU32.set(points);
    context.push(outer, 6, 0, 0, length);
    assert.equal(bridge.frameValues(outer)[1], String.fromCodePoint(...points));
    assert.throws(() => context.push(outer, 6, 0, pick(2048) * 4, 2049), /outside/);
    bridge.finish(outer);
    assert.equal(bridge.frames.size, 0);
  } catch (error) {
    console.error(`Replay: make test-bridge-fuzz FUZZ_SEED=${caseSeed} FUZZ_CASES=1`);
    throw error;
  }
}
console.log(`Bridge fuzz PASS: seed=${seed} cases=${cases}, 64 reference steps per case.`);
