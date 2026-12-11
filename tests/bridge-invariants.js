// Exercise the shipped bridge and its embedded C/JS transfer body without a DOM.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const root = path.join(__dirname, '..');
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(root, 'scripts/ecl-web.js'), 'utf8'), context);
const bridge = context.LuiECL;
const frame = bridge.frame([]);
assert.throws(() => bridge.frame({}), /must be an array/);
assert.throws(() => bridge.frameValues(-1), /inactive/);
for (const value of [1n, Symbol('unsupported')]) {
  assert.throws(() => bridge.kind(value), /unsupported/);
  assert.throws(() => bridge.retain(value), /only objects/);
  const id = bridge.frame([() => value]);
  assert.equal(bridge.execute(id, 3), 21); // Error string, not an object transport.
  assert.match(bridge.frameValues(id)[0], /unsupported/);
  bridge.finish(id);
}
const object = {};
const id = bridge.retain(object);
assert.equal(bridge.retain(object), id);
bridge.release([id]);
assert.equal(bridge.get(id), object);
bridge.release([id]);
assert.throws(() => bridge.get(id));
// Nested argument frames must remain independent, including failures.
const nested = bridge.frame([() => { throw new Error('injected'); }]);
assert.equal(bridge.execute(nested, 3), 21);
assert.equal(bridge.frameValues(frame).length, 0);
bridge.finish(nested);
bridge.finish(nested); // Cleanup is intentionally idempotent.
assert.throws(() => bridge.execute(nested, 3), /inactive/);

// Evaluate the actual EM_JS body so bounds tests cannot drift from the C bridge.
const c = fs.readFileSync(path.join(root, 'scripts/ecl-web.c'), 'utf8');
const body = c.match(/EM_JS\(void, js_push,[\s\S]*?\{([\s\S]*?)\n\}\);/)[1];
context.HEAPU8 = new Uint8Array(8192);
context.HEAPU32 = new Uint32Array(context.HEAPU8.buffer);
vm.runInContext(`function push(frame, kind, number, data, length) {${body}}`, context);
for (const args of [[5, -1, 1], [5, 8192, 1], [5, 0, -1], [6, 2, 1],
                    [6, 8192, 1], [6, 0, 2049], [10, 0, 0]]) {
  assert.throws(() => context.push(frame, args[0], 0, args[1], args[2]), /LUI bridge/);
  assert.equal(bridge.frameValues(frame).length, 0);
}
context.HEAPU8[8191] = 65;
context.push(frame, 5, 0, 8191, 1);
assert.equal(bridge.frameValues(frame).pop(), 'A');
context.push(frame, 5, 0, 8192, 0);
assert.equal(bridge.frameValues(frame).pop(), '');
context.HEAPU32.fill(0x1f600);
context.push(frame, 6, 0, 0, 2048);
assert.equal(bridge.frameValues(frame).pop(), '😀'.repeat(2048));
bridge.finish(frame);
assert.equal(bridge.frames.size, 0);
console.log('Bridge value, frame, reference, and WebAssembly string invariants passed.');
