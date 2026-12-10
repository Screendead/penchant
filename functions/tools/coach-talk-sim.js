'use strict';

// The trial's stand-in for the device: the coach's state between turns, the
// actions applied to it as lib/train/coach/apply.dart applies them (its
// refusals included), and the request rebuilt from it, so each turn the coach
// sees its own changes. Days are yyyy-MM-dd keys in UTC.

const { estimateMinutes } = require('../coach_talk.js');

const WEEKDAY = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const MAX_MEMORY = 80;
const MAX_CHECK_INS = 3;
const MAX_OPEN_QUESTIONS = 10;
const PURCHASES_PER_WEEK = 2;
const MAX_WEEKS = 3;
// A device built to Train 2 (caps train2).
const MAX_MINUTES = 240;

const dateOf = (key) => new Date(`${key}T00:00:00Z`);
const keyOf = (d) => d.toISOString().slice(0, 10);
const addDays = (key, n) => {
  const d = dateOf(key);
  d.setUTCDate(d.getUTCDate() + n);
  return keyOf(d);
};
const between = (a, b) => Math.round((dateOf(b) - dateOf(a)) / 86400000);
const weekday = (key) => WEEKDAY[dateOf(key).getUTCDay()];
const mondayOf = (key) => addDays(key, -((dateOf(key).getUTCDay() + 6) % 7));
const refDay = (ref) => ref.split('/')[0];

class Refused extends Error {
  constructor(reason) {
    super(reason);
    this.reason = reason;
  }
}

class CoachSim {
  // [table](day) is the programme's sessions on that day, refs set; [menu]
  // the coach's menu; [logs] newest first.
  constructor({ table, menu, logs = [], ledger = [], verdicts = [] }) {
    this.table = table;
    this.menu = new Map(menu.map((i) => [i.id, i]));
    this.logs = logs;
    this.weeks = new Map();
    this.ledger = ledger.map((e) => ({ ...e }));
    this.memory = [];
    this.nextMemory = 1;
    this.meals = [];
    this.verdicts = verdicts.map((v) => ({ ...v }));
    this.commendations = [];
    this.purchases = [];
    this.checkIns = [];
    this.questions = [];
    this.moves = [];
  }

  addLog(log) {
    this.logs.unshift(log);
    if (log.ref && !this.ledger.some((e) => e.ref === log.ref)) {
      this.ledger.push({ ref: log.ref, title: log.title, status: log.outcome === 'done' ? 'kept' : 'partial' });
    }
  }

  // Sessions of days before [today] that nothing logged or closed are missed.
  closeDays(today) {
    for (let d = addDays(today, -14); d < today; d = addDays(d, 1)) {
      for (const s of this.sessionsOn(d)) {
        if (!this.ledger.some((e) => e.ref === s.ref) && !this.logs.some((l) => l.ref === s.ref)) {
          this.ledger.push({ ref: s.ref, title: s.title, status: 'missed' });
        }
      }
    }
  }

  tableWeek(monday) {
    const out = [];
    for (let i = 0; i < 7; i++) out.push(...this.table(addDays(monday, i)));
    return out;
  }

  sessionsOn(day) {
    const week = this.weeks.get(mondayOf(day));
    return (week ? week.sessions : this.table(day)).filter((s) => refDay(s.ref) === day);
  }

  materialise(day) {
    const monday = mondayOf(day);
    if (!this.weeks.has(monday)) this.weeks.set(monday, { sessions: this.tableWeek(monday), why: null });
  }

  find(ref) {
    for (const w of this.weeks.values()) {
      const s = w.sessions.find((p) => p.ref === ref);
      if (s) return s;
    }
    throw new Refused('no_session');
  }

  remove(ref) {
    for (const w of this.weeks.values()) w.sessions = w.sessions.filter((p) => p.ref !== ref);
  }

  highestOrdinal(day, also = []) {
    let high = 0;
    const refs = [
      ...[...this.weeks.values()].flatMap((w) => w.sessions.map((p) => p.ref)),
      ...also.map((p) => p.ref),
      ...this.ledger.map((e) => e.ref),
      ...this.moves.flatMap((m) => [m.from, m.to]),
    ];
    for (const r of refs) if (refDay(r) === day) high = Math.max(high, Number(r.split('/')[1]));
    return high;
  }

  placed(spec, ref) {
    const named = (x) => ({ ...x, name: this.menu.get(x.variant)?.name ?? x.name });
    const filled = {
      ...spec,
      warmup: (spec.warmup || []).map(named),
      groups: spec.groups.map((g) => ({ rounds: g.rounds ?? 1, steps: g.steps.map(named) })),
      cooldown: (spec.cooldown || []).map(named),
    };
    const [day, n] = ref.split('/');
    return {
      ref, key: `c-${day.replace(/-/g, '')}-${n}`, title: spec.title, kind: spec.kind,
      minutes: estimateMinutes(spec, this.menu), spec: filled,
    };
  }

