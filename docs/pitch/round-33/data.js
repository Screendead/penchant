// One synthetic person, 60 days, seeded: every prototype on this page reads the same days and logs.
// Planted (sizes on the daily mean pleasantness, -1..1):
//   strong  short sleep (under 6 h) -> a flatter, lower next day
//   medium  a heavy calendar on a workday -> fear words in the afternoon, often "about work"
//   medium  a training session -> pleasant, calmer logs for about three hours
//   medium  two or more glasses of wine -> a flat, tired next morning
//   medium  wine is more likely in the evening after a fear log (the loop back)
//   weak    over 10,000 steps -> slightly more pleasant (too small to find in 60 days)
//   rhythm  Sunday evenings lean to fear; energy dips mid-afternoon
//   none    coffee: more cups after short nights, no effect of its own (a confound through sleep)
//   none    wine on the same evening goes with joy and love because both happen on weekends and with people
// Self-started logs lean to stronger and more unpleasant feelings than prompted ones.
(function () {
  'use strict';
  function mulberry32(a) {
    return function () {
      a |= 0; a = (a + 0x6D2B79F5) | 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }
  const R = mulberry32(window.PD_SEED || 2);
  const RN = mulberry32((window.PD_SEED || 2) + 7919);
  const rnd = () => R();
  const chance = (p) => R() < p;
  const normal = (m, s) => { let u = 0, v = 0; while (!u) u = R(); while (!v) v = R(); return m + s * Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v); };
  const pick = (a) => a[Math.floor(R() * a.length)];
  const clamp = (x, a, b) => Math.max(a, Math.min(b, x));

  const FAMILIES = [
    { id: 'surprise', label: 'Surprise', p: 0.15, e: 0.7 },
    { id: 'joy', label: 'Joy', p: 0.75, e: 0.45 },
    { id: 'love', label: 'Love', p: 0.7, e: -0.1 },
    { id: 'flat', label: 'Flat', p: -0.3, e: -0.65 },
    { id: 'sadness', label: 'Sadness', p: -0.7, e: -0.35 },
    { id: 'fear', label: 'Fear', p: -0.65, e: 0.6 },
    { id: 'anger', label: 'Anger', p: -0.7, e: 0.7 },
  ];
  const FAM = Object.fromEntries(FAMILIES.map((f) => [f.id, f]));
  const WORDS = {
    surprise: ['Amazed', 'Confused', 'Moved', 'Stunned'],
    joy: ['Happy', 'Content', 'Proud', 'Excited', 'Hopeful'],
    love: ['Calm', 'Relaxed', 'Peaceful', 'Affectionate'],
    flat: ['Tired', 'Meh', 'Bored', 'Numb', 'Restless'],
    sadness: ['Sad', 'Disappointed', 'Lonely'],
    fear: ['Stressed', 'Anxious', 'Overwhelmed', 'Nervous', 'Dread'],
    anger: ['Frustrated', 'Irritable', 'Exasperated'],
  };
  const HABITS = [
    { id: 'coffee', name: 'Coffee', unit: 'cup', color: 'h1' },
    { id: 'wine', name: 'Wine', unit: 'glass', color: 'h2' },
    { id: 'snacks', name: 'Snacking', unit: 'time', color: 'h3' },
  ];
  const ABOUT = { work: 'Work', people: 'People', body: 'Body', food: 'Food', sleep: 'Sleep', training: 'Training' };

  const START = new Date(2026, 9, 15);
  const N = 182;
  const days = [];
  const logs = [];
  const misses = [];
  const at = (d, h) => new Date(START.getFullYear(), START.getMonth(), START.getDate() + d, 0, Math.round(h * 60));

  let prevWine = 0;
  for (let d = 0; d < N; d++) {
    const date = new Date(START.getFullYear(), START.getMonth(), START.getDate() + d);
    const wd = (date.getDay() + 6) % 7;
    const weekend = wd >= 5;
    const ill = d >= 33 && d <= 35;
    let sleep = normal(7.2, 0.7) - (prevWine >= 2 ? 0.6 : 0) - (wd === 0 ? 0.4 : 0);
    if (chance(0.1)) sleep -= normal(1.6, 0.4);
    sleep = clamp(Math.round(sleep * 4) / 4, 4, 9.5);
    const busy = weekend ? (chance(0.15) ? normal(1.5, 0.6) : 0) : clamp(normal(3.9, 1.9), 0, 8);
    const busyR = Math.round(busy * 2) / 2;
    const hrv = Math.round(52 + 5 * (sleep - 7) - (prevWine >= 2 ? 7 : 0) + normal(0, 6));
    const trainP = ill ? 0 : [0.65, 0.15, 0.6, 0.15, 0.3, 0.55, 0.2][wd];
    const train = chance(trainP) ? { at: weekend ? normal(10, 0.8) : (chance(0.6) ? normal(7, 0.4) : normal(18.3, 0.5)), kind: pick(['Run', 'Strength', 'Run', 'Strength', 'Cycle']), mins: Math.round(normal(48, 10)) } : null;
    const steps = Math.max(1500, Math.round(normal(7600, 2200) + (train && train.kind === 'Run' ? 5200 : 0) + (weekend ? 1200 : 0)));
    const social = !ill && chance(weekend ? 0.55 : (wd === 4 ? 0.45 : 0.15));
    const sunday = wd === 6;
    const day = { i: d, date, wd, weekend, sleep, busy: busyR, hrv, steps, train, social, ill, entries: [], urges: [], checkIns: [], tags: [], meals: [], weight: null, note: null };
    if (ill) day.tags.push('Ill');
    if (social) day.tags.push(weekend ? 'Friends' : 'Out after work');
    if (d >= 22 && d <= 24) day.tags.push('Work trip');
    if (d % 3 === 1) day.weight = Math.round((78.4 - d * 0.03 + normal(0, 0.35)) * 10) / 10;
    day.meals = [8, 13, 19.5].map((h) => ({ at: h + normal(0, 0.4) }));

    const cups = clamp(Math.round(1.4 + (sleep < 6.25 ? 1.3 : 0) + normal(0, 0.6)), 0, 5);
    for (let c = 0; c < cups; c++) day.entries.push({ habit: 'coffee', at: c === 0 ? normal(7.8, 0.4) : c === 1 ? normal(11, 0.8) : normal(15.2, 0.5), qty: 1 });
    if (chance(0.45 + (busyR > 5 ? 0.15 : 0))) day.entries.push({ habit: 'snacks', at: normal(16, 1.6), qty: 1 });

    function pointAt(h) {
      let p = 0.12, e = 0.0;
      e += h < 9 ? -0.25 : h < 12.5 ? 0.15 : h >= 14.5 && h < 16.5 ? -0.25 : h >= 21 ? -0.35 : 0;
      if (sleep < 6) { p -= h < 13 ? 0.5 : 0.35; e -= 0.35; }
      if (!weekend && busyR > 5 && h >= 12 && h < 18.5) { p -= 0.32; e += 0.45; }
      if (prevWine >= 2 && h < 13) { p -= 0.28; e -= 0.35; }
      if (train && h > train.at && h - train.at < 3.2) { p += 0.42; e += 0.05; }
      if (sunday && h >= 17.5) { p -= 0.42; e += 0.4; }
      if (social && h >= 18.5) { p += 0.35; e += 0.1; }
      if (steps > 10000) p += 0.06;
      if (ill) { p -= 0.25; e -= 0.4; }
      return { p: p + normal(0, 0.38), e: e + normal(0, 0.35) };
    }
    function feel(h, self) {
      const pt = pointAt(h);
      if (self) { pt.p -= 0.12; pt.p *= 1.25; pt.e *= 1.2; }
      const bias = { fear: 0, anger: 0, love: 0, surprise: -0.6, joy: 0, flat: 0, sadness: 0 };
      if (!weekend && busyR > 5 && h >= 12 && h < 18.5) bias.fear += 1.2;
      if (sunday && h >= 17.5) bias.fear += 1.6;
      if (social && h >= 18.5 && chance(0.12)) bias.anger += 2.5;
      if (train && h > train.at && h - train.at < 3.2) bias.love += 0.6;
      const sc = FAMILIES.map((f) => -((f.p - pt.p) ** 2 + (f.e - pt.e) ** 2) / 0.18 + bias[f.id]);
      const mx = Math.max(...sc);
      const w = sc.map((s) => Math.exp(s - mx));
      let r = rnd() * w.reduce((a, b) => a + b, 0), k = 0;
      while ((r -= w[k]) > 0) k++;
      const fam = FAMILIES[k].id;
      const mag = Math.hypot(pt.p, pt.e);
      const strength = clamp(Math.round(1 + mag * 3 + normal(0, 0.7) + (self ? 0.8 : 0)), 1, 5);
      let word = null;
      if (chance(0.55)) {
        const ws = WORDS[fam];
        if (fam === 'flat' && (sleep < 6 || prevWine >= 2)) word = chance(0.7) ? 'Tired' : pick(ws);
        else if (fam === 'fear' && sunday && h >= 17.5) word = chance(0.6) ? 'Dread' : pick(ws);
        else if (fam === 'fear' && busyR > 5) word = chance(0.6) ? 'Stressed' : pick(ws);
        else word = pick(ws);
      }
      return { fam, strength, word, p: pt.p, e: pt.e };
    }
    function context(h) {
      const c = {};
      c.work = !weekend && h >= 9 && h < 18.5 && (busyR > 5 ? chance(0.6) : chance(0.15));
      c.sleep = sleep < 6 && h < 14 && chance(0.4);
      c.training = !!(train && h > train.at && h - train.at < 3.2 && chance(0.65));
      c.people = social && h >= 18.5 && chance(0.7);
      c.body = (ill && chance(0.6)) || chance(0.04);
      c.food = chance(0.05);
      return Object.keys(c).filter((k) => c[k]);
    }
    const NOTES = {
      work: ['Deadline moved up again', 'Back-to-back meetings, no lunch', 'Inbox out of control', 'Meetings ran over and I missed the gym slot', 'Deadline tomorrow and the deck is not ready', 'Meetings all afternoon about the same thing', 'Boss changed the brief again'],
      workGood: ['Good feedback on the report', 'Shipped the thing finally', 'Quiet afternoon, got deep work done'],
      sleep: ['Slept badly, woke at 4', 'Barely slept, head is foggy', 'Woke up groggy and slow', 'Up twice in the night'],
      training: ['Good run by the river', 'Strong session, felt light after', 'Legs heavy but felt great after', 'Easy ride, sun out', 'Lifting went well'],
      people: ['Dinner with friends, laughed a lot', 'Long call with my sister', 'Quiz night at the pub', 'Cooked for friends', 'Drinks after work with the team'],
      argue: ['Argument with my partner about the weekend', 'Snapped at a friend, felt bad after', 'Row about the washing up'],
      wine: ['Too much wine last night', 'Head a bit foggy after last night', 'Should not have opened the second bottle'],
      sunday: ['Sunday scaries', 'Dreading Monday', 'Week ahead looks heavy', 'Inbox already piling up for tomorrow'],
      ill: ['Still ill, stayed in bed', 'Cold is lingering, no energy'],
      joy: ['Sun out, walked the long way home', 'Booked the trip finally', 'Good news from the house viewing', 'Laughed all through lunch'],
      love: ['Slow morning with coffee in bed', 'Cosy evening in, candles and a book', 'Bath and an early night', 'Lovely quiet evening at home'],
      flat: ['Tired for no reason', 'Dragging through the afternoon', 'Could not focus, just tired', 'Low energy all day'],
      sadness: ['Missing home', 'Felt lonely this evening', 'Bad news from an old friend', 'Weekend plans fell through'],
      fear: ['Worried about the review next week', 'Anxious, heart racing before the call', 'Anxious, too many things due at once', 'Worried I forgot something'],
      anger: ['Train cancelled again', 'Neighbours drilling all morning', 'Customer service runaround'],
      plain: ['Nothing much going on', 'Quiet afternoon', 'Rain all day', 'Walked to the shops', 'Watched a film', 'Tidied the kitchen', 'Long walk at lunch', 'Read on the sofa'],
    };
    function noteFor(h, f, tags) {
      const nc = (q) => RN() < q, np = (arr) => arr[Math.floor(RN() * arr.length)];
      if (ill && nc(0.6)) return np(NOTES.ill);
      if (f.fam === 'anger' && social && h >= 18.5) return np(NOTES.argue);
      if (sunday && h >= 17.5 && f.fam === 'fear') return np(NOTES.sunday);
      if (tags.includes('work')) return f.p > 0.1 ? np(NOTES.workGood) : np(NOTES.work);
      if (tags.includes('sleep') || (sleep < 6 && h < 12 && nc(0.6))) return np(NOTES.sleep);
      if (prevWine >= 2 && h < 12 && nc(0.6)) return np(NOTES.wine);
      if (tags.includes('training')) return np(NOTES.training);
      if (tags.includes('people')) return np(NOTES.people);
      if (!weekend && busyR > 5 && (f.fam === 'fear' || f.fam === 'anger')) return np(NOTES.work);
      if (nc(0.55) && NOTES[f.fam]) return np(NOTES[f.fam]);
      return np(NOTES.plain);
    }
    function addLog(h, via, prompted, odds, activity) {
      const self = !prompted;
      const f = feel(h, self);
      const tags = context(h);
      if (activity) tags.push('habit:' + activity.habit);
      const twoFeelings = chance(0.12);
      const second = twoFeelings ? feel(h, self) : null;
      const log = { day: d, at: at(d, h), h, via, prompted, odds, fam: f.fam, strength: f.strength, word: f.word, p: f.p, e: f.e, about: tags, activity: activity ? activity.habit : null, second: second && second.fam !== f.fam ? { fam: second.fam, strength: second.strength, word: second.word } : null, note: null };
      if (RN() < (self ? 0.65 : 0.38)) log.note = noteFor(h, f, tags);
      logs.push(log);
      return log;
    }

    const waking = [8, 22.5];
    const nPrompts = 3;
    const promptTimes = [];
    for (let k = 0; k < nPrompts; k++) {
      const lo = waking[0] + (k * (waking[1] - waking[0])) / nPrompts;
      promptTimes.push(lo + rnd() * ((waking[1] - waking[0]) / nPrompts));
    }
    promptTimes.forEach((h) => {
      if (chance(ill ? 0.4 : 0.76)) addLog(h + rnd() * 0.25, 'checkIn', true, 1 / 3);
      else misses.push({ day: d, at: at(d, h), h, kind: 'checkIn', odds: 1 / 3 });
    });
    if (train) day.train.at = Math.round(train.at * 4) / 4;

    const recentFear = () => logs.some((l) => l.day === d && l.fam === 'fear' && l.h >= 15 && l.h < 20.5);
    let wineP = (weekend ? 0.5 : wd === 4 ? 0.5 : 0.18) + (social ? 0.25 : 0) + (ill ? -0.4 : 0);
    if (recentFear()) wineP += 0.3;
    let wine = 0;
    if (chance(clamp(wineP, 0, 0.95))) wine = clamp(Math.round(normal(social ? 2.6 : 1.7, 0.8)), 1, 5);
    let firstWine = null;
    for (let g = 0; g < wine; g++) {
      const e = { habit: 'wine', at: 19 + g * 0.7 + normal(0, 0.2), qty: 1 };
      day.entries.push(e);
      if (!firstWine) firstWine = e;
    }
    if (!ill && (wineP > 0.5 || recentFear()) && chance(0.6)) day.urges.push({ habit: 'wine', at: normal(18, 0.6), strength: Math.round(clamp(normal(3, 1), 1, 5)) });

    day.entries.sort((a, b) => a.at - b.at);
    day.entries.forEach((e) => {
      if (chance(1 / 3)) addLog(e.at + 0.02, 'entrySheet', true, 1 / 3, e);
    });

    const nSelf = (chance(0.55) ? 1 : 0) + (chance(0.15) ? 1 : 0);
    for (let k = 0; k < nSelf; k++) {
      let h = waking[0] + rnd() * (waking[1] - waking[0]);
      if (sunday && chance(0.5)) h = 18 + rnd() * 3.5;
      if (!weekend && busyR > 5 && chance(0.5)) h = 13 + rnd() * 4.5;
      addLog(h, 'wheel', false, null);
    }
    const dayLogs = logs.filter((l) => l.day === d);
    const todayP = dayLogs.length ? dayLogs.reduce((a, l) => a + l.p, 0) / dayLogs.length : 0;
    if (chance(0.55)) {
      const f = todayP > 0.25 ? 'joy' : todayP > 0 ? 'love' : todayP > -0.25 ? 'flat' : (busyR > 5 ? 'fear' : 'sadness');
      logs.push({ day: d, at: at(d, 22.6 + rnd() * 0.6), h: 22.8, via: 'checkIn', prompted: true, odds: 1, span: 'today', fam: f, strength: clamp(Math.round(2 + Math.abs(todayP) * 4), 1, 5), word: chance(0.4) ? pick(WORDS[f]) : null, p: todayP, e: 0, about: [], activity: null, second: null, note: RN() < 0.3 ? (sunday ? NOTES.sunday[Math.floor(RN() * NOTES.sunday.length)] : busyR > 5 ? NOTES.work[Math.floor(RN() * NOTES.work.length)] : NOTES.plain[Math.floor(RN() * NOTES.plain.length)]) : null });
    }
    if (chance(0.35)) day.checkIns.push({ at: normal(20.5, 1), ok: todayP > -0.2 });
    day.wine = wine;
    day.coffee = cups;
    prevWine = wine;
    days.push(day);
  }
  logs.forEach((l) => { if (!l.span) l.span = 'now'; });
  logs.sort((a, b) => a.at - b.at);
  logs.forEach((l, i) => { l.id = i; });

  const DOW = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const fmtDay = (d) => DOW[(d.getDay() + 6) % 7] + ' ' + d.getDate() + ' ' + MON[d.getMonth()];
  const fmtTime = (h) => { const hh = Math.floor(h) % 24, mm = Math.floor((h - Math.floor(h)) * 60); return String(hh).padStart(2, '0') + ':' + String(mm).padStart(2, '0'); };

  function permBand(labels, has, target, reps, seed) {
    const r2 = mulberry32(seed || 7);
    const n = labels.length, k = labels.filter((x) => x === target).length;
    if (!k) return [0, 0];
    const idx = labels.map((_, i) => i);
    const shares = [];
    for (let rep = 0; rep < (reps || 300); rep++) {
      for (let i = n - 1; i > n - 1 - k; i--) { const j = Math.floor(r2() * (i + 1)); const t = idx[i]; idx[i] = idx[j]; idx[j] = t; }
      let c = 0; for (let i = n - k; i < n; i++) if (has[idx[i]]) c++;
      shares.push(c / k);
    }
    shares.sort((a, b) => a - b);
    return [shares[Math.floor(shares.length * 0.05)], shares[Math.floor(shares.length * 0.95)]];
  }

  function ols(X, y) {
    const n = y.length, p = X[0].length;
    const A = Array.from({ length: p }, () => new Array(p).fill(0)), b = new Array(p).fill(0);
    for (let i = 0; i < n; i++) for (let j = 0; j < p; j++) { b[j] += X[i][j] * y[i]; for (let k = 0; k < p; k++) A[j][k] += X[i][j] * X[i][k]; }
    const M = A.map((r, i) => r.concat(Array.from({ length: p }, (_, j) => (i === j ? 1 : 0))));
    for (let c = 0; c < p; c++) {
      let piv = c; for (let r = c + 1; r < p; r++) if (Math.abs(M[r][c]) > Math.abs(M[piv][c])) piv = r;
      [M[c], M[piv]] = [M[piv], M[c]];
      const v = M[c][c] || 1e-12; for (let k = 0; k < 2 * p; k++) M[c][k] /= v;
      for (let r = 0; r < p; r++) if (r !== c) { const f = M[r][c]; for (let k = 0; k < 2 * p; k++) M[r][k] -= f * M[c][k]; }
    }
    const inv = M.map((r) => r.slice(p));
    const beta = inv.map((r) => r.reduce((a, v, j) => a + v * b[j], 0));
    let rss = 0; for (let i = 0; i < n; i++) { const f = X[i].reduce((a, v, j) => a + v * beta[j], 0); rss += (y[i] - f) ** 2; }
    const s2 = rss / Math.max(1, n - p);
    const se = inv.map((r, j) => Math.sqrt(Math.max(0, r[j] * s2)));
    return { beta, se, df: n - p };
  }
  function pTwo(z) {
    const t = 1 / (1 + 0.2316419 * Math.abs(z));
    const d = 0.3989423 * Math.exp(-z * z / 2);
    const q = d * t * (0.3193815 + t * (-0.3565638 + t * (1.781478 + t * (-1.821256 + t * 1.330274))));
    return 2 * q;
  }

  function upTo(n) {
    const ds = days.slice(0, n);
    const ls = logs.filter((l) => l.day < n);
    const ms = misses.filter((m) => m.day < n);
    return { days: ds, logs: ls, misses: ms, n };
  }

  window.PD = { FAMILIES, FAM, WORDS, HABITS, ABOUT, DOW, MON, days, logs, misses, upTo, fmtDay, fmtTime, permBand, ols, pTwo, mulberry32, N: 60 };

  // Every page carries the same "data so far" switch: 30 or 60 days.
  window.PD.mountSpan = function (el, onChange, initial, extra) {
    let cur = initial || 60;
    el.innerHTML = '<div class="seg" role="radiogroup" aria-label="How much data"><button role="radio" data-n="30">After 30 days</button><button role="radio" data-n="60">After 60 days</button>' + (extra ? '<button role="radio" data-n="182">After 6 months</button>' : '') + '</div>';
    const paint = () => el.querySelectorAll('button').forEach((b) => b.setAttribute('aria-checked', String(+b.dataset.n === cur)));
    el.addEventListener('click', (e) => { const b = e.target.closest('button[data-n]'); if (!b) return; cur = +b.dataset.n; paint(); onChange(cur); });
    paint();
    onChange(cur);
  };
})();

