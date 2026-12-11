// Loaded before the ECL module. All Lisp strings cross as Unicode codepoints;
// no application text is evaluated as Lisp or JavaScript.
var LuiECL = (() => {
  const values = new Map(), identities = new WeakMap(), roots = new Map();
  const rootIds = new WeakMap(), methods = new WeakMap();
  const canvasRecords = new WeakMap();
  let next = 0;
  const timers = new Map();
  function forget(callback) {
    const id = rootIds.get(callback);
    if (id !== undefined) { _lui_release(id); roots.delete(id); }
  }
  const scheduled = {};
  for (const [start, stop] of [['requestAnimationFrame', 'cancelAnimationFrame'],
                               ['setTimeout', 'clearTimeout']]) {
    scheduled[start] = (callback, ...args) => {
      const token = globalThis[start]((...values) => {
        timers.delete(start + token);
        try { callback(...values); } finally { forget(callback); }
      }, ...args);
      timers.set(start + token, callback);
      return token;
    };
    scheduled[stop] = token => {
      globalThis[stop](token);
      const callback = timers.get(start + token);
      if (callback) { timers.delete(start + token); forget(callback); }
    };
  }
  const frames = new Map();
  const freeFrames = [];
  let nextFrame = 0;
  function requireInvariant(valid, message) {
    if (!valid) throw new Error('LUI bridge: ' + message);
  }
  function frameValues(id) {
    requireInvariant(frames.has(id), 'inactive argument frame');
    return frames.get(id);
  }
  function retain(value) {
    requireInvariant(value !== null && ['object', 'function'].includes(typeof value),
                     'only objects and functions can be retained');
    let id = identities.get(value);
    if (!id) { id = ++next; identities.set(value, id); }
    const entry = values.get(id) || {value, count: 0};
    entry.count++;
    values.set(id, entry);
    return id;
  }
  function kind(value) {
    if (value === null) return 0;
    if (value === undefined) return 1;
    if (value === false) return 2;
    if (value === true) return 3;
    if (typeof value === 'number') return 4;
    if (typeof value === 'string') return 5;
    requireInvariant(['object', 'function'].includes(typeof value), 'unsupported JavaScript value');
    return rootIds.has(value) ? 8 : 7;
  }
  function property(object, key) {
    const value = object[key];
    if (typeof value !== 'function') return value;
    // Preserve method receivers and callback identity (removeEventListener).
    if (rootIds.has(value)) return value;
    if ((typeof object !== 'object' && typeof object !== 'function') || !object)
      return value.bind(object);
    let cache = methods.get(object);
    if (!cache) { cache = new Map(); methods.set(object, cache); }
    let entry = cache.get(key);
    if (!entry || entry.original !== value) {
      entry = {original: value, bound: key === 'remove' ? (...args) => {
        const result = value.apply(object, args);
        if (typeof object.onclick === 'function') forget(object.onclick);
        return result;
      } : value.bind(object)};
      cache.set(key, entry);
    }
    return entry.bound;
  }
  return {
    property, frames, frameValues, requireInvariant, retain, rootIds, kind,
    canvasRecorder: graphics => {
      const state = {graphics, commands: null, reusable: true};
      const functions = new Map();
      const proxy = new Proxy(graphics, {
        get(target, key) {
          const value = target[key];
          if (typeof value !== 'function') return value;
          if (!functions.has(key)) functions.set(key, (...args) => {
            if (state.commands) {
              state.commands.push([key, args]);
              // Backdrops also update a scratch canvas outside this recorder.
              if (key === 'drawImage') state.reusable = false;
            }
            return value.apply(target, args);
          });
          return functions.get(key);
        },
        set(target, key, value) {
          if (state.commands) state.commands.push([key, value, true]);
          target[key] = value; return true;
        }
      });
      canvasRecords.set(proxy, state);
      return proxy;
    },
    canvasBegin: proxy => {
      const state = canvasRecords.get(proxy);
      state.commands = []; state.reusable = true;
    },
    canvasEnd: proxy => {
      const state = canvasRecords.get(proxy), commands = state.commands;
      state.commands = null;
      return state.reusable ? commands : null;
    },
    canvasReplay: (proxy, commands) => {
      const g = canvasRecords.get(proxy).graphics;
      for (const [key, value, assignment] of commands) {
        if (assignment) g[key] = value;
        else g[key](...value);
      }
    },
    // Keep each Canvas primitive in one bridge call, with ordinary immediate
    // drawing semantics. No retained pixels or application state live here.
    canvasSurface: (g, x, y, width, height, radius, color, alpha, stroke) => {
      g.globalAlpha = alpha;
      const outlined = stroke !== null, inset = outlined ? stroke / 2 : 0;
      if (outlined) { g.lineWidth = stroke; g.strokeStyle = color; }
      else g.fillStyle = color;
      width = Math.max(0, width - inset * 2);
      height = Math.max(0, height - inset * 2);
      if (radius === 0) {
        if (outlined) g.strokeRect(x + inset, y + inset, width, height);
        else g.fillRect(x, y, width, height);
      } else {
        g.beginPath();
        g.roundRect(x + inset, y + inset, width, height,
                    Math.max(0, radius - inset));
        if (outlined) g.stroke(); else g.fill();
      }
    },
    canvasText: (g, font, text, x, y, color) => {
      g.globalAlpha = 1; g.font = font; g.fillStyle = color;
      g.fillText(text, x, y);
    },
    canvasClip: (g, x, y, width, height) => {
      g.restore(); g.save(); g.beginPath();
      g.roundRect(x, y, Math.max(0, width), Math.max(0, height), 0);
      g.clip();
    },
    frame: args => {
      requireInvariant(Array.isArray(args), 'argument frame must be an array');
      const id = freeFrames.length ? freeFrames.pop() : ++nextFrame;
      frames.set(id, args);
      return id;
    },
    finish: id => { if (frames.delete(id)) freeFrames.push(id); },
    execute: (id, op) => {
      const args = frameValues(id);
      let result;
      try {
        switch (op) {
          case 0: result = LuiECL.global(args[0]); break;
          case 1: result = args.slice(1).reduce(property, args[0]); break;
          case 2: {
            const parent = args.slice(2, -1).reduce(property, args[0]);
            parent[args[args.length - 1]] = args[1];
            break;
          }
          case 3: result = args[0](...args.slice(1)); break;
          case 4: result = Reflect.construct(args[0], args.slice(1)); break;
          case 5: LuiECL.release(args); break;
          case 6: roots.delete(args[0]); break;
          case 7: result = LuiECL.global(args[0])(...args.slice(1)); break;
          default: throw new Error('Unknown bridge operation ' + op);
        }
        args.length = 1; args[0] = result;
        return kind(result);
      } catch (error) {
        args.length = 1; args[0] = String(error);
        return 16 + 5; // Failure bit plus string result kind.
      }
    },
    get: id => values.get(id).value,
    global: path => {
      if (scheduled[path]) return scheduled[path];
      if (path === 'null') return null;
      if (path === 'undefined') return undefined;
      if (path === 'true') return true;
      if (path === 'false') return false;
      return path.split(':').reduce(property, globalThis);
    },
    release: ids => ids.forEach(id => {
      const entry = values.get(id);
      if (entry && --entry.count === 0) values.delete(id);
    }),
    root: (id, callable) => {
      if (!roots.has(id)) {
        const value = callable ? (...args) => {
          const frame = LuiECL.frame(args);
          try {
            if (!_lui_callback(id, frame)) throw new Error('LUI callback failed; see Lisp error');
          } finally { LuiECL.finish(frame); }
        } : {};
        roots.set(id, value); rootIds.set(value, id);
      }
      return roots.get(id);
    },
    dropRoot: id => { roots.delete(id); return null; }
  };
})();
