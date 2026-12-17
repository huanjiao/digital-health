const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const path = require.resolve('./stepsort-core.js');
const { buildTrace } = require(path);
const days = [0, 1, 2, 3, 4, 5, 6];

test('playback seeks safely, retains the week when switching methods, and restores the original order', () => {
  const core = require(path);
  assert.equal(typeof core.weekPlayer, 'function');
  const view = core.weekPlayer([8400, 4200, 6800, 2900, 9800, 5200, 7500], 'bubble');
  assert.equal(view.median, 6800);
  assert.equal(view.mean, 6400);
  assert.equal(view.seek(2).swaps, 1);
  assert.deepEqual(view.seek(-1).order, days);
  assert.equal(view.index, 0);
  assert.equal(view.seek(1000).comparisons, 18);
  assert.equal(view.index, view.last);
  view.use('insertion');
  assert.equal(view.index, 0);
  assert.equal(view.seek(view.last).comparisons, 14);
  assert.deepEqual(view.seek(view.last).order, [3, 1, 5, 2, 6, 0, 4]);
  assert.throws(() => view.use('other'));
  assert.throws(() => view.seek(NaN));
});

test('the same trace is available as a standalone script and a Node module', () => {
  assert.equal(typeof buildTrace, 'function');
  const browser = {};
  vm.runInNewContext(fs.readFileSync(path, 'utf8'), browser);
  const trace = browser.StepSortCore.buildTrace(days, 'bubble');
  assert.deepEqual(structuredClone(trace), buildTrace(days, 'bubble'));
});

test('bubble stops after its first swap-free pass, even when all counts tie', () => {
  for (const counts of [days, Array(7).fill(5000)]) {
    const trace = buildTrace(counts, 'bubble');
    assert.equal(trace.length, 8);
    assert.deepEqual(trace.at(-1), {
      order: days, kind: 'done', active: [], comparisons: 6, swaps: 0, pass: 1
    });
  }
});

for (const method of ['bubble', 'insertion']) {
  test(method + ' keeps day identities and chronological ties without mutating input', () => {
    const counts = Object.freeze([3, 1, 3, 0, 1, 2, 99999]);
    const trace = buildTrace(counts, method);
    assert.deepEqual(trace.at(-1)?.order, [3, 1, 4, 5, 0, 2, 6]);
  });

  test(method + ' separates each comparison and swap on a reversed week', () => {
    const trace = buildTrace([7, 6, 5, 4, 3, 2, 1], method);
    assert.equal(trace.length, 44);
    assert.deepEqual(trace[0], {
      order: days, kind: 'start', active: [], comparisons: 0, swaps: 0, pass: 0
    });
    assert.deepEqual(trace.at(-1), {
      order: [6, 5, 4, 3, 2, 1, 0], kind: 'done', active: [], comparisons: 21, swaps: 21, pass: 6
    });
    for (let i = 1; i <= 21; i++) {
      const before = trace[2 * i - 2], compare = trace[2 * i - 1], swap = trace[2 * i];
      assert.equal(compare.kind, 'compare');
      assert.deepEqual(compare.order, before.order);
      assert.deepEqual([compare.comparisons, compare.swaps], [i, i - 1]);
      const [left, right] = compare.active;
      const pos = before.order.indexOf(left);
      assert.ok(pos >= 0 && before.order[pos + 1] === right);
      const order = before.order.slice();
      order.splice(pos, 2, right, left);
      assert.deepEqual(swap, {
        order, kind: 'swap', active: [left, right], comparisons: i, swaps: i, pass: compare.pass
      });
    }
    const first = trace.filter(f => f.pass === 1 && f.kind === 'compare');
    const pairs = method === 'bubble' ? [[0, 1], [0, 2], [0, 3], [0, 4], [0, 5], [0, 6]] : [[0, 1]];
    assert.deepEqual(first.map(f => f.active), pairs);
  });
}

test('rejects missing days, invalid step counts, and unsupported methods', () => {
  for (const counts of [null, '1234567', [], Array(7), days.slice(1), [...days, 7]]) {
    assert.throws(() => buildTrace(counts, 'bubble'));
  }
  for (const value of [-1, 100000, NaN, Infinity, 2.5, '4', null, undefined]) {
    assert.throws(() => buildTrace([0, 1, 2, 3, 4, 5, value], 'insertion'));
  }
  for (const method of [undefined, 'quick', 'constructor']) {
    assert.throws(() => buildTrace(days, method));
  }
});