// Small view helpers shared by the prototypes.
(function () {
  const P = window.PD;
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const famLabel = (f) => P.FAM[f].label;
  const dot = (f) => `<span class="dot" style="background:var(--d-${f})"></span>`;
  const habitName = (id) => (P.HABITS.find((h) => h.id === id) || {}).name || id;
  const aboutLabel = (t) => (t.startsWith('habit:') ? habitName(t.slice(6)) : P.ABOUT[t] || t);
  const how = (l) => (l.span === 'today' ? 'Today overall' : l.via === 'entrySheet' ? 'Asked at a ' + habitName(l.activity).toLowerCase() + ' entry' : l.prompted ? 'Asked at random' : 'Started myself');
  function logRow(l, mark) {
    const name = (l.word || famLabel(l.fam)) + (l.second ? ' and ' + (l.second.word || famLabel(l.second.fam)) : '');
    let note = l.note ? esc(l.note) : '';
    if (note && mark) note = note.replace(new RegExp('\\b(' + mark.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + ')\\b', 'ig'), (m) => '<mark>' + m + '</mark>');
    return `<div class="logrow"><span class="t">${P.fmtTime(l.h)}</span>${dot(l.fam)}<span><b>${esc(name)}</b>${l.strength ? ` <span class="mu small">${'●'.repeat(l.strength)}${'○'.repeat(5 - l.strength)}</span>` : ''}<br><span class="mu small">${esc(how(l))}</span>${l.about.map((t) => `<span class="tag">${esc(aboutLabel(t))}</span>`).join('')}${note ? `<div class="note">“${note}”</div>` : ''}</span></div>`;
  }
  function sheet() {
    let s = document.getElementById('sheet');
    if (!s) {
      document.body.insertAdjacentHTML('beforeend', '<div class="scrim" id="scrim"></div><div class="sheet" id="sheet" role="dialog" aria-modal="true"><div class="grab"></div><div id="sheetBody"></div><p style="margin-top:12px"><button class="close" id="sheetClose">Close</button></p></div>');
      s = document.getElementById('sheet');
      const close = () => { s.classList.remove('open'); document.getElementById('scrim').classList.remove('open'); };
      document.getElementById('scrim').addEventListener('click', close);
      document.getElementById('sheetClose').addEventListener('click', close);
    }
    return {
      open(html) { document.getElementById('sheetBody').innerHTML = html; s.scrollTop = 0; s.classList.add('open'); document.getElementById('scrim').classList.add('open'); },
    };
  }
  const pct = (a, b) => (b ? Math.round((100 * a) / b) : 0);
  P.ui = { esc, famLabel, dot, habitName, aboutLabel, how, logRow, sheet, pct };
})();

