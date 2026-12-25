'use strict';

// What coachTalk's or coachTurn's process holds at its peak for a turn with six
// photos of the largest size, which sets its memory in index.js. The function itself
// runs, behind the body parser Google's functions-framework uses, against a
// stand-in for the Claude API that asks for four rounds. Nothing leaves this
// machine, no key is needed. Run with the number of turns at once (default 1)
// and the function (default coachTalk):
//   node functions/tools/coach-photo-memory.js 1 coachTurn
// The process is a fresh one each time; --max-old-space-size in NODE_OPTIONS
// shows how little heap it can do with.

const { fork } = require('node:child_process');
const http = require('node:http');

// coachTurn's largest photo is 200,000 characters of base64.
const FUNCTION = process.argv[3] ?? 'coachTalk';
const PHOTO_BYTES = FUNCTION === 'coachTurn' ? 149997 : 520000;
const ROUNDS = 4;
// A call takes the model seconds, in which other turns arrive.
const CALL_MS = 400;

if (process.send) {
  process.env.FIREBASE_DEBUG_MODE = 'true';
  if (FUNCTION === 'coachTurn') process.env.FUNCTIONS_EMULATOR = 'true';
  delete process.env.ANTHROPIC_API_KEY;
  process.env.FIREBASE_DEBUG_FEATURES = JSON.stringify({ skipTokenVerification: true });
  for (const key of ['FEDERATION_RULE_ID', 'ORGANIZATION_ID', 'SERVICE_ACCOUNT_ID', 'WORKSPACE_ID']) process.env[`ANTHROPIC_${key}`] = 'stand-in';
  const real = globalThis.fetch;
  globalThis.fetch = (url, init) => {
    const u = String(url);
    if (u.startsWith('http://metadata')) return Promise.resolve(new Response('token'));
    if (u.includes('/oauth/')) return Promise.resolve(Response.json({ access_token: 'stand-in', expires_in: 3600, token_type: 'Bearer' }));
    if (!u.startsWith('https://api.anthropic.com/v1/messages')) throw new Error(`no such address here: ${u}`);
    return real(process.env.STAND_IN, init);
  };
  const express = require('express');
  const bodyParser = require('body-parser');
  const functions = require('../index.js');
  const app = express();
  app.use(bodyParser.json({ limit: '1024mb', verify: (req, _res, buf) => { req.rawBody = buf; } }));
  app.post('/', functions[FUNCTION]);
  const server = app.listen(0, '127.0.0.1', () => process.send({ port: server.address().port, rss: process.memoryUsage().rss }));
  let peak = 0;
  setInterval(() => { peak = Math.max(peak, process.memoryUsage().rss); }, 2);
  process.on('message', () => process.send({ peak }));
} else {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}

const body = (req) => new Promise((resolve) => {
  const parts = [];
  req.on('data', (d) => parts.push(d));
  req.on('end', () => resolve(Buffer.concat(parts)));
});

// The same reply as coachTurn's client reads it, streamed.
function streamed(message) {
  const events = [{ type: 'message_start', message: { ...message, content: [], stop_reason: null } }];
  message.content.forEach((b, index) => {
    const text = b.type === 'text';
    events.push(
      { type: 'content_block_start', index, content_block: text ? { type: 'text', text: '' } : { ...b, input: {} } },
      { type: 'content_block_delta', index, delta: text ? { type: 'text_delta', text: b.text } : { type: 'input_json_delta', partial_json: JSON.stringify(b.input) } },
      { type: 'content_block_stop', index },
    );
  });
  events.push({ type: 'message_delta', delta: { stop_reason: message.stop_reason }, usage: { output_tokens: 1 } }, { type: 'message_stop' });
  return events.map((e) => `event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`).join('');
}

