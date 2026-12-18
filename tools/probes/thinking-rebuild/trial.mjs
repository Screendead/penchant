// M0 probe: is a conversation rebuilt between turns from stored text, with no
// thinking blocks from earlier assistant turns, accepted by the Messages API
// with adaptive thinking and tool use on the models coach-brain.md names?
//
// Run: node tools/probes/thinking-rebuild/trial.mjs
// The key is read at run time from ANTHROPIC_ENV_FILE, else
// ~/development/tracker-tools/anthropic.env (a line `export ANTHROPIC_API_KEY=...`).
// It is never printed. Raw HTTP so the probe needs no npm install.

import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

const envFile = process.env.ANTHROPIC_ENV_FILE ?? join(homedir(), 'development/tracker-tools/anthropic.env');
const key = /ANTHROPIC_API_KEY=["']?([^"'\s]+)/.exec(readFileSync(envFile, 'utf8'))?.[1];
if (!key) throw new Error(`no ANTHROPIC_API_KEY in ${envFile}`);

const SONNET = 'claude-sonnet-5-5';
const HAIKU = 'claude-haiku-5-5';

const tools = [{
  name: 'look_up',
  description: 'Read one part of the person\'s journal from their phone.',
  strict: true,
  input_schema: {
    type: 'object',
    properties: { part: { type: 'string', enum: ['sessions', 'meals', 'sleep'] } },
    required: ['part'],
    additionalProperties: false,
  },
}];

const system = 'You are a blunt training coach. Answer in at most two sentences. Use look_up when you need data.';

// An earlier turn as the thread stores it: the coach's words and its tool
// call, the phone's tool result, the coach's reply. No thinking blocks.
const earlierTurn = [
  { role: 'user', content: 'How did my sessions go this week?' },
  { role: 'assistant', content: [
    { type: 'text', text: 'Let me check your sessions.' },
    { type: 'tool_use', id: 'toolu_01Rebuilt000000000000001', name: 'look_up', input: { part: 'sessions' } },
  ] },
  { role: 'user', content: [
    { type: 'tool_result', tool_use_id: 'toolu_01Rebuilt000000000000001', content: 'Mon run 30 min; Wed strength 45 min; Fri run 25 min (cut short).' },
  ] },
  { role: 'assistant', content: [{ type: 'text', text: 'Three of three done, Friday cut short. Solid week.' }] },
];

// A new turn after it.
const completed = [...earlierTurn, { role: 'user', content: 'Should I add a fourth session next week?' }];

// Mid-turn: the last assistant message is a tool call whose thinking was not
// kept, and the request carries its result. The design keeps thinking within
// a turn (`carry`); this checks what happens if it is lost.
const midTurn = [
  ...earlierTurn,
  { role: 'user', content: 'And my meals?' },
  { role: 'assistant', content: [
    { type: 'tool_use', id: 'toolu_01Rebuilt000000000000002', name: 'look_up', input: { part: 'meals' } },
  ] },
  { role: 'user', content: [
    { type: 'tool_result', tool_use_id: 'toolu_01Rebuilt000000000000002', content: 'Average 2100 kcal, protein 95 g a day.' },
  ] },
];

const cases = [
  { name: 'sonnet, new turn after a rebuilt tool turn', model: SONNET, effort: 'low', messages: completed },
  { name: 'sonnet, same, history check opted into ("error")', model: SONNET, effort: 'low', messages: completed, enforce: true },
  { name: 'sonnet, mid-turn tool_result after a tool_use with no thinking', model: SONNET, effort: 'low', messages: midTurn, enforce: true },
  { name: 'haiku, new turn after a rebuilt tool turn', model: HAIKU, effort: 'low', messages: completed },
  { name: 'haiku, mid-turn tool_result after a tool_use with no thinking', model: HAIKU, effort: 'low', messages: midTurn, enforce: true },
];

const total = { input: 0, output: 0 };
for (const c of cases) {
  const thinking = { type: 'adaptive' };
  const headers = { 'x-api-key': key, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' };
  if (c.enforce) {
    thinking.block_binding = { prefix_mismatch_behavior: 'error' };
    headers['anthropic-beta'] = 'thinking-binding-controls-2026-08-01';
  }
  const body = {
    model: c.model,
    max_tokens: 1024,
    system,
    tools,
    tool_choice: { type: 'auto' },
    thinking,
    output_config: { effort: c.effort },
    messages: c.messages,
  };
  const res = await fetch('https://api.anthropic.com/v1/messages', { method: 'POST', headers, body: JSON.stringify(body) });
  const json = await res.json();
  if (!res.ok) {
    console.log(`REJECTED ${res.status}  ${c.name}\n  ${JSON.stringify(json.error)}`);
    continue;
  }
  total.input += json.usage.input_tokens;
  total.output += json.usage.output_tokens;
  const blocks = json.content.map((b) => b.type).join(',');
  const words = json.content.filter((b) => b.type === 'text').map((b) => b.text).join(' ').slice(0, 160);
  console.log(`ACCEPTED ${res.status}  ${c.name}\n  stop=${json.stop_reason} blocks=[${blocks}] usage=${json.usage.input_tokens}in/${json.usage.output_tokens}out` +
    (json.input_transformations ? ` input_transformations=${JSON.stringify(json.input_transformations)}` : '') +
    `\n  "${words}"`);
}
console.log(`total tokens: ${total.input} input, ${total.output} output`);
