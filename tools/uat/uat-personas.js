export const meta = {
  name: 'uat-personas',
  description: 'Simulated user acceptance test: 24 personas with goals, no directions, on three simulators; catalogue praise, frustrations and screenshots',
  phases: [{ title: 'Pilot' }, { title: 'Sessions' }],
}

const WT = '~/development/tracker-worktrees/uat'
const CAT = '~/development/tracker-worktrees/uat-catalogue/docs/uat/2026-12-17'
const SHOTS = '~/Library/Caches/penchant-uat/shots'
// A re-run passes {ids, tag, note}: only those personas, files named <id><tag>.
const IDS = (args && args.ids) || null
const TAG = (args && args.tag) || ''
const NOTE = (args && args.note) || ''
const LANES = [
  { udid: '1521AF1E-257D-437E-8DA0-E9CCB12B8D0A', name: 'UAT pilot' },
  { udid: 'F0CDE8BE-4B58-4663-B484-DCCBF1298E82', name: 'UAT 2' },
  { udid: '95DEF10B-3312-4963-B791-C076C8B09485', name: 'UAT 3' },
]

const PATIENCE = {
  high: 'You are patient and curious: you explore, try several routes, and keep going for up to about 70 actions or 25 minutes before you stop.',
  medium: 'You give a fair go: you try a couple of routes when something is unclear, but if you are stuck for several attempts you move on or stop. Up to about 45 actions or 15 minutes.',
  low: 'You are not very motivated. You do not explore menus or settings hunting for things, you do not read long text, and you give up quickly: if what you want is not obvious within two or three tries, you stop and say why (giving up is a real, valid result). Up to about 20 actions or 7 minutes.',
}