// A stand-in for the next stage's engine: one regression per link on daily values, weekday or weekend and the
// thing's own yesterday held fixed, sleep too for links that run through it; Benjamini-Hochberg at 0.1 over
// a family of 400 tests (the engine's size for about 21 grouped measures; the other tests stand in as nulls); "consistent" also needs the same sign in each half of the days. Its grades are illustrative.
(function () {
  const P = window.PD;
  const pv = (l) => P.FAM[l.fam].p * (0.45 + 0.11 * (l.strength || 3));
  P.pleasant = pv;
  const LINKS = [
    { id: 'sleep', from: 'Sleep', to: 'Mood', label: 'More sleep, a more pleasant day after', x: (D, d) => d.sleep, y: 'mood' },
    { id: 'busy', from: 'Calendar', to: 'Mood', label: 'A heavy calendar, a less pleasant day', x: (D, d) => (d.weekend ? 0 : d.busy), y: 'mood' },
    { id: 'train', from: 'Training', to: 'Mood', label: 'Training days, more pleasant', x: (D, d) => (d.train ? 1 : 0), y: 'mood' },
    { id: 'wine', from: 'Wine', to: 'Mood', label: 'Two or more glasses, a flatter next morning', x: (D, d) => (d.i > 0 && D.days[d.i - 1].wine >= 2 ? 1 : 0), y: 'morning' },
    { id: 'coffee', from: 'Coffee', to: 'Mood', label: 'More coffee, a flatter day', x: (D, d) => d.coffee, y: 'mood', adjSleep: true },
    { id: 'steps', from: 'Steps', to: 'Mood', label: 'Over 10,000 steps, more pleasant', x: (D, d) => (d.steps > 10000 ? 1 : 0), y: 'mood' },
    { id: 'people', from: 'People', to: 'Mood', label: 'Time with people, more pleasant', x: (D, d) => (d.social ? 1 : 0), y: 'mood' },
    { id: 'moodWine', from: 'Mood', to: 'Wine', label: 'A less pleasant afternoon, wine that evening', x: (D, d) => 'aft', y: 'wine', reverse: true },
  ];
  P.LINKS = LINKS;
  P.links = function (n) {
    const D = P.upTo(n);
    const asked = D.logs.filter((l) => l.span === 'now' && l.prompted);
    const dayMood = D.days.map((d) => { const ls = asked.filter((l) => l.day === d.i); return ls.length ? ls.reduce((a, l) => a + pv(l), 0) / ls.length : null; });
    const morn = D.days.map((d) => { const ls = D.logs.filter((l) => l.span === 'now' && l.day === d.i && l.h < 13); return ls.length ? ls.reduce((a, l) => a + pv(l), 0) / ls.length : null; });
    const aft = D.days.map((d) => { const ls = D.logs.filter((l) => l.span === 'now' && l.day === d.i && l.h >= 12 && l.h < 19); return ls.length ? ls.reduce((a, l) => a + pv(l), 0) / ls.length : null; });
    const out = LINKS.map((L) => {
      const rows = [];
      D.days.forEach((d, i) => {
        let y, x, own;
        if (L.y === 'wine') { y = d.wine > 0 ? 1 : 0; x = aft[i]; own = i > 0 ? (D.days[i - 1].wine > 0 ? 1 : 0) : null; }
        else { y = L.y === 'morning' ? morn[i] : dayMood[i]; x = L.x(D, d); own = i > 0 ? dayMood[i - 1] : null; }
        if (y === null || x === null || own === null || x === undefined) return;
        const r = [1, x, d.weekend ? 1 : 0, own];
        if (L.adjSleep) r.push(d.sleep);
        rows.push({ r, y, i });
      });
      if (rows.length < 12) return { L, n: rows.length, z: 0, p: 1, beta: 0, halves: [0, 0] };
      const o = P.ols(rows.map((q) => q.r), rows.map((q) => q.y));
      const z = o.beta[1] / (o.se[1] || 1e-9);
      const half = (part) => { const rs = rows.filter((q, k) => (part ? k >= rows.length / 2 : k < rows.length / 2)); if (rs.length < 8) return 0; const oo = P.ols(rs.map((q) => q.r), rs.map((q) => q.y)); return oo.beta[1]; };
      let raw = null;
      if (L.adjSleep) { const o2 = P.ols(rows.map((q) => q.r.slice(0, 4)), rows.map((q) => q.y)); raw = { beta: o2.beta[1], z: o2.beta[1] / (o2.se[1] || 1e-9) }; }
      const sd = (a) => { const m = a.reduce((s, v) => s + v, 0) / a.length; return Math.sqrt(a.reduce((s, v) => s + (v - m) ** 2, 0) / a.length) || 1; };
      const std = o.beta[1] * sd(rows.map((q) => q.r[1])) / sd(rows.map((q) => q.y));
      return { L, n: rows.length, z, p: P.pTwo(z), beta: o.beta[1], std, halves: [half(0), half(1)], raw };
    });
    const FAMILY = 400;
    const nulls = Array.from({ length: FAMILY - out.length }, (_, j) => ({ p: (j + 1) / (FAMILY - out.length + 1) }));
    const sorted = out.concat(nulls).sort((a, b) => a.p - b.p);
    let k = 0; sorted.forEach((r, i) => { if (r.p <= ((i + 1) / FAMILY) * 0.1) k = i + 1; });
    const pass = new Set(sorted.slice(0, k));
    out.forEach((r) => {
      const same = Math.sign(r.halves[0]) === Math.sign(r.beta) && Math.sign(r.halves[1]) === Math.sign(r.beta);
      r.grade = pass.has(r) && same ? 'consistent' : r.p < 0.1 ? 'early' : 'none';
    });
    return { links: out, days: n };
  };
})();
