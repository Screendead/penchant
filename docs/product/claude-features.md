# Claude in your journal

Penchant can ask Anthropic's Claude to help with a few jobs: suggest tags for a note, ask one question about a note,
tag or tidy older tags, put last week's figures into words, answer questions about the journal, investigate a
question, write a letter about a period, and turn spoken or typed words into entries. Each job is off until the person
turns it on, or runs only when they tap for it. Each says what it sends before it sends anything. The journal stays
end-to-end encrypted; only what a feature names leaves the device, and only for that request. Two server jobs that run
on a schedule, and that the person notices, close this page.

Train's coach also uses Claude. Its rules are in the Train spec; it shares the account rules and the "working" screen
below.

## Who may use Claude

Only a signed-in account with a verified email address, or one that signs in with Apple, may use any Claude feature.
A guest, or an account whose email is not yet verified, sees every Claude switch off and greyed, with "Add and verify
an email address first."; tapping the row opens Account Settings.

Rules:
- The server refuses the same accounts, whatever the app does. An account that has just verified its email works at
  once; the app does not ask the person to sign in again.
- Every Claude switch lives on one page, Settings > Claude in your journal. All switches are off by default.
- Each switch is stored per device. Turning a feature on one device does not turn it on another.
- Turning a switch on first shows a short statement of exactly what will be sent, to whom, and that Anthropic does
  not train on it and deletes it within 30 days. The person must agree before the switch turns on. Turning a switch
  off needs no confirmation and stops all sending at once.
- Every feature has a daily limit per account, kept by the server and reset each day at midnight UTC. The limits are
  generous and approximate. They exist to bound misuse and cost, not to ration normal use.
- Nothing a Claude feature sends is logged on the server: the server keeps only outcome codes and counts.
- Claude's replies are untrusted. The device and the server each check every reply against rules the feature sets
  (below). A reply, or a part of one, that fails a check is never shown. Where a part was dropped, the person is told
  how many.
- Requests are processed in the United States; Anthropic offers no European processing.
- With no connection, or when the service fails, every feature says so in place and leaves the person's own work
  (their typed words, their tags, their journal) untouched.

## The "Claude is working" screen

Every Claude request in flight looks the same. A quick answer simply appears. A slower one grows a full-screen
working view out of the button the person tapped. It shows plain status lines about what is known, such as "Sent your
question and your habits' names" or "Ran 3 queries on this phone", and never a progress percentage. Behind the text
is an animation drawn from the person's own last 28 days of entries on this device. Nothing of that drawing is sent.

Rules:
- The full-screen view appears only if the request is still running after about half a second. Once shown, it stays
  at least about a second and a half, so it never flickers.
- When the answer comes, the view gathers into the result in place. On failure or Stop it shrinks back into the
  button.
- Back hides the view and lets the request carry on; the answer still lands on its page.
- Stop, where offered, really drops the request: its answer is neither shown nor saved, nor counted as an answer.
- Requests that start on their own (Last week in words) and requests waiting on the page show the same look in a card,
  not full screen.
- With Reduce Motion on, the animation stands still and the view fades in and out.

## Suggest tags from notes

Shipped. When the person writes a note on an entry ("What was going on?") or a note about a day, and moves on to the
tags step, Claude reads the note and suggests up to four tags from Penchant's built-in tag list. Each suggestion is
tied to the words in the note that justify it; the device marks those words and the tag appears beside them. The
person drops any tag by tapping it, adds others by hand, and nothing is saved until Done.

Rules:
- Switch: Settings > Claude in your journal > "Suggest tags from notes".
- What is sent: the note's text alone. No habit name, amount, time or other entry.
- The note is sent when the person moves from the note to the tags step, not while typing. Going back and changing
  the note reads it again; coming back with the note unchanged does not send it again.
- Notes are 1 to 2000 characters. An empty or longer note is not sent.
- Suggestions come only from the built-in tag list, never invented tags. A suggestion whose quoted words are not in
  the note exactly is dropped. A tag the entry already has, or one that would take the entry past its 10-tag limit,
  is not added.
- If no answer comes within about 10 seconds, or the call fails, the tags step says "Could not read the note. Pick
  tags by hand." If nothing fits, it says "Nothing recognised. Pick tags by hand."
- The saved note stays end-to-end encrypted.
- With Mood (a Preview feature) on, feelings are logged on the mood wheel instead of as tags.

## Ask one question about a note

Shipped. With note tags on, Claude may also ask one short question about something in the note, such as who was
there or what happened just before. It appears as an extra step, "One more, if you like", quoting the words it is
about. The person may type an answer or skip.