  replaced(p, spec) {
    const minutes = estimateMinutes(spec, this.menu);
    if (minutes < 5 || minutes > MAX_MINUTES) throw new Refused('minutes');
    p.spec = spec;
    p.minutes = minutes;
  }

  // One action that passed the stateless checks: {summary} or a Refused.
  // [live] is the session under way in the player, whose changes stay there.
  apply(a, now, live = null) {
    const today = now.date;
    const at = `${now.date} ${now.time}`;
    if (live && (a.type === 'adjust_dose' || a.type === 'swap_exercise') && a.session === live.ref) {
      return a.type === 'adjust_dose'
        ? `In the player: step ${a.step} ${JSON.stringify({ ...a, type: undefined, session: undefined, step: undefined })}`
        : `In the player: ${a.from} for ${a.to}`;
    }
    switch (a.type) {
      case 'set_week': {
        const old = this.weeks.get(a.weekStart);
        const base = old ? old.sessions : this.tableWeek(a.weekStart);
        const logged = new Set(this.logs.map((l) => l.ref).filter(Boolean));
        const kept = base.filter((p) => refDay(p.ref) < today || (refDay(p.ref) === today && logged.has(p.ref)));
        const next = new Map();
        const ordinal = (day) => {
          const n = next.get(day) ?? this.highestOrdinal(day, base) + 1;
          next.set(day, n + 1);
          return n;
        };
        const placed = a.sessions.map((p) => this.placed(p.session, `${p.day}/${ordinal(p.day)}`));
        for (const day of new Set(placed.map((p) => refDay(p.ref)))) {
          if ([...kept, ...placed].filter((p) => refDay(p.ref) === day).length > 2) throw new Refused('per_day');
        }
        this.weeks.set(a.weekStart, {
          sessions: [...kept, ...placed].sort((x, y) => (refDay(x.ref) < refDay(y.ref) ? -1 : 1)),
          why: a.why,
        });
        const keys = [...this.weeks.keys()].sort();
        while (keys.length > MAX_WEEKS) this.weeks.delete(keys.shift());
        return `${a.sessions.length} sessions set for the week of ${a.weekStart}`;
      }
      case 'move_session': {
        this.materialise(refDay(a.session));
        this.materialise(a.to);
        const p = this.find(a.session);
        if (this.sessionsOn(a.to).length >= 2) throw new Refused('per_day');
        const moved = `${a.to}/${this.highestOrdinal(a.to) + 1}`;
        this.remove(a.session);
        this.weeks.get(mondayOf(a.to)).sessions.push({ ...p, ref: moved });
        this.moves.push({ from: a.session, to: moved });
        return `Moved ${p.title} to ${weekday(a.to)}`;
      }
      case 'skip_session': {
        this.materialise(refDay(a.session));
        const p = this.find(a.session);
        this.remove(a.session);
        this.ledger.push({ ref: a.session, title: p.title, status: a.owed ? 'owed' : 'excused', why: a.why.slice(0, 200) });
        return `${p.title} on ${weekday(refDay(a.session))} ${a.owed ? 'skipped, owed' : 'excused'}`;
      }
      case 'swap_exercise': {
        this.materialise(refDay(a.session));
        const p = this.find(a.session);
        const steps = [...(p.spec.warmup || []), ...p.spec.groups.flatMap((g) => g.steps), ...(p.spec.cooldown || [])];
        if (!steps.some((x) => x.variant === a.from)) throw new Refused('not_in_session');
        const swap = (x) => {
          if (x.variant !== a.from) return x;
          const { cue: _cue, ...rest } = x;
          return { ...rest, variant: a.to, name: this.menu.get(a.to)?.name };
        };
        this.replaced(p, {
          ...p.spec,
          warmup: (p.spec.warmup || []).map(swap),
          groups: p.spec.groups.map((g) => ({ ...g, steps: g.steps.map(swap) })),
          cooldown: (p.spec.cooldown || []).map(swap),
        });
        return `Swapped ${a.from} for ${a.to} in ${p.title}`;
      }
      case 'adjust_dose': {
        this.materialise(refDay(a.session));
        const p = this.find(a.session);
        const all = [...(p.spec.warmup || []), ...p.spec.groups.flatMap((g) => g.steps), ...(p.spec.cooldown || [])];
        if (a.step >= all.length) throw new Refused('no_step');
        let index = 0;
        let changed = null;
        const adjust = (x) => {
          if (index++ !== a.step) return x;
          changed = { ...x };
          for (const k of ['sets', 'reps', 'kg', 'restSec', 'seconds', 'zone', 'bounds']) if (a[k] != null) changed[k] = a[k];
          return changed;
        };
        const warmup = (p.spec.warmup || []).map(adjust);
        const groups = p.spec.groups.map((g) => {
          const steps = g.steps.map(adjust);
          const holds = steps.includes(changed);
          return { ...g, rounds: holds && a.rounds != null ? a.rounds : g.rounds, steps };
        });
        if (a.rounds != null && !groups.some((g) => g.steps.includes(changed))) throw new Refused('rounds');
        const cooldown = (p.spec.cooldown || []).map(adjust);
        this.replaced(p, { ...p.spec, warmup, groups, cooldown });
        return `Changed ${changed.name || changed.variant} in ${p.title}`;
      }
      case 'log_meal':
        this.meals.push({
          day: a.day, ...(a.time ? { time: a.time } : {}), text: a.text,
          ...(a.proteinG != null ? { proteinG: a.proteinG } : {}), ...(a.kcal != null ? { kcal: a.kcal } : {}),
        });
        return 'Logged a meal';
      case 'remember':
        if (this.memory.length >= MAX_MEMORY) throw new Refused('memory_full');
        this.memory.push({ id: `m${this.nextMemory++}`, topic: a.topic, note: a.note, at: today });
        return `Noted: ${a.note}`;
      case 'forget':
        if (!this.memory.some((n) => n.id === a.memory)) throw new Refused('no_memory');
        this.memory = this.memory.filter((n) => n.id !== a.memory);
        return 'Forgot a note';
      case 'ask_intake': {
        if (this.questions.filter((q) => q.state === 'open').length >= MAX_OPEN_QUESTIONS) {
          throw new Refused('too_many_questions');
        }
        this.questions.push({ id: `c${this.questions.length + 1}`, section: a.section, q: a.text.slice(0, 200), state: 'open' });
        return `Asked: ${a.text}`;
      }
      case 'commend': {
        const week = mondayOf(today);
        if (this.commendations.some((c) => c.week === week)) throw new Refused('one_a_week');
        this.commendations.push({ week, title: a.title });
        return `Commended: ${a.title}`;
      }
      case 'weekly_verdict':
        if (this.verdicts.some((v) => v.week === a.week)) throw new Refused('already_given');
        this.verdicts.push({ week: a.week, grade: a.grade });
        return `Week of ${a.week}: ${a.grade}`;
      case 'write_off_owed': {
        const e = this.ledger.find((x) => x.ref === a.owed);
        if (!e) throw new Refused('no_entry');
        if (e.status !== 'owed' && e.status !== 'missed') throw new Refused('not_owed');
        e.status = 'writtenOff';
        e.why = a.why.slice(0, 200);
        return `Wrote off ${e.title}`;
      }
      case 'suggest_purchase': {
        const week = mondayOf(today);
        if (this.purchases.filter((p) => p.week >= week).length >= PURCHASES_PER_WEEK) throw new Refused('two_a_week');
        if (this.purchases.some((p) => p.status === 'open' && p.item.toLowerCase() === a.item.toLowerCase())) {
          throw new Refused('already_open');
        }
        this.purchases.push({
          id: `p${this.purchases.length + 1}`, week, item: a.item.slice(0, 80), costLow: a.costLow,
          costHigh: a.costHigh, currency: a.currency, status: 'open',
        });
        return `Suggested: ${a.item}`;
      }
      case 'schedule_check_in': {
        this.checkIns = this.checkIns.filter((c) => c.at.replace('T', ' ') > at);
        if (this.checkIns.length >= MAX_CHECK_INS) throw new Refused('three_pending');
        this.checkIns.push({ at: a.at, topic: a.topic });
        return `Check-in set for ${weekday(a.at.slice(0, 10))} at ${a.at.slice(11)}`;
      }
      case 'notify': {
        if (a.at == null) {
          this.quietWords = a.text;
          return `Quiet notice: ${a.text}`;
        }
        this.checkIns = this.checkIns.filter((c) => c.at.replace('T', ' ') > at && c.at !== a.at);
        if (this.checkIns.length >= MAX_CHECK_INS) throw new Refused('three_pending');
        this.checkIns.push({ at: a.at, topic: a.topic ?? 'general' });
        return `Notice ${weekday(a.at.slice(0, 10))} ${a.at.slice(11)}: ${a.text}`;
      }
      case 'commit': {
        this.commitments = this.commitments || [];
        if (this.commitments.filter((c) => c.status === 'open').length >= 5) throw new Refused('too_many_open');
        this.commitments.push({
          id: `k${this.commitments.length + 1}`, what: a.what, made: today, by: a.by, measure: a.measure,
          target: a.target, have: 0, status: 'open',
        });
        return `Holding you to: ${a.what}`;
      }
      case 'credit_workout': {
        const w = (this.workouts || []).find((x) => x.id === a.workout);
        if (!w) throw new Refused('no_workout');
        if (w.credit) throw new Refused('already_credited');
        if (w.planned) throw new Refused('logged_session');
        w.credit = a.bonus ? 'bonus' : 'counts';
        if (!a.bonus) w.creditRef = a.session;
        return a.bonus ? `Rewarded on top: ${w.activity}` : `Counted ${w.activity} as a session`;
      }
      case 'set_block': {
        this.nextRetest = this.nextRetest || 1;
        const retests = (a.retests || []).map((t) => ({ id: `t${this.nextRetest++}`, ...t }));
        this.block = { start: a.start, weeks: a.weeks, goal: a.goal, phases: a.phases, retests };
        return `Block set: ${a.weeks} weeks from ${weekday(a.start)} ${a.start}`;
      }
      case 'record_retest': {
        const t = (this.block?.retests || []).find((x) => x.id === a.retest);
        if (!t) throw new Refused('no_retest');
        this.retestResults = this.retestResults || [];
        if (this.retestResults.some((r) => r.retest === a.retest)) throw new Refused('already_given');
        this.retestResults.push({ retest: a.retest, title: t.title, measure: t.measure, day: a.day, value: a.value });
        return `Recorded: ${t.title}, ${a.value} ${t.measure}`;
      }
      case 'end_session':
        if (!live) throw new Refused('no_live');
        return `Ended the session: ${a.why}`;
      case 'decide':
        if (!live?.breach) throw new Refused('no_breach');
        return `${a.verdict}${a.restSec != null ? ` ${a.restSec} s` : ''}: ${a.why}`;
      default:
        throw new Refused('unknown_type');
    }
  }

