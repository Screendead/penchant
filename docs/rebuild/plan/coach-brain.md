# The coach pipeline

Seam 4 of the spine (`README.md` section 4). This file designs how a message to the coach is answered: on the phone
where it can be, by a routing call and one specialist where it cannot; one daily allowance; the consent; the "what I
read" line; the checks on every proposed change; and how all of it sits beside the frozen app's callables.

It does not design the cards a reply shows or the action catalogue (`coach-kit-and-actions.md`), the store
(`data-sync-and-sealing.md`), or the Needs list (`today-and-needs.md`). It uses them through the seams listed at the
end.

Sources checked on 2026-12-17: Apple's Foundation Models documentation (`SystemLanguageModel`, "Generating content and
performing tasks with Foundation Models"), Firebase's callable-functions documentation (streaming), and the Claude API
model and parameter reference. Facts taken from them are marked (docs). Everything about today's server is from
`../keep-server-contract.md` and `../today-coach-reach.md`.

## 1. What the person sees

One conversation. The person types, speaks or taps a chip, and one of three things happens.

1. **The phone answers.** "2 coffees and a cig", "undo that", "open Trends", "how many coffees this week", "move
   Friday's session to Saturday", "too heavy". The reply is there before the keyboard has dropped. It works with no
   signal, before verification, and before any consent. It has no footer.
2. **Claude answers.** "Why are my Thursdays so heavy?", "plan next week around the trip", "write me a letter about
   this year". A working line appears inside the thread ("Reading your question", "Counting",
   "Writing"), with elapsed seconds and Stop. The reply's footer reads **Claude · read: habits, mood**: the areas
   that actually left the phone for this reply, and nothing else.
3. **The coach asks first.** If the request needs Claude and the person has not consented, or the request is
   ambiguous, the reply is a card with buttons, not an error: "To answer that I need to send your habits and notes to
   Claude" with **See what's sent** and **Not now**; or "Did you mean: log it · ask about it".

Nothing in the thread shows a price. The person never chooses an ability, a model or a mode; "Ask", "Investigate",
"Say it" and "Tidy tags" do not exist as words in the app. Abilities are named below only for builders.