Rules:
- Switch: "Ask one question about a note". It has no effect while "Suggest tags from notes" is off.
- Nothing more is sent than for tags: the same request carries both, and counts once against the daily limit.
- A question is shown only if it is a single question of at most 140 characters, on one line, ending in its only
  question mark, with no digits and no word from a list of sensitive or clinical terms, and the words it quotes are in
  the note exactly. Otherwise no question step appears.
- The answer is optional, up to 500 characters. Skip saves nothing.
- A typed answer is saved, end-to-end encrypted, with the question and the quoted words, on that entry or day note.
  Opening the entry or day note later shows them.
- The answer is never sent to Claude by this feature. (The Letter sends it if the person asks for a letter.)

## Tag older notes

Shipped. A page that offers the note tagger to notes written before it was turned on. The person taps "Read the next
20 notes"; Penchant sends them one at a time, then shows each note with its suggested tags marked against the words
that justify them. The person keeps the ticked tags, drops all for that note, or keeps every ticked tag on the page at
once after a confirmation that gives the count.

Rules:
- Place: Settings > Claude in your journal > "Tag older notes". Usable only while "Suggest tags from notes" is on.
- Covers entries with a note, newest first. Day notes are not included. Locked entries (ones this device cannot open)
  and entries that already hold 10 tags are left out, and the page says how many.
