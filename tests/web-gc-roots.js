// Exercise the actual linker pass list with a deterministic scanning collector.
// An unmarked allocation is invalid immediately, without relying on heap reuse.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {execFileSync} = require('node:child_process');

const root = path.resolve(__dirname, '..');
const bundled = path.join(root, 'build/deps/emsdk/upstream/bin/wasm-opt');
const optimizer = process.env.WASM_OPT || (fs.existsSync(bundled) ? bundled : 'wasm-opt');
const passes = fs.readFileSync(path.join(root, 'scripts/ecl-web-passes.txt'), 'utf8').trim().split(',');

async function check(file) {
  let instance, objects, collections, next;
  const {instance: loaded} = await WebAssembly.instantiate(fs.readFileSync(file), {
    test: {
      allocate: () => { const p = next; next += 16; objects.set(p, true); return p; },
      collect: () => {
        ++collections;
        const roots = new Set();
        const heap = new Uint32Array(instance.exports.memory.buffer);
        for (let i = instance.exports.__stack_pointer.value / 4; i < 65536 / 4; ++i)
          roots.add(heap[i]);
        for (const [pointer, alive] of objects)
          objects.set(pointer, alive && roots.has(pointer));
        return 1;
      },
      consume: pointer => Number(objects.get(pointer) === true),
      verify: () => Number([...objects.values()].every(Boolean)),
    },
  });
  instance = loaded;
  const results = {};
  for (const [name, fn] of Object.entries(instance.exports)) {
    if (typeof fn !== 'function') continue;
    new Uint8Array(instance.exports.memory.buffer).fill(0);
    objects = new Map(); collections = 0; next = 131072;
    results[name] = fn() === 1;
    assert.ok(collections > 0, `${name}: collector was not reached`);
    assert.equal(instance.exports.__stack_pointer.value, 65536, `${name}: leaked stack space`);
  }
  return results;
}

(async () => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'lui-web-gc-'));
  try {
    for (const [name, options] of [['unprotected', ['--vacuum']],
                                  ['spill-only', ['--spill-pointers']], ['production', passes]]) {
      const output = path.join(directory, name + '.wasm');
      execFileSync(optimizer, [path.join(__dirname, 'web-gc-roots.wat'), ...options, '-o', output]);
      const result = await check(output);
      const failures = Object.keys(result).filter(key => !result[key]);
      if (name === 'production') assert.deepEqual(failures, [], 'Live GC roots were lost');
      if (name === 'unprotected') assert.ok(failures.length > 0, 'Negative control did not detect lost roots');
      console.log(`${name}: ${Object.keys(result).length - failures.length}/${Object.keys(result).length} passed`);
      if (failures.length) console.log(`  Missing roots: ${failures.join(', ')}`);
    }
  } finally {
    fs.rmSync(directory, {recursive: true, force: true});
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