// coachTurn's request at its largest: six photos and every other part at its limit together.
function turnRequest(day, data) {
  const { AREAS, MAX_PAYLOAD_CHARS } = require('../coach_turn/wire.js');
  return {
    v: 1, caps: require('../coach_turn/contract/caps.json'), round: 0, ability: 'talk', domain: 'food', trigger: 'message', text: 'That’s lunch.', carry: null, toolResults: [],
    card: { now: Date.now(), timeZone: 'Europe/London', locale: 'en_GB', units: 'kilograms', country: 'GB', areas: AREAS, has: {}, needs: [], recent: [], habits: [] },
    parts: { meals: { meals: [], filler: 'x'.repeat(MAX_PAYLOAD_CHARS - 2000) }, foodPhotos: [1, 2, 3, 4, 5, 6].map((n) => ({ id: `f${n}`, day, data })) },
  };
}

async function main() {
  const { fullRequest } = require('./coach-full-request.js');
  const turns = Number(process.argv[2] ?? 1);
  let images = 0;
  let largest = 0;
  const api = http.createServer(async (req, res) => {
    const sent = await body(req);
    largest = Math.max(largest, sent.length);
    const { messages } = JSON.parse(sent);
    images = Math.max(images, messages[0].content.filter((b) => b.type === 'image').length);
    const round = (messages.length + 1) / 2;
    await new Promise((r) => setTimeout(r, CALL_MS));
    const message = {
      id: 'msg', type: 'message', role: 'assistant', model: 'stand-in', usage: { input_tokens: 1, output_tokens: 1 },
      ...(round < ROUNDS
        ? { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: `t${round}`, name: 'remember', input: { note: `Note ${round}.`, topic: 'food' } }] }
        : { stop_reason: 'end_turn', content: [{ type: 'text', text: 'Done.' }] }),
    };
    const stream = JSON.parse(sent).stream === true;
    res.setHeader('content-type', stream ? 'text/event-stream' : 'application/json');
    res.end(stream ? streamed(message) : JSON.stringify(message));
  });
  await new Promise((r) => api.listen(0, '127.0.0.1', r));
  const child = fork(__filename, ['', FUNCTION], { env: { ...process.env, STAND_IN: `http://127.0.0.1:${api.address().port}` }, stdio: ['ignore', 'ignore', 'inherit', 'ipc'] });
  const next = () => new Promise((resolve, reject) => {
    child.once('message', resolve);
    child.once('exit', (code, signal) => reject(new Error(`the function's process ended: ${code ?? signal}`)));
  });
  const { port, rss } = await next();

  // A curly quote makes the body a two-byte string once it is read.
  const input = fullRequest({ text: 'That’s lunch.' });
  input.caps.push('train3');
  const data = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), Buffer.alloc(PHOTO_BYTES - 3, 0x5a)]).toString('base64');
  if (FUNCTION === 'coachTalk') input.photos = [1, 2, 3, 4, 5, 6].map((n) => ({ id: `f${n}`, day: input.now.date, data }));
  const part = (v) => Buffer.from(JSON.stringify(v)).toString('base64url');
  const token = (n) => `${part({ alg: 'none' })}.${part({ sub: `user${n}`, uid: `user${n}`, email: 'a@b.test', email_verified: true, firebase: { sign_in_provider: 'password' } })}.x`;
  const { randomUUID } = require('node:crypto');
  const turn = FUNCTION === 'coachTurn' ? { ...turnRequest(new Date().toISOString().slice(0, 10), data), turnId: randomUUID() } : input;
  const sent = JSON.stringify({ data: turn });
  const answers = await Promise.all(Array.from({ length: turns }, async (_, n) => {
    const r = await fetch(`http://127.0.0.1:${port}/`, {
      method: 'POST', headers: { 'content-type': 'application/json', authorization: `Bearer ${token(n)}` }, body: sent,
    });
    const { result } = await r.json();
    return result?.done?.reason ?? result?.reason ?? `HTTP ${r.status}`;
  }));
  child.send('peak');
  const { peak } = await next();
  const mb = (n) => `${(n / 1048576).toFixed(1)} MiB`;
  console.log(`request ${mb(Buffer.byteLength(sent))}, largest call to the model ${mb(largest)} with ${images} photos, answers: ${answers.join(', ')}`);
  console.log(`${turns} at once: ${mb(rss)} before, ${mb(peak)} at the peak`);
  child.removeAllListeners('exit');
  child.kill();
  api.close();
}