// Longest expected sessions first, so the shared queue finishes evenly.
const P = [
  { id: 'maya', area: 'Logging and Today', patience: 'medium', who: 'Maya, 34, product designer, comfortable with apps. You track coffee, wine and water and have about two months of history in the app.',
    goal: 'You forgot to log last night\'s two glasses of wine and this morning\'s second coffee. Get your journal right. Then find out whether this week is heavier than usual for you, and whether that afternoon coffee will still be in your system at bedtime.' },
  { id: 'priya', area: 'Trends and history', patience: 'high', who: 'Priya, 29, data analyst, likes numbers and charts. You have over a year of history across eight habits.',
    goal: 'You changed jobs about five months ago. Find out whether your drinking, or anything else, changed around then. Then get all of your data out in a form you could open in a spreadsheet.' },
  { id: 'sam', area: 'Insights', patience: 'high', who: 'Sam, 41, manager, sleeps badly. Six months of coffee and wine history with notes. You use Apple Health on this phone.',
    goal: 'You keep ending up with a glass of wine late at night. Find out whether the app can tell you what tends to lead to it, and whether it is linked to your sleep.' },
  { id: 'rosa', area: 'Claude features', patience: 'high', who: 'Rosa, 39, writes a few sentences in the app most days. Eight months of history.',
    goal: 'You want to ask your journal questions in plain English, for example what was going on in the weeks you drank the most, and get a real answer.' },
  { id: 'dan', area: 'Training', patience: 'high', who: 'Dan, 30, office worker, wants to get fit. Has never used the training side of the app. No Apple Watch.',
    goal: 'You want to be able to run 5k in a few months. Get a plan that fits where you are now, and start today\'s session.' },
  { id: 'alex', area: 'Training', patience: 'medium', who: 'Alex, 26, lifts weights four times a week, uses Health on this phone. Has not used the training side of this app yet. No Apple Watch with you today.',
    goal: 'Set up your training in the app so it fits what you already do, do a strength session, and see how you compare with last time.' },
  { id: 'jo', area: 'Food', patience: 'medium', who: 'Jo, 38, busy parent of two, has been logging meals in the app for six weeks.',
    goal: 'Log what you have eaten today. Then sort out dinners for the rest of the week and know what you need to buy.' },
  { id: 'ben', area: 'Claude features', patience: 'medium', who: 'Ben, 55, accountant, a year of history in the app with a few notes.',
    goal: 'You would like a written summary of how your year has gone, something you could sit and read on a Sunday.' },
  { id: 'nadia', area: 'Account and privacy', patience: 'high', who: 'Nadia, 31, privacy-conscious, careful with apps. You have never used Penchant. If you need an email, use nadia.uat@example.com and make up a password. Making an account is part of this test and the owner has approved it: the account exists only on the local test server (Firebase emulators, project demo-tracker), never a real service. Decide in character whether Nadia would make one, but if she would, do it, and test what an account adds (backup and restore, what it uploads).',
    goal: 'Start using the app. Make sure nobody who picks up your phone can read your journal, find out exactly what of your data leaves your phone, and make sure you could get your journal back if you lost this phone.' },
  { id: 'lena', area: 'Insights', patience: 'medium', who: 'Lena, 37, four months of history across four habits. A friend told you the app has a game where you guess your week.',
    goal: 'Make your guess for this week and find out how good you are at judging yourself.' },
  { id: 'ellie', area: 'Mood', patience: 'medium', who: 'Ellie, 27, anxious lately, has been recording her moods in the app for three weeks.',
    goal: 'Record how you are feeling right now, with a note about why. Then look back over your moods for the last couple of weeks and see if anything stands out.' },
  { id: 'kemi', area: 'Food', patience: 'medium', who: 'Kemi, 33, has logged her meals for six weeks.',
    goal: 'Understand when you eat: is your eating window regular, do weekends look different, and are you eating later than you think?' },
  { id: 'marcus', area: 'Mood', patience: 'medium', who: 'Marcus, 44, sceptical of wellness apps, logs wine and beer and has recorded moods for three weeks.',
    goal: 'You suspect you feel worse the day after you drink. Find out whether the app can show you if that is true.' },
  { id: 'chris', area: 'Account and privacy', patience: 'medium', who: 'Chris, 48, ten months of history across five habits, not very technical.',
    goal: 'You are getting a new phone next week. Make sure you will not lose your journal when you switch.' },
  { id: 'gareth', area: 'Trends and history', patience: 'medium', who: 'Gareth, 61, retired, uses his phone for calls and photos mostly. Logs whisky and walks.',
    goal: 'Your GP asked how much you drink. Get something you could show or send her that sums up the last month.' },
  { id: 'tom', area: 'Logging and Today', patience: 'low', who: 'Tom, 52, cutting down on smoking, not confident with technology. A month of history: cigarettes, beer, nicotine gum.',
    goal: 'You just had a strong craving for a cigarette and did not smoke. You want that noted. You would also like the app to nudge you during the day to check how you are doing.' },
  { id: 'raj', area: 'Insights', patience: 'low', who: 'Raj, 35, very busy, logs coffee, beer and runs and has done for months.',
    goal: 'You want the app to just tell you one useful thing about your habits. You will give it a few minutes, no more.' },
  { id: 'bev', area: 'Training', patience: 'low', who: 'Bev, 49, her GP said she should exercise more. Hates gyms. Only logs wine in the app.',
    goal: 'See whether this app can get you doing something easy and gentle today.' },
  { id: 'zoe', area: 'Claude features', patience: 'low', who: 'Zoe, 22, student, logs coffee, cigarettes and social media time. Hates tapping through screens.',
    goal: 'You want to just tell the app what you did today in your own words instead of tapping things in.' },
  { id: 'sue', area: 'Trends and history', patience: 'low', who: 'Sue, 58, works in a shop, logs wine and beer, not into apps.',
    goal: 'You have a feeling you have been drinking more lately. Find out if that is true.' },
  { id: 'ines', area: 'Mood', patience: 'low', who: 'Ines, 31, unconvinced mood tracking is worth it, logs wine and coffee.',
    goal: 'Log your mood quickly. If it is a faff you will not bother again.' },
  { id: 'pat', area: 'Account and privacy', patience: 'low', who: 'Pat, 66, retired, logs whisky. Fed up with this phone buzzing at him.',
    goal: 'The app keeps sending you reminders and you are fed up with them. Make them stop, without losing your whisky log.' },
  { id: 'liam', area: 'Food', patience: 'low', who: 'Liam, 27, lives on takeaways and logs them in the app.',
    goal: 'You just had a takeaway. Log it. That is all you want to do.' },
  { id: 'kev', area: 'Logging and Today', patience: 'low', who: 'Kev, 23, only installed this because his partner asked. Logs energy drinks and vapes, rarely.',
    goal: 'You just had a vape. Log it. If it is a hassle you will probably delete the app.' },
]

