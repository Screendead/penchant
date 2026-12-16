// All copy for this page. Edit here and reload; nothing rebuilds it.
// A section with no steps renders nothing. To add calls, add steps to a section ("analysis" is waiting empty).
// Each call id is the key its answer is saved under in the "answers" collection: keep ids unique and never reuse one.
window.PAGE = {
 "title": "Penchant: every open choice",
 "h1": "Every open choice, in one place",
 "lede": "Five new demos built overnight in the real app, each behind its own switch and none merged, plus the seven mood views from the previous page that still wait on you. My recommendation: build all five demos, cheapest first, and four of the mood views now.",
 "note": "Shipped overnight: a note on each feeling you log, and a Journal page to read them back with search. Both are in the app behind the Mood preview switch.",
 "storageKey": "penchant-r34-answers",
 "sections": [
  {
   "id": "start",
   "heading": "",
   "steps": [
    {
     "id": "read-first",
     "tab": "Read first",
     "kind": "Read first",
     "title": "What happened overnight, and how to answer",
     "intro": [],
     "cards": [
      {
       "h": "Shipped",
       "cls": "yes",
       "list": [
        "You can now write a note on each feeling you log, and read every note back on a new Journal page, newest first, with search. Sealed with your journal key like the rest of the journal; nothing new leaves the phone.",
        "Mood stage two: mood, food, training, weight, urges and check-ins now feed Insights in both directions, in their own section, and Insights runs without Apple Health. Behind the Mood switch. One call on it is on this page.",
        "Both are on your iPhone and Mac (build 2996).",
        "Housekeeping, nothing to decide: GitHub's 35 security alerts cleared (server and test dependencies, deployed); a rare failure when leaving a household fixed (the leave went through but was reported as refused); PR checks take about 8 minutes instead of 15; an audit removed about 300 tests that only pinned layout or wording and about 280 lines of dead code, keeping every write, key, sealing, rules and statistics test."
       ]
      },
      {
       "h": "One thing only you can do",
       "cls": "no",
       "list": [
        "Her phone did not get last night's build: Xcode's sign-in to your developer account has lapsed (\"No Accounts\", missing token), so the build for her phone cannot be signed. Open Xcode, Settings, Accounts, and sign in again; then tell me and I will install it on her phone (about 15 minutes, nothing for you to do)."
       ]
      },
      {
       "h": "Built, not merged: five demos",
       "list": [
        "Five new features were built for real in the app, each behind its own switch in Settings, Preview, off by default. None is merged; each waits on your call.",
        "What's still in you (caffeine and alcohol on the Day Dial), Your chapters (your history split into eras), Race last time (your previous session live in the player), Call it (guess your week), When you eat (your eating window).",
        "My recommendation: build all five, about three to four days in all, cheapest first: When you eat, What's still in you, Your chapters, Race last time, Call it."
       ]
      },
      {
       "h": "This page holds every open choice",
       "list": [
        "Also here, written out again in full: the seven ways to look back at your moods from the previous page, which you have not answered yet. You need not open any earlier page.",
        "Each demo: a video first, then stills, then what it is, why, cost, risks, what leaves the phone and the choice. Some have a second question below the first.",
        "Answers save as you tap; the last step lists them all."
       ]
      }
     ],
     "calls": []
    }
   ]
  },
  {
   "id": "demos",
   "heading": "Five demos",
   "steps": [
    {
     "tab": "What's still in you",
     "kind": "Demo",
     "title": "What's still in you: today's caffeine and alcohol drawn on the Day Dial",
     "verdict": "Build it",
     "vc": "yes",
     "mine": "It answers \"is that coffee still in me?\" on the screen you already open at night, with ranges, not advice. Nothing leaves the phone.",
     "pr": "https://github.com/Screendead/penchant/pull/501",
     "video": {
      "src": "media/iys.mp4",
      "poster": "media/iys-poster.webp",
      "cap": "The switch, Today with both bands, then the coffee and wine sheets. Made-up day, clock fixed at 21:30."
     },
     "stills": [
      {
       "src": "media/iys-today-light.webp",
       "cap": "Today: coffee (orange) and wine (red) bands inside the rim, one line each under the dial."
      },
      {
       "src": "media/iys-coffee.webp",
       "cap": "Tap Coffee: the 24 hours around now, middle estimate as a line, the person-to-person range as a band, Now and Bed marked."
      },
      {
       "src": "media/iys-wine-dark.webp",
       "cap": "Tap Wine: grams still to clear and roughly when, in dark."
      },
      {
       "src": "media/iys-today-dark.webp",
       "cap": "Today in dark."
      },
      {
       "src": "media/iys-rings-light.webp",
       "cap": "Separate rings: coffee at the rim, wine on its own arc inside it."
      },
      {
       "src": "media/iys-rings-dark.webp",
       "cap": "Separate rings, dark."
      }
     ],
     "cards": [
      {
       "h": "What it is",
       "list": [
        "For every habit with a strength set (coffee in mg of caffeine, drinks as ABV), Today's dial gets a thin translucent band whose depth is how much is still in the body, hour by hour.",
        "Under the dial, one line each: \"Coffee: about 80 mg in you now, 70 mg at 23:00\" and \"Wine: about 19 g of alcohol to clear, by about 23:50\". Tap a line for its sheet.",
        "Figures only: no limit, no warning colour, no blood-alcohol figure, no advice. A \"Bed around\" time (default 23:00) sits under the switch."
       ]
      },
      {
       "h": "Why it is worth having",
       "cls": "yes",
       "list": [
        "It turns entries you already log into the one figure people actually want in the evening: how much is left at bedtime.",
        "It is cheap: one optional layer on the dial; with the switch off the dial is exactly as today."
       ]
      },
      {
       "h": "Cost to finish",
       "list": [
        "About half a day to a day: try it on the iPhone and Mac with real entries, including ones across midnight; settle the ring choice below; then merge. No data, rules, index or server changes."
       ]
      },
      {
       "h": "Risks",
       "cls": "no",
       "list": [
        "The figures are population estimates: caffeine's half-life runs 3 to 7 hours between people, so it is shown as a range.",
        "While on, Today also listens to yesterday's entries (for what carries over midnight).",
        "A standard-drink habit with no ABV counts here from grams per drink, but counts nothing in Trends' Units view, so the two can disagree."
       ]
      },
      {
       "h": "What leaves the phone",
       "list": [
        "Nothing. Only the switch and the bedtime are stored, on the device."
       ]
      }
     ],
     "calls": [
      {
       "id": "demo-in-your-system",
       "q": "Build What's still in you?",
       "opts": [
        {
         "label": "Build it",
         "detail": "Finish and merge it, still behind its switch until you have used it."
        },
        {
         "label": "Later",
         "detail": "Keep the demo unmerged; ask again in a later batch."
        },
        {
         "label": "Never",
         "detail": "Close it."
        }
       ],
       "rec": "Build it",
       "why": "It answers a real evening question from data already logged, at under a day's work, with nothing sent anywhere and honest ranges instead of a single number.",
       "ifnothing": "The demo stays unmerged with its switch off on every device, so the app is unchanged; the code waits until you answer."
      },
      {
       "id": "demo-in-your-system-rings",
       "q": "Coffee and alcohol: separate rings on the dial, or one shared ring?",
       "opts": [
        {
         "label": "Separate rings",
         "detail": "Coffee keeps the band at the rim; alcohol gets its own band just inside it, so the two never overlap. This is what the demo now draws."
        },
        {
         "label": "One shared ring",
         "detail": "Both bands at the same place inside the rim, as first built."
        }
       ],
       "rec": "Separate rings",
       "why": "With one shared ring the wine band lies on top of coffee's evening tail from about 19:30 (first still above), the stretch before bed the feature is for. With separate rings (the last two stills) coffee's tail runs unbroken along the rim and wine sits on its own arc inside it. Separate rings are now what the demo draws.",
       "ifnothing": "It stays as the demo now draws it: separate rings."
      }
     ],
     "id": "demo-in-your-system"
    },
    {
     "tab": "Your chapters",
     "kind": "Demo",
     "title": "Your chapters: your history split into eras automatically",
     "verdict": "Build it",
     "vc": "yes",
     "mine": "Your whole journal read as a story: stretches where things held steady, and the weeks where several things changed at once. Nothing leaves the phone.",
     "pr": "https://github.com/Screendead/penchant/pull/504",
     "video": {
      "src": "media/chapters.mp4",
      "poster": "media/chapters-poster.webp",
      "cap": "Opening Chapters from the menu, scrolling the timeline, opening one chapter. Made-up journal."
     },
     "stills": [
      {
       "src": "media/chapters-list.webp",
       "cap": "The timeline: each chapter with its dates and the three things that moved most, and \"Changed around Nov 2, give or take a week\" between them."
      },
      {
       "src": "media/chapters-detail.webp",
       "cap": "One chapter: every habit's weekly average before, during and after, and a field to name it."
      },
      {
       "src": "media/chapters-dark.webp",
       "cap": "The timeline in dark."
      },
      {
       "src": "media/chapters-too-soon.webp",
       "cap": "With under about four months of journal it says so and when to come back."
      }
     ],
     "cards": [
      {
       "h": "What it is",
       "list": [
        "It reads every habit (archived too), training sessions and weigh-ins, week by week, and splits the history where several of them changed together.",
        "Each chapter card shows its dates, its length and the three series that moved most from the chapter before (\"Gym 4.8 a week, up from 0.8\"; \"Weight 0.9 kg lower\"), each with a small weekly strip.",
        "Tap a chapter for every series before, during and after it, and give it a name only you see. No good or bad colouring, and no causes claimed."
       ]
      },
      {
       "h": "Why it is worth having",
       "cls": "yes",
       "list": [
        "Nothing else in the app looks across everything at once over months. It shows when your life changed shape, which no single chart shows.",
        "Naming chapters turns a log into a personal history people come back to."
       ]
      },
      {
       "h": "Cost to finish",
       "list": [
        "About half a day: carry chapter names in backup and in delete-everything, write the docs, tune it on a real journal with many habits, and time it on the phone."
       ]
      },
      {
       "h": "Risks",
       "cls": "no",
       "list": [
        "Boundaries marked \"Maybe\" (dashed) may almost never appear on real data; a weak boundary shows a wide \"give or take\" range instead.",
        "Certainty came out overconfident with a plain resampling check, so the demo reports the more cautious of two measures.",
        "It says what moved together and when, never why."
       ]
      },
      {
       "h": "What leaves the phone",
       "list": [
        "Nothing. Chapter names are encrypted with your journal key in a file kept on the device."
       ]
      }
     ],
     "calls": [
      {
       "id": "demo-chapters",
       "q": "Build Your chapters?",
       "opts": [
        {
         "label": "Build it",
         "detail": "Finish and merge it, still behind its switch until you have used it."
        },
        {
         "label": "Later",
         "detail": "Keep the demo unmerged; ask again in a later batch."
        },
        {
         "label": "Never",
         "detail": "Close it."
        }
       ],
       "rec": "Build it",
       "why": "It is the most original of the five, reads only data already on the phone, and costs about half a day; the cautious certainty measure keeps it from overclaiming.",
       "ifnothing": "The demo stays unmerged with its switch off on every device, so the app is unchanged; the code waits until you answer."
      }
     ],
     "id": "demo-chapters"
    },
    {
     "tab": "Race last time",
     "kind": "Demo",
     "title": "Race last time: your previous run of the same session, live in the player",
     "verdict": "Build it",
     "vc": "yes",
     "mine": "During a session, last time's heart rate as a faint dashed line under today's, step by step, with \"38 s ahead of last time\". Nothing leaves the phone.",
     "pr": "https://github.com/Screendead/penchant/pull/502",
     "video": {
      "src": "media/race.mp4",
      "poster": "media/race-poster.webp",
      "cap": "An interval session in the player with last time drawn behind today, then the sheet naming the run it compares against. Made-up sessions."
     },
     "stills": [
      {
       "src": "media/race-player.webp",
       "cap": "The player: today's heart rate, last time dashed behind it, and \"3:20 in: 168 now, 175 last time; 38 s ahead of last time\"."
      },
      {
       "src": "media/race-sheet.webp",
       "cap": "Tap the row: which run it is compared with (\"Wednesday's 4x4 intervals, 6 days ago\") and how steps are lined up."
      },
      {
       "src": "media/race-pace-only.webp",
       "cap": "When last time had no heart rate: pace only, with the reason in one line."
      },
      {
       "src": "media/race-dark.webp",
       "cap": "The player in dark."
      }
     ],
     "cards": [
      {
       "h": "What it is",
       "list": [
        "While a session runs, the live heart-rate graph also shows your heart rate from the last time you did this session, lined up by step rather than clock time, so a rest that ran long last time does not shift every step after it.",
        "A row under the heart card says where you are against last time; tapping it says which earlier run it is."
       ]
      },
      {
       "h": "Why it is worth having",
       "cls": "yes",
       "list": [
        "Racing your own last effort is a familiar motivator in training apps, and here it uses the heart rate and sessions the app already records.",
        "It makes progress visible in the moment (same session, lower heart rate) instead of only in charts afterwards."
       ]
      },
      {
       "h": "Cost to finish",
       "list": [
        "About half a day to a day: settle which run counts as last time (below), show it on strength sets and without a Watch, fade it in, handle reduce motion, add a widget test."
       ]
      },
      {
       "h": "Risks",
       "cls": "no",
       "list": [
        "An exact match of the same session almost never happens, so today it falls back to any session of the same kind with the same number of steps, which can pair sessions with different step lengths or one that was ended early (the choice below fixes this).",
        "Opening the player reads the whole session history once while the switch is on."
       ]
      },
      {
       "h": "What leaves the phone",
       "list": [
        "Nothing. Last time's heart rate is read on the iPhone and held in memory only while the player is open."
       ]
      }
     ],
     "calls": [
      {
       "id": "demo-race-last-time",
       "q": "Build Race last time?",
       "opts": [
        {
         "label": "Build it",
         "detail": "Finish and merge it, still behind its switch until you have used it."
        },
        {
         "label": "Later",
         "detail": "Keep the demo unmerged; ask again in a later batch."
        },
        {
         "label": "Never",
         "detail": "Close it."
        }
       ],
       "rec": "Build it",
       "why": "It makes every repeated session more engaging using data already recorded, costs under a day, and sends nothing; the one real flaw, which run it compares with, is settled by the next question.",
       "ifnothing": "The demo stays unmerged with its switch off on every device, so the app is unchanged; the code waits until you answer."
      },
      {
       "id": "demo-race-last-time-match",
       "q": "Which earlier session counts as \"last time\"?",
       "opts": [
        {
         "label": "Same title, else same kind and steps",
         "detail": "The last session with the same name (for example \"4x4 intervals\"); if none, the last of the same kind with the same number of steps. The sheet names which rule it used."
        },
        {
         "label": "Same kind and number of steps",
         "detail": "What the demo does now. Can pair two different workouts that happen to have the same step count."
        },
        {
         "label": "Same step lengths",
         "detail": "Only a session with the same steps and durations. The fairest race, but it rarely finds one when the plan changes week to week, so the line would often be missing."
        }
       ],
       "rec": "Same title, else same kind and steps",
       "why": "The session's name is what you mean by \"the same session\", and it survives small changes to step lengths; the fallback keeps the feature working for unnamed sessions, and naming the rule on the sheet means a loose match is never hidden.",
       "ifnothing": "It keeps matching on same kind and number of steps, as now."
      }
     ],
     "id": "demo-race-last-time"
    },
    {
     "tab": "Call it",
     "kind": "Demo",
     "title": "Call it: guess your week, then see how well you know yourself",
     "verdict": "Build it",
     "vc": "yes",
     "mine": "On Monday you guess each habit's week as a range; on Sunday it is scored. Over weeks it says where you misjudge yourself. Nothing leaves the phone.",
     "pr": "https://github.com/Screendead/penchant/pull/503",
     "video": {
      "src": "media/callit.mp4",
      "poster": "media/callit-poster.webp",
      "cap": "Making the week's call in the weekly review, then the history of past calls. Made-up weeks."
     },
     "stills": [
      {
       "src": "media/callit-sheet.webp",
       "cap": "Monday: drag your best guess and a range you are fairly sure of; it starts at your usual week. Locks at midnight."
      },
      {
       "src": "media/callit-made.webp",
       "cap": "The call made, with how far each habit is so far this week."
      },
      {
       "src": "media/callit-card.webp",
       "cap": "Past weeks: your range as a bar, the real week as a dot (filled inside, hollow outside), and a lean when there is one: \"You guess Wine about 3 glasses low; low in 6 weeks of 8\"."
      },
      {
       "src": "media/callit-history-dark.webp",
       "cap": "The history in dark, including training sessions."
      }
     ],
     "cards": [
      {
       "h": "What it is",
       "list": [
        "On Monday the weekly review offers \"Make your call for this week\": for each habit, and for training sessions when there is a plan, a best guess and a range you are fairly sure of. The call locks at the end of Monday.",
        "Each finished week is scored inside or outside your range. After 4 scored weeks each item gets a lean (you guess low or high), but only when it is clearly more than chance; otherwise \"No steady lean yet\". It also shows how often your ranges held, against the half a well-judged range should."
       ]
      },
      {
       "h": "Why it is worth having",
       "cls": "yes",
       "list": [
        "It turns tracking into self-knowledge: seeing in numbers where you misjudge yourself, week after week, is a nudge that needs no rule or target.",
        "It gives a reason to open the app every Monday."
       ]
      },
      {
       "h": "Cost to finish",
       "list": [
        "About a day: the storage and backup choices below, a Monday reminder, VoiceOver on the range slider tested on a device, and a device pass."
       ]
      },
      {
       "h": "Risks",
       "cls": "no",
       "list": [
        "As built, calls are kept where iOS may clear them, so past calls could vanish without warning (the first question below).",
        "With only 4 to 6 weeks, most people will see \"No steady lean yet\" for a while.",
        "History is scorable back about 17 weeks for sessions and 26 for habits."
       ]
      },
      {
       "h": "What leaves the phone",
       "list": [
        "Nothing. Calls are one encrypted file on the phone."
       ]
      }
     ],
     "calls": [
      {
       "id": "demo-call-it",
       "q": "Build Call it?",
       "opts": [
        {
         "label": "Build it",
         "detail": "Finish and merge it, still behind its switch until you have used it."
        },
        {
         "label": "Later",
         "detail": "Keep the demo unmerged; ask again in a later batch."
        },
        {
         "label": "Never",
         "detail": "Close it."
        }
       ],
       "rec": "Build it",
       "why": "Its value grows with every week of calls, so starting soon matters more than for the others; it sends nothing and costs about a day.",
       "ifnothing": "The demo stays unmerged with its switch off on every device, so the app is unchanged; the code waits until you answer."
      },
      {
       "id": "demo-call-it-storage",
       "q": "Where should your weekly guesses be kept on the phone?",
       "opts": [
        {
         "label": "Kept storage",
         "detail": "Storage that survives and is included in the phone's own backups, like chapter names and other kept files."
        },
        {
         "label": "Storage iOS may clear",
         "detail": "As the demo is now: iOS can empty it when space runs low, and past calls are lost without warning."
        }
       ],
       "rec": "Kept storage",
       "why": "Losing someone's past calls silently is worse than any cost of keeping a small file; the whole feature rests on that history.",
       "ifnothing": "Calls stay where iOS may clear them, as built."
      },
      {
       "id": "demo-call-it-backup",
       "q": "Should your calls go in the app's backup, restore and export?",
       "opts": [
        {
         "label": "Yes",
         "detail": "Backup and restore carry them, and the export includes them, like every other part of the journal."
        },
        {
         "label": "No",
         "detail": "Calls stay on this phone only; a new phone starts from nothing."
        }
       ],
       "rec": "Yes",
       "why": "They are journal content like any log; leaving them out means a new phone or a restore quietly wipes months of scoring.",
       "ifnothing": "Calls are left out of backup and export, as built."
      }
     ],
     "id": "demo-call-it"
    },
    {
     "tab": "When you eat",
     "kind": "Demo",
     "title": "When you eat: your eating window, its regularity and your weekend shift",
     "verdict": "Build it",
     "vc": "yes",
     "mine": "Your food log's times as one page: your usual first and last meal, how much they move, and how much later weekends run. Lowest risk of the five.",
     "pr": "https://github.com/Screendead/penchant/pull/500",
     "video": {
      "src": "media/eating.mp4",
      "poster": "media/eating-poster.webp",
      "cap": "From Food's Trends to the page, scrolling the days and opening one. Made-up meals."
     },
     "stills": [
      {
       "src": "media/eating-page.webp",
       "cap": "The page: \"Usually 07:55 to 20:20, an 11 h 40 window\", \"Weekends run 1 h 30 later\", how much your first meal moves, then one row per day."
      },
      {
       "src": "media/eating-day.webp",
       "cap": "Tap a day for its meals and times."
      },
      {
       "src": "media/eating-dark.webp",
       "cap": "In dark."
      },
      {
       "src": "media/eating-few-days.webp",
       "cap": "With under 10 days of meals it says how many more it needs."
      }
     ],
     "cards": [
      {
       "h": "What it is",
       "list": [
        "A \"When you eat\" row on Food's Trends opens a page built from the times in your food log: your usual first and last meal and the window between (over the latest 28 days), how much later weekends run (shown only with enough weekend days), and how much your first meal moves day to day.",
        "Below, one row per day for up to 100 days on a 24-hour axis, weekends banded, your usual window behind them. It is descriptive only: no target window, no fasting language."
       ]
      },
      {
       "h": "Why it is worth having",
       "cls": "yes",
       "list": [
        "Meal timing and weekend drift are things people sense but never see; this shows them from data already logged, with no new effort.",
        "It pairs naturally with sleep and training timing later."
       ]
      },
      {
       "h": "Cost to finish",
       "list": [
        "About half a day: docs, a check on the phone with a real food log and VoiceOver, and the final wording of the weekend line."
       ]
      },
      {
       "h": "Risks",
       "cls": "no",
       "list": [
        "Low. The day runs 04:00 to 04:00, so a late snack counts to the day before.",
        "The weekend figure compares the middle of each day's eating, not first meals.",
        "Its uncertainty check (1,000 resamples) runs on the main thread whenever the log changes; cheap at 100 days. Rows are small tap targets."
       ]
      },
      {
       "h": "What leaves the phone",
       "list": [
        "Nothing. It reads the food log already on the phone; only the switch is stored."
       ]
      }
     ],
     "calls": [
      {
       "id": "demo-eating-clock",
       "q": "Build When you eat?",
       "opts": [
        {
         "label": "Build it",
         "detail": "Finish and merge it, still behind its switch until you have used it."
        },
        {
         "label": "Later",
         "detail": "Keep the demo unmerged; ask again in a later batch."
        },
        {
         "label": "Never",
         "detail": "Close it."
        }
       ],
       "rec": "Build it",
       "why": "Half a day, no new data, nothing sent, and it shows something people cannot see any other way.",
       "ifnothing": "The demo stays unmerged with its switch off on every device, so the app is unchanged; the code waits until you answer."
      }
     ],
     "id": "demo-eating-clock"
    }
   ]
  },
  {
   "id": "analysis",
   "heading": "From last night's analysis work",
   "steps": [
    {
     "id": "analysis-entry-mood",
     "tab": "Mood at entries",
     "kind": "Call",
     "title": "Keep or hide the card \"When you log a habit, your mood is ... than at check-ins\"?",
     "verdict": "Hide it for now",
     "vc": "no",
     "mine": "One of the new mood cards can show a difference that comes from how you answer, not from the habit. Hide that one card until the app records unanswered check-ins.",
     "pr": "https://github.com/Screendead/penchant/pull/497",
     "stills": [
      {"src": "media/links-cards.webp", "cap": "The new Insights section, made-up person. The third card is the one in question."},
      {"src": "media/links-journal-only.webp", "cap": "With no Apple Health connected, Insights now runs on the journal alone and says what needs Health."}
     ],
     "cards": [
      {
       "h": "What shipped overnight",
       "cls": "yes",
       "list": [
        "Mood stage two is built and checked: mood, food, training, weight, urges and check-ins now go into Insights in both directions, in their own section (\"Mood, food, training and urges\"), only while the Mood switch is on.",
        "18 comparisons, tested on made-up people with no real links: 7 in 100 people would see any false card, under the 1 in 10 line. Today's Insights cards are byte-for-byte unchanged with the new section on or off.",
        "An independent check caught and fixed three real errors before merge, the worst a card that said \"the day after Wine your mood is lower\" when in truth low days led to Wine.",
        "Without Apple Health, Insights now runs on the journal alone instead of showing nothing.",
        "It merges once its checks pass and goes on your iPhone and Mac and her phone, still behind the Mood switch."
       ]
      },
      {
       "h": "The problem with one card",
       "cls": "no",
       "list": [
        "The card compares feelings you log on a habit's entry with your answers to random check-ins at the same hour.",
        "Those are two different ways of answering. You log a feeling with an entry whatever your mood; a random check-in is easier to ignore when you are low, so check-ins look happier than your days really are.",
        "In simulation, someone who skips check-ins twice as often on low days, with no real link, is shown this card 12 times in 100 (the line is 10), reading entries as less pleasant. Logging feelings on entries only when good pushes it the other way.",
        "The app cannot correct this today, because it does not record the check-ins you leave unanswered. The other four mood cards do not have this problem."
       ]
      },
      {
       "h": "For your information, no decision needed",
       "list": [
        "A habit that starts your day (coffee before your first check-in) gets no \"the day after, your mood was ...\" card. To say honestly which came first, the comparison needs your mood from before the habit, and there is none. It is listed under \"What isn't shown, and why\"."
       ]
      }
     ],
     "calls": [
      {
       "id": "analysis-entry-mood-card",
       "q": "The card comparing your mood at a habit's entries with your check-ins: keep it or hide it?",
       "opts": [
        {"label": "Hide it for now", "detail": "About an hour's work. It comes back once a later stage records unanswered check-ins, which lets the bias be corrected."},
        {"label": "Keep it", "detail": "It stays as worded, on the two household phones only, and may reflect how you answer rather than the habit."}
       ],
       "rec": "Hide it for now",
       "why": "It is the one comparison in the new section whose bias cannot be measured or bounded from what the app keeps, and losing it costs only the use of entry-sheet feelings in Insights until unanswered check-ins are recorded.",
       "ifnothing": "It stays visible, as built, behind the Mood switch."
      }
     ]
    },
    {
     "id": "analysis-new-model",
     "tab": "The new model",
     "kind": "Calls",
     "title": "Three choices before the new Insights model is built",
     "verdict": "Set the bar by what is findable; record skipped check-ins",
     "vc": "yes",
     "mine": "The new model (it will replace today's Insights cards, as you chose) now has its test bench: made-up people with planted cause-and-effect links, and a scorer any engine must pass. Building it showed the bar as written cannot be met by anything honest.",
     "pr": "https://github.com/Screendead/penchant/pull/520",
     "cards": [
      {
       "h": "What exists now",
       "list": [
        "A generator of made-up people with every stream the app records (habits, sleep, heart, steps, mood at random check-ins with some skipped, meals, training, weight, urges) and links planted at known strengths and delays.",
        "A scorer: how many planted links an engine finds, how often what it shows is false, and whether it gets the direction and delay right. It correctly fails an engine that shows every correlation (too many false) and one that shows nothing (finds nothing).",
        "Not built yet: the model itself. The replacement also waits on a Full debug bundle from you (Settings, About, Diagnostics, with the Mood switch on)."
       ]
      },
      {
       "h": "Why the bar needs you",
       "cls": "no",
       "list": [
        "The design's targets (find 90% of strong links in 6 months) were measured on clean values. Seen through what the app actually records (a few check-ins a day, entries, a noisy scale), a strong link reads about half as strong.",
        "Even an engine that shows every correlation with no protection against false ones finds only 78% of strong links and 50% of medium ones at 6 months. So no honest engine will meet the written targets (my inference from that ceiling, not proven)."
       ]
      }
     ],
     "calls": [
      {
       "id": "analysis-model-bar",
       "q": "How should the new model's pass mark for finding real links be set?",
       "opts": [
        {"label": "Relative to what is findable", "detail": "Pass if it finds at least half of what the show-everything engine finds, while keeping false findings to 1 in 10. The false, direction and no-link checks stay exactly as designed."},
        {"label": "Keep the written targets", "detail": "90% of strong links in 6 months as designed. Likely never met, so today's cards would stay indefinitely."},
        {"label": "Plant stronger links", "detail": "Keep the numbers but test on links stronger than the design called strong. Easier to pass, less meaningful."}
       ],
       "rec": "Relative to what is findable",
       "why": "It judges the model against what your data can show at all, and keeps every protection against false findings as written.",
       "ifnothing": "The written targets stand, and the new model likely never replaces today's cards."
      },
      {
       "id": "analysis-model-interim",
       "q": "Until the coach, weekly review and experiments move to the new model (the stage after), what should they read?",
       "opts": [
        {"label": "Today's comparisons, unshown", "detail": "They keep reading today's findings, computed in the background. For a few weeks the coach may mention a finding the page shows differently or not at all."},
        {"label": "Move them in the same stage", "detail": "Everything switches at once; the replacement is delayed by that work."}
       ],
       "rec": "Today's comparisons, unshown",
       "why": "It lets the page change sooner, and the mismatch lasts only until the next stage.",
       "ifnothing": "Today's comparisons, unshown."
      },
      {
       "id": "analysis-record-skips",
       "q": "Record the check-ins you leave unanswered (time, odds, answered or not), sealed, from the next build?",
       "opts": [
        {"label": "Record them", "detail": "A new optional record per prompt shown, sealed with your journal key, compatible with existing data. It lets the model correct for skipping check-ins when low, and would let the mood-at-entry card come back corrected."},
        {"label": "Don't record", "detail": "The model can never correct for when you skip check-ins."}
       ],
       "rec": "Record them",
       "why": "Skipping check-ins on low days is the one bias the model cannot otherwise measure, and the record holds nothing you wrote.",
       "ifnothing": "Nothing is recorded; the bias stays uncorrected."
      }
     ]
    }
   ]
  },
  {
   "id": "mood",
   "heading": "Carried over: the mood views",
   "steps": [
    {
     "id": "mood-first",
     "tab": "Mood: read first",
     "kind": "Carried over",
     "title": "Ways to look back at your moods: what exists, what the data can say",
     "lead": "Two months is enough to describe you well and too little to prove much.",
     "intro": [
      "Seven ways to look back at yourself through mood after a month or two, sent on the previous page and not yet answered, written out again here in full. Each is a working phone prototype on two months of made-up data: tap through it as you would on your phone. Each has a switch at the top, After 30 days and After 60 days, showing what the view could honestly say at each point.",
      "My recommendation: build four now, none claiming causes and nothing leaving the phone: the two-month calendar, before and after, your notes read back, and a month in review. The drivers map, the rhythm grid and the feelings-flow view later; Claude reading your notes later. Three facts shape every idea:"
     ],
     "cards": [
      {
       "h": "Already in the app",
       "list": [
        "Mood history (behind Settings, Preview, Mood): a 30-day week strip, where your logs sat between pleasant and unpleasant and how much energy, each day's logs, and the feelings logged in the two hours before each habit's entries, as plain counts.",
        "Shipped overnight: a note on each feeling, and a Journal page that lists every note newest first with search, all sealed and kept on the phone. Being built now: the next stage of the model, which adds mood, food, training, weight, urges and check-ins to Insights in both directions, in a separate check for chance so today's Insights cards are not disturbed.",
        "Nothing below replaces those; each idea extends them."
       ]
      },
      {
       "h": "What the data can honestly say",
       "cls": "no",
       "list": [
        "Descriptions are fine from week two: what you felt, when, what you wrote, what else happened that day.",
        "Counts with a base rate are fine at a month (\"16 of your 31 Fear logs came on days with over 5 hours booked, against 27% of all your logs\") if they say how much luck alone could give.",
        "Causes are not. In the model's own simulation (21 grouped measures), a strong link was found 44% of the time by 90 days and 95% by 180; medium links 11% and 52%. At 60 days expect a few leaning links and almost nothing proven.",
        "Unprompted logs usually lean unpleasant (you log when something is going on), so the random prompts are the fair baseline. The prototypes say when this matters."
       ]
      },
      {
       "h": "What leaves the phone",
       "cls": "yes",
       "list": [
        "Nothing, for every idea as recommended. All of it is worked out on the phone from the sealed journal.",
        "Two optional extras would send something, each behind its own switch, off by default: Claude reading your notes for themes (a question on the notes step), and the existing Letter taking your moods (no new question; it already has its switch).",
        "Sleep, heart rate variability and steps come from Apple Health on the phone only; the Mac would show these views without them."
       ]
      },
      {
       "h": "The made-up person in the prototypes",
       "list": [
        "60 days, about 4 feelings a day (three random prompts, some at habit entries, some started by hand), notes on about 4 in 10, plus sleep, calendar, steps, training, coffee, wine, snacking, urges and weigh-ins.",
        "Planted: short nights make a flatter day (strong); a heavy calendar brings afternoon fear (medium); training lifts the next three hours (medium); two or more glasses of wine flatten the next morning (medium); over 10,000 steps helps slightly (too weak to find); a fear log in the afternoon makes wine that evening likelier (medium, the loop back); Sunday evenings lean to dread; coffee has no effect of its own but follows short nights, so it looks guilty until sleep is held still.",
        "The prototypes compute everything live from that data, noise included. The person was picked from many random runs so that the planted links are visible; a typical two months would show fewer of them."
       ]
      }
     ],
     "calls": []
    },
    {
     "id": "mood-calendar",
     "tab": "Mood: two months",
     "kind": "Carried over: idea 1",
     "title": "Two months at a glance",
     "verdict": "Build now",
     "vc": "yes",
     "mine": "The cheapest idea and useful from week two: every day as one mark, with sleep, wine, training or a heavy calendar marked beside it.",
     "intro": [
      "A calendar of the two months. Each day is a ring split by the feelings logged that day, or one colour from unpleasant to pleasant. Tap a day for its logs and notes alongside its sleep, calendar, steps, training, habits and weigh-in. Turn marks on for short nights, wine, training or busy days and the page counts how those days felt against the rest."
     ],
     "protos": [
      {
       "src": "p3-calendar.html",
       "label": "Two months.",
       "cap": "Switch Feelings and Pleasant; turn marks on and off; tap any day."
      }
     ],
     "cards": [
      {
       "h": "What it shows",
       "list": [
        "Runs and clusters that averages hide: an ill spell, a bad week, the days after short nights.",
        "Each marked kind of day against the rest, as a count: \"Under 6 h sleep: 9 days; 85% of their logs unpleasant, against 53% on other days\" (the made-up person at 60 days)."
       ]
      },
      {
       "h": "At 30 and 60 days",
       "list": [
        "30: a month to read by eye and find a day again; the comparisons rest on a handful of days.",
        "60: patterns visible by eye. The comparisons stay counts: a marked day can share other things, like being a weekday."
       ]
      },
      {
       "h": "Needs and cost",
       "list": [
        "Descriptive only; no model. Reads moods, entries, training, weigh-ins, calendar and Health already on the phone.",
        "About 3 days (my estimate). Risk: low; the one trap is reading the marked-day counts as causes, which the copy guards."
       ]
      }
     ],
     "calls": [
      {
       "id": "mood-calendar",
       "q": "Build the two-month calendar?",
       "opts": [
        {
         "label": "Build now",
         "detail": "A Calendar view in the mood history, first in the order."
        },
        {
         "label": "Later",
         "detail": "After the model's next stage ships."
        },
        {
         "label": "Never",
         "detail": "The week strip is enough."
        }
       ],
       "rec": "Build now",
       "why": "It answers \"what was that week like\" immediately, needs no statistics, and is the screen the other ideas link back to when you tap a day.",
       "ifnothing": "No calendar; the mood history keeps its 30-day week strip."
      }
     ]
    },
    {
     "id": "mood-before",
     "tab": "Mood: before and after",
     "kind": "Carried over: idea 2",
     "title": "What comes before each feeling, and what follows each habit",
     "verdict": "Build now",
     "vc": "yes",
     "mine": "The closest honest answer to \"what causes which emotions\" at two months: counts against your own base rate, with a band showing what luck alone would give.",
     "intro": [
      "Two directions on one screen. Before a feeling: pick Fear and see how often a short night, a heavy calendar, wine the night before, training, coffee, an urge, a Sunday evening or the afternoon came before your Fear logs, against how often it came before any feeling. After a habit: pick wine or training and see the feelings in the three hours after, and the next morning, against the same times of day otherwise."
     ],
     "protos": [
      {
       "src": "p1-before-after.html",
       "label": "Before and after.",
       "cap": "Pick a feeling, or switch to After a habit and pick one; try Weekdays and Weekends; open Coffee."
      }
     ],
     "cards": [
      {
       "h": "What it shows",
       "list": [
        "For each thing, \"12 of 23\" against the share among all your logs, and a shaded band where the bar would land by luck. Bars outside it are labelled; the page says how many would be outside by luck alone.",
        "What you said each feeling was about (your own tags), kept apart from what the app found.",
        "A built-in check for confounds: open Coffee and it splits coffee days by the night before, the check that tells a habit from the short night behind it. In this made-up data the gap is small at two months; the drivers map shows the full effect at six."
       ]
      },
      {
       "h": "At 30 and 60 days",
       "list": [
        "30: most feelings have under 20 logs; a feeling under 8 logs shows nothing. Bars outside their band are things to watch.",
        "60: strong, frequent pairs stand clear (here: busy days and Sunday evenings before Fear, short nights before Flat and Sadness, training before Love). One bar is outside its band by luck (an urge before Joy), as the page warns. Weak ones stay inside the band. It never says \"causes\"; grading links is the model's job."
       ]
      },
      {
       "h": "Needs and cost",
       "list": [
        "Descriptive, on the phone. The luck band is a shuffle of your own logs, a few milliseconds.",
        "Extends today's \"before each habit\" counts with base rates, the band, Health and calendar, and the after direction. About a week (estimate).",
        "Risk: medium. People read bars as causes; the copy, the band and the confound note are the guard. Without Health (the Mac) it loses sleep."
       ]
      }
     ],
     "calls": [
      {
       "id": "mood-before",
       "q": "Build before and after?",
       "opts": [
        {
         "label": "Build now",
         "detail": "Replace the history's \"before each habit\" section with this screen."
        },
        {
         "label": "Later",
         "detail": "Wait for the model's findings and show only those."
        },
        {
         "label": "Never",
         "detail": "Plain counts are enough."
        }
       ],
       "rec": "Build now",
       "why": "It is what you asked for, made honest: you see what tends to precede each feeling, with your own base rate and luck shown, months before the model can grade anything.",
       "ifnothing": "The history keeps its plain counts of feelings before each habit, with no base rate and no after view."
      }
     ]
    },
    {
     "id": "mood-notes",
     "tab": "Mood: your notes",
     "kind": "Carried over: idea 3",
     "title": "Your notes, read back by feeling or by cause",
     "verdict": "Build now; Claude later",
     "vc": "yes",
     "mine": "The payoff for writing the notes: read them back by feeling or by what they were about, with the words that set each feeling apart, all on the phone.",
     "intro": [
      "The Journal page that shipped overnight already lists every note newest first, with search. This idea adds the rest: notes grouped by feeling or by their about tag, and above the list, the words you use with that feeling and rarely elsewhere: \"meetings: 5 of 15 Fear notes, 2% elsewhere\". Tap a word to read those notes with it highlighted."
     ],
     "protos": [
      {
       "src": "p5-journal.html",
       "label": "Your notes.",
       "cap": "Pick a feeling or a tag, tap a word, or search."
      }
     ],
     "cards": [
      {
       "h": "At 30 and 60 days",
       "list": [
        "30: about 50 notes; searching and reading back work, and a word or two stands out for the common feelings.",
        "60: over 100 notes; a few words per common feeling stand out. A standing-out word is what you write about, not a cause."
       ]
      },
      {
       "h": "Needs and cost",
       "list": [
        "The note on each feeling (shipped overnight). Word counting on the phone; nothing sent.",
        "About a week (estimated before the Journal page shipped; its list and search now exist, so likely less). Risk: low. Notes are short and repetitive, so word patterns are crude; repeated phrases are merged so \"candles\" and \"cosy\" show once."
       ]
      },
      {
       "h": "Claude reading the notes (separate question)",
       "cls": "no",
       "list": [
        "It would group notes into themes across different wording (a deadline, the deck, a changed brief: one theme) and say which themes came before which feelings, with the phone checking every theme against your own counts.",
        "It means note text leaves the phone, decrypted, on a tap, behind a new switch, off by default, like the note reader and the Letter today. About a week more (estimate)."
       ]
      }
     ],
     "calls": [
      {
       "id": "mood-notes",
       "q": "Build your notes, read back?",
       "opts": [
        {
         "label": "Build now",
         "detail": "Read back by feeling and by tag, search, and words that set each feeling apart, all on the phone."
        },
        {
         "label": "Later",
         "detail": "After the note field has a month of use."
        },
        {
         "label": "Never",
         "detail": "Notes stay on each log only."
        }
       ],
       "rec": "Build now",
       "why": "Writing a note is only worth it if you can read it back by feeling; on-phone word patterns add something no other view has, at no privacy cost.",
       "ifnothing": "Notes are visible only on each day's log, one at a time."
      },
      {
       "id": "mood-notes-claude",
       "q": "Should Claude be able to read your mood notes for themes, behind its own switch?",
       "opts": [
        {
         "label": "Later",
         "detail": "Revisit after the on-phone version has been used for a month or two."
        },
        {
         "label": "Yes, now",
         "detail": "A new switch, off by default; notes in view sent on a tap, daily cap, refused to guests and unverified emails, nothing logged but counts."
        },
        {
         "label": "Never",
         "detail": "Mood notes never leave the phone."
        }
       ],
       "rec": "Later",
       "why": "The on-phone word patterns may be enough, and sending feeling notes is the most sensitive thing the app could send; it should earn its place against what the phone already shows.",
       "ifnothing": "Mood notes never leave the phone."
      }
     ]
    },
    {
     "id": "mood-month",
     "tab": "Mood: month in review",
     "kind": "Carried over: idea 4",
     "title": "A month in review",
     "verdict": "Build now",
     "vc": "yes",
     "mine": "The \"incisive look at ourselves\" after a month, written on the phone from fixed templates: your mix, your best and hardest day, what came before your lows and highs, what the model can say so far.",
     "intro": [
      "One scrolling page per month: how many feelings and notes, the mix against the month before and the biggest change (flagged when small), the best and hardest day with their notes and context, what came before your lower and better moments (only where it beats luck), your most-used tags and last note, and the model's links so far with their grades."
     ],
     "protos": [
      {
       "src": "p6-month.html",
       "label": "Month in review.",
       "cap": "Switch between the first month (30 days) and the second (60 days)."
      }
     ],
     "cards": [
      {
       "h": "At 30 and 60 days",
       "list": [
        "30: a description of the month; its \"what came before\" lines rest on few logs and often show nothing.",
        "60: adds the comparison with the month before and the model's first links, mostly marked early. It says when a change is small enough to be noise."
       ]
      },
      {
       "h": "Needs and cost",
       "list": [
        "Reuses the calendar's and before-and-after's figures and, for its last card, the model's grades. Nothing sent.",
        "About a week (estimate), less after those two. A notification at month end is optional and can wait.",
        "Risk: low. Templated sentences can read flat; Claude's Letter is the richer, opt-in version."
       ]
      },
      {
       "h": "With Claude",
       "list": [
        "Claude's Letter already looks back over 1, 3 or 6 months, off by default and sent only on a tap. With mood on it could include the month's moods. No new switch; a small change to what the Letter sends, which I would bring to you before building."
       ]
      }
     ],
     "calls": [
      {
       "id": "mood-month",
       "q": "Build the month in review?",
       "opts": [
        {
         "label": "Build now",
         "detail": "A page for each finished month in the mood history, after the calendar and before and after."
        },
        {
         "label": "Later",
         "detail": "After two months of your own data, to tune the sentences."
        },
        {
         "label": "Never",
         "detail": "No monthly review."
        }
       ],
       "rec": "Build now",
       "why": "It is the screen you described: after a month, one place that says what the month was like and what stood out, without overclaiming. It costs little once the other two exist.",
       "ifnothing": "No monthly look back; the history shows 30 days."
      }
     ]
    },
    {
     "id": "mood-drivers",
     "tab": "Mood: drivers map",
     "kind": "Carried over: idea 5",
     "title": "A map of your drivers",
     "verdict": "Later: when the model finds links",
     "vc": "part",
     "mine": "The best long-term view, already in the mood plan you approved on 15 December; at 60 days it is honestly mostly \"early\", so it should open when it has something to show.",
     "intro": [
      "Mood in the middle, sleep, calendar, training, wine, coffee, steps and people around it. A line is a link the model found: solid when consistent, dashed when early, thicker when larger, with + or −. Tap a line or a node for the sentence, the timing, the grade, and what was held fixed. At 6 months Coffee shows the confound: flat days without sleep held fixed, nothing with it."
     ],
     "protos": [
      {
       "src": "p7-drivers.html",
       "label": "Drivers map.",
       "cap": "Switch 30 days, 60 days and 6 months; at 6 months tap Coffee, then Sleep."
      }
     ],
     "cards": [
      {
       "h": "At 30, 60 days and 6 months",
       "list": [
        "30: two links lean one way; nothing clears chance.",
        "60: four early, none consistent, which matches the model's simulation.",
        "6 months: three consistent, one early. The weak planted links (steps, people) are still not found, as expected, and neither is the planted loop from a worse afternoon to wine, a medium link this data cannot yet separate from chance."
       ]
      },
      {
       "h": "Needs and cost",
       "list": [
        "The model's next stage (being built) for the grades, and its stage after that for the map itself, which the mood plan you approved on 15 December already includes. The grades in the prototype come from a simple stand-in on made-up data, not the real model.",
        "About a week and a half of screen on top of the model (estimate). The coach sees these links only under its existing \"Share my mood and what drives it\" switch."
       ]
      },
      {
       "h": "Risk",
       "cls": "no",
       "list": [
        "Shown too early, a map of dashed lines invites over-reading. Shown with the grades and the \"what this can say\" line, it teaches what the data can and cannot say."
       ]
      }
     ],
     "calls": [
      {
       "id": "mood-drivers",
       "q": "When should the drivers map be built?",
       "opts": [
        {
         "label": "Build now",
         "detail": "Build the screen now on the next stage's links, showing early links from the start."
        },
        {
         "label": "Later",
         "detail": "With the model's later stage, as planned on 15 December."
        },
        {
         "label": "Never",
         "detail": "Findings stay as Insights cards only."
        }
       ],
       "rec": "Later",
       "why": "Before the model has graded links the map is mostly empty or dashed; building it with the model's stage after next keeps the effort where the data is.",
       "ifnothing": "It is built as already planned on 15 December, with the model's later stage."
      }
     ]
    },
    {
     "id": "mood-rhythm",
     "tab": "Mood: rhythm",
     "kind": "Carried over: idea 6",
     "title": "Your rhythm by time of day and weekday",
     "verdict": "Later",
     "vc": "part",
     "mine": "Cheap and pleasant to look at, but its cells are thin at two months; its two strongest lines fit inside the month in review.",
     "intro": [
      "A grid of weekdays by six times of day, coloured from unpleasant to pleasant (or by energy, or by how many logs), thin cells dashed and blank. Switch to random prompts only for the fair picture, or fold days into weekdays and weekends. Below it, when you log: unprompted logs lean unpleasant, and the page shows by how much."
     ],
     "protos": [
      {
       "src": "p2-rhythm.html",
       "label": "Rhythm.",
       "cap": "Switch Pleasant, Energy and How many; try Asked at random only; tap a cell."
      }
     ],
     "cards": [
      {
       "h": "At 30 and 60 days",
       "list": [
        "30: about four of each weekday; most cells hold two or three logs. Only the time-of-day row and the weekday column are worth reading.",
        "60: about eight of each; averages steady, single cells still jumpy. Weekdays and weekends is the fair view until about three months."
       ]
      },
      {
       "h": "Needs and cost",
       "list": [
        "Descriptive, on the phone. About 3 to 4 days (estimate).",
        "Risk: low, but a 42-cell grid of noise invites stories. The lowest time of day and Sunday evenings can go into the month in review now."
       ]
      }
     ],
     "calls": [
      {
       "id": "mood-rhythm",
       "q": "Build the rhythm grid?",
       "opts": [
        {
         "label": "Build now",
         "detail": "A Rhythm view in the mood history now."
        },
        {
         "label": "Later",
         "detail": "At about three months of your data."
        },
        {
         "label": "Never",
         "detail": "No rhythm grid."
        }
       ],
       "rec": "Later",
       "why": "At two months the grid is mostly noise; its two useful lines (your lowest time of day, and how unprompted logs differ) go into the month in review for free. Worth its own screen at about three months.",
       "ifnothing": "The month in review carries the lowest time of day; no grid."
      }
     ]
    },
    {
     "id": "mood-flow",
     "tab": "Mood: feelings flow",
     "kind": "Carried over: idea 7",
     "title": "How feelings move from one to the next",
     "verdict": "Later",
     "vc": "part",
     "mine": "The most novel view, and the thinnest: 49 squares of transitions from about 170 pairs at two months.",
     "intro": [
      "A grid of what you logged next after each feeling, the same day; for one feeling, where it usually goes against how often anything goes there, how long it typically lasted, and what happened between a feeling and its turn (training, a meal, a habit, nothing logged)."
     ],
     "protos": [
      {
       "src": "p4-flow.html",
       "label": "How feelings move.",
       "cap": "Tap a row of the grid."
      }
     ],
     "cards": [
      {
       "h": "At 30 and 60 days",
       "list": [
        "30: under a hundred pairs over 49 squares; most rows unreadable.",
        "60: the common feelings show where they go and how long they last. \"What happened in between\" is coincidence, not a cure: you may train when you already feel better."
       ]
      },
      {
       "h": "Needs and cost",
       "list": [
        "Descriptive, on the phone. About 4 to 5 days (estimate).",
        "Risk: medium. How long a feeling \"lasts\" depends on when you log, so it can mislead; it needs several months and steady prompts."
       ]
      }
     ],
     "calls": [
      {
       "id": "mood-flow",
       "q": "Build the feelings-flow view?",
       "opts": [
        {
         "label": "Build now",
         "detail": "Build it now as an experiment in the history."
        },
        {
         "label": "Later",
         "detail": "At about six months of your data."
        },
        {
         "label": "Never",
         "detail": "Not worth a screen."
        }
       ],
       "rec": "Later",
       "why": "It needs more pairs than two months give, and its timings depend on when you log; revisit at six months, when the prompts have built up a fair sample.",
       "ifnothing": "Not built."
      }
     ]
    },
    {
     "id": "mood-order",
     "tab": "Mood: the order",
     "kind": "Carried over",
     "title": "The recommended set, and why in that order",
     "verdict": "Four now, in this order",
     "vc": "yes",
     "mine": "Calendar, before and after, notes read back, month in review: each is useful by itself, none claims causes, nothing leaves the phone.",
     "intro": [
      "Mood reached your phone on 15 December, so the first full month ends in mid-January. The order puts something useful in place before each point. No choice on this step; it summarises the four recommended above."
     ],
     "cards": [
      {
       "h": "Build now, in this order",
       "cls": "yes",
       "list": [
        "1. Two months at a glance (about 3 days): useful from week two; every other view links to its day sheet.",
        "2. Before and after (about a week): your question, answered honestly, from about a month.",
        "3. Your notes, read back (about a week, likely less now): the note field and Journal page shipped overnight.",
        "4. Month in review (about a week): ready for the first full month in mid-January.",
        "About three and a half weeks in all (estimate), alongside the model's next stage; all behind the existing Mood preview switch."
       ]
      },
      {
       "h": "Later",
       "list": [
        "Drivers map: with the model's later stage, as planned on 15 December.",
        "Rhythm grid: at about three months of data.",
        "Feelings flow: at about six months.",
        "Claude reading notes: after the on-phone version has been used."
       ]
      },
      {
       "h": "Why not all seven now",
       "list": [
        "Three of them show mostly noise at two months, and a screen of noise teaches you to distrust the good ones. Each waits for the data that makes it honest."
       ]
      }
     ],
     "calls": []
    }
   ]
  }
 ]
};