Every change the coach makes, from either tier, appears as a change card with Undo (the card is
`coach-kit-and-actions.md`'s). Prose can never be the only evidence of a change: cards are built from applied actions,
never from what the model wrote. This is the design's answer to "a reply can claim a change it never made"
(`../today-coach-reach.md`, How it fails).

## 2. The pipeline in one picture

```
message ─► phone tier ─► handled on the phone ───────────────────────────► reply, no footer
              │
              └─ not routine ─► gates (consent, verified, online, allowance)
                                   │
                                   └─► coachTurn (one streaming callable)
                                          router (Haiku)  ─►  specialist (its own prompt, model, effort, tools)
                                             ▲                    │  asks the phone for data (tool round)
                                             └── handoff, once ───┘  proposes actions
                                   ◄── status lines, text, checked actions
              phone checks every action again ─► applies through the action functions ─► cards, "what I read"
```

Three properties hold everywhere:

- **One way to change anything.** Both tiers emit action ids with inputs; the phone runs the same action function the
  screens run, with the person's units and locale (debt-lessons rule 3). Neither tier writes the store.
- **The server keeps no state and holds no key**, as today. Everything Claude knows in a turn was sent by the phone in
  that turn.
- **The phone decides what leaves it.** The server can ask for data; only the phone can send it, and it sends only
  areas the consent covers.

## 3. The phone tier

### 3.1 Foundation Models against a deterministic parser

What Apple's on-device model is (docs):

- `FoundationModels` exists on iOS, iPadOS, macOS and visionOS 26. It is not on watchOS.
- It runs only where Apple Intelligence does. `SystemLanguageModel.default.availability` can be
  `.unavailable(.deviceNotEligible)` or `.unavailable(.modelNotReady)`, and Apple says to "plan for a fallback
  experience". An iOS 26 floor does not make every supported iPhone eligible.
- One session holds 4,096 tokens across instructions, prompts and outputs; past that it throws
  `LanguageModelError.contextSizeExceeded`.
- Apple lists "do basic math" and "perform logical reasoning" as things to avoid, and lists extraction, classification
  and tagging as things it does well. Guided generation (`@Generable`) guarantees the output is an instance of a
  Swift type; tools conform to `Tool`.
- The model changes with OS updates: Apple names three versions so far (26.0 to 26.3, 26.4, 27.0) and has a page on
  updating prompts for new versions. `supportsLocale(_:)` says whether a language is supported.

What the phone tier must be (decision 4): instant, free, offline, the same on every phone.

| | Deterministic parser | Foundation Models |
| --- | --- | --- |
| Runs on every iOS 26 iPhone, and for the Watch's relayed words | yes | no: eligible devices and regions only, model may be "not ready" |
| Speed | under a frame (inferred; a grammar over a few hundred words) | "may take a few seconds" (docs) |
| Counts and arithmetic | exact, from the store's named functions | Apple says to avoid |
| Same answer every time, testable by fixture | yes | no; changes with OS releases |
| Paraphrase ("had a couple of flat whites earlier") | only what the grammar and aliases cover | good at exactly this extraction |

**Decision.** The deterministic parser is the phone tier. Foundation Models is an optional second reader inside it.
It is not in the first build; it arrives in the build after (spine 3a, decision 14). It is used for one job: turning a short message the parser could not fully read into the same typed intent, by guided
generation. It never answers a question, never counts, never writes prose the person sees, and never holds journal
content beyond the habit names and aliases it needs to match (they do not leave the phone). Every intent it produces
passes the parser's own validation before anything happens. With it absent, the same message goes to Claude's router
or, offline, gets the plain fallback card. No feature depends on it.

This honours claude row 12 and logging rows 11 and 33 ("2 coffees, 3 cigs" parsed on the phone) and training rows 5
and 7 ("move Friday's session", "too heavy", "add a set"). It declines one inferred suggestion: claude row 3's
phone-side tag matcher is not in the first build. Tags must be leaves of the built-in tree with a quote from the
note; the system model's `contentTagging` use case produces its own free tags (inferred from its description), so a
matcher would be a second tagging system (rule 1). Tag suggestion stays one Claude ability (`notes`).

### 3.2 What the phone handles

| Kind | Examples | How |
| --- | --- | --- |
| Log by words | "2 coffees, 3 cigs", "82.4 kg", "a pint at 6", "felt flat, 3 out of 7" | Amounts, habit names and aliases, times; each entry goes to the logging pipeline (`logging-and-inputs.md`). |
| Undo and correct | "undo", "make that 3", "that was yesterday" | Acts on the last applied action in the thread. |
| Go somewhere | "open Trends", "show Tuesday", "start my session", "settings" | The `place.open` action, shown as a link block (`coach-kit-and-actions.md` section 3.7); every destination is a route constant (rule 6). |
| Fixed lookups | "how many coffees this week", "when did I last smoke", "protein today", "what's left today" | A closed set of lookup templates, each answered by the one named function the screens use (rule 1), shown as the same card. |
| Needs | "done", "skip the check-in", "nothing to add for Tuesday" | Resolves a Need through its action; the Needs list is read, never copied. |
| Plan and session moves | "move Friday's session to Saturday", "skipping today", "too heavy", "add a set" | Training actions with the same bounds checks the player uses. |
| Settings by words | "turn off all reminders", "use pounds" | Settings actions, except the UI-only security controls. |

Lookup replies add a plain comparison line with both numbers ("1.8 a day. Usually 1.4."; Jack, 2026-12-17, and his
copy rules of 2026-12-18) from the same
`ComparisonWords` function Today and Trends use (`insights-and-models.md` section 4), with no praise words. Phone
answers follow the terse rule of section 5.2: the line, the card, nothing more.

### 3.3 How the phone decides a request is routine

```swift
enum PhoneOutcome {
    case handled([ActionCall], reply: PhoneReply)   // every word accounted for
    case lookup(LookupTemplate, LookupArgs)         // a closed template matched whole
    case clarify(question: String, chips: [Chip])   // two readings; asked on the phone, free
    case notRoutine(hint: ParseHint?)               // goes on to the gates and Claude
}
```

A request is routine only when all of these hold; otherwise it is `notRoutine`:

1. **Whole parse.** Every word is consumed by the grammar or is on its filler list. One unread content word fails it.
2. **No open question.** "why", "should", "how come", "what do you think", "is it bad", or a question that matches no
   lookup template, is never routine. The fixed app-help family ("where is", "what is", "how do I" plus a name from
   the app guide, section 3.4) is a lookup template, so it stays on the phone.
3. **Resolved names.** Each habit, food, exercise or place name matches exactly one of the person's own, by id.
   Two matches is `clarify`; none is `notRoutine`.
4. **Anchored amounts.** Every amount and time in the result appears in the words (Say it's rule: one entry per
   amount said, nothing invented).
5. **Within bounds.** The action's own checks pass. A far-above-usual amount (from `summaries/{uid}`, claude row 13)
   is still routine but takes the confirm card instead of applying at once.

The Foundation Models reader is tried only after rule 1 or 3 fails, only for messages under about 200 characters, and
only when `availability == .available` and `supportsLocale` is true. Its output is a `@Generable` value with closed
enums for action id and habit id; rules 2 to 5 are then run on it unchanged. A fixture set of utterances runs on a
real device per model version before release (rule 10), and a device log line records the code path, never the words.

Writes parsed from words apply at once when the parse is exact and the amount is usual, with a "Logged" card carrying
Change and Undo (what Zoe liked, `../../uat/2026-12-17/zoe-2.md`). They take a confirm card first when more than
three entries, an earlier day, or an unusual amount is involved. Replies are short and carry no advice (Zoe's
"Logged 2 coffees, 3 cigs").

Every phone reply has a quiet **Ask Claude instead** affordance. That is the recovery from a phone-tier misread.

**A partial parse is shown, not lost.** When rule 1 fails but some of the message was read (before consent, before
verification, offline, or anywhere in M2 where no Claude exists), the fallback card is a review card of what the phone did
read, editable, with the unread words named: "I read 2 coffees at 09:10; I didn't follow 'after the gym'". The
person can save, fix or drop it. Only a message with nothing read gets the plain fallback card.

**M2's bar** (`build-order.md` M2). A fixed set of logging phrasings, taken from the UAT reports
(`../../uat/2026-12-17/`) and Jack's own past Say it inputs as he types them on his phone (never committed), is
parsed whole on a device by at least 80 in 100 (inferred target; Jack's eye sets the final bar), and every one of the
rest gets the review card above with at least one entry read where the words hold one.

### 3.4 Questions about the app itself

"How do I add a habit?", "what is a check-in?", "where do I turn off reminders?", "why don't I see any patterns
yet?", "how do units work?". These are about the app, not the journal, and the goal asks the coach to answer them.

- **One generated app guide.** Built at compile time from what the app already declares, so it cannot drift: the
  `Route` constants and their titles (`coach-kit-and-actions.md` 3.7), each `NeedKind`'s words (`today-and-needs.md`
  section 2), the `SettingKey` registry with each setting's page, the action catalogue's entry points, and each
  model's threshold and progress words (`insights-and-models.md` section 10). A test fails when any of these has no
  guide entry.
- **On the phone, free, before consent.** "Where is / what is / how do I" plus a name the guide knows is a lookup
  template (section 3.3, rule 2): the reply is the guide's sentence and a link block to the place, an `explain`
  block where it helps. It works before consent, offline and in M2.
- **Through Claude for the rest.** Anything looser goes to `talk.general`, which carries the guide as a cached
  system block (section 15), so "why isn't my mood showing patterns?" is answered from the model's own threshold
  and progress, through the usual gates. Only a question about neither the journal nor the app gets
  `not_about_journal_or_app`.
- **Proof.** The guide's coverage test above; twenty app questions from the UAT reports added to the router's
  labelled set (section 16), each routed to the guide lookup or `talk.general`, never refused.

## 4. Gates before anything is sent

In order, each with its own card and words (rule 6: no generic fallback for a known reason):

| Gate | If it fails | Card |
| --- | --- | --- |
| Signed in with a verified email or Apple | unverified email | "Claude needs a verified account" with Verify. The phone tier keeps working. |
| Consent given | never asked, or declined | The consent card (section 9), in the thread. |
| Area ticked for what the request needs | e.g. Notes unticked, question is about notes | "That needs your notes." with **Allow notes** (the real consent switch, section 9) and **Not now**. |
| Online | no connection | The message is kept as "Waiting for a connection" (section 12). |
| Allowance left | spent | The allowance card (section 8). |

There are no guest accounts (Jack, 2026-12-17), so the first gate is "verify your email". The server's guest refusal
stays, because the frozen app and production still hold anonymous accounts; a journal one carries into the Swift app
is asked to link an account first (`data-sync-and-sealing.md` section 10).

## 5. The server side: one callable, a router, eight specialists

`coachTurn` is one new streaming callable in `europe-west2`. Inside it, the router and the specialists are separate
modules, each with its own prompt, model, effort, tool list, budget and fixture. They are separate endpoints in
Jack's sense (specialised prompts, different models and effort) without a second network hop: routing then
dispatching in one invocation saves a round trip, an App Check verification and a possible cold start on every
Claude-tier message (inferred; to be measured). Long work goes to a second callable, `coachLong`, with a longer
timeout and more memory, because Firebase sets those per function. The phone is told to call it by the router's
reply; `coachLong` runs the same gates and checks, so nothing is trusted from that hand-off.

| Callable | Holds | Timeout / memory (lean; server-only, free to change) |
| --- | --- | --- |
| `coachTurn` | router; `talk`, `log`, `ask`, `notes`, `tags` | 120 s / 512 MiB |
| `coachLong` | `look`, `letter`, `week`; `talk`'s plan-writing turns (a week of training, a week of meals) | 360 s / 1 GiB |

### 5.1 The router

- **Model and effort:** `claude-haiku-5-5`, effort `low` set explicitly (its default is `medium`; docs). Structured
  output through `output_config.format`; no tools. One call, about a second (inferred).
- **Why Haiku and not Sonnet:** the answer is one of nine labels plus a few flags, a wrong one is cheap to recover
  from (section 11), and it runs on every Claude-tier message.
- **Skipped entirely** when the phone already knows the ability: a button or card that names one ("Write the letter",
  "Look deeper", a Need's "Tell me about Tuesday"), a proactive trigger (`weekStart`, `afterSession`, `breach`…), a
  note just saved, a tool round of a turn already routed, or a phone-tier `ParseHint` of "logging with leftovers".

Inputs. No journal content goes to the router:

| Field | Content |
| --- | --- |
| `text` | The message, at most 2,000 characters. |
| `recent` | The last three turns as `{who, ability, firstLine}` (first 120 characters), so "and last month?" routes with its question. |
| `has` | Booleans: training set up, food in use, mood in use, a session running, notes exist. |
| `areas` | The consent areas ticked. |
| `hint` | The phone's `ParseHint`, if any: which words it read and as what. |
| `caps`, `v` | What this build can apply and show (section 13). |

Output schema:

```
{ ability:  "talk" | "log" | "ask" | "look" | "letter" | "week" | "notes" | "tags" | "none",
  domain:   "train" | "food" | "habits" | "mood" | "general",      // which talk variant and guide to open
  parts:    [ "sessions" | "logs" | "meals" | "kitchen" | "health" | "habits" | "mood" | "notes" | "findings" | … ],
  sure:     "yes" | "fairly" | "no",
  short:    true | false,                                           // a question with a short answer (section 7, length)
  clarify:  { question, options: [ability, ability] } | null,        // used when sure is "no"
  why_none: "not_about_journal_or_app" | "unsafe" | "unclear" | null }
```

`parts` is the router's guess at what the specialist will need. The phone attaches those parts to the first
specialist call, which usually saves a tool round (section 10). `sure: "no"` returns the clarify card without running
a specialist and without drawing on the allowance.

### 5.2 The specialists

Effort is set explicitly on every call. Thinking is adaptive throughout; on `claude-opus-5-5` and `claude-sonnet-5-5`
it cannot be disabled and forced `tool_choice` is rejected (docs), so every tool list is offered with
`tool_choice: auto`, `strict: true` schemas, and structured output where the reply must be JSON. Action ids below are
the catalogue's (`coach-kit-and-actions.md` section 3; spine 3a, decision 9); the server's tool map holds today's names
as aliases.

Tool search (the API's deferred tool loading) was weighed on 2026-12-19, at Jack's question, and is not used for now.
Today's coach sends 35 tools, 12,572 tokens (counted with the token-counting endpoint), already behind the cache
breakpoint, so after the first call in a cache window they are read at a tenth of the input price. Splitting `talk`
into variants with fixed tool lists (below) already cuts what each call carries, and keeps each variant cacheable;
tool search would save part of the rest but adds a search round trip on most turns, since most coach turns call a
tool. Revisit if a variant still carries more than about 30 tools once M3 is built, measured on real turns.

| Ability (today's feature) | Purpose of its prompt | Model, effort | Tools it may call |
| --- | --- | --- | --- |
| `talk` (the training coach, `coachTalk`; now app-wide) | The coach itself: blunt, plain, acts only through actions. Three variants with fixed tool lists, `train`, `food`, `general`, so each caches. Works with no training profile (rule 4). | `claude-sonnet-5-5`, `medium`. Plan-writing turns (`weekStart`, `intakeDone`, a week of meals): `claude-opus-5-5`, `medium`. Breach turns: Sonnet, `low`, 25 s. | Every action in the catalogue that the variant covers; phone reads (`look_up` parts, `see_photos`); server reads (`open_guide`, `read_evidence`); `web_search` only while the buying guide is open, as today; `hand_off`. |
| `log` (Say it, now and earlier days) | Turn words the phone could not fully parse into entries, one per amount said, notes only as quoted. Never advises. | `claude-haiku-5-5`, `low` | None. Returns `entry.log`, `meal.log`, `mood.log`, `weight.log` proposals for the review card; `hand_off` if the words were a question. |
| `ask` (Ask your journal) | Write read-only queries and chart specs for a question about the journal; say plainly when it cannot. | `claude-sonnet-5-5`, `low` | `run_queries` (the phone runs them); `escalate` to `look`; link blocks (`place.open`) for days and notes. |
| `look` (the Analyst, "the deeper look") | Work a question over several rounds of counted results and end with a checked account labelled "a reading, not a finding". Hands "why" to Patterns. | `claude-opus-5-5`, `medium` | `run_queries` with results read back, up to 6 rounds; `finding` (final). No actions that write. |
| `letter` (the Letter) | A few hundred words about a period of the journal, every claim tied to what was sent. | `claude-opus-5-5`, `medium` | None. Output is sections with their supporting quotes, for the passage checks. |
| `week` (weekly words, the weekly grade, the Last week review's text) | One weekly read: what happened, in plain words, with a verdict and its numbers ("Heavier: 14 drinks, usually 9"). Feature-map merge A. | `claude-opus-5-5`, `low` | `coach.weeklyVerdict`, `coach.commend`, `plan.setWeek` when "let the coach run my plan" is on; otherwise none. |
| `notes` (note reader, the one follow-up question, older notes; mood 16 "Your notes") | Suggest built-in tags with a quote from the note; optionally one short question. Mood 16 (Coach): asked "what do my notes say about anxious days?", group notes by the feeling logged beside them and name each group's distinctive words, each with a quoted note, as a `table` of feelings with `note` blocks. | `claude-haiku-5-5`, `low`; the mood 16 reading `claude-sonnet-5-5`, `low` | None. Returns tags and at most one `ask_follow_up`. Older notes run as a background batch of the same call. Mood 16 needs the Notes and Mood areas ticked. |
| `tags` (tidy my tags) | Suggest merges of own-words labels and mappings onto built-in tags. | `claude-haiku-5-5`, `low` | None. Returns suggestions for the tidy card. |

**Terse by default: every specialist prompt carries this rule** (Jack, 2026-12-18: "The coach doesn't always need
to be long-winded; sometimes two or three words (plus an optional graphic or link) is plenty!"). A reply's length
matches its question. A yes-or-no or how-much question gets the answer in a few words, with a chart block or a link
when that helps, and nothing else: "am I drinking more than last month?" is answered "Yes, a bit." above a chart of
the two months. No preamble, no restating the question, no offer to say more, no sign-off. Longer prose only when
the person asked for it or the question cannot be answered shorter. `letter`, `look` and `week` produce long-form
output by design and are exempt from the length check in section 7, not from the rest of the rule.

Reasons for the choices that differ from today:

- `talk` keeps today's split (Sonnet for chat, Opus for plan turns; `functions/coach_talk.js:24-29`). Sonnet's
  default effort is `high`; `medium` is the documented starting point for multistep tool use and is where trials
  start. `low` is tried for the `general` variant once a trial set exists.
- `week` moves from Sonnet (weekly words) to Opus at `low`: it now carries the training grade, which is on Opus
  today, it runs once a week, and its verdict sentence is the thing testers asked for (Maya, Sue, Raj).
- `ask` stays on Sonnet at `low`, as today ("fastest accepted thinking and effort",
  `docs/architecture/ask-and-analyst.md`).
- `claude-fable-5-2` is not used in the request path. Nothing here needs it, its turns can run for minutes (docs),
  and it is not offered under zero data retention (docs), which matters for journal content. It is for building and
  trialling the prompts, not for answering people.
- Every Sonnet and Opus call sets the server-side refusal fallback (`fallbacks: "default"`, beta
  `server-side-fallback-2026-07-01`; docs) and checks `stop_reason` before reading content. Haiku has no server
  fallback; a Haiku refusal returns reason `refusal`, and the router's refusal falls through to `talk.general`.

A year letter is offered (Jack, 2026-12-17: "Yes, add a year"). `letter` accepts periods of 1, 3, 6 or 12 months
back from today, or "this year" (1 January to today). The payload limits stay as today's (5,000 entries, 200 day
notes, the server's character cap); a period that would pass them is trimmed from its start, oldest first, and the
letter's receipt says from which day it actually starts ("Covers 14 March to today: earlier days did not fit"). The
allowance weight stays as designed. The frozen `letter` callable is not edited; the new callable's input check
accepts the new periods.

Call it stays (Jack, 2026-12-17): `week` receives the person's calls and their scores and may mention them, as
figures, never as praise.

The weekly grade waits for the next open (Jack, 2026-12-17): `week` runs on the first open after the week ends,
whenever that is, and is never lost to a closed window. A week is graded once; if several weeks passed unopened, only
the last finished week is graded and the earlier ones are named as "not graded: no opens".

Training has no standing number (Jack, 2026-12-17). `talk.train`'s tools include `owed.writeOff` and
`coach.commend`; its brief carries week streaks, owed sessions and medals, never a score or level.

Insights shows plain descriptions (Jack, 2026-12-17). `look`'s label ("a reading, not a finding") sits beside that
tier's "description, not a finding"; neither reaches `talk` as a finding.

### 5.3 What moves and what does not

- Ask and the deeper look become one conversation (claude rows 8 and 9, merge B). `ask` answers; when the question
  needs more than three cards can show, it calls `escalate`, the phone shows one line, "This takes about 30 seconds",
  with Go (a time confirm, not a consent: spine 3a, decision 16), and the same thread continues in `look`. The word "Investigate" is gone.
- **One source of figures.** Every number the person sees in an `ask` or `look` reply is a cell from a query the
  phone ran, drawn by the phone. The model's prose passes the same digits check as today (numerals only from cells
  sent). This is the fix for Rosa's two answers that disagreed (rule 1).
- Say it and the coach's `entry.log` are one words-to-entries path (merge C): phone parser, then `log`, both ending
  in the logging pipeline's review rules.
- The note question reuses the answer card; the stored fields `followUpQuestion`, `followUpQuote`, `followUpAnswer`
  are unchanged, so old answers still read (claude row 4).
- Siri's "Ask Penchant" intent (claude row 10, and training row 22's Siri half) is cut (`cut-list.md`, approved 2026-12-18). The design
  stays for a later build: its words would enter this pipeline as a message that cannot navigate, so it cannot end a
  running session (rule 8; owned by `watch-and-system.md`).

## 6. One turn, in detail

```swift
struct TurnRequest {            // phone → coachTurn / coachLong
    let v: Int; let caps: [String]
    let turnId: UUID            // idempotency: a retry of the same turn is not charged twice
    let round: Int              // 0 = first call of the turn
    let ability: String?        // nil lets the router choose; set on tool rounds and explicit entries
    let trigger: String         // "message", "afterSession", "weekStart", "breach", "note", "retry", …
    let text: String?
    let card: ContextCard       // the small always-sent context (section 10)
    let parts: [String: Part]   // data pulled for this round, by consent area
    let carry: Data?            // the server's own transcript for this turn, returned untouched
    let toolResults: [ToolResult]
}

enum TurnEvent {                // coachTurn → phone, streamed
    case status(Stage, detail: StatusCode?)          // routing, reading, counting, writing
    case text(String)                                // prose deltas, where the ability allows (section 12)
    case need(tools: [ToolCall], carry: Data)        // "run these on the phone and call me again"
    case done(Reply, read: [Area], reason: Reason, left: AllowanceBand)
}
```

1. The phone sends round 0. The server runs the gates (App Check, signed in, verified, input valid, model
   configured, consent, allowance), routes if `ability` is nil, and starts the specialist.
2. If the specialist calls a phone tool, the server ends the invocation with `need`. The phone runs the tool
   (a query, a `look_up` part), checks the result against consent, and calls again with `round + 1`, the `carry`
   and the results. Rounds are capped: 3 for `talk` and `ask`, 6 for `look`, 0 for the rest.
3. Server tools (`open_guide`, `read_evidence`, `web_search`) run inside the invocation, as today.
4. The final `done` carries prose and proposed actions that have passed the server's checks. The phone checks them
   again and applies them.

`carry` is the model's own content blocks for this turn, opaque to the phone. It exists because the server is
stateless and the newer models require their thinking blocks back unchanged within a conversation (docs). It is held
in memory for the length of the turn and never stored. Between turns the conversation is rebuilt from the thread as
plain text, with no thinking blocks. M0 trial (2026-12-18): a conversation
rebuilt this way is accepted. Five requests to `claude-sonnet-5-5` and `claude-haiku-5-5`, with adaptive thinking and
a tool, all returned HTTP 200, also with the prefix check forced on (docs: preserved thinking, prefix checks). The
constraint, inferred from those docs: within one turn's tool rounds, thinking is sent back unchanged and system and
tools stay identical; between turns they may change. The server trusts nothing
in `carry` or `toolResults`: every action is checked whatever the transcript says, as the Analyst does today.

## 7. Checks on every proposed action

The server proposes; the phone disposes. Both run the same cases from one fixture (README section 6).

**On the server, before `done`:**

- The action id is in the catalogue and in this build's `caps`; else it is refused to the model as `needs_update`
  with the hint, as today.
- The input validates against the action's schema. The schemas are generated from the catalogue and shipped to
  `functions/` as one JSON file; a test fails when the Swift catalogue and that file differ (rule 1).
- Domain checks that need no device state: bounds on loads and durations, the meal-plan and child-food checks, date
  windows, sizes. Today's `coach_talk_fixture.json` cases carry over as cases of the new fixture.
- The action's consent area is ticked (logging a habit by words needs Habits; `ask_follow_up` needs Notes).
- Prose checks: no link in the message (links are link blocks running `place.open`); for `ask`, `look`, `letter` and `week`, numerals
  only from what was sent, quotes only of text that was sent, no causal terms where the ability forbids them.
- UI-only controls (the named security list in `coach-kit-and-actions.md`) can never be proposed.
- **Length** (section 5.2's terse rule), for `talk`, `ask`, `log`, `notes` and `tags`: a reply to a question the
  router tags `short` (yes or no, how much, when, which) whose prose passes 25 words is sent back once with
  "shorter"; a second miss is trimmed to its first sentence and the cards. The 25 is inferred, set by trials.

**On the phone, before anything changes:**

- The same schema and domain checks again, from the same fixture.
- Checks only the phone can do: the target exists, the write is allowed by the schema gate (rule 9), a running
  session is not disturbed (rule 8), the store's revision has not moved under the action.
- Then the action function runs: the same one the screen calls, with the person's units, locale and country
  (rule 3). The coach is sent the weight unit and the country in `card` (training row 20), and a refused load comes
  back with the nearest loads the kit allows (training row 25).
- A refused action becomes a row with its own words. Every refusal code has words; a test fails the build on a code
  without them (rule 6; today at least thirteen codes have none).
- Applied actions are recorded with ids, so Undo addresses the action and not "the last thing" (rule 2).

Partial success stays normal: refused rows sit beside applied ones. A reply whose every action was refused says so
at the top in the app's words, whatever the model's prose claimed.

## 8. One daily allowance

**What exists today.** Ten separate caps, each an in-memory map per server instance, so each is approximate and a
cold start forgets it (`../keep-server-contract.md` section 2). The coach shows a per-reply cost label that eight
testers read as a charge (UAT theme 3).

**The design.** One allowance per account per day, exact, counted in points the person never sees as a number of
anything they owe.

- **Weights** (lean; server-only values): `notes` 1; `talk`, `ask`, `log`, `tags` 2; `week` 4; `look` and a
  plan-writing `talk` turn 10; `letter` 20. The router is free. A turn is charged once, on round 0, whatever its
  rounds; a retry with the same `turnId`, a clarify card, a refusal and a server failure are not charged.
- **Size** (Jack, 2026-12-18): 200 points a day, about a hundred ordinary messages. One number in server config.
- **Exact.** The count lives in `allowances/{uid}`: `{day, used}`, written only by the server in a transaction,
  readable by its owner, closed to client writes (the same rule shape as `summaries/{uid}`). This satisfies training
  row 20 ("make the daily cap exact") and overrules claude row 1's "keep the daily caps as they are": per-feature
  caps were a property of separate features, and one coach with ten hidden caps would refuse in ways no one could
  explain. Abuse bounds stay as today: `maxInstances`, the workspace's spend and rate limits, and input size limits.
- **Proactive turns** (the debrief, the weekly read, a check-in, at most one a day by spine 3a decision 2) draw on the
  same allowance, at most six a day as today, and never when under a quarter is left: the person's own questions come first.
- **The day** is the UTC date, as today. The card says when it returns in local time.

**How it is shown.**

- Normally: nothing. No meter, no count, no label on replies. The response carries no cost field at all; token
  counts are logged on the server (section 14).
- Before a heavy ability: its confirm card says size in the person's terms ("A letter is a big one: about a tenth of
  today's Claude time. Send?"). `look` and `letter` already have a confirm card for what they send; this is one line
  on it.
- Under a fifth left: one quiet line above the composer, "Claude is nearly done for today. Logging and lookups are
  unaffected."
- Spent: the message is kept, and the card reads "That's today's Claude time. It's back at 01:00. Everything on this
  phone still works." with **Keep it for tomorrow** and **Discard**. Never "Enough for today." alone, and never the
  generic failure (rule 6; `lib/ask/ask_page.dart:115` shows the generic one today).
- Settings › Privacy › Claude today: a plain bar, "Today: about two thirds left", and one sentence on what uses it.

The server returns a band (`plenty`, `low`, `spent`, and the return time), not a number, so no screen can grow a
count by accident.

## 9. Consent, and the "what I read" line

**What the person sees.** The consent is first asked as one calm page of first run (`logging-and-inputs.md` 1a). If it was put off, the first time a request needs Claude the thread shows the consent card
(claude row 1: "at the point of use, as a button in the chat"; Zoe and Rosa asked for exactly this). Tapping it opens
the same page, as a flow. Page 1 is a title and one line, Jack's sentence:

> **Let your coach read your journal?**
> Enabling lets your coach get to know you better. Your data is retained for 30 days by Anthropic before deletion,
> subject to their terms.
>
> **Enable** · Choose what · Not now

**Enable** (the primary) ticks every area. **Choose what** (the secondary) opens page 2, the areas, each ticked and
each untickable, with Save:

> ☑ Habits and urges: names, amounts, times
> ☑ Food: meals, kitchen, plan
> ☑ Training: plan, sessions, weights
> ☑ Mood: check-ins and words
> ☑ Notes: what you wrote, on entries and days
> ☑ Health: daily summaries (sleep, steps, heart rate, workouts)
> ☑ Calendar: Reads busy times only, never titles. Adds the meal blocks you choose.
> ☑ Findings: what Patterns has found

This matches first run (`logging-and-inputs.md` 1a) and the Need table (`today-and-needs.md`). The lead sentence is
Jack's, word for word (2026-12-18); it is the page's one allowed lead line under the no-subtitle rule
(`themes-and-design.md` 4a). It is short on purpose: five testers did not read today's long privacy blocks (UAT theme
7). On page 2 each area expands to one more sentence and an example of what is sent. What is never sent (keys, the
photo library, raw Health samples) and that every answer says what it read are on Settings › Privacy › What leaves
the device. The list is the one in decision 2, plus "urges" named beside habits
because the store keeps them apart and the person should not have to wonder.

- **One consent per account**, not per device (merge E). It is `{version, areas, at}` in plaintext on
  `accountState`, written only by the owner and read by the server (spine 3a, decision 6): switches, not journal
  content. The server refuses a request whose `parts` hold an area the record does not tick, so a
  buggy or old client cannot over-send. A new area in a later version is unticked until the person sees it.
- **A photo the person attaches** to a message is sent because they attached it; that is said on the attach sheet,
  not in the consent. In the first build that is a label the phone could not read; meal and shelf photos are cut
  (food 2; `cut-list.md`, approved 2026-12-18).
- **Area missing for one request.** The gate card offers **Allow this area**, which ticks it on `accountState`
  through the same switch as the Privacy page, and **Not now**. There is no one-time send: the server checks every
  request against the stored record, and a per-request exception would be a flag any client could set.
- **One consent source during coexistence.** The frozen app's coach reads its own switches in `coachState`
  (`seesHabits`, `seesMood`, `seesCalendar`, with findings under the habits words) and Health's agreed words on the
  training profile (`coachHealthSeen`, `lib/train/coach/shares.dart`). Unticking Habits, Mood, Calendar or Findings in
  Swift also turns the matching `coachState` switch off in the same action (`v` 6, `rev + 1`), and unticking Health
  sets `coachHealthSeen` to 0 (inferred to stop the frozen Health share); Swift never turns one on. Where no switch
  maps (Notes, Food: inferred from `shares.dart`), the
  Privacy page says "The older Penchant app on another device still sends under its own settings" until the frozen
  app is retired.
- **The Letter's confirm is a size line, not a second consent** (spine 3a, decision 16): one line, "Sends about 140
  notes and 2,100 entries from June to November", with **Send**; the "what I read" footer reports what went.
- **Unticking Habits** restores the weekly read's "Habit A, Habit B" renaming; with it ticked, real names go and the
  renaming step is dropped (claude row 7, the Drop list).
- Settings › Privacy › What leaves the device shows the same list with the same switches, and under it the last twenty "what I
  read" lines with their dates, so "what has it actually sent?" has an answer on one page (Nadia).

Calendar is the only one of the four rebuilt (Jack, 2026-12-17: "Calendar only, for now"), so the Calendar row stays
on the list. Reminders, Places and photo history are not read at all, so they have no row and no switch.

**The "what I read" line.** Built by the phone, never by the model:

- It is the union of the areas in every `parts` and `toolResults` the phone sent in the turn and in the context
  card's filtered turns and memory (section 10), plus "your question".
  The phone knows this exactly because it is the only sender.
- Shown as the reply's footer: **Claude · read: habits, mood**. Tapping it lists what went, in counts: "42 days of
  habit totals, 14 days of mood, 3 query results (118 rows). No notes." For `ask` answers where only the question
  and habit names left the phone it reads **Claude · read: your question, habit names**.
- Phone-tier replies have no footer; only a Claude reply says what it read (Jack, 2026-12-18).
- The line is stored with the message (sealed, on the message's `coachThread` document), so it survives a relaunch and feeds the Settings
  list.

## 10. What is fetched: a small card, then tools

Today the coach's request carries a full brief: profile, intake, plan, logs, meals, kitchen and more, up to 200,000
characters, on every turn, and `look_up` reads parts of it on the server. That was right for a training-only coach.
For an app-wide one it would send food to a question about mood, and it makes "what I read" always "everything".

**Decision: a small fixed card on every call, and tools that pull the rest from the phone.**

The card (target under about 1,500 tokens; inferred size):

- now, time zone, locale, units, country;
- which areas exist and which are ticked;
- the habit list: number, name, unit words, archived (needed to resolve names; sent only if Habits is ticked);
- today's Needs as ids and kinds, from the Needs engine (the coach never keeps its own list);
- one line each of standing state where set up: training week and next session, today's meals count, a session
  running or not;
- the last six thread turns as plain text, and `memory` (what the coach was told to remember), filtered: each stored
  turn and memory note carries the consent areas it drew on and whether the phone answered it. The card holds only
  turns and notes whose areas are all ticked now, and never a phone-tier turn (the consent card promises nothing is
  sent for what the phone answers). The "what I read" line counts the card's areas with the parts'.

Everything else is a **part**, pulled by name: `sessions`, `logs`, `plan`, `intake`, `meals`, `kitchen`,
`household`, `health`, `habits` (daily totals), `mood`, `notes`, `findings`, `workouts`, `body`, `calendar`. Each
part has one builder on the phone, one size limit, and one consent area. A part is attached in one of two ways:

1. **Up front**, when the router's `parts` or the trigger names it. `afterSession` always attaches that session's
   log; a `food` domain attaches today's meals and the kitchen.
2. **By tool**, when the specialist asks: `look_up(part, range)` or `run_queries`. This costs a round.

So most turns are one call with two or three parts, a few take a second round, and the footer names exactly what
went. Queries (`run_queries`) run in the on-device database with today's layers unchanged in behaviour (read-only,
one statement, the authorizer's column list, 250 ms, 500 rows, 256 KB; `docs/architecture/ask-and-analyst.md`),
off the main thread, with speed on a full journal measured on a device before the ability ships (the debt item
`unverified-on-device/insights-and-ask-performance`, rule 10). The authorizer's column list is derived from the ticked
areas for every table (notes, mood, food, Health and habits alike), with one test per area that an unticked area's
columns cannot be read; results go back to the model only in `look`, cut as today (20 columns, 50 rows, 8,000 characters).

Health stays summaries: the parts are built from daily figures, never samples. Live heart rate in a session goes
only in a breach turn, as today.

## 11. Misroutes and recovery

| What went wrong | What catches it | What the person sees |
| --- | --- | --- |
| The phone tier read a question as a log | The confirm card for anything unusual; Undo on everything else; "Ask Claude instead" | One tap to undo, one to re-send to Claude. |
| The phone tier could not read a routine request | It falls to the router with its `hint`; `log` handles it | Slower, and it uses a little allowance; no error. |
| The router is unsure | `sure: "no"` returns `clarify` | "Did you mean: log it · ask about it". Free. |
| The router picked the wrong specialist | The specialist's `hand_off(ability, why)`; the server re-dispatches once in the same turn, no second charge | Nothing, except a slower reply. |
| A specialist answered the wrong question | "Not what I meant" under every Claude reply | Chips for the other readings; the re-run names the ability, skips the router, and is not charged. |
| `ask` cannot answer in three cards | `escalate` | The "takes about 30 seconds" card. |
| Not about the journal, or the model declines | `ability: "none"` with `why_none`, or reason `refusal` | Words per reason, and a way forward (a chip to today's session or the Log chooser), not only Try again (training row 21; Bev). |

Misroute signals are logged as codes (`hand_off` from and to, "not what I meant" taps by ability), which gives a
routing error rate without content.

## 12. Working, streaming, offline

**The working state** (claude row 2: merged into the message stream). One row in the thread, under the person's
message:

- plain status lines as they happen: "Working out who should answer", "Counting", "Reading
  the buying guide", "Writing";
- elapsed seconds after the first two;
- **Stop**, which cancels the call and discards any reply, so nothing is applied (a stopped turn that never reached
  `done` is not charged);
- leaving the thread lets it carry on. If the app goes to the background while a `coachLong` turn runs, a local
  notification says the reply is ready (training row 21; Jo) when the reply lands within the background time iOS
  grants (about 24 s from leaving the screen on Jack's iPhone, `build-order.md` M0 item 10); otherwise the reply
  waits as a strip line on Today. No remote push (spine 3a, decision 7). It
  names no habit and no content.

No full-screen takeover and no animation over the text. The emulator-only demo gallery is not built (rule 5).

**Streaming.** `coachTurn` and `coachLong` are streaming callables: the server sends chunks with
`response.sendChunk` when `request.acceptsStreaming` is true, and the Swift SDK reads them from `.stream` as
`StreamResponse.message` then `.result` (docs; `StreamResponse` is available from iOS 15 and watchOS 8). What streams:

- status events, always;
- prose, for `talk` only. Its change cards still appear only at `done`, after both checks;
- nothing but status for `ask`, `look`, `letter`, `week`, `notes`, `tags`, `log`: their output must pass whole-reply
  checks (digits, quotes, schema) and is shown complete or not at all. A letter that fails a passage check says
  which kind of passage was left out and why (Ben), from the check's reason code.

If streamed `talk` prose is followed by a failed turn, the prose is removed and the failure card replaces it.

**Offline** (decision 4; account row 13).

- The phone tier is unaffected: logging, undo, lookups, navigation, Needs, plan moves, all through the store's
  durable queue (rule 7).
- A message that needs Claude is written to the thread at once, durably, marked "Waiting for a connection". When the
  connection returns it shows **Send now**; it is sent automatically only if it is under ten minutes old, because an
  hour-old "what should I eat now" should not fire by itself. Nothing typed is ever lost to a quit.
- A reply's actions are applied through the same durable queue, so a reply that arrives just before a tunnel is not
  half applied.
- A breach during a session never waits on the network: the phone answers with the step's default after 25 seconds
  and says the coach was not asked, as today.
- Failure kinds keep today's set (`enough`, `offline`, `timeout`, `noKey`, `busy`, `full`) and gain words for every
  server reason; `other` remains only for the truly unknown, and a test fails when a known reason maps to it.

## 13. Beside the frozen app

The Flutter app keeps calling `readNote`, `tidyTags`, `writeWeekly`, `coachTalk`, `askJournal`, `writeLetter`,
`investigate` and `readEntries` until it is retired. None of them changes.

- **New names only.** `coachTurn` and `coachLong` are added; no existing callable's name, request, response, reason
  codes, cap or `caps` meaning is touched (`../keep-server-contract.md` section 10). The new code lives in its own
  folder under `functions/` and may import the old modules' pure checks; it never edits them. A CI test runs the
  old fixtures against the old modules on every functions change, so the frozen build's contract is proven on each
  deploy.
- **Server before client.** Functions deploy on merge, so the new callables are live before any Swift build exists.
  They are safe to be live: App Check, a verified caller, the consent record and the allowance all gate them, and
  the frozen app never calls them.
- **Its own version line.** Requests carry `v` and `caps` from a new family (`coach1`, `coach2`, …), unrelated to
  `train2`–`train11`. An action or card a build does not list is refused to the model as `needs_update`, and the
  person is told to update in words (rule 9; today those words are never shown).
- **Allowances do not mix.** The frozen app's in-memory caps keep counting its own calls. A person using both apps
  in one day can spend both; that is accepted for the months of overlap rather than changing the frozen callables.
- **Shared data the coach writes** stays compatible. `coachState` is written by both apps under its `rev` check and
  `coachStateVersion` gate; the Swift app writes version 6 as it stands and reads higher versions without writing.
  The new conversation is stored in the new sealed `coachThread` collection (spine 3a, decision 5), never on
  `coachMessages`: the frozen app sends every text turn there to Claude in its `coachTalk` requests. M0 checked
  (2026-12-18, reading `lib/train/coach/store.dart:256-281`, `messages.dart:260-278`, `talk.dart:443-455` and
  `turn.dart:766-797`) that the frozen coach reads every `coachMessages` document whose `ownerID` is the uid, so
  decision 5's separate `coachThread` is needed and enough for the conversation. Three changes follow:
  - The only `coachMessages` write, the weekly verdict paragraph, carries no outcomes. If it were the newest, its
    outcomes would replace the frozen app's own in the request.
  - The Swift app never writes the `coachState` fields that only the frozen `talk.train` writes: `memory` and
    commitments, and also the intake answers and the coach's questions (`turn.dart:578-606`), the ledger's `skipWhy`
    (`:713`), commendation titles (`:722-723`) and purchase items (`:725-732`). The Swift coach keeps its own copy of
    these in `accountState`'s sealed envelope, with its other memory notes (with their area tags, which the frozen
    `MemoryNote.fromJson` would drop) and check-ins. Check-in text is not sent, only its topic and time.
  - Shared journal data also leaves through the frozen app's coach: logged meals (text and item names), kitchen, meal
    plans, household summaries, food spend and weigh-ins (`food_request.dart:125-140`; `talk.dart:520-700`). The
    Privacy page says so (`history-and-settings.md` section 7.2).
- **One new collection from this section:** `allowances/{uid}`, server-written. It needs a rules entry the frozen
  app survives (it never touches the path), and a line in `OWNED_COLLECTIONS`-style clean-up and account erase.
- **Retirement.** When the Flutter app is retired, the eight old callables are deleted by hand, as CI will not
  remove them.

Same account gate as today: `verifiedCaller` unchanged, with the one token refresh and retry on `permission-denied`.

## 14. Logging: codes and counts, never content

On the server, one line per invocation:

- callable, ability, domain, trigger, round, model, effort, reason;
- router `sure`, whether a hand-off happened and between which abilities;
- counts: model calls, server-tool calls by tool id, phone-tool requests by tool id, actions proposed by type,
  actions refused by code, parts present by area (booleans), photos;
- tokens in, out, cache-read and cache-written; duration in buckets; allowance band after the turn;
- on `api_error`, the status and error code.

Never: the uid, the message, any part, any query or its result, any reply text, search queries, habit names, tag
labels, the `carry`. A check's reason is logged only before any colon, as today (`term:x` logs `term`). A test greps
the new folder for log calls and fails on any argument that is not a code, a count or a boolean.

On the phone, the same rule through the diagnostics event log: `diag.event` codes with ids, reason codes, numbers
and durations. The phone tier logs which path answered (parser, Foundation Models, router) as a code, which is how
the share of free answers is known.

## 15. Prompt caching and latency

Caching is a prefix match in the order tools, system, messages (docs). So:

- Each specialist's tool list and system prompt are byte-stable: no date, no name, no per-person text. `talk` has
  three fixed variants instead of one tool list that changes by domain, because a changed tool list empties the
  cache. A cache breakpoint sits at the end of the system prompt.
- Guides open as tool results after the breakpoint, as today, so they do not disturb the prefix.
- The card and parts go in the first user message; the date and time live there, never in the system prompt.
- Within a turn, round 1 re-reads round 0's prefix from cache (the gap is seconds). Across turns it helps only while
  people talk within the cache's lifetime; across people it helps because the prefix holds nothing personal.
- Caches are per model (docs), so the router and each specialist cache apart. The router's prompt may be under
  Haiku's minimum cacheable length and then simply does not cache; it is small.
- `cache_read_input_tokens` is logged; a week at zero on a specialist means something volatile crept into its
  prefix, and a test builds each prefix twice and compares bytes.

Latency budget (targets, all inferred until measured on a phone against production):

| Path | Target |
| --- | --- |
| Phone tier, parser | reply drawn in the same frame as send |
| Phone tier, Foundation Models reader | under 2 s, else abandon it and go to the router |
| Router | about 1 s |
| `talk`, first words on screen | under 4 s from send |
| `ask`, cards drawn | under 8 s |
| `look`, `letter`, a plan week | tens of seconds to minutes, with the working row and a ready notification or strip line |

What buys it: routing and the specialist in one invocation; the router skipped whenever the entry names the ability;
`parts` attached up front from the router's guess; status lines from the first chunk; low effort where the work is
light. With `maxInstances: 2` and no warm instance, a cold start adds seconds to the first message of a quiet hour.
That is accepted: no instance is kept warm and both coach functions start cold (Jack, 2026-12-18: "fast enough
as-is").

## 16. What this section proves, and how

- **Parity (rule 3).** A test runs every action through three paths, the screen's call, the phone tier's parse and a
  fixture reply from the server, and compares the stored result.
- **No training gate (rule 4).** A test opens the coach, routes a food question and a habits question, and applies
  their actions with no training profile.
- **Words for every failure (rule 6).** Reason codes and refusal codes are enums; a test fails on one without words.
- **Durable messages (rule 7).** A test kills the app after send and finds the message and, after a reply, its
  actions.
- **A running session survives (rule 8).** A test sends every trigger, intent and notification during a session.
- **Mixed builds (rule 9).** A test sends a reply with an unknown action and an unknown card and checks both are
  refused with update words and nothing else is dropped.
- **On a device (rule 10).** The phone-tier fixture, the Foundation Models reader per model version, query speed on
  a full journal, and one turn of each ability are recorded before the milestone closes: on the iPhone Simulator until a phone
  switches, then on Jack's iPhone (`build-order.md` section 4). What needs hardware waits on Jack's call on a probe
  device (`HANDOVER.md`).
- **Prompts.** Each specialist has a trial script with made-up journals, as `functions/tools/*-trial.js` do today,
  and the router has a labelled set of messages, including Jack's own phrasings and the UAT's failed asks.

## Seams I assumed

- **`coach-kit-and-actions.md`:** the action catalogue with ids, input schemas and checks, exportable as one JSON
  file for the server; the named UI-only security list; `place.open` with route constants, shown as link blocks; cards for change
  rows, confirm, clarify, review (several entries), answer, chart, consent, allowance and failure; Undo addressed by
  action id; refusal words for every code.
- **`data-sync-and-sealing.md`:** the consent record `{version, areas, at}` in plaintext on `accountState`, owner
  written, server read; the conversation in the new sealed `coachThread` collection, including each message's
  "what I read" line; a durable outbound queue that holds a waiting message and a reply's actions; rules, erase and clean-up
  entries for `allowances/{uid}`; `coachState` written under its existing version gate.
- **`logging-and-inputs.md`:** the logging pipeline accepts typed entries from the parser and from `log`, owns the
  review rules (one entry per amount, far-above-usual warning, quoted notes only), the alias list for habit names,
  and speech-to-text. The words-to-entries grammar is specified there and executed here.
- **`today-and-needs.md`:** the Needs list as a function the coach reads; a Need can open the coach with a named
  ability (the coach sits first in the bar and the app opens in the conversation: decided, Jack, 2026-12-18); when
  proactive turns are due and whether they may run in the
  background.
- **`insights-and-models.md`:** the lookup functions behind fixed lookups and the comparison line's numbers; findings as a
  part; the statistics behind `week`'s figures; the on-device query database's tables.
- **`watch-and-system.md`:** the Watch's dictation hands its words to the phone's pipeline (the Siri intent is cut);
  the Watch runs no model and holds no key; the session engine's breach protocol and its 25-second default.
- **`food-and-household.md`:** the food, kitchen and household parts and their checks (child food, plan; the budget
  setting is cut).
- **`build-order.md`:** CI runs old fixtures against old callables on every functions change; the functions deploy
  switch; a milestone in which the phone tier ships before any Claude ability.

## Questions for Jack

None open. Decided on 2026-12-18 (Jack): about a hundred ordinary messages a day, a letter worth ten; no warm
instance, both coach functions start cold; replies terse by default. Decided earlier in the review pass on the lean
and confirmed on 2026-12-18: both apps' limits usable in one day while both exist (spine 3a, decision 13); the fixed
parser first, Apple's on-device model in the build after (decision 14).
