# Training feature: evidence base and programme table

Written 2026-12-08 for the person Train is designed around: an adult man who once trained hard (strong upper body and
core, weaker legs), then did no exercise for years, and is now largely sedentary after a suspected viral illness. Every
claim below cites a source fetched while writing this doc. Each reference is tagged
**[full]** (full text read), **[abs]** (abstract read) or **[sec]** (secondary only: a press release, a search
snippet or another paper's summary). Lines marked *Judgement* are design choices, not findings.

## Summary: how the app runs it

1. First run asks where to start: week 1, 3, 5 or 7 of the table, by how active the person already is. (The safety gate and pacing track of §1 were removed by the owner's decision on 2026-12-08.)
2. Weeks 1–4 follow the BMJ return-to-activity phases, ≥ 7 days each: breathing and mobility, easy walks, then 5-min brisk blocks.
3. Walking breaks from day 1: a daily goal of 4–6 two-minute walks, nudged after 30–60 min idle, because lying down all day is the main problem.
4. Weeks 5–8 build an easy base: 3× a week, 30–45 min at 60–70 % HRmax.
5. Intervals from week 7; the Norwegian 4×4 (4 min at 90–95 % HRmax, 3 min at 70 %) by week 10, twice a week from week 11.
6. Home full-body strength 2× a week from week 3, 3× from week 7; legs first: by week 13, 10+ weekly sets for quads and glutes, 9–12 hamstrings, 6–8 calves, upper body 6–9, sets ending 1–3 reps short of failure.
7. Every 4th week from week 8 is lighter: a checkpoint for managing load, not a proven gain.
8. He advances only after a clean week. A bad check-in drops him a week, at most once a week and never below the week he chose.
9. Readiness only ever makes a day easier: low HRV against his 10-day baseline, raised resting HR, < 6 h sleep or alcohol > 0.25 g/kg turns an interval day into an easy one.
10. Nutrition fits one meal a day: protein 104–143 g (1.6–2.2 g/kg), about +10 % energy (gain 0.16–0.33 kg a week), creatine 3–5 g, optional 26–36 g protein after lifting.
11. Pings at one daily time and cue he chooses; walking-break nudges only while he is idle.
12. Progress: Watch VO2max as a trend only (it reads about 6 mL/kg/min low), resting HR, and HR drop in the first minute after the last 4×4 rep.

---

## 1. Safety gate (verbatim-ready)

**Removed from the app by the owner's decision on 2026-12-08:** no screen, doctor step, pause or pacing track. The
plan starts at the week the person picks and moves on by §1.4's advancing rule; a bad check-in (unwell or wiped out
straight after, or drained or worse the next morning) drops a week, at most once in 7 days and never below the chosen
week. §1.1 to §1.4 stay below as the evidence record only.

### 1.1 Why the gate is strict

- **The BMJ guide has a narrow scope.** It covers people who lost fitness after covid-19 but do **not** have an
  enduring post-acute illness. Patients "with ongoing symptoms or who had severe covid-19 or a history suggestive of
  cardiac involvement need further clinical assessment". Exercise resumes only "after at least seven days free of
  symptoms" [Salman 2021, BMJ](https://doi.org/10.1136/bmj.m4721).
- **WHO's strong recommendation:** exertional desaturation and cardiac impairment "should be ruled out and managed
  before consideration of physical exercise training". For post-exertional symptom exacerbation (PESE), WHO recommends
  pacing, and exercise training only "in the absence of PESE"
  [WHO 2023, Clinical management of COVID-19 living guideline](https://www.who.int/teams/health-care-readiness/post-covid-19-condition).
- **World Physiotherapy:**
  - Screen for PESE before recommending physical activity, and keep monitoring.
  - Exclude cardiac impairment.
  - Investigate a fall of ≥3 % in oxygen saturation on exertion.
  - "Graded exercise therapy or fixed activity prescription should not be used" when PESE is present.
  - Symptoms "typically worsen 12 to 48 hours after activity" [World Physiotherapy 2021, Briefing Paper 9](https://world.physio/sites/default/files/2021-07/Briefing-Paper-9-Long-Covid-FINAL-English-202107.pdf).
- **NICE NG206 (ME/CFS), as reported by Kingdon et al.:** GET "should not be offered", and nor should any programme
  using "fixed or quota-based incremental increases" [Kingdon 2022, Healthcare](https://doi.org/10.3390/healthcare10122438).
  NICE's own pages refused automated fetches, so NG206 is cited **only through this secondary source**. NG188 (long
  COVID) was not obtained at all.
- **A largely horizontal day is itself a warning sign.** Lying down most of the day after a suspected infection may
  be habit or deconditioning. It may also be fatigue from an enduring post-COVID illness. Salman's guide does not cover the second
  case, so the gate has to ask which it is.

### 1.2 First-run questions

**Section A: see a doctor first.** Any "yes" ends the gate with "see a doctor first".

| id | Question (as shown) | Source |
|----|---------------------|--------|
| A1 | Since your most recent illness, such as COVID-19, have you had chest pain or chest tightness, at rest or when active? | Salman 2021; World Physio 2021 |
| A2 | Have you had palpitations: a racing, pounding or irregular heartbeat at rest, or out of proportion to what you were doing? | Salman 2021; World Physio 2021 |
| A3 | Have you fainted or nearly fainted, during or after activity or on standing up? | Salman 2021 (syncope, pre-syncope) |
| A4 | Do you get breathless out of proportion to what you are doing? For example, can you **not** walk 500 m on the flat without stopping for breath? | Salman 2021 (500 m criterion, abnormal breathlessness) |
| A5 | Was that illness severe: hospital, oxygen, or a diagnosis of myocarditis, pericarditis or a blood clot? | Salman 2021 (hospitalised → post-COVID services; confirmed myocarditis → 3–6 months' restriction) |
| A6 | Since the illness, have any symptoms lasted or come back: fever, cough, loss of smell, dizziness on standing, brain fog, or tiredness that rest doesn't fix? | Salman 2021 (ongoing symptoms → primary care); World Physio 2021 (autonomic screening) |
| A7 | Why do you spend most of the day lying down? (a) habit or comfort: I could be up and active without paying for it later; (b) I feel too tired, unwell, dizzy, breathless or sore to stay upright. **(b) counts as "yes".** | Judgement, from Salman's scope (ongoing symptoms) |
| A8 | Has a doctor told you that you have a heart condition, or that you should only exercise under supervision? Do you take medicine for blood pressure or heart rhythm? | *Unsourced.* World Physio names PAR-Q+ as a useful screen, but PAR-Q+ itself was not fetched |

**Section B: PEM screen.** These are the DSQ-PEM items, verbatim from
[Cotler 2018, Diagnostics, Appendix A](https://pmc.ncbi.nlm.nih.gov/articles/PMC6165517) **[full]**. World
Physiotherapy recommends this 5-item questionnaire as a possible screen in long COVID.

Instructions:
- "For each symptom below, please circle one number for frequency and one number for severity."
- Frequency: "Throughout the past 6 months, how often have you had this symptom?" 0 = none of the time,
  1 = a little of the time, 2 = about half the time, 3 = most of the time, 4 = all of the time.
- Severity: "Throughout the past 6 months, how much has this symptom bothered you?" 0 = symptom not present, 1 = mild,
  2 = moderate, 3 = severe, 4 = very severe.

| id | Item |
|----|------|
| B1 | Dead, heavy feeling after starting to exercise |
| B2 | Next day soreness or fatigue after non-strenuous, everyday activities |
| B3 | Mentally tired after the slightest effort |
| B4 | Minimum exercise makes you physically tired |
| B5 | Physically drained or sick after mild activity |
| B9 | "If you feel worse after activities, how long does this last?" <1 h / 2–3 h / 4–10 h / 11–13 h / 14–23 h / ≥24 h |

Cotler's scoring rule reads: "A frequency and severity score of 2, 2 on any items 1–5 is indicative of PEM."
- The app reads this as **frequency ≥ 2 and severity ≥ 2**. A literal "exactly 2 and 2" would wave through a 4/4
  answer, so ≥ is the conservative reading. *Judgement.*
- Items 1–5 alone over-call PEM outside the groups they were validated in (ME/CFS, MS, post-polio; no healthy or
  deconditioned controls). In a German general-population sample they flagged 12.8 %; adding the step-2 criteria
  (items 7/8 and worsening lasting ≥ 14 h) cut that to 0.8 %
  ([PMC12443770](https://pmc.ncbi.nlm.nih.gov/articles/PMC12443770/)) **[full]**. World Physio asks for "both screening
  and supplementary questions (questions 1-10) alongside self-report", and for monitoring "in the days following
  increased physical activity"
  ([Briefing Paper 9](https://world.physio/sites/default/files/2021-07/Briefing-Paper-9-Long-Covid-FINAL-English-202107.pdf)).
- So a scored item is followed up (Jack, 2026-12-08):
  - **B9** (item 9, how long feeling worse lasts, with "I don't feel worse" added): 14 h or more paces. Cotler uses
    14 h for ME/CFS, not PEM; using it here is *judgement*.
  - **B10**, when it starts: "the next day or later" paces (the 12–48 h delay World Physio and NICE NG206 describe).
    *Judgement* wording.
  - **B11**: "In the last month, have you walked briskly for 30 minutes or more and felt no worse over the next two
    days?" Anything but yes paces. Observed tolerance is how WHO and World Physio judge PESE; the question is
    *judgement*.
- A missed case is caught by §1.4: worse 12–48 h after a session moves him to pacing.

**Section C: recent symptoms** (Salman's 7-symptom-free-days rule).

| id | Question |
|----|----------|
| C1 | In the last 7 days, have you had fever, new cough, unusual breathlessness, palpitations or loss of smell? |

### 1.3 Decision rule (encode exactly)

```text
if any(A1..A8 == yes):          track = DOCTOR_FIRST
elif any(Bi.freq >= 2 and Bi.sev >= 2 for i in 1..5) and (
        B9 >= 14 h or B10 == next day or later or B11 != yes):
                                 track = PACING          # and advise a GP visit
elif C1 == yes:                  track = WAIT_7_DAYS     # re-ask daily; any yes restarts the 7 days
else:                            track = NORMAL          # starts at week 1, stage 1
```

**DOCTOR_FIRST:**
- Offer only everyday movement at RPE ≤ 11 (Borg 6–20), with no structured training.
- He can re-enter the gate by confirming: "A doctor has assessed me since these symptoms and cleared me to exercise."
  Then he answers Section B and C.

**PACING** (symptom-titrated; WHO 2023, World Physio 2021):
- No fixed weekly increments and no intervals.
- It starts at the walk he says he manages with no worse next day (P1: under 10, 10–20, 20–30, 30–45, 45–60, 60+ min →
  5, 10, 20, 30, 45, 60 min), since World Physio says "Graded exercise therapy or fixed activity prescription should
  not be used". It grows one step (5, 10, 15, 20, 30, 45, 60 min) after a clean week, at most three steps. *Judgement.*
- Daily activity at RPE ≤ 11 (Borg 6–20), stopping before symptoms appear.
- He logs symptoms the next day, and Watch HR is shown so he can see his effort.
- DSQ-PEM is re-screened every 4 weeks.
- Pacing chosen by the answers ends when re-answered questions no longer pace. Pacing chosen by a check-in (worse the
  day after a session) ends only when two re-screens in a row are negative and he confirms a clinician agrees.
  *Judgement.*
- There is deliberately **no HR ceiling**: no number for one was sourced (see Unsourced).

### 1.4 Per-session and next-day check-in

**Asked 1 h after each session:**
1. "Are you back to how you felt before the session?"
2. "During or after it, did you have chest pain, palpitations, fainting or near-fainting, or breathlessness out of
   proportion to the effort?"

**Asked next morning:**
1. "Compared with before yesterday's session, are you more exhausted, foggy, unwell, or sore all over rather than in
   the trained muscles?"
2. "Was your breathing or heart rate unusual yesterday for the effort?"

Rules:
- **STOP and see a doctor:** any yes to the cardiac question (chest pain, palpitations, fainting or near-fainting,
  disproportionate breathlessness). The plan pauses until he is symptom-free and has re-taken the gate (Salman: "stop,
  seek medical advice … restart the process when symptom-free").
- **DROP BACK and repeat for at least 7 days** if any of these happen. "Back" means the previous calendar week's
  prescription (week n − 1); from a lighter week, repeat that lighter week; never below week 1:
  - he is not recovered at 1 h or the next day;
  - he has excessive fatigue or lethargy;
  - his breathlessness or heart rate is abnormal;
  - he "fails to progress as expected" (Salman 2021).
- **Move to PACING and re-screen DSQ-PEM, advising a GP visit,** if either happens:
  - symptoms are worse 12–48 h after a session, out of proportion to it (World Physio 2021);
  - he drops back twice within 21 days. *Judgement.*
- **Not a trigger:** soreness only in the muscles that were trained (normal after strength work). *Judgement.*
- **Advancing** to the next week needs all of the following in the past 7 days (*Judgement*, on Salman's "minimum of
  seven days at each phase … stay at the phase they feel comfortable with"):
  - every check-in clean;
  - at least 80 % of planned sessions done;
  - no readiness downgrade on more than 2 days.

---

## 2. Intensity: HRmax, zones, RPE

- **HRmax = 208 − 0.7 × age** (age is an input). This comes from 351 studies (18,712 subjects), cross-validated in 514
  adults. The paper found it independent of sex and habitual activity, and that 220 − age underestimates HRmax in
  older adults [Tanaka 2001, JACC](https://doi.org/10.1016/s0735-1097(00)01054-8) **[abs]**. *Example: age 30 gives
  HRmax 187.*
- **Correcting the estimate:** if HR above the predicted HRmax is held for at least 10 s in a hard interval, and this
  happens again in a second session within 14 days, the app replaces HRmax with the lower of the two peaks. One
  spurious wrist reading must not raise every target. *Judgement.* The often-quoted ±10 bpm error for Tanaka was seen only in a search snippet.
- **Using resting HR (heart-rate reserve):** target = HRrest + p × (HRmax − HRrest). This is optional and off by
  default. %HRR tracks %VO2 reserve, not %VO2max [Swain 1997, MSSE](https://doi.org/10.1097/00005768-199703000-00018)
  **[abs]**. The engine stores **%HRmax**, because the 4×4 evidence is written in %HRmax. Karvonen's 1957 paper itself
  was not read.
- **Zone labels** (*convention, unsourced*): Z1 50–60, Z2 60–70, Z3 70–80, Z4 80–90, Z5 90–100 % HRmax. Blocks store
  %HRmax directly, and zones are labels only.
- **RPE** is always **Borg 6–20**, as in Salman.
  - Salman's anchors: RPE 6–8 is extremely light; under 11 is light ("hold a full conversation"); 12–14 is moderate
    ("not out of breath and could hold a conversation").
  - Every HR target carries an RPE fallback in case the Watch HR drops out or HRmax is wrong.

## 3. The normal track

### 3.1 Evidence used

- **Breaking up lying and sitting time.** WHO advises everyone to reduce sedentary time, though evidence was
  insufficient to set a threshold [Bull 2020, BJSM](https://doi.org/10.1136/bjsports-2020-102955) **[abs]**.
  - In 19 overweight adults, 2-min walks every 20 min lowered post-meal glucose and insulin compared with sitting
    still [Dunstan 2012, Diabetes Care](https://doi.org/10.2337/dc11-1931) **[abs]**.
  - A 2026 meta-analysis (20 crossover trials) found 2–5 min bouts every ≤ 30 min cut glucose and insulin AUC in people
    with metabolic disorders [Peng 2026, DMSO](https://doi.org/10.2147/dmso.s624200) **[abs]**.
  - *He has none of these conditions, so applying this to him is an extrapolation.*
- **Exercise snacks for fitness.**
  - Stair-climbing snacks (3 flights, 3×/day, 3 days/week for 6 weeks) raised VO2peak in sedentary young adults, though
    the increase was modest [Jenkins 2019, APNM](https://doi.org/10.1139/apnm-2018-0675) **[abs]**.
  - A BJSM 2025 meta-analysis (11 trials, 414 inactive adults; bouts ≤ 5 min, ≥ 2×/day) found improved
    cardiorespiratory fitness with 91 % compliance. Its effect size was not seen
    [BJSM 2025 press release](https://bmjgroup.com/exercise-snacks-may-boost-cardiorespiratory-fitness-of-physically-inactive-adults/) **[sec]**.
- **Phased start.** Salman's phases (each at least 7 days):
  1. RPE 6–8: breathing, stretching and light strengthening.
  2. RPE 6–11: walking and light yoga, increasing "10–15 minutes per day at the same RPE when tolerated".
  3. RPE 12–14: "two 5-minute blocks" of brisk activity with recovery between, adding "an interval per day as tolerated".
  4. More complex movement and bodyweight circuits, "without it feeling hard".

  The paper's Figure 1 was not readable, so nothing is taken from it. **Thin evidence:** Salman says all guidance "is
  based on consensus or expert opinion".
- **Intervals for VO2max.**
  - Helgerud 2007 trained 40 *moderately trained* men (VO2max about 55–60) 3×/week for 8 weeks, matched for total work.
    The 4×4 group did 4 min at **90–95 % HRmax** with 3 min of active recovery at **70 % HRmax**. VO2max rose 7.2 %,
    significantly more than in the 70 % and 85 % HRmax continuous groups, and stroke volume rose about 10 %
    [Helgerud 2007, MSSE](https://doi.org/10.1249/mss.0b013e3180304570) **[abs]**.
  - In healthy adults aged 18–45, both endurance training (+4.9 mL/kg/min) and HIT (+5.5) gave large gains over
    controls. HIT gave more (+3.2) to those with lower baseline fitness
    [Milanović 2015, Sports Med](https://doi.org/10.1007/s40279-015-0365-0) **[abs]**.
  - Interval training in sedentary or recreationally active adults under 45 (6–13 weeks) raised VO2max by 0.51 L/min.
    Longer intervals gave about 0.8–0.9 L/min [Bacon 2013, PLoS One](https://doi.org/10.1371/journal.pone.0073182)
    **[abs]**.
  - *The evidence is not from detrained ex-athletes. The 4×4 is taken from trained men and applied to him late (week 10)
    and conditionally.*
- **The "zone 2" base.** No fetched source shows easy training beats intervals for VO2max (Helgerud shows the
  opposite). The easy base is here for tolerability, volume and a safe on-ramp after Salman's phases, not as the main
  VO2max driver. *Judgement.*
- **Progression rate and deloads.**
  - Not sourced: no "x % per week" rule was fetched. The app progresses by stage only after a clean week (section 1.4).
  - A 1-week break mid-programme did not change hypertrophy and slightly reduced strength
    [Coleman 2024, PeerJ](https://doi.org/10.7717/peerj.16777) **[abs]**.
  - Reduced-volume weeks at weeks 4 and 8 did not hinder gains in untrained men
    [Pancar 2026, Sci Rep](https://doi.org/10.1038/s41598-026-40612-5) **[abs]**.
  - So the lighter weeks here are for **load management and a scheduled checkpoint**, not because they add gains.

### 3.2 Week-by-week table

Key:
- **Snack** = a 2-min easy walk (RPE ≤ 9). The per-day count is a minimum goal. Nudges trigger after 30–60 min idle
  while awake, at most one every 30 min, and keep going after the goal is met. **Stair snack** = climb 3 flights
  briskly (RPE 14–16).
- **Z2** = 60–70 % HRmax (RPE 11–13).
- **4×4** = 10-min warm-up building to 70 % and 5-min cool-down (both *judgement*, not in the Helgerud abstract), with
  4 × (4 min at 90–95 % + 3 min at 70 %) between them.
- **Strength dose** = sets per exercise, legs / upper body, at the target reps in reserve (RIR).
- Each week opens only when the previous week was clean (section 1.4).

| Wk | Stage | Aerobic sessions | Intervals | Strength | Daily movement | Notes |
|----|-------|------------------|-----------|----------|----------------|-------|
| 1 | Salman 1 | 7 × 10 min breathing and mobility, RPE 6–8 | none | none | 4 snacks/day, RPE 6–8 | |
| 2 | Salman 2 | 7 easy walks of 15, 15, 20, 20, 25, 25, 30 min, RPE 6–11 | none | none | 6 snacks/day | |
| 3 | Salman 3 | 2 × 20 min easy walk, RPE ≤ 11 | 4 brisk walks: 2×5, 2×5, 3×5, 3×5 min at RPE 12–14, 3 min easy between | 2 × A/B, 1/1 sets, RIR 4–5, bodyweight | 6 snacks/day | |
| 4 | Salman 4 | 3 × 25 min continuous, RPE 12–14 | none | 2 × A/B, 1/1 sets, RIR 4 | 6 snacks/day | Phase 4 coordination drills in the warm-ups |
| 5 | Base | 3 × Z2 30 min (5 + 20 + 5) | none | 2 × A/B, 2/2 sets, RIR 3 | 6 snacks/day | |
| 6 | Base | 3 × Z2 35 min | none | 2 × A/B, 2/2 sets, RIR 3 | 6 snacks/day | |
| 7 | Build | 2 × Z2 40 min | 1 × 4 × 3 min at 80–88 %, 3 min at 60–70 % | 3 × A/B/C, 3/2 sets, RIR 2–3 | snacks + stair snacks 3/day on 3 days | First hard effort; peak HR may reset HRmax |
| 8 | Lighter | 3 × Z2 30 min | none | 2 × A/B, 2/1 sets, RIR 3–4 | snacks | Checkpoint |
| 9 | Build | 2 × Z2 40 min | 1 × 4×4 at 85–92 % | 3 × A/B/C, 3/2, RIR 2 | snacks + stair snacks | |
| 10 | Build | 2 × Z2 45 min | 1 × 4×4 at 90–95 % | 3 × A/B/C, 3/2, RIR 2 | snacks + stair snacks | Helgerud intensity reached |
| 11 | Build | 1 × Z2 45 min | 2 × 4×4 at 90–95 % | 3 × A/B/C, 3/2, RIR 1–2 | snacks + stair snacks | |
| 12 | Lighter | 2 × Z2 35 min | 1 × 2 × 4 min at 90–95 % | 2 × A/B, 2/1, RIR 3 | snacks | Checkpoint and marker review |
| 13 | Build | 2 × Z2 45, 50 min | 2 × 4×4 | 3 × A/B/C, 3/3 sets, RIR 1–2 | snacks + stair snacks | |
| 14 | Build | 2 × Z2 50, 60 min | 2 × 4×4 | 3 × A/B/C, 4/3, RIR 1–2 | snacks + stair snacks | |
| 15 | Build | 2 × Z2 60 min | 2 × 4×4 | 3 × A/B/C, 4/3, RIR 1–2 | snacks + stair snacks | |
| 16 | Lighter | 2 × Z2 40 min | 1 × 4×4 (marker session) | 2 × A/B, 2/2, RIR 3 | snacks | Marker review |

**Ongoing (week 17 on)** repeats a 4-week cycle: weeks 13–15 as written, then a lighter week 16.
- To progress, he goes faster or steeper at the same %HRmax; the app does not raise the HR targets.
- Strength progresses by the rules in section 4.
- When the lighter week is unpleasant, the app may swap one 4×4 for a second Z2 session. *Judgement.*

### 3.3 Machine-readable plan

Sessions are templates, and weeks list `{template, count}` with per-week overrides; `snacksPerDay` counts `snack_easy`; `strength` runs each listed template once at that dose. Expanding a week
gives exactly `week, sessions: [{kind, minutes, blocks: [{name, minutes | sets/reps, target}]}]`.

```yaml
conventions:
  rpeScale: borg6to20
  hrMax: {formula: "208 - 0.7*age", source: "Tanaka 2001", overrideWithObservedPeak: {minSustainSeconds: 10, confirmWithinDays: 14, use: lowerOfTwoPeaks}}  # judgement
  zonesPctHrMax: {z1: [50, 60], z2: [60, 70], z3: [70, 80], z4: [80, 90], z5: [90, 100]}  # labels only, unsourced
  targetTypes: [hrPctMax, zone, rpe, rir]
  everyHrTargetHasRpeFallback: true
  advanceWeekRequires: {allCheckInsClean: true, minSessionCompletion: 0.8, maxReadinessDowngradeDays: 2}
  dropBack: "go to week n-1; if week n is stage lighter, repeat week n; never below 1; stay >= 7 days"
  overrides:  # per-week keys; after any override the session's minutes are recomputed from its blocks
    minutes: "sets the work block of walk_easy or z2 (z2 work = minutes - 10)"
    minutesBySession: "as minutes, one value per session in order"
    workRepsBySession: "reps of the work block, one value per session"
    workRepsOverride: "reps of the work block for every session"
    workTargetOverride: "replaces the work block's target"
    snackTarget: "replaces snack_easy's target for that week"
    recoveryReps: "always work reps - 1"
    variant: "bodyweight = use the no-kit variant of every strength exercise"
    markerSession: "record HR recovery after the last work rep (section 8)"
  snacksPerDay: "minimum daily count of snack_easy; nudges trigger on 30-60 min idle while awake, at most 1 per 30 min, uncapped"
  strengthDose: "each block takes sets from legSets or upperSets by group (core always 2), and target {type: rir, low: rir[0], high: rir[1]}"

sessionTemplates:
  snack_easy: {kind: snack, minutes: 2, blocks: [{name: easy walk, minutes: 2, target: {type: rpe, low: 6, high: 9}}]}
  snack_stairs: {kind: snack, minutes: 1, blocks: [{name: climb 3 flights briskly, minutes: 1, target: {type: rpe, low: 14, high: 16}}]}
  mobility_10:
    kind: walk
    minutes: 10
    blocks: [{name: breathing and stretching, minutes: 10, target: {type: rpe, low: 6, high: 8}}]
  walk_easy:  # minutes set per week
    kind: walk
    minutes: 20
    blocks: [{name: easy walk, minutes: 20, target: {type: rpe, low: 6, high: 11}}]
  brisk_blocks:  # reps set per session in week 3
    kind: walk
    minutes: 23
    blocks:
      - {name: warm-up walk, minutes: 5, target: {type: rpe, low: 9, high: 11}}
      - {name: brisk walk or stairs, minutes: 5, reps: 2, recoveryMinutes: 3, target: {type: rpe, low: 12, high: 14}}
      - {name: cool-down walk, minutes: 5, target: {type: rpe, low: 6, high: 10}}
  continuous_moderate:
    kind: walk
    minutes: 25
    blocks:
      - {name: warm-up with side-steps and direction changes, minutes: 5, target: {type: rpe, low: 9, high: 11}}
      - {name: continuous brisk walk, minutes: 15, target: {type: rpe, low: 12, high: 14}}
      - {name: cool-down, minutes: 5, target: {type: rpe, low: 6, high: 10}}
  z2:  # minutes set per week; the work block is total minus 10
    kind: zone2
    minutes: 30
    blocks:
      - {name: warm-up, minutes: 5, target: {type: hrPctMax, low: 50, high: 60}, fallback: {type: rpe, low: 9, high: 11}}
      - {name: steady walk, hill walk or jog, minutes: 20, target: {type: hrPctMax, low: 60, high: 70}, fallback: {type: rpe, low: 11, high: 13}}
      - {name: cool-down, minutes: 5, target: {type: hrPctMax, low: 50, high: 60}, fallback: {type: rpe, low: 7, high: 10}}
  intervals_intro:
    kind: intervals
    minutes: 36
    blocks:
      - {name: warm-up building, minutes: 10, target: {type: hrPctMax, low: 60, high: 70}, fallback: {type: rpe, low: 10, high: 12}}
      - {name: work, minutes: 3, reps: 4, target: {type: hrPctMax, low: 80, high: 88}, fallback: {type: rpe, low: 14, high: 16}}
      - {name: active recovery, minutes: 3, reps: 3, target: {type: hrPctMax, low: 60, high: 70}, fallback: {type: rpe, low: 10, high: 12}}
      - {name: cool-down, minutes: 5, target: {type: hrPctMax, low: 50, high: 60}, fallback: {type: rpe, low: 7, high: 10}}
  norwegian_4x4:  # Helgerud 2007; the 85-92 variant is used in week 9
    kind: intervals
    minutes: 40
    blocks:
      - {name: warm-up building to 70%, minutes: 10, target: {type: hrPctMax, low: 60, high: 70}, fallback: {type: rpe, low: 10, high: 12}}
      - {name: work, minutes: 4, reps: 4, target: {type: hrPctMax, low: 90, high: 95}, fallback: {type: rpe, low: 16, high: 18}}
      - {name: active recovery, minutes: 3, reps: 3, target: {type: hrPctMax, low: 70, high: 70}, fallback: {type: rpe, low: 11, high: 13}}
      - {name: cool-down, minutes: 5, target: {type: hrPctMax, low: 50, high: 60}, fallback: {type: rpe, low: 7, high: 10}}
      # the last work rep's end is the HR-recovery marker (section 7)
  strength_A:  # sets and RIR come from the week's strength dose; progression in section 4.3
    kind: strength
    minutes: 40
    blocks:
      - {name: goblet squat, group: legs, kit: [DB, KB], reps: [8, 15]}
      - {name: bulgarian split squat, group: legs, kit: [BW, DB], reps: [8, 12], perSide: true}
      - {name: sliding leg curl, group: legs, kit: [BW], reps: [8, 15]}
      - {name: push-up, group: upper, kit: [BW], reps: [6, 15]}
      - {name: pull-up, group: upper, kit: [BAR], reps: [5, 10]}
      - {name: single-leg calf raise, group: legs, kit: [BW, DB], reps: [10, 25], perSide: true}
      - {name: hollow-body hold, group: core, kit: [BW], seconds: [20, 40]}
  strength_B:
    kind: strength
    minutes: 40
    blocks:
      - {name: romanian deadlift, group: legs, kit: [DB, KB], reps: [8, 12]}
      - {name: reverse lunge, group: legs, kit: [BW, DB], reps: [8, 12], perSide: true}
      - {name: one-arm row, group: upper, kit: [DB], reps: [8, 12], perSide: true}
      - {name: standing overhead press, group: upper, kit: [DB], reps: [6, 12]}
      - {name: single-leg hip thrust, group: legs, kit: [BW, DB], reps: [10, 20], perSide: true}
      - {name: side plank, group: core, kit: [BW], seconds: [20, 45], perSide: true}
  strength_C:
    kind: strength
    minutes: 40
    blocks:
      - {name: kettlebell swing, group: legs, kit: [KB, DB], reps: [12, 20]}
      - {name: step-up, group: legs, kit: [STEP, DB], reps: [8, 12], perSide: true}
      - {name: chin-up, group: upper, kit: [BAR], reps: [5, 10]}
      - {name: pike push-up or dumbbell floor press, group: upper, kit: [BW, DB], reps: [6, 12]}
      - {name: heels-raised goblet squat, group: legs, kit: [DB, KB], reps: [12, 20]}
      - {name: single-leg calf raise, group: legs, kit: [BW, DB], reps: [10, 25], perSide: true}

weeks:
  # strength: the listed templates each run once that week at the given dose
  - {week: 1, stage: salman1, sessions: [{template: mobility_10, count: 7}], snacksPerDay: 4, snackTarget: {type: rpe, low: 6, high: 8}}
  - {week: 2, stage: salman2, sessions: [{template: walk_easy, count: 7, minutesBySession: [15, 15, 20, 20, 25, 25, 30]}], snacksPerDay: 6}
  - week: 3
    stage: salman3
    sessions: [{template: brisk_blocks, count: 4, workRepsBySession: [2, 2, 3, 3]}, {template: walk_easy, count: 2, minutes: 20}]
    strength: {templates: [strength_A, strength_B], legSets: 1, upperSets: 1, rir: [4, 5], variant: bodyweight}
    snacksPerDay: 6
  - week: 4
    stage: salman4
    sessions: [{template: continuous_moderate, count: 3}]
    strength: {templates: [strength_A, strength_B], legSets: 1, upperSets: 1, rir: [4, 4]}
    snacksPerDay: 6
  - {week: 5, stage: base, sessions: [{template: z2, count: 3, minutes: 30}], strength: {templates: [strength_A, strength_B], legSets: 2, upperSets: 2, rir: [3, 3]}, snacksPerDay: 6}
  - {week: 6, stage: base, sessions: [{template: z2, count: 3, minutes: 35}], strength: {templates: [strength_A, strength_B], legSets: 2, upperSets: 2, rir: [3, 3]}, snacksPerDay: 6}
  - week: 7
    stage: build
    sessions: [{template: z2, count: 2, minutes: 40}, {template: intervals_intro, count: 1}]
    strength: {templates: [strength_A, strength_B, strength_C], legSets: 3, upperSets: 2, rir: [2, 3]}
    snacksPerDay: 6
    stairSnacks: {perDay: 3, daysPerWeek: 3}
  - {week: 8, stage: lighter, sessions: [{template: z2, count: 3, minutes: 30}], strength: {templates: [strength_A, strength_B], legSets: 2, upperSets: 1, rir: [3, 4]}, snacksPerDay: 6}
  - week: 9
    stage: build
    sessions: [{template: z2, count: 2, minutes: 40}, {template: norwegian_4x4, count: 1, workTargetOverride: {type: hrPctMax, low: 85, high: 92}}]
    strength: {templates: [strength_A, strength_B, strength_C], legSets: 3, upperSets: 2, rir: [2, 2]}
    snacksPerDay: 6
    stairSnacks: {perDay: 3, daysPerWeek: 3}
  - week: 10
    stage: build
    sessions: [{template: z2, count: 2, minutes: 45}, {template: norwegian_4x4, count: 1}]
    strength: {templates: [strength_A, strength_B, strength_C], legSets: 3, upperSets: 2, rir: [2, 2]}
    snacksPerDay: 6
    stairSnacks: {perDay: 3, daysPerWeek: 3}
  - week: 11
    stage: build
    sessions: [{template: z2, count: 1, minutes: 45}, {template: norwegian_4x4, count: 2}]
    strength: {templates: [strength_A, strength_B, strength_C], legSets: 3, upperSets: 2, rir: [1, 2]}
    snacksPerDay: 6
    stairSnacks: {perDay: 3, daysPerWeek: 3}
  - week: 12
    stage: lighter
    sessions: [{template: z2, count: 2, minutes: 35}, {template: norwegian_4x4, count: 1, workRepsOverride: 2}]
    strength: {templates: [strength_A, strength_B], legSets: 2, upperSets: 1, rir: [3, 3]}
    snacksPerDay: 6
    markerReview: true
  - week: 13
    stage: build
    sessions: [{template: z2, count: 2, minutesBySession: [45, 50]}, {template: norwegian_4x4, count: 2}]
    strength: {templates: [strength_A, strength_B, strength_C], legSets: 3, upperSets: 3, rir: [1, 2]}
    snacksPerDay: 6
    stairSnacks: {perDay: 3, daysPerWeek: 3}
  - week: 14
    stage: build
    sessions: [{template: z2, count: 2, minutesBySession: [50, 60]}, {template: norwegian_4x4, count: 2}]
    strength: {templates: [strength_A, strength_B, strength_C], legSets: 4, upperSets: 3, rir: [1, 2]}
    snacksPerDay: 6
    stairSnacks: {perDay: 3, daysPerWeek: 3}
  - week: 15
    stage: build
    sessions: [{template: z2, count: 2, minutes: 60}, {template: norwegian_4x4, count: 2}]
    strength: {templates: [strength_A, strength_B, strength_C], legSets: 4, upperSets: 3, rir: [1, 2]}
    snacksPerDay: 6
    stairSnacks: {perDay: 3, daysPerWeek: 3}
  - week: 16
    stage: lighter
    sessions: [{template: z2, count: 2, minutes: 40}, {template: norwegian_4x4, count: 1, markerSession: true}]
    strength: {templates: [strength_A, strength_B], legSets: 2, upperSets: 2, rir: [3, 3]}
    snacksPerDay: 6
    markerReview: true

ongoing:
  cycle: [13, 14, 15, 16]  # repeat; progress pace or slope at fixed %HRmax, and strength by section 4
```

---

## 4. Strength and physique

### 4.1 Evidence

- **Volume.**
  - Each extra weekly set added about 0.37 % to the muscle-size gain. The trend across < 5, 5–9 and 10+ sets per muscle
    a week favoured more [Schoenfeld 2017, J Sports Sci](https://doi.org/10.1080/02640414.2016.1210197) **[abs]**.
  - In 67 studies (2,058 participants), hypertrophy rose with volume, with diminishing returns. Counting an indirect set
    as half a set ("fractional") fitted best
    [Pelland 2026, Sports Med](https://doi.org/10.1007/s40279-025-02344-w) **[abs]**. The abstract gives no set numbers,
    so the targets here use Schoenfeld's categories:
    - by week 13, quads and glutes reach **10+ direct sets a week**, hamstrings 9 (12 at 4 sets) and calves 6–8;
    - upper body stays at **6–9**, because it is already his strength.
- **Proximity to failure.**
  - Hypertrophy grows as sets end closer to failure, while strength gains were similar across a wide range of RIR.
    These are exploratory meta-regressions [Robinson 2024, Sports Med](https://doi.org/10.1007/s40279-024-02069-2)
    **[abs]**.
  - Training to momentary failure had no proven advantage over stopping short
    [Refalo 2023, Sports Med](https://doi.org/10.1007/s40279-022-01784-y) **[abs]**.
  - So the plan targets **RIR 1–2** at full dose (the last set of an isolation move may go to RIR 0–1).
- **Load.** With sets to failure, hypertrophy was similar from low to high loads; heavy loads gave more 1RM strength
  [Schoenfeld 2017, JSCR](https://doi.org/10.1519/jsc.0000000000002200) **[abs]**. This is what makes dumbbells and
  bodyweight at home workable, as long as RIR is honest: rep ranges of 6–20 for compound lifts and up to 30 for calves.
- **Frequency.** With volume equated, frequency "does not significantly or meaningfully impact" hypertrophy
  [Schoenfeld 2019, J Sports Sci](https://doi.org/10.1080/02640414.2018.1555906) **[abs]**. Pelland 2026 agrees and
  finds strength rises with frequency. 2–3 full-body sessions is a convenience choice.
- **"Muscle memory" is thin evidence.**
  - Retraining a previously trained leg gave no faster gain than a naïve one. The authors say the design could not
    rigorously test the idea [Psilander 2019, J Appl Physiol](https://doi.org/10.1152/japplphysiol.00917.2018) **[abs]**.
  - DNA-methylation changes persisted after detraining, and gains on reloading were larger
    [Seaborne 2018, Sci Rep](https://doi.org/10.1038/s41598-018-20287-3) **[abs]**.
  - The app must **not** promise faster regain. Psilander's abstract reports strength still elevated after 20 weeks
    off (a lasting motor-learning effect), but whether that carries over years of layoff is *unsourced*.
- **Doing cardio and strength together.**
  - In 43 studies, adding aerobic training did not compromise hypertrophy or maximal strength. Explosive strength was
    blunted, more so in the same session than when sessions were ≥ 3 h apart
    [Schumann 2022, Sports Med](https://doi.org/10.1007/s40279-021-01587-7) **[abs]**.
  - An older meta-analysis found interference rising with running (not cycling) and with the frequency and duration of
    endurance work [Wilson 2012, JSCR](https://doi.org/10.1519/jsc.0b013e31823a3e2d) **[abs]**.
  - **Scheduling rule:**
    - Put strength and 4×4 on different days where possible.
    - If they share a day, separate them by at least 3 h.
    - If they must be in one session, lift first. *Judgement; no fetched source tested exercise order.*
    - Never schedule a 4×4 the day after leg-heavy session A or C if the next-day check-in shows leg soreness above
      "mild". *Judgement.*

### 4.2 Home sessions

**Equipment:** BW = bodyweight, BAR = pull-up bar, DB = adjustable dumbbells, KB = kettlebell, STEP = a sturdy
knee-height step or bench. Each session takes 35–45 min with 2 min rest on compound lifts and 1 min on the rest.

| Session | Exercise | Group | Kit | Reps |
|---------|----------|-------|-----|------|
| A | Goblet squat (no kit: tempo bodyweight squat) | legs (quads, glutes) | DB or KB | 8–15 |
| A | Bulgarian split squat | legs | BW → DB | 8–12 per leg |
| A | Sliding leg curl (towel or socks on a hard floor) | legs (hamstrings) | BW | 8–15 |
| A | Push-up (feet raised, then deficit or weighted vest) | upper (chest, triceps) | BW | 6–15 |
| A | Pull-up | upper (back, biceps) | BAR | 5–10 (add DB between feet past 10) |
| A | Single-leg calf raise | legs (calves) | BW → DB | 10–25 |
| A | Hollow-body hold | core | BW | 20–40 s |
| B | Romanian deadlift | legs (hamstrings, glutes) | DB or KB | 8–12 |
| B | Reverse lunge | legs | BW → DB | 8–12 per leg |
| B | One-arm row | upper (back) | DB | 8–12 per side |
| B | Standing overhead press | upper (shoulders) | DB | 6–12 |
| B | Single-leg hip thrust (shoulders on sofa) | legs (glutes) | BW → DB | 10–20 per leg |
| B | Side plank | core | BW | 20–45 s per side |
| C | Kettlebell swing | legs (posterior chain) | KB (DB at a pinch) | 12–20 |
| C | Step-up | legs (quads, glutes) | STEP + DB | 8–12 per leg |
| C | Chin-up | upper (back, biceps) | BAR | 5–10 |
| C | Pike push-up, or floor press with dumbbells | upper (shoulders, chest) | BW / DB | 6–12 |
| C | Heels-raised goblet squat | legs (quads) | DB or KB, plate or book under heels | 12–20 |
| C | Single-leg calf raise | legs | BW → DB | 10–25 |

- **Doses:** "legSets" applies to every legs row and "upperSets" to every upper row (doses in section 3.3). Core work
  is always 2 sets.
- **Weekly volume at 3 leg sets** (weeks 9–13), direct sets: quads about 15 (five squat or lunge patterns), glutes 10+,
  hamstrings 9 (Romanian deadlift, sliding leg curl, swing), calves 6. At 4 leg sets (weeks 14–15) hamstrings reach
  12 and calves 8. Upper body: 4–6 per muscle at 2 sets, 6–9 at 3.
- **Without dumbbells or kettlebell:** use the bodyweight variants with slower lowering and more reps, still to the
  target RIR. Drop the kettlebell swing for single-leg Romanian deadlifts holding nothing.
- **How-to steps** (the session player's numbered setup, movement, form and breathing lines for each exercise, and the
  pace and talk-test lines for cardio steps, in `lib/train/programme.dart`) are standard coaching guidance: *judgement*,
  not a sourced rule. They change no dose.

### 4.3 Progression (double progression; *Judgement*, built on the RIR evidence above)

1. Each exercise has a rep range. Start at a load or variation he can do at the **bottom** of the range at the week's
   RIR.
2. When every set reaches the **top** of the range at or above the target RIR, add load (the smallest DB step) or move
   to a harder variation next session, and go back to the bottom of the range.
3. If reps drop by more than 2 across sessions at the same load, hold for a week. If they drop again, cut one set for
   that exercise for a week.
4. Sets rise only on the calendar in section 3.3, and only if the week was clean.
5. He logs reps and RIR for each set; the app works out the next session's load.

---

## 5. Readiness: what the Watch's morning data can change

### 5.1 Evidence

- **HRV-guided training.**
  - 26 moderately fit men trained for 4 weeks. On a "significant decrease" in morning HRV (below the 10-day mean − SD, or
    falling for 2 days) they did low intensity or rest; otherwise high intensity. VO2peak rose in the HRV group (56→60)
    and not in the fixed-plan group, but the difference between groups was not significant
    [Kiviniemi 2007, EJAP](https://doi.org/10.1007/s00421-007-0552-2) **[abs]**.
  - Similar results in well-trained cyclists [Javaloyes 2019, IJSPP](https://doi.org/10.1123/ijspp.2018-0122) **[abs]**.
  - A meta-analysis found HRV-guided training at best "a small margin" better for fitness, with "less likelihood of
    negative responses" [Manresa-Rocamora 2021, IJERPH](https://doi.org/10.3390/ijerph181910299) **[abs]**.
  - Averaging HRV over a week appeared better than single days for monitoring, from a 2-athlete case comparison
    [Plews 2012, EJAP](https://doi.org/10.1007/s00421-012-2354-4) **[sec]**. A review recommends "appropriate averaging
    techniques" [Plews 2013, Sports Med](https://doi.org/10.1007/s40279-013-0071-8) **[abs]**.
  - Interpret changes against measurement error and the smallest meaningful change
    [Buchheit 2014, Front Physiol](https://doi.org/10.3389/fphys.2014.00073) **[abs]**.
- **The Watch is a noisy instrument.**
  - The Watch stores SDNN. In 5-min supine morning readings with the Breathe app, Series 9 and Ultra 2 read SDNN 8 ms
    low against a chest strap, with a 29 % MAPE and limits of agreement from −54 to +37 ms. Resting HR was close
    (MAE 3.7 bpm) [O'Grady 2024, Sensors](https://doi.org/10.3390/s24196220) **[full]**.
  - Kiviniemi used high-frequency power from controlled recordings, not Watch SDNN. **Applying the rule to Apple's
    passive SDNN is an extrapolation.**
- **Alcohol.** In 4,098 employees, alcohol dose-dependently raised sympathetic and lowered parasympathetic activity in
  the first 3 h of sleep, even at ≤ 0.25 g/kg. Regular activity did not protect
  [Pietilä 2018, JMIR Ment Health](https://doi.org/10.2196/mental.9519) **[abs]**. This measured sleep physiology, not
  next-day training.
- **Short sleep.** Sleep loss (≤ 6 h) cut exercise performance by about 7.6 % on average, worst after deprivation or
  waking early, at about 0.4 % per extra hour awake [Craven 2022, Sports Med](https://doi.org/10.1007/s40279-022-01706-y)
  **[abs]**.
- **Caffeine:** no source fetched, so no caffeine rule.

### 5.2 Rule (downgrade only; *Judgement* built on Kiviniemi's thresholds)

Inputs:
- `lnSDNN`: the mean of the night's or morning's SDNN samples, log-transformed.
- `rhr`: Watch resting HR.
- `sleepHours`.
- `alcoholGramsLastEvening`: grams of alcohol logged between 12:00 the previous day and bedtime.

The app needs at least 10 valid baseline days before any HRV term applies.

```text
ref_hrv   = mean(lnSDNN, previous 10 valid days) - sd(lnSDNN, same days)     # Kiviniemi 2007
hrv_low   = today.lnSDNN < ref_hrv  or  (lnSDNN fell on each of the last 2 days)
rhr_high  = today.rhr > mean(rhr, previous 10 days) + sd(rhr, same days)  and  today.rhr - mean >= 5 bpm   # unsourced threshold
sleep_low = sleepHours < 6                                                      # Craven 2022
alc_mod   = alcoholGramsLastEvening > 0.25 * bodyKg     # (Pietilä 2018 bands)
alc_high  = alcoholGramsLastEvening > 0.75 * bodyKg     #

flags = hrv_low + rhr_high + sleep_low + alc_mod
if alc_high or flags >= 2:   intervals -> rest or 20-min Z2; strength -> RIR +2 and one set fewer; snacks unchanged
elif flags == 1:             intervals -> Z2 of the same length; strength unchanged
else:                        as planned
never: upgrade a session, or move a missed 4x4 onto the next day if that makes two hard days in a row
```

- A downgraded day doesn't count against advancing unless it happens on more than 2 days in a week (section 3.3).
- The app shows the reason ("HRV below your 10-day range"), never only a score.

---

## 6. Nutrition with one meal a day

### 6.1 Evidence

- **Protein.**
  - In 49 RCTs, protein supplementation increased resistance-training gains, which plateaued at **1.62 g/kg/day
    (95 % CI 1.03–2.20)**. The authors suggest "~2.2 g protein/kg/d for those seeking to maximise" gains
    [Morton 2018, BJSM](https://doi.org/10.1136/bjsports-2017-097608) **[full]**.
  - For him that is **104 g a day as a floor and 143 g as a ceiling**.
- **One meal against spreading protein out** (the evidence points both ways).
  - **For one large meal:**
    - 100 g of milk protein after whole-body resistance exercise gave a larger and longer (> 12 h) anabolic response
      than 25 g, with little extra oxidation [Trommelen 2023, Cell Rep Med](https://doi.org/10.1016/j.xcrm.2023.101324)
      **[full]**.
    - Limits: an acute study of 36 recreationally active young men, protein taken as a single drink.
    - A commentary warns the result does not dismiss meal distribution, and may not hold in trained women
      [Witard & Mettler 2024, IJSNEM](https://doi.org/10.1123/ijsnem.2024-0041) **[abs]**.
  - **For spreading it out:**
    - Over 12 h after exercise, 4 × 20 g of whey beat 2 × 40 g or 8 × 10 g for myofibrillar protein synthesis
      [Areta 2013, J Physiol](https://doi.org/10.1113/jphysiol.2012.244897) **[abs]**.
    - One review recommends 0.4 g/kg per meal over at least 4 meals
      [Schoenfeld & Aragon 2018, JISSN](https://doi.org/10.1186/s12970-018-0215-1) **[abs]**.
    - 40 g of whey after whole-body training beat 20 g [Macnaughton 2016, Physiol Rep](https://doi.org/10.14814/phy2.12893)
      **[abs]**.
  - **Long-term studies of eating windows:**
    - Eating within 4 h on 4 days a week, while training, did not hurt muscle or strength gains, though lean mass rose
      more in the normal-diet group (+2.3 kg, d = 0.25) [Tinsley 2017, EJSS](https://doi.org/10.1080/17461391.2016.1223173)
      **[abs]**.
    - 16/8 eating kept fat-free mass in trained men, but they were eating to maintenance
      [Moro 2016, J Transl Med](https://doi.org/10.1186/s12967-016-1044-0) **[abs]**.
  - **No fetched trial tested strict one-meal-a-day eating during a muscle-gain phase.** Evidence is thin.
- **Energy surplus.**
  - For novice and intermediate lifters, about 10–20 % above maintenance and a gain of 0.25–0.5 % of bodyweight a week;
    advanced lifters should be more conservative [Iraki 2019, Sports](https://doi.org/10.3390/sports7070154) **[abs]**.
  - He is detrained but experienced, so the plan takes the low end: **about +10 %** and **0.16–0.33 kg a week**.
  - The brief's "+5–10 %" was not found in any fetched source.
  - Iraki also gives 0.40–0.55 g/kg of protein per meal, including within 1–2 h either side of training, and fat at
    0.5–1.5 g/kg/day.
- **Creatine.** Monohydrate improves high-intensity performance and training adaptations, and is safe in healthy
  people over long-term use [Kreider 2017, JISSN](https://doi.org/10.1186/s12970-017-0173-z) **[abs]**. Iraki gives
  **3–5 g/day**.
- **Fasted training.** Eating beforehand improved *prolonged* aerobic performance but not shorter efforts
  [Aird 2018, SJMSS](https://doi.org/10.1111/sms.13054) **[abs]**. So fasted 4×4, strength and Z2 sessions under 60 min
  are fine. Z2 sessions of 60 min or more do better after eating. *Applying a 60-min cut-off is judgement.*

### 6.2 What the app suggests

- **The meal:** at least 104 g of protein (aim for 120–140 g) from two or more sources, such as meat or fish plus eggs
  plus dairy (skyr, Greek yoghurt or milk). The app adds it up from labels or his food log.
  - *Gram values for specific foods were not sourced, so the app must use label data, not built-in numbers.*
  - Fat and carbohydrate fill the surplus, with fat at 33–98 g a day (Iraki's 0.5–1.5 g/kg).
- **Optional second feed (opt-in, for someone used to one meal a day):**
  - On strength days, 26–36 g of protein (0.4–0.55 g/kg; e.g. whey) within 2 h after training (Iraki; Macnaughton).
  - The app frames it as "probably helps a little, not essential", because Trommelen and Areta point opposite ways.
- **Creatine:** 3–5 g a day, taken with the meal.
- **Weekly weight check** (same conditions, 7-day average):
  - under 0.16 kg/week for 3 weeks: suggest about +150 kcal;
  - over 0.33 kg/week: suggest about −150 kcal.
  - The step size is *judgement*.

---

## 7. When to ping (keep short)

- **Habit formation.**
  - In 96 adults repeating a daily behaviour tied to a cue, automaticity peaked after an average of 66 days (range
    18–254). Missing one day did not derail it
    [Lally 2010, Eur J Soc Psychol](https://doi.org/10.1002/ejsp.674) **[sec: UCL and BPS summaries via search]**.
  - New gym members needed at least 4 sessions a week for 6 weeks to form an exercise habit. Consistency predicted
    habit formation [Kaushal & Rhodes 2015, J Behav Med](https://doi.org/10.1007/s10865-015-9640-7) **[abs]**.
  - Planning in "if-then" form (implementation intentions) had a d = 0.65 effect on reaching goals across 94 studies
    [Gollwitzer & Sheeran 2006, Adv Exp Soc Psychol](https://kops.uni-konstanz.de/entities/publication/2e749bfb-8533-437c-8203-7e788c910c5f)
    **[sec]**.
  - Training at a consistent time, especially mornings, is a **hypothesis** for better adherence, not a finding
    [Schumacher 2020, ESSR](https://doi.org/10.1249/jes.0000000000000226) **[abs]**.
- **Rule:**
  - On first run he picks one daily time and an anchor ("When I [cue], I will [session]").
  - The app pings once at that time every day, including rest days, which get a walking-break goal.
  - The time doesn't drift, and a missed day doesn't change the plan.
  - Walking-break nudges: after 30–60 min (his choice) with no steps while he is awake, at most one every 30 min,
    and still sent after the day's snack goal is met (Dunstan; Peng).
  - None while he is asleep, during a calendar event, or during a workout.

---

## 8. Measuring progress with what the Watch already records

- **Cardio Fitness (VO2max).**
  - Estimated only from Outdoor Walk, Outdoor Run or Hiking workouts. Range 14–65 mL/kg/min; HR-limiting medicines can
    cause an overestimate [Apple Support](https://support.apple.com/en-us/108790) **[full]**.
  - Validation studies:
    - 28 adults: the Watch read 6.07 mL/kg/min low, limits of agreement −6 to +18, MAPE 13.3 %. Only one estimate per
      person, so tracking over time was not tested [Lambe 2025, PLoS One](https://doi.org/10.1371/journal.pone.0323741)
      **[full]**.
    - Series 10: −6.25 mL/kg/min, MAPE 13.2 %, poor agreement for individuals, and longitudinal reliability unknown
      [Lambe 2026, Mayo Clin Proc Digit Health](https://doi.org/10.1016/j.mcpdig.2026.100357) **[abs]**.
  - **The app's use:**
    - Show the trend (4-week median), never one reading, and never a fitness label from it.
    - Ask for one outdoor Z2 walk a week as the "measurement" workout.
- **Resting HR:** trend as a 7-day mean; Watch MAE 3.7 bpm (O'Grady 2024).
- **HR recovery.**
  - In 2,428 clinical exercise-test patients, a drop of ≤ 12 bpm in the first minute after peak predicted death
    [Cole 1999, NEJM](https://doi.org/10.1056/nejm199910283411804) **[abs]**.
  - The app measures HR at the end of the last 4×4 work rep minus HR 60 s later, and trends it. It must **not** show
    Cole's threshold as a diagnosis: Cole's was a symptom-limited clinical test with a defined protocol.
- **How much VO2max should change.**
  - Helgerud: +7.2 % in 8 weeks in already-fit men.
  - Milanović: +4.9 (endurance) and +5.5 (HIT) mL/kg/min against controls, plus about 3.2 more for lower baseline
    fitness.
  - Bacon: +0.51 L/min over 6–13 weeks.
  - In cardiometabolic patients, HIIT beat moderate continuous training by 3.03 mL/kg/min (9.1 %)
    [Weston 2014, BJSM](https://doi.org/10.1136/bjsports-2013-092576) **[abs]**. Those patients are not like him.
  - **Inference, not a finding:** an improvement of roughly 5–9 mL/kg/min over 12–16 weeks is plausible from his low
    starting point. A detrained ex-athlete may do better, but no fetched source covers that group. The Watch's error
    (MAE about 7) is as large as the expected change, so the trend needs several weeks of data.

---

## 9. Could not source (left out, or labelled as judgement above)

- **NICE NG206 verbatim and NICE NG188:** nice.org.uk refused automated fetches. NG206 is cited only through Kingdon
  2022 and World Physiotherapy.
- **Salman's Figure 1:** a fifth phase or other figure content may exist, but only phases 1–4 from the text are used.
- **Karvonen's original paper:** no abstract was available, so the heart-rate-reserve method is cited to Swain 1997.
- **Tanaka's ±10 bpm error:** seen only in a search snippet.
- **"Zone 2 = 60–70 % HRmax" and the zone map:** a convention, with no source showing easy training is superior for
  VO2max.
- **Weekly progression rate (a "10 % rule"),** and any benefit from deloads (the fetched trials show none for
  hypertrophy).
- **Faster regain from muscle memory in humans:** mixed or indirect evidence only.
- **A "+5–10 %" surplus:** the fetched source gives 10–20 % for novices and intermediates.
- **Caffeine and HRV or next-day training:** no source.
- **Apple Watch's passive overnight SDNN against ECG:** no source; validity is known only for 5-min Breathe readings.
- **Fasted-training cut-off at 60 min.**
- **The resting-HR "+5 bpm" threshold,** a pacing HR ceiling, PAR-Q+ item wording, and protein content of foods.
- **Effect size of the BJSM 2025 exercise-snack meta-analysis** (press release only).
- **Lally 2010 and Gollwitzer & Sheeran 2006:** secondary summaries only.
- **Time of day for best training performance:** not searched (out of scope given the time box).
- **Exercise order in concurrent training,** the 4×4 warm-up and cool-down lengths, and whether strength regain after
  years off is faster.

## References

- Aird TP, Davies RW, Carson BP. 2018. Scand J Med Sci Sports. https://doi.org/10.1111/sms.13054 [abs]
- Apple. About Cardio Fitness levels. https://support.apple.com/en-us/108790 [full]
- Areta JL et al. 2013. J Physiol. https://doi.org/10.1113/jphysiol.2012.244897 [abs]
- Bacon AP, Carter RE, Ogle EA, Joyner MJ. 2013. PLoS One. https://doi.org/10.1371/journal.pone.0073182 [abs]
- BMJ Group press release on exercise-snacks meta-analysis (BJSM 2025, doi 10.1136/bjsports-2025-110027). https://bmjgroup.com/exercise-snacks-may-boost-cardiorespiratory-fitness-of-physically-inactive-adults/ [sec]
- Buchheit M. 2014. Front Physiol. https://doi.org/10.3389/fphys.2014.00073 [abs]
- Bull FC et al. 2020. WHO 2020 guidelines on physical activity and sedentary behaviour. Br J Sports Med. https://doi.org/10.1136/bjsports-2020-102955 [abs]
- Cole CR et al. 1999. N Engl J Med. https://doi.org/10.1056/nejm199910283411804 [abs]
- Coleman M et al. 2024. PeerJ. https://doi.org/10.7717/peerj.16777 [abs]
- Cotler J, Holtzman C, Dudun C, Jason LA. 2018. A brief questionnaire to assess post-exertional malaise. Diagnostics. https://pmc.ncbi.nlm.nih.gov/articles/PMC6165517 [full]
- Craven J et al. 2022. Sports Med. https://doi.org/10.1007/s40279-022-01706-y [abs]
- Dunstan DW et al. 2012. Diabetes Care. https://doi.org/10.2337/dc11-1931 [abs]
- Gollwitzer PM, Sheeran P. 2006. Adv Exp Soc Psychol 38:69–119. https://kops.uni-konstanz.de/entities/publication/2e749bfb-8533-437c-8203-7e788c910c5f [sec]
- Helgerud J et al. 2007. Med Sci Sports Exerc. https://doi.org/10.1249/mss.0b013e3180304570 [abs]
- Iraki J, Fitschen P, Espinar S, Helms E. 2019. Sports. https://doi.org/10.3390/sports7070154 [abs]
- Javaloyes A et al. 2019. Int J Sports Physiol Perform. https://doi.org/10.1123/ijspp.2018-0122 [abs]
- Jenkins EM et al. 2019. Appl Physiol Nutr Metab. https://doi.org/10.1139/apnm-2018-0675 [abs]
- Kaushal N, Rhodes RE. 2015. J Behav Med. https://doi.org/10.1007/s10865-015-9640-7 [abs]
- Kingdon C, Lowe A, Shepherd C, Nacul L. 2022. Healthcare (Basel). https://doi.org/10.3390/healthcare10122438 [full; secondary for NICE NG206]
- Kiviniemi AM et al. 2007. Eur J Appl Physiol. https://doi.org/10.1007/s00421-007-0552-2 [abs]
- Kreider RB et al. 2017. J Int Soc Sports Nutr. https://doi.org/10.1186/s12970-017-0173-z [abs]
- Lally P, van Jaarsveld C, Potts H, Wardle J. 2010. Eur J Soc Psychol. https://doi.org/10.1002/ejsp.674 [sec]
- Lambe R, O'Grady B, Baldwin M, Doherty C. 2025. PLoS One. https://doi.org/10.1371/journal.pone.0323741 [full]
- Lambe R et al. 2026. Mayo Clin Proc Digit Health. https://doi.org/10.1016/j.mcpdig.2026.100357 [abs]
- Macnaughton LS et al. 2016. Physiol Rep. https://doi.org/10.14814/phy2.12893 [abs]
- Manresa-Rocamora A et al. 2021. Int J Environ Res Public Health. https://doi.org/10.3390/ijerph181910299 [abs]
- Milanović Z, Sporiš G, Weston M. 2015. Sports Med. https://doi.org/10.1007/s40279-015-0365-0 [abs]
- Moro T et al. 2016. J Transl Med. https://doi.org/10.1186/s12967-016-1044-0 [abs]
- Morton RW et al. 2018. Br J Sports Med. https://doi.org/10.1136/bjsports-2017-097608 [full]
- O'Grady B, Lambe R, Baldwin M, Acheson T, Doherty C. 2024. Sensors. https://doi.org/10.3390/s24196220 [full]
- Pancar Z et al. 2026. Sci Rep. https://doi.org/10.1038/s41598-026-40612-5 [abs]
- Pelland JC, Remmert JF, Robinson ZP, Hinson SR, Zourdos MC. 2026. Sports Med. https://doi.org/10.1007/s40279-025-02344-w [abs]
- Peng Y et al. 2026. Diabetes Metab Syndr Obes. https://doi.org/10.2147/dmso.s624200 [abs]
- Pietilä J et al. 2018. JMIR Ment Health. https://doi.org/10.2196/mental.9519 [abs]
- Plews DJ et al. 2012. Eur J Appl Physiol. https://doi.org/10.1007/s00421-012-2354-4 [sec]
- Plews DJ, Laursen PB, Stanley J, Kilding AE, Buchheit M. 2013. Sports Med. https://doi.org/10.1007/s40279-013-0071-8 [abs]
- Psilander N et al. 2019. J Appl Physiol. https://doi.org/10.1152/japplphysiol.00917.2018 [abs]
- Refalo MC et al. 2023. Sports Med. https://doi.org/10.1007/s40279-022-01784-y [abs]
- Robinson ZP et al. 2024. Sports Med. https://doi.org/10.1007/s40279-024-02069-2 [abs]
- Salman D et al. 2021. Returning to physical activity after covid-19. BMJ 372:m4721. https://doi.org/10.1136/bmj.m4721 [full, read from a copy of the BMJ PDF]
- Schoenfeld BJ, Aragon AA. 2018. J Int Soc Sports Nutr. https://doi.org/10.1186/s12970-018-0215-1 [abs]
- Schoenfeld BJ, Grgic J, Krieger J. 2019. J Sports Sci. https://doi.org/10.1080/02640414.2018.1555906 [abs]
- Schoenfeld BJ, Grgic J, Ogborn D, Krieger JW. 2017. J Strength Cond Res. https://doi.org/10.1519/jsc.0000000000002200 [abs]
- Schoenfeld BJ, Ogborn D, Krieger JW. 2017. J Sports Sci. https://doi.org/10.1080/02640414.2016.1210197 [abs]
- Schumacher LM et al. 2020. Exerc Sport Sci Rev. https://doi.org/10.1249/jes.0000000000000226 [abs]
- Schumann M et al. 2022. Sports Med. https://doi.org/10.1007/s40279-021-01587-7 [abs]
- Seaborne RA et al. 2018. Sci Rep. https://doi.org/10.1038/s41598-018-20287-3 [abs]
- Swain DP, Leutholtz BC. 1997. Med Sci Sports Exerc. https://doi.org/10.1097/00005768-199703000-00018 [abs]
- Tanaka H, Monahan KD, Seals DR. 2001. J Am Coll Cardiol. https://doi.org/10.1016/s0735-1097(00)01054-8 [abs]
- Tinsley GM et al. 2017. Eur J Sport Sci. https://doi.org/10.1080/17461391.2016.1223173 [abs]
- Trommelen J et al. 2023. Cell Rep Med. https://doi.org/10.1016/j.xcrm.2023.101324 [full]
- Weston KS, Wisløff U, Coombes JS. 2014. Br J Sports Med. https://doi.org/10.1136/bjsports-2013-092576 [abs]
- Wilson JM et al. 2012. J Strength Cond Res. https://doi.org/10.1519/jsc.0b013e31823a3e2d [abs]
- Witard OC, Mettler S. 2024. Int J Sport Nutr Exerc Metab. https://doi.org/10.1123/ijsnem.2024-0041 [abs]
- World Physiotherapy. 2021. Briefing Paper 9: Safe rehabilitation approaches for people living with Long COVID. https://world.physio/sites/default/files/2021-07/Briefing-Paper-9-Long-Covid-FINAL-English-202107.pdf [full]
- WHO. Post COVID-19 condition (summary of Clinical management of COVID-19 living guideline, 18 Aug 2023). https://www.who.int/teams/health-care-readiness/post-covid-19-condition [full page; guideline itself not read]
