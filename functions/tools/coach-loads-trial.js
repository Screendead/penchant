'use strict';

// One turn asking the coach to move a plan onto the kit's loads, where every
// dumbbell step in the plan holds a load the kit cannot make (several to a
// session). Prints each load the coach sets, whether the kit makes it, what
// was refused inside the turn, the reply and the cost. Nothing here is
// anyone's real data.
// Run: ANTHROPIC_API_KEY=... node functions/tools/coach-loads-trial.js

const Anthropic = require('@anthropic-ai/sdk');
const talk = require('../coach_talk.js');
const { fullRequest } = require('./coach-full-request.js');

const KIT = [2, 4.5, 7.5, 9, 12, 14.5, 17, 19.5];

async function main() {
  const text = 'Update my dumbbell workouts to use my kit\'s weights.';
  const request = fullRequest({ text, chat: [{ role: 'person', at: '2026-12-09 20:10', text }] });
  request.profile.loads = { db: KIT, db2: KIT };
  // The full request carries two answers without ids, which the contract refuses.
  request.intake.answers = request.intake.answers.filter((a) => a.id != null);
  const input = talk.validInput(request);
  if (input === null) throw new Error('invalid input');
  const client = new Anthropic({ maxRetries: 1, timeout: 90000 });
  const wrapped = {
    messages: {
      stream: (body, options) => {
        for (const b of [body.messages.at(-1).content].flat()) {
          if (b.type === 'tool_result' && /^Refused/.test(b.content)) console.log(`(in turn) ${b.content}`);
        }
        return client.messages.stream(body, options);
      },
    },
  };
  const turn = await talk.coachTalk(wrapped, input);
  const menu = new Map(input.menu.map((i) => [i.id, i]));
  const specs = new Map(input.plan.days.flatMap((d) => d.sessions.map((p) => [p.ref, p.spec])));
  for (const a of turn.reply?.actions || []) {
    if (a.type !== 'adjust_dose' || a.kg == null) {
      console.log(a.type);
      continue;
    }
    const spec = specs.get(a.session);
    const step = spec && [...(spec.warmup || []), ...spec.groups.flatMap((g) => g.steps), ...(spec.cooldown || [])][a.step];
    console.log(`${a.session} ${menu.get(step?.variant)?.name} ${step?.kg} -> ${a.kg} kg${KIT.includes(a.kg) ? '' : ' NOT MAKEABLE'}`);
  }
  console.log(`\nreason ${turn.reason}, refused in turn ${turn.refused}, rounds ${turn.rounds}`);
  console.log(`reply: ${turn.reply?.message}`);
  console.log(`about $${talk.turnCost(turn.usage, turn.model)?.toFixed(4)} spent (${turn.model})`);
}

main();