const PREP_SCHEMA = { type: 'object', properties: { ok: { type: 'boolean' }, detail: { type: 'string' } }, required: ['ok', 'detail'] }
const UAT_SCHEMA = { type: 'object', properties: {
  outcome: { type: 'string', enum: ['achieved', 'partly', 'gave up', 'blocked'] },
  actions_taken: { type: 'integer' },
  journey: { type: 'array', items: { type: 'string' }, description: 'what you did and saw, step by step, in plain words, as the persona' },
  praise: { type: 'array', items: { type: 'string' } },
  frustrations: { type: 'array', items: { type: 'object', properties: {
    what: { type: 'string' }, where: { type: 'string' }, severity: { type: 'string', enum: ['blocker', 'major', 'minor'] }, screenshot: { type: 'string' } },
    required: ['what', 'where', 'severity'] } },
  confusing_words: { type: 'array', items: { type: 'string' } },
  suggestions: { type: 'array', items: { type: 'string' } },
  environment_suspicions: { type: 'array', items: { type: 'string' }, description: 'things that may be test-setup limits rather than the app' },
  verdict_quote: { type: 'string', description: 'one line in character' },
  would_keep_using: { type: 'string' } },
  required: ['outcome', 'journey', 'praise', 'frustrations', 'verdict_quote', 'would_keep_using'] }

function prepPrompt(p, lane) {
  return `You set up an iPhone simulator for a user test. Run commands exactly; you are not the tester.
Device: ${lane.udid} (${lane.name}). Only touch this device.
1. Run (sandbox off; a hook may add a busy-run prefix: re-issue exactly as it prints): \`cd ${WT} && tools/uat/prepare.sh ${lane.udid} ${p.id}\`. It erases the simulator, seeds persona "${p.id}" into the local emulators and installs Penchant. It takes 2-6 minutes; use a long timeout. If it fails, read the last 40 lines of its log (path printed) and retry once.
2. ${p.id === 'nadia' ? 'Skip Health seeding.' : `Run \`cd ${WT} && tools/uat/seed-health.sh ${lane.udid} ${p.id}\` in the background (run_in_background). When it prints "TAP: allow Health access", use mcp__Claude_Code_iOS_Simulator__control (load with ToolSearch "select:mcp__Claude_Code_iOS_Simulator__control"; always pass device ${lane.udid}; never call attach): screenshot, tap "Select All ... Topics" (about 207,770 in a 721x1568 space), swipe from (360,1300) to (360,200), tap "Allow" (about 360,1219), screenshot to confirm. Then wait for the script to finish (SEED DONE).`}
3. Relaunch Penchant so it is in front: \`xcrun simctl terminate ${lane.udid} com.screendead.penchant; xcrun simctl launch ${lane.udid} com.screendead.penchant\`, wait 5 s, screenshot. ${p.id === 'nadia' ? 'Expect the welcome or sign-in screen.' : 'Expect the app signed in on Today with entries, no sign-in screen.'}
Return ok=true only if the app shows the expected screen; detail = one line on what the final screenshot shows and anything odd.`
}

function testPrompt(p, lane) {
  return `You are taking part in a user acceptance test of an iPhone app called Penchant. Stay in character the whole time.

WHO YOU ARE: ${p.who}
${PATIENCE[p.patience]}

YOUR GOAL: ${p.goal}

How this works:
- This is your iPhone (a simulator, device ${lane.udid}). Penchant is open on it${p.id === 'nadia' ? '' : ' and already holds your own history'}. Use it only through mcp__Claude_Code_iOS_Simulator__control (load it with ToolSearch "select:mcp__Claude_Code_iOS_Simulator__control"; always pass device "${lane.udid}"; never call attach). Take a screenshot before acting and after each action that changes the screen; coordinates are points in the space the tool reports.
- You know the app ONLY from what you see on screen, exactly like a real person. Do NOT read any files, code, docs or websites, and do not search the computer for information about the app. The only shell command you may run is the screenshot-saving one below.
- Nobody will tell you how to use the app. Find your own way, or don't. Behave as your character would: if they would give up, give up.
- If the app asks for a permission (Health, Calendar, notifications, location), answer as your character would.
- Test environment, not the app: ignore the red DEBUG ribbon in the corner; there is no Apple Watch; notifications may not arrive. If something looks broken for a reason like that, list it under environment_suspicions as well as saying what you saw.
- SCREENSHOTS: every time you hit a frustration, confusion or roadblock, save a screenshot of it with \`xcrun simctl io ${lane.udid} screenshot ${SHOTS}/${p.id}${TAG}-NN-short-label.png\` (NN = 01, 02, ...; if the sandbox refuses, retry the same command with the sandbox off), and put that file name in the frustration's screenshot field. You may also save one or two of things you liked.

When you stop (goal reached, gave up, or out of time), report honestly and frankly as ${p.who.split(',')[0]}: praise what works, and describe every frustration or roadblock plainly, with where it happened and how bad it was. Do not soften it and do not invent problems. Use plain words, not developer words.`
}