  // Every action of a reply, with the stateless verdicts [checked] (one
  // reason or null each): [{type, applied, reason?, summary?}].
  applyAll(actions, checked, now, live = null) {
    return actions.map((a, i) => {
      const type = typeof a?.type === 'string' ? a.type : '?';
      if (checked[i] != null) return { type, applied: false, reason: checked[i] };
      try {
        return { type, applied: true, summary: this.apply(a, now, live) };
      } catch (e) {
        if (e instanceof Refused) return { type, applied: false, reason: e.reason };
        throw e;
      }
    });
  }

  plan(today) {
    const monday = mondayOf(today);
    const logged = new Set(this.logs.map((l) => l.ref).filter(Boolean));
    const days = [];
    for (let i = 0; i < 14; i++) {
      const date = addDays(today, i);
      days.push({
        date,
        weekday: weekday(date),
        sessions: this.sessionsOn(date).map((s) => ({ ...s, ...(logged.has(s.ref) ? { logged: true } : {}) })),
      });
    }
    return {
      lighterWeek: false,
      readiness: 'go',
      weekStarts: [monday, addDays(monday, 7)],
      authored: { thisWeek: this.weeks.has(monday), nextWeek: this.weeks.has(addDays(monday, 7)) },
      days,
    };
  }

  // The request's parts this state decides.
  request(now) {
    return {
      memory: this.memory,
      plan: this.plan(now.date),
      logs: this.logs.slice(0, 60),
      ledger: this.ledger.slice(-200).map(({ ref, title, status, why }) => ({ ref, title, status, ...(why ? { why } : {}) })),
      records: {
        verdicts: this.verdicts.slice(-8),
        commendations: this.commendations.slice(-4).map((c) => c.title.slice(0, 60)),
        purchases: this.purchases.map(({ week: _w, ...p }) => p),
        checkIns: this.checkIns,
      },
      meals: this.meals.filter((m) => between(m.day, now.date) < 14),
      coachQuestions: this.questions,
      ...(this.workouts ? { workouts: this.workouts.map(({ creditRef, ...w }) => ({ ...w, ...(creditRef ? { creditRef } : {}) })) } : {}),
      ...(this.commitments ? { commitments: this.commitments.map(({ have, ...c }) => ({ ...c, ...(have != null ? { have } : {}) })) } : {}),
      ...(this.block || this.retestResults ? { block: this.blockJson(now.date) } : {}),
    };
  }

  blockJson(today) {
    const b = this.block;
    const results = (this.retestResults || []).map(({ title, measure, day, value }) => ({ title, measure, day, value }));
    if (!b) return { results };
    const week = Math.max(0, Math.min(13, Math.floor(between(b.start, today) / 7) + 1));
    return {
      start: b.start, weeks: b.weeks, week, goal: b.goal, phases: b.phases,
      retests: b.retests.map((t) => {
        const r = (this.retestResults || []).find((x) => x.retest === t.id);
        const placed = this.sessionsOn(t.day).some((sx) => sx.title.toLowerCase() === t.title.toLowerCase());
        return { ...t, placed, ...(r ? { result: r.value } : {}) };
      }),
      results,
    };
  }
}

module.exports = { CoachSim, addDays, weekday, mondayOf };