- Each note is sent alone, exactly as for a new note. No question is asked.
- At most 40 notes a day on this device (the device's own local day), leaving room under the server limit for new
  notes. The page shows how many are left today; at the limit it says to come back tomorrow.
- Reading continues if the person leaves the page. Stop drops the note in flight, which stays unread.
- Progress is kept on the device, encrypted: which notes are read or decided, and the tags waiting for review. A
  note is never sent twice.
- A suggested tag is shown only if its quoted words are still in the note as it is now, the entry does not already
  have it, and the entry has room.
- New notes are read only once everything waiting is reviewed.
- If a save fails, that note stays in the review list. If an entry was deleted meanwhile, the page says so.

## Tidy my tags

Shipped. Tags the person typed in their own words drift: "work stress", "stressed at work", "Work". This page gathers
every own-words tag from entries and day notes and, on a tap, asks Claude to suggest merges (several labels into one
of them) and mappings (a label onto a built-in tag). The person accepts or skips each suggestion, then applies the
accepted ones.

Rules:
- Place: Settings > Claude in your journal > "Tidy my tags". No switch: the page lists every label before sending and
  sends only on the tap "Send N labels to Claude".
- What is sent: the labels alone, most used first, at most 200. Each is 1 to 60 characters on one line. No entry,
  note or count goes with them.
- Needs at least two own-words labels; with fewer it says "Nothing to tidy yet".
- Each label appears in one suggestion at most. A mapping always lands on a built-in tag.
- Apply says how many entries and day notes will change and that it cannot be undone in one step; each can be changed
  back by hand. Order of tags on an entry is kept and no tag appears twice.
- Entries typed later with an old label are not renamed.
- Limit: 10 tidies a day. At the limit: "That's enough tidying for today."
- Locked entries and day notes are not read and not changed.

## Last week in words

Shipped. On the Last week review (opened from Insights), Claude writes the week's figures as three to five plain
sentences above the lists. It says only what the figures say.

Rules:
- Switch: "Last week in words".
- Starts on its own when the page opens. It is the one feature that sends without a tap; the switch is the consent.
- What is sent: the figures the page lists. Each habit goes as "Habit A", "Habit B" with its unit words, its total,
  usual week, entries and days; the three busiest hours; up to five built-in tags with counts; how many own-words tags
  (not the words); and the summary lines of up to three findings that are new or no longer hold. Habit names, entries,
  notes and Health values are never sent. The real habit names are put back on the device.
- The paragraph is shown only if every number in it is one that was sent, written as digits, and it names no habit it
  was not given. Otherwise nothing is shown, and the lists stand alone. Any failure behaves the same way.
- Each week's paragraph is asked for once per app session; reopening the page does not send again. It is not saved.
- Limit: 10 a day.

## Ask your journal

Shipped. The person types a question about their journal, such as "When was my last week without wine?", and gets an
answer counted on their own device. Claude never sees the journal: it writes a database query from the question, and
the phone runs that query over a private copy of the journal held in memory. Each answer is one to three cards, each
with a title, a one-line explanation, a chart or table, and "Show query".

Rules:
- Switch: "Ask your journal". Place: the Penchant menu > Ask your journal, shown while the switch is on.
- What is sent: the question (1 to 300 characters), today's date and weekday, and each habit's name, unit words and
  whether it is archived. A follow-up also sends the session's last five questions and the queries written for them.
  No entry, amount, time, tag, note or result is ever sent.
- Habit names are encrypted everywhere else; here they leave the device, and the disclosure says so.
- The private copy covers the whole journal: entries, tags, notes, day notes and every calendar day from the first
  entry to today. Locked entries keep their numbers but not their contents. The copy exists only while the page is
  open and is discarded on leaving or on a change of account.
- Claude's query is treated as hostile. It may only read, only the journal's own tables, in one statement, with no
  way to write, attach anything or reach outside the copy. A query that runs past about a quarter of a second is
  stopped. A card whose query is refused or fails says "Penchant couldn't run that." beside the others.
- Results show at most the first 500 rows, and say so.
- Charts: a single number, bars, lines (one per habit or series) or a table. If the chart Claude asked for does not
  fit the result, a table is shown. A habit's line takes its habit colour. Touching or dragging a chart shows each
  value; a point that is a day, week or month offers "Open … in Today".
- Each card says "Counted on this device".
- A "why" question gets "That is a 'why', which Insights answers by comparison, and only when the numbers hold up."
  with "Open it in Insights". A question it cannot answer says so and why: not about habits, a habit it doesn't know,
  outside what it can count, or unclear.
- Follow-ups carry on the session; "New question" clears it.
- A failed request says "Couldn't read the question just now. Nothing was counted." This includes reaching the daily
  limit of 60 questions.
- Nothing about the question, query or answer is logged anywhere.

## Investigate (the Analyst)

Shipped. When Ask cannot answer, or the person wants more, Claude can investigate: it writes queries, the device runs
them, Claude reads cut-down results and writes more, and in the end it writes a short account. The account is labelled
"Claude's reading of figures counted on this device, not a finding", and lists every query it rests on as Ask cards.

Rules:
- Switch: "Investigate", under Ask's switch and without effect while Ask is off.
- Started from the Ask page: "Investigate with Claude" on an answer that needs Insights or could not be answered, or
  "Investigate this question" under the field. Each time, a confirmation says what will be sent, and nothing goes
  until the person says "Yes, investigate".
- What is sent: everything Ask sends, plus the results of Claude's queries, trimmed to at most 50 rows, 20 columns
  and about 8000 characters each: counts, amounts, totals, dates, times, urge ratings, prices, how entries were logged,
  built-in tag names and habit names. Goes to Claude Opus.
- Never sent: note text, day-note text, follow-up answers and own-words tags. The investigation's copy of the journal
  does not contain note text at all and refuses to read it; own-words tags appear only as "own words 1", "own words
  2" and so on.
- At most six steps, each with up to three queries; the last step must conclude. Progress shows as "Investigating…
  step N of at most 6".
- The account is shown only if every query it rests on ran; every number in it came from a result; a quoted phrase is
  a whole result value; and it makes no causal claim. Otherwise: "Claude's account didn't pass Penchant's checks, so
  it isn't shown." Whether one thing causes another is handed to Insights ("Test it in Insights").
- Investigations are kept in memory only, until New question, sign-out or the app closes. If the page closes
  mid-investigation, it stops before its next step and shows as stopped.
- Limits: 5 investigations and 40 steps a day. At the limit: "That's enough investigations for today."

## Ask from Siri

Shipped on iPhone with iOS 17 or later. The person says "Ask Penchant" (or "Ask my journal in Penchant", "Ask Penchant
a question"); Siri asks for the question, then opens Penchant on the Ask page and asks it exactly as if typed. The
answer appears in the app; Siri does not speak it.

Rules:
- The question is 1 to 300 characters; a longer one is refused by Siri with a message saying so.
- The question waits, in memory only, until the person is signed in, the app lock is open and the journal is loaded.
- If Ask is on, the Ask page opens (or comes to the front) and asks. If an earlier question there is still being
  answered, the new one waits, then goes as a follow-up.
- If Ask is off, Penchant opens Settings > Claude in your journal and says nothing was sent. A guest or unverified
  account goes to Account Settings with the same note. The question is dropped, so turning the switch on later sends
  nothing.
- Signing out or switching account drops a waiting question. The question is never logged.

## Letter

Shipped. On request, Claude reads a chosen period of the journal and writes a few hundred words: what the person wrote
about most, what shifted, and a few things worth testing. The person sees everything that will be sent before
pressing Send. Letters are kept on the device, encrypted, and can be reread or deleted.

Rules:
- Switch: "Letter". Place: the Penchant menu > Letter, shown while the switch is on.
- Period: the last 1, 3 (the default) or 6 months.
- What is sent, shown in full first: every note, day note, and follow-up question and answer in the period, in full;
  each entry's date, time, amount, unit, habit name, tags and urge rating in words; and totals worked out on the
  device (per habit and per month, entries and days with use, note counts, the ten commonest tags). Goes to Claude
  Opus.
- Never sent: Health, places, calendar, Insights findings, or anything outside the period. Locked entries and notes,
  and entries of a locked or deleted habit, are left out and counted.
- If the period is too large for one letter, it starts later until it fits, and the preview says from when. If even
  one day is too much, or the period is empty, it says so and nothing is sent.
- Writing takes one to two minutes. The person may leave the page; the letter is saved when it arrives as long as
  Penchant stays open. If Penchant is closed first, the letter is lost.
- Every quoted phrase must be from something sent; every number must be one of the figures, dates or labels sent;
  no counts in words, and no word from a list of clinical or loaded terms. A passage that fails is left out, and the
  letter says how many ("One passage was left out."). If too little survives, no letter is shown.
- A failed letter says why: Claude declined; it couldn't be asked for (check the connection; reaching the daily
  limit also shows this); it arrived but couldn't be kept; or it didn't pass the checks. Nothing is saved.
- A saved letter shows when it was written and how much was sent, its sections and its "Worth testing" list, which
  links to Insights. It is not synced. Deleting asks first and cannot be undone.
- Limit: 3 a day.

## Say it to log, and earlier days

Shipped. One page with two modes. Now: the person says or types what they had ("Two pints at the pub with Sam, about
an hour ago"). Earlier days: they pick up to seven missed days from the last fourteen and describe each. Claude
suggests entries; the person checks each one, changes habit, amount or time, or removes it, then saves them all
together. One Undo removes the whole batch.

Rules:
- Switches: "Say it to log" (Now) and "Say it for earlier days". While either is on, the centre of the Log button
  becomes "Say it". With both on, the page starts with a Now / Earlier days choice; a mode whose switch is off is not
  offered.
- Speaking (iPhone only): speech becomes text on the device; the recording never leaves it. Where the device has no
  on-device speech model for the language, the microphone is not offered. If permission is denied, the page says how
  to allow it, or to type.
- Nothing is sent until "Read it". What is sent: the words in the box (up to 500 characters for Now, 2000 for earlier
  days), the time now, the days allowed with weekdays, and each unarchived habit this device can open (up to 50) with
  its name and unit words. Habit names leave the device here, and the disclosure says so.
- Now may place entries on today or yesterday; earlier days only on the picked days. No entry may be in the future.
- A suggestion is kept only if its habit was sent, its amount is above 0 and at most 1000, its date was allowed, its
  time is valid and not after now, and any note is one line copied exactly from the words. Tags must be built-in and
  quoted from the words. At most 10 entries (Now) or 40 (earlier days). The page says how many were left out.
- One entry per amount said. A range or "about" amount takes the lower number, which the person can raise. Words with
  no amount, or a container not in the habit's unit with no size ("a bottle"), are not suggested, and the page says
  so.
- An amount over three times the habit's usual amount is marked "Far above your usual: check the amount". The usual
  comes from the monthly summary below.
- Saved entries record how they were logged: spoken (Now) or caught up (earlier days). In Insights, caught-up entries
  count on their day but are left out of time-of-day comparisons, and those comparisons say how many were left out.
- Stop drops the answer unseen. A failed read keeps the words in the box. Limits: 60 reads a day for Now, 10 for
  earlier days; at the limit: "That's enough reading for today."
- Nothing is sent from the person's existing entries, notes, Health, places or calendar.

## Monthly habit summaries (server job)

Shipped. Once a month the server works out each habit's usual amount: the middle value of the person's positive
amounts over the last 90 days. The app uses it to size marks on the Day Dial, to choose the step of the amount
control, and to warn about unusual amounts in Say it.

Rules:
- Runs at 03:00 UTC on the 1st of each month, for every account with at least one habit.
- Reads only each entry's habit link, amount and time, which are stored unencrypted for this purpose. It never reads
  habit names, units or notes, which are end-to-end encrypted.
- Covers at most the newest 20,000 entries in the window.
- The person can read their own summary; nobody can write it but the server.
- Before the first summary exists, or while it cannot be read, the app falls back to the day's own amounts. A new
  habit has no usual until the next run.
- An account with no habits left loses its summary at the next run.

## Clean-up of abandoned guest data (server job)

Partly built: runs every day in a dry run that counts and deletes nothing. Guest accounts that are never upgraded are
removed by the sign-in service after 30 days, but their journal data would stay behind. This job finds that data so it
can be deleted.

Rules:
- Runs daily at 04:30 UTC.
- A guest account counts as gone only after it is missing on two separate daily runs.
- When switched to live, it deletes all the gone account's data, removes it from any household, deletes a household
  it leaves empty, and deletes expired household invitations. It deletes in small batches per run and carries on the
  next day.
- Today it only logs what it would delete. No person's data is touched.