function writePrompt(p, lane, prep, r) {
  return `Write the catalogue entry for one user-test session. Use only Bash and file writing.
1. For each PNG in ${SHOTS} starting with "${p.id}${TAG}-": convert to a JPEG at most 800 px tall with \`sips -s format jpeg -s formatOptions 70 -Z 800 <png> --out ${CAT}/shots/<same name>.jpg\` (sandbox off if refused), one file at a time. Only after its JPEG exists, move that one PNG away with \`trash <that png>\`. Never use rm, never trash a folder or a wildcard, and never touch a file that does not start with "${p.id}${TAG}-": other sessions are writing their screenshots to the same folder right now.
2. Write ${CAT}/${p.id}${TAG}.md, in plain Markdown, with: a title "${p.id[0].toUpperCase() + p.id.slice(1)}: ${p.area}${NOTE ? ' (' + NOTE + ')' : ''}"; a short header block (persona, patience ${p.patience}, goal, outcome, actions taken, simulator ${lane.name}); "Verdict" (the quote, and would keep using); "Journey" (numbered); "What worked" (bullets); "Frustrations and roadblocks" (a table: severity, where, what, screenshot as a relative link shots/<name>.jpg or "none"); "Confusing words"; "Suggestions"; "Possibly the test setup" (environment suspicions); and "Setup" (one line: ${JSON.stringify(prep && prep.detail || '')}). Keep the tester's own words. Do not add analysis.
Session result JSON: ${JSON.stringify(r)}
Return the path written.`
}

async function session(p, lane) {
  const prep = await agent(prepPrompt(p, lane), { label: `prep:${p.id}`, phase: 'Sessions', schema: PREP_SCHEMA, model: 'sonnet', effort: 'low' })
  if (!prep || !prep.ok) {
    const prep2 = await agent(prepPrompt(p, lane) + '\nA previous setup attempt failed: ' + JSON.stringify(prep), { label: `prep2:${p.id}`, phase: 'Sessions', schema: PREP_SCHEMA, model: 'sonnet', effort: 'medium' })
    if (!prep2 || !prep2.ok) return { id: p.id, error: 'setup failed', prep: prep2 || prep }
  }
  const r = await agent(testPrompt(p, lane), { label: `test:${p.id}`, phase: 'Sessions', schema: UAT_SCHEMA, model: 'opus', effort: 'medium', agentType: 'Explore' })
  if (!r) return { id: p.id, error: 'tester returned nothing' }
  const file = await agent(writePrompt(p, lane, prep, r), { label: `write:${p.id}`, phase: 'Sessions', model: 'haiku', effort: 'low' })
  return { id: p.id + TAG, area: p.area, patience: p.patience, outcome: r.outcome, file, nFrustrations: r.frustrations.length, blockers: r.frustrations.filter(f => f.severity === 'blocker').map(f => f.what) }
}

const queue = IDS ? P.filter(p => IDS.includes(p.id)) : P.slice()
const results = []

if (!IDS) {
  phase('Pilot')
  const first = queue.shift()
  const pilot = await session(first, LANES[0])
  results.push(pilot)
  log(`pilot ${first.id}: ${pilot.error || pilot.outcome}`)
  if (pilot.error) return { stoppedAfterPilot: true, results }
}

phase('Sessions')
async function lane(l) {
  while (queue.length) {
    const p = queue.shift()
    const res = await session(p, l).catch(e => ({ id: p.id, error: String(e) }))
    results.push(res)
    log(`${p.id} (${l.name}): ${res.error || res.outcome}; ${queue.length} left`)
  }
}
await parallel(LANES.map(l => () => lane(l)))
return { results }