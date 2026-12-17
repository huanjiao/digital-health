(() => {
  'use strict';

  function buildTrace(counts, method) {
    if (!Array.isArray(counts) || counts.length !== 7) {
      throw new TypeError('Provide seven daily step counts, Monday to Sunday.');
    }
    for (const count of counts) {
      if (!Number.isInteger(count) || count < 0 || count > 99999) {
        throw new RangeError('Use whole step counts from 0 to 99,999.');
      }
    }
    if (method !== 'bubble' && method !== 'insertion') {
      throw new TypeError('Choose bubble or insertion sort.');
    }

    const order = [0, 1, 2, 3, 4, 5, 6];
    const trace = [];
    let comparisons = 0, swaps = 0, pass = 0;
    function record(kind, active = []) {
      trace.push({ order: order.slice(), kind, active, comparisons, swaps, pass });
    }

    // Both frames identify the same two days in their pre-swap order.
    function compareAndSwap(i) {
      const left = order[i], right = order[i + 1];
      comparisons++;
      record('compare', [left, right]);
      if (counts[left] <= counts[right]) return false;
      order[i] = right;
      order[i + 1] = left;
      swaps++;
      record('swap', [left, right]);
      return true;
    }

    record('start');
    while (pass < order.length - 1) {
      pass++;
      if (method === 'bubble') {
        const before = swaps;
        for (let i = 0; i < order.length - pass; i++) compareAndSwap(i);
        if (swaps === before) break;
      } else {
        for (let i = pass - 1; i >= 0; i--) {
          if (!compareAndSwap(i)) break;
        }
      }
    }
    record('done');
    return trace;
  }

  // Cache both traces for the same input, so changing the playback speed or
  // inspecting a previous frame cannot change the comparison totals.
  function weekPlayer(counts, method = 'bubble') {
    const traces = {bubble: buildTrace(counts, 'bubble'), insertion: buildTrace(counts, 'insertion')};
    let index = 0;
    function use(next) {
      if (next !== 'bubble' && next !== 'insertion') throw new TypeError('Unknown sort.');
      method = next;
      index = 0;
    }
    use(method);
    const bubble = traces.bubble.at(-1), insertion = traces.insertion.at(-1);
    return {
      median: counts[bubble.order[3]],
      mean: counts.reduce((sum, x) => sum + x, 0) / counts.length,
      totals: {bubble, insertion},
      get index() { return index; },
      get last() { return traces[method].length - 1; },
      get method() { return method; },
      use,
      seek(position) {
        if (!Number.isInteger(position)) throw new RangeError('Choose a whole frame.');
        index = Math.max(0, Math.min(position, traces[method].length - 1));
        return traces[method][index];
      }
    };
  }

  if (typeof module !== 'undefined' && module.exports) module.exports = { buildTrace, weekPlayer };
  else globalThis.StepSortCore = { buildTrace, weekPlayer };
})();
