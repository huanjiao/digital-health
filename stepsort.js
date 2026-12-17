'use strict';
(() => {
  const $ = id => document.getElementById(id);
  const fmt = value => value.toLocaleString('en-US', {maximumFractionDigits: 1});
  const days = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
  const sample = [8400, 4200, 6800, 2900, 9800, 5200, 7500];
  const rules = {
    bubble: 'Compare neighbors from left to right. Each pass moves the largest remaining count to the right. Stop after a pass with no swaps.',
    insertion: 'Grow a sorted group on the left. Move the next day leftward until its count is at least as large as the one before it.'
  };
  let counts, player, timer = null;
  const bars = days.map(day => {
    const bar = document.createElement('div');
    bar.className = 'bar';
    bar.innerHTML = '<b><span></span></b><em>' + day + '</em>';
    $('plot').append(bar);
    return bar;
  });
  const fields = days.map(day => {
    const label = document.createElement('label');
    label.textContent = day;
    const input = document.createElement('input');
    input.type = 'number';
    input.inputMode = 'numeric';
    input.required = true;
    input.min = '0';
    input.max = '99999';
    input.step = '1';
    label.append(input);
    $('fields').append(label);
    return input;
  });

  function explain({kind, active:[a,b], order}) {
    if (kind === 'start') return ['Start with Monday', 'The bars are in weekday order. Press Play or step forward to compare the first two days.'];
    if (kind === 'done') return ['Median: ' + fmt(player.median) + ' steps', days[order[3]] + ' is fourth in the sorted week, with three days on either side. Tied counts stay in weekday order.'];
    const pair = days[a] + ' and ' + days[b];
    if (kind === 'swap') return ['Swapped ' + pair, days[b] + ' now comes first because ' + fmt(counts[b]) + ' is less than ' + fmt(counts[a]) + '.'];
    const message = counts[a] === counts[b] ? 'Equal counts keep their original order.'
      : counts[a] > counts[b] ? 'The larger count is on the left. Swap these days next.' : 'The smaller count is already on the left. Keep this order.';
    return ['Compare ' + pair, fmt(counts[a]) + ' vs. ' + fmt(counts[b]) + '. ' + message];
  }

  function showControl() {
    const ended = player.index === player.last;
    const action = timer !== null ? 'Pause' : ended ? 'Replay' : 'Play';
    const symbol = action === 'Pause' ? 'Pause' : ended ? 'RotateCcw' : 'Play';
    $('play').innerHTML = '<svg class="' + (ended ? 'restart' : '') + '" aria-hidden="true"><use href="#i-' + symbol + '"/></svg>' + action;
  }

  // Move the original nodes between slots so the weekday labels travel with their counts.
  function draw(position) {
    const s = player.seek(position);
    const done = s.kind === 'done';
    const highlight = done ? [s.order[3]] : s.kind === 'start' ? [0,1] : s.active;
    s.order.forEach((id, slot) => {
      bars[id].style.setProperty('--pos',slot);
      bars[id].classList.toggle('hot',highlight.includes(id));
    });
    $('plot').setAttribute('aria-label', 'Steps, left to right: ' + s.order.map(id => days[id] + ' ' + fmt(counts[id])).join('; '));
    $('seek').max = player.last;
    $('seek').value = player.index;
    $('frame').textContent = 'Step ' + player.index + ' / ' + player.last;
    $('legend').textContent = done ? 'Median day' : s.kind === 'start' ? 'First pair' : s.kind === 'swap' ? 'Swapped pair' : 'Comparing';
    $('pass').textContent = done ? 'Complete' : s.pass ? 'Pass ' + s.pass : 'Ready';
    $('comp').textContent = s.comparisons;
    $('swaps').textContent = s.swaps;
    const [title, details] = explain(s);
    $('action').textContent = title;
    $('details').textContent = details;
    $('back').disabled = player.index === 0;
    $('next').disabled = done;
    $('jump').textContent = done ? 'Back to start' : 'Show sorted week';
    if (done) pause();
    else showControl();
  }

  function pause() {
    clearInterval(timer);
    timer = null;
    showControl();
  }
  function run() {
    clearInterval(timer);
    const duration = 850 / Number($('speed').value);
    timer = setInterval(() => draw(player.index + 1), duration);
    showControl();
  }
  function selectMethod(method) {
    pause();
    player.use(method);
    for (const name of Object.keys(rules)) $(name).setAttribute('aria-pressed',String(method === name));
    $('rule').textContent = $(method).textContent;
    $('ruleText').textContent = rules[method];
    draw(0);
  }
  function loadWeek(values,label) {
    player = StepSortCore.weekPlayer(values, player?.method);
    counts = values.slice();
    $('week').textContent = label;
    const highest = Math.max(1,...counts);
    bars.forEach((bar,id) => {
      bar.style.setProperty('--height',(counts[id] / highest * 94) + '%');
      const value = bar.querySelector('span');
      value.textContent = fmt(counts[id]);
      value.dataset.raw = counts[id];
    });
    const {bubble,insertion} = player.totals;
    $('bc').textContent = bubble.comparisons;
    $('ic').textContent = insertion.comparisons;
    $('bs').textContent = bubble.swaps;
    $('is').textContent = insertion.swaps;
    const diff = bubble.comparisons - insertion.comparisons;
    const comparison = !diff ? 'Both methods use the same number of comparisons.'
      : (diff > 0 ? 'Insertion' : 'Bubble') + ' sort uses ' + Math.abs(diff) + ' fewer comparison' + (Math.abs(diff) === 1 ? '' : 's') + ' for this week.';
    $('summary').textContent = 'Both methods find a median of ' + fmt(player.median) + ' steps. ' + comparison;
    $('mean').textContent = 'The mean is ' + fmt(player.mean) + ' steps per day. It uses all seven values, while the median uses only the middle value after sorting.';
    selectMethod(player.method);
  }

  $('play').onclick = () => {
    if (timer !== null) return pause();
    if (player.index === player.last) draw(0);
    draw(player.index + 1);
    if (player.index < player.last) run();
  };
  function seek(step) { pause(); draw(step); }
  $('back').onclick = () => seek(player.index - 1);
  $('next').onclick = () => seek(player.index + 1);
  $('seek').oninput = e => seek(e.target.valueAsNumber);
  $('jump').onclick = () => seek(player.index === player.last ? 0 : player.last);
  $('speed').onchange = () => {
    $('plot').style.setProperty('--duration', Math.min(320, 600 / Number($('speed').value)) + 'ms');
    if (timer !== null) run();
  };
  for (const name of Object.keys(rules)) $(name).onclick = () => selectMethod(name);
  $('reset').onclick = () => {
    player.use('bubble');
    $('speed').value = '1';
    $('speed').onchange();
    loadWeek(sample,'Sample week');
  };
  $('shuffle').onclick = () => {
    const values = counts.slice();
    for (let i = values.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [values[i],values[j]] = [values[j],values[i]];
    }
    if (values.every((v,i) => v === counts[i])) values.push(values.shift());
    loadWeek(values,'Shuffled week');
  };
  $('edit').onclick = () => {
    pause();
    fields.forEach((field,i) => { field.value = counts[i]; });
    $('editor').showModal();
    fields[0].focus();
  };
  $('cancel').onclick = $('close').onclick = () => $('editor').close();
  $('entry').onsubmit = e => {
    e.preventDefault();
    loadWeek(fields.map(f => f.valueAsNumber),'Custom week');
    $('editor').close();
  };
  document.addEventListener('visibilitychange', () => { if (document.hidden) pause(); });
  window.addEventListener('pagehide', pause);
  loadWeek(sample,'Sample week');
})();
