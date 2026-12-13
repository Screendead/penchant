# Diet coaching: evidence for breastfeeding, protein and explaining a recommendation (December 2026)

*A citation check (2026-12-13) corrected parts of §2–§5; the corrected text, as the app and the coach use it, is in
`docs/fitness/evidence.md` §6.1 items 10, 15a–15b and 26–32 and §6.3. Where the two differ, that file holds.*

Why this exists: a breastfeeding user told the coach she was breastfeeding. The coach suggested creatine, and set a
protein target of 100–120 g a day with no reason she could see, so she judged it did not apply to her. This brief is the
evidence the coach prompt (`functions/coach/core.md`, `functions/coach/guides/food.md`), `functions/coach_evidence.md`
§6 and §12, and `lib/train/nutrition.dart` are to be rewritten on. It is evidence and rules, not code.

How to read it. Each claim names its source as (Author Year); the References at the end give the full citation and
what was read. Tags, as in `docs/fitness/evidence.md`: **[full]** full text read, **[abs]** abstract read, **[rec]**
the database record's summary read (for LactMed: its "Summary of Use during Lactation", read from the Europe PMC REST
API's copy of the NCBI Bookshelf record, because ncbi.nlm.nih.gov refused automated reading), **[full summary]** a full text read through a fetch tool's summary, figures in images not seen, **[sec]** a search snippet, press
release or another paper's account only, **[carried]** cited from `evidence.md`, read in an earlier session and not
re-opened for this brief. *Judgement* marks a design choice, not a finding. Strength is given as: RCT, meta-analysis,
observational, expert position, official reference value, or no human data.

"No human data" is not the same as "shown to be safe". Where LactMed says a substance has never been measured in milk,
the brief treats it as unknown and the coach does not suggest it.

---

## 1. Creatine while breastfeeding

**What the evidence says**

1. **LactMed** (NIH's Drugs and Lactation Database), record "Creatine", Europe PMC record date 2025-07-15 **[rec]**: creatine is
   a normal part of breast milk and supplies about 9 % of a baby's daily need. Milk levels have **never been measured
   after a mother takes creatine**. It is converted to creatinine in mother and baby, and can raise the baby's serum
   creatinine, which may distort a reading of the baby's kidney function. Some authors speculate that supplementing
   nursing mothers might prevent creatine deficiency syndromes, but no study has tested this. LactMed's conclusion:
   until there are more data it is probably best to avoid creatine while breastfeeding (it adds "unless prescribed").
   Strength: **no human data** on supplementation.
2. **ISSN position stand on creatine** (Kreider 2017) **[full, re-opened]**: covers pregnancy as a research interest
   (the fetus relies on maternal creatine through the placenta; benefit "postulated", supported by animal work) and
   safety "from infants to the elderly" in clinical use. It does not mention lactation, breastfeeding or breast milk
   anywhere in its text. Its dose (0.3 g/kg for 5–7 days, then 3–5 g a day) is for adults in general. Strength: expert
   position; **silent on lactation**.
3. **ISSN review of creatine in women** (Smith-Ryan 2025) **[full]**: discusses milk creatine falling over the first
   two weeks and a newborn's demand for creatine, but makes **no recommendation** for breastfeeding and cites **no
   trial** of supplementation in lactating women; its perinatal supplementation work is in animals.
4. **Milk creatine across lactation** (Mihatsch 2024) **[full summary]**: in 10 mothers, milk creatine was highest in
   colostrum, fell about a third in two weeks, then held steady to six months; high variation between mothers. No
   supplementation arm. Funded by a creatine producer (Alzchem) and a formula company (Danone Nutricia); two of three
   authors employed by them.

**Conclusion.** The app should **not suggest creatine while someone is breastfeeding**. Nothing shows it is harmful;
the problem is that nobody has measured what reaches the baby, and the one database built for this question says to
leave it. That is a stronger reason not to suggest it than the small benefit it gives a lifter for a few months.

The sentence a person reads (core.md forbids "ask your doctor"; this keeps to that):

> "I've left creatine out while you're breastfeeding: no one has measured how much gets into breast milk, and the
> breastfeeding drug database advises waiting, so it's one to start when you stop feeding."

**What the coach should do**

- While breastfeeding (said in the intake or in chat), never suggest creatine, and do not show the creatine line.
- If she already takes it or asks, give the sentence above once, without alarm, and log it if she says she took it.
- When she says she has stopped breastfeeding, creatine is back on the menu on the usual terms (§6.3).

*Code hook:* `nutritionFor` shows `_creatine` whenever `!pregnant`. It needs `&& !breastfeeding`, and the intake has no
breastfeeding answer to read (only `hadBaby`, "I had a baby in the last year", which does not say whether she feeds).

---

## 2. Other supplements and stimulants while breastfeeding

All rows are LactMed **[rec]** unless marked; dates are the Europe PMC record dates (Europe PMC gives no revision date, so
the live LactMed page may show another).

| Substance | What LactMed says | Strength |
| --- | --- | --- |
| **Caffeine** (2026-04-15) | Too little good data for a firm limit. Infant fussiness, jitteriness and poor sleep only at about 10+ cups of coffee a day; 5 cups a day showed no effect in babies 3 weeks and older. 300–500 mg a day "might be" safe for most; European authorities set 200 mg. Over 130 mg a day may slow weight gain in exclusively breastfed babies (unconfirmed). Newborns and preterm babies clear caffeine very slowly, so less for their mothers. Energy drinks, guarana and mate act the same, dose for dose. | Small human studies, observational |
| **Alcohol** (2026-11-15) | Wait 2–2.5 h per drink before feeding. Milk alcohol tracks blood alcohol (peak 30–60 min, later with food), so it leaves milk as it leaves blood. Feeding after 1–2 drinks cut the baby's intake 20–23 %; 5+ drinks impair let-down; more than 2 a day may shorten breastfeeding. | Human pharmacokinetic and observational |
| **Vitamin D** (2024-07-15) | 10–50 µg (400–2,000 IU) a day in the mother does not put enough into milk for an exclusively breastfed baby, who then needs 10 µg directly; 100 µg (4,000 IU) or more in the mother may. | Small RCTs |
| **Iodine** (2026-09-15) | US total intake 290 µg a day in lactation, WHO 250 µg. The American Thyroid Association advises a daily 150 µg supplement. Many US lactating women fall short. Vegan and vegetarian mothers have lower milk iodine. Too much (e.g. seaweed soup) can make a baby transiently hypothyroid; no lasting thyroid harm at 3 years. | Official guidance, observational |
| **Omega-3 (marine oils)** (2026-11-15) | Current advice for nursing mothers is 250–375 mg DHA plus EPA a day. Fish oil up to 3 g a day is GRAS as a food. Maternal diet sets milk DHA; higher milk DHA goes with better infant outcomes; an expert panel calls DHA supplementation in breastfeeding "desirable". | Meta-analyses, mixed |
| **Vitamin B12** (2026-10-15) | Lactation RDA 2.8 µg a day. Babies of vegan and vegetarian mothers are at particular risk of deficiency, which can harm development. Low doses (1–10 µg, as in a multivitamin) raise milk B12 only slightly; deficiency needs 50–250 µg a day. | Official value, case series |
| **Iron salts** (2026-04-15) | Prenatal or multimineral iron does not change milk iron; higher doses to treat the mother's anaemia are not expected to harm the baby. | Human data |
| **Green tea** (2025-05-15) | Caffeine as above; L-theanine in milk never studied; oral green tea extract never studied. | No human data (extract) |
| **Bitter orange / synephrine** (2021-06-21; fat burners) | No data on milk transfer or safety; high doses are combined with caffeine in weight-loss products; animal data suggest it may lower milk production; probably avoid, especially with a newborn or preterm baby. | No human data |
| **Ashwagandha (Withania)** (2024-12-15) | No published experience in breastfeeding; avoid, especially with a newborn or preterm baby. | No human data |
| **Fenugreek** (2026-10-15) | Sold to raise milk supply; one meta-analysis finds a mild effect with unknown safety, another no good evidence; limited safety data for mother or baby. | Mixed small RCTs |
| **Creatine** | §1. | No human data |

No LactMed record was found (Europe PMC title search) for whey or other protein powders, yohimbe, tribulus,
beta-alanine, DMAA/DMHA, arginine, carnitine or taurine. LactMed's standard supplement text (in the bitter orange and
Withania records) says supplements need no pre-market safety proof, often differ from their labels, and one product's
test results may not apply to another.

**Official guidance read for this brief**

- **NHS** "Breastfeeding and diet" (reviewed 15 May 2026) **[full]**: no special diet needed; caffeine no more than
  200 mg a day (coffee 90 mg, tea 55, green tea 38, cola 37, a 250 ml energy drink 80); consider 10 µg vitamin D a day
  in autumn and winter; at least 2 portions of fish a week, one oily, and no more than 2 oily; vegans may need added
  B12 and iodine-fortified dairy alternatives.
- **CDC** "Maternal Diet" (reviewed 25 August 2026) **[full]**: 330–400 kcal a day extra for well-nourished
  breastfeeding mothers; caffeine 300 mg or less (2–3 cups of coffee) is low to moderate; iodine 290 µg a day; 2–3
  servings (8–12 oz) a week of low-mercury fish; babies of mothers who eat no animal products may get very little B12.

**What the coach should do**

- Caffeine counts from every source (coffee, tea, cola, energy drinks, pre-workout) against **200 mg a day** while
  breastfeeding (NHS; the stricter of the official figures and LactMed's European figure), lower with a newborn. The
  pre-session dose in §6 (3–6 mg/kg, 195–390 mg at 65 kg) does not apply: a strong coffee before training uses the
  day's allowance. Never suggest pre-workout or fat-burner products.
- Alcohol: if she drinks, 2–3 h per drink before the next feed; expressing does not clear it faster (NHS). No other
  comment.
- Suggest only what helps a breastfeeding mother and is well supported: 10 µg vitamin D (her own; the baby's drops
  are not the coach's to manage), iodine from dairy or fish or a 150 µg supplement if she eats neither, oily fish up
  to twice a week or an algae or fish oil giving about 250–375 mg DHA plus EPA, and B12 if vegan or vegetarian (vegan:
  required, as now).
- Never suggest creatine, ashwagandha, bitter orange or synephrine, fenugreek, test boosters, or any pre-workout or
  fat-burner product while she breastfeeds. A protein powder is a food, not a drug: fine as a way to reach protein,
  with no claim beyond that (*Judgement*; no lactation data either way).

---

## 3. Energy and weight loss while breastfeeding

**Extra energy, by months after birth**

1. CDC: **330–400 kcal a day** extra for well-nourished breastfeeding mothers **[full]**; the two numbers are the
   older US reference values for months 0–6 and 7–12 **[sec]**. Official guidance.
2. EFSA 2013: **500 kcal a day** extra for women exclusively breastfeeding in the first six months (EFSA press release
   **[full]**; the opinion itself refused automated reading). Official reference value.
3. NICHD: about 450–500 kcal a day **[full]**. Official guidance.
4. NASEM 2023 energy DRI: lactating EER = expenditure + the energy cost of milk, minus energy drawn from body stores.
   A committee slide gives 780 ml of milk a day at 0–6 months (about +500 kcal, less 170 from stores) and 600 ml at
   7–12 months (about +400, none from stores) **[sec; the report refused automated reading]**. Official reference value,
   figures unverified.
5. Carried: one baby may need 300–500 kcal a day more (Woodroffe 2024 **[carried]**).

The spread is explained by what is counted: about 500 kcal of milk a day when feeding exclusively, of which some comes
from fat laid down in pregnancy in the first months. Partial feeding and weaning take it down.

**Losing weight without hurting milk supply**

6. **Lovelady 2000** (RCT, NEJM, 40 overweight women, BMI 25–30, exclusively breastfeeding) **[abs]**: from 4 weeks
   after birth, eating 500 kcal a day less and exercising 45 min 4 days a week lost 4.8 kg in 10 weeks (about
   0.5 kg a week; 4.0 kg of it fat) against 0.8 kg; the babies' growth in weight and length did not differ.
7. **Dusdieker 1994** (intervention, 22 completers) **[abs, via subagent]**: a deficit of about 538 kcal a day for
   10 weeks lost 4.8 kg; milk volume held (759 to 802 ml a day).
8. **Dewey & McCrory 1994** (expert review) **[abs, via subagent]**: once lactation is established, moderate energy
   restriction for a loss of up to **2 kg a month** is probably safe for women who start overweight.
9. **Cochrane: Amorim Adegboye 2013** (12 trials, 910 women) **[abs]**: diet, or diet with exercise, lost about
   1.7–1.9 kg more than usual care; exercise alone lost no more; the interventions did not appear to harm
   breastfeeding.
10. **Minimum intake floors**: no source was found for the commonly repeated 1,500 or 1,800 kcal a day floor; neither
    CDC, NHS nor NICHD states one. It should not be cited as evidence. The trials above limited the deficit (about
    500 kcal a day) and the rate (about 0.5 kg a week), not an absolute floor.
11. Only Lovelady 2000 restricted entry to overweight women (BMI 25–30); Dusdieker 1994 enrolled healthy, well-nourished
    women and Dewey 1994 sedentary women, with no BMI criterion; Dewey & McCrory's 2 kg a month applies to women
    overweight at the start. **No trial targeted lean breastfeeding women.** (Corrected 2026-12-13 after a citation
    check.)

**Exercise and milk**

12. **Dewey 1994** (RCT, NEJM, 33 women from 6–8 weeks, 45 min a day 5 days a week at 60–70 % heart-rate reserve)
    **[abs]**: no difference in milk volume or composition, infant weight gain or prolactin; the exercisers ate about
    330 kcal a day more, and fitness rose 25 %.
13. **Lactic acid**: milk lactate rises after **maximal** exercise and stays up at 90 min, but not after moderate work
    (Carey 1997 **[abs, via subagent]**; Quinn & Carey 1999 **[abs, via subagent]**). An early study found babies took
    post-exercise milk less well (Wallace 1992 **[abs, via subagent]**); a better-controlled one (24 women, blinded
    raters) found no difference even after a maximal test (Wright 2002 **[abs]**).
14. Carried: activity does not change milk quantity or quality; excessive fatigue points to anaemia or eating too little
    (Davenport 2025 **[carried]**).

**What the coach should do**

- Count breastfeeding in what she burns: about **+500 kcal a day while feeding exclusively in the first six months**
  (EFSA 2013), about **+400 from 7 to 12 months while still feeding several times a day** (the older US value, IOM 2005
  via CDC; its 0–6 month net figure is +330), less as solids take over (*Judgement* on combining them).
- If she wants to lose weight: not before about 6 weeks after birth and only once feeding is going well (*Judgement*;
  the trials started at 4–8 weeks), a deficit of **no more than about 500 kcal a day** below that total, and a rate of
  **at most 0.5 kg a week** (Lovelady 2000, one trial in overweight women feeding exclusively, 4–14 weeks after birth,
  where this pace was shown safe, not tested as a maximum; Dewey & McCrory's 2 kg a month agrees), whatever the app's
  usual 0.5–1 % a week gives. If she is not overweight,
  aim lower (*Judgement*: untested).
- No fixed calorie floor; the deficit and the rate are the limits. If she reports her supply dropping, the baby
  feeding less well, or fatigue out of line with training, go back to maintenance at once (*Judgement*).
- Training intensity does not need limiting for milk's sake. If a baby fusses at the breast after a maximal session,
  feeding before hard sessions solves it (Carey 1997; Wright 2002).

*Code hooks:* the `intakeHadBaby` line gives one 300–500 kcal figure with no months and no feeding status; `lose`
allows 0.5–1 % a week (0.33–0.65 kg at 65 kg), above the 0.5 kg a week tested.

---

## 4. Protein while breastfeeding, and with training

**Reference values**

1. **US and Canadian DRI (IOM 2005)**: lactation EAR **1.05 g/kg** a day, RDA **1.3 g/kg** (71 g at the reference
   weight), at every age (Health Canada DRI macronutrient table **[full]**; the same in Weiler 2023). Official
   reference value. The adult RDA is 0.8 g/kg.
2. **EFSA 2012**: adult PRI 0.83 g/kg a day, plus **19 g a day in the first six months of lactation and 13 g a day
   after** (EFSA press release **[full]**; the opinion refused automated reading). Official reference value, set
   factorially from the protein in milk.

**Direct measurement**

3. **Rasmussen 2020** (Elango and Ball group, indicator amino acid oxidation, conference abstract) **[abs, re-read]**:
   11 women exclusively breastfeeding at about 4.7 months; preliminary requirement **about 1.7–1.9 g/kg a day** at 3–6
   months, against the EAR of 1.05. No full paper was found, no confidence interval or population-safe figure is
   given, and the method is disputed (Millward 2024 argues it misreads how amino acid oxidation adapts **[sec]**).
   Strength: one small tracer study, preliminary.
4. **Weiler 2023** (narrative review) **[full, via subagent]** argues the US values are too low for older adults,
   pregnancy and lactation, citing the figure above. Funded by Abbott Nutrition; two of three authors employed by it.

**With training**

5. **Morton 2018** (meta-analysis, 49 RCTs, 1,863 people, all with resistance training) **[full, via subagent]**:
   gains in fat-free mass plateaued at **1.62 g/kg** a day (95 % CI 1.03–2.20); 2.2 is the authors' "prudent" upper
   suggestion, not a measured effect. Few women were studied. One author reports dairy-industry funding.
6. **No trial** has tested protein intake with resistance training in breastfeeding or postpartum women. One RCT of
   aerobic plus resistance exercise from 4 weeks after birth found less lean-mass loss in exercisers (PubMed 19727023;
   search snippet only, not in the References).

**How these fit together.** For a breastfeeding woman whose goal is health (see §5 item 8 for the 1.2–1.6 g/kg health
range), adding the EFSA lactation increment to that range gives, at 65 kg, about 97–123 g a day (about 1.5–1.9 g/kg).
The preliminary measured need, 1.7–1.9 g/kg, sits inside it, and the US RDA (1.3 g/kg, 85 g at 65 kg) sits below it as
a floor. Whether a given target such as 100–120 g is right therefore depends on her weight: at roughly 60–70 kg it
falls in this range, at a lower weight it is above it. What the evidence does not support is reaching it from an
athletes' position stand, or giving it with no reason (*inference*: her weight and the tier the app used are not known
here).

**What the coach should do** (in the `_Protein` shape: floor, aim low, aim high, g/kg)

- Breastfeeding, any goal: **floor at least 1.3 g/kg** (US RDA for lactation), and **add 20 g a day to the goal's aim
  in the first six months, 15 g after** (EFSA's 19 and 13, rounded) (*Judgement* on combining).
- Breastfeeding with a health or maintenance goal: health tier (1.2, 1.2, 1.6) plus the increment, which at 65 kg is
  floor 85 g, aim 100–125 g. With a muscle or strength goal: the training tier (1.6, 1.85, 2.15) plus the increment,
  aim top not above 2.2 g/kg plus the increment (*Judgement*; nothing tested it).
- Say where the number comes from in her terms: "about 1.2–1.6 g per kg for health, plus about 20 g for the milk you
  make".

---

## 5. Explaining protein: what it does, what it does not, and a target that fits the goal

**What more protein does**

1. **Fullness.** Raising protein from 15 % to 30 % of energy cut spontaneous intake by about 440 kcal a day and lost
   4.9 kg in 12 weeks without counting (Weigle 2005, controlled feeding, 19 people **[abs, via subagent]**). A review
   puts the useful range at about 1.2–1.6 g/kg with meals of 25–30 g (Leidy 2015 **[abs, via subagent]**; funded by
   beef, dairy, egg and pork bodies).
2. **Keeping muscle while losing fat.** Across 24 RCTs of energy-restricted diets, higher protein lost 0.8 kg more
   weight and 0.9 kg more fat and kept 0.4 kg more lean mass (Wycherley 2012, meta-analysis **[abs, via subagent]**). In
   a hard deficit with heavy training, 2.4 g/kg gained lean mass where 1.2 did not (Longland 2016; young men only).
3. **Bone.** Higher protein gave a small lumbar-spine density benefit (+0.52 %) and no effect at the hip or elsewhere
   (Shams-White 2017, meta-analysis **[abs, via subagent]**); no sign of harm to bone (Darling 2019 **[sec]**).
4. **Kidneys.** In 28 RCTs of healthy adults, about 1.8 g/kg against 0.9 g/kg made no meaningful difference to kidney
   function (Devries 2018, meta-analysis **[full, via subagent]**; evidence graded low; dairy and beef funding to one
   author). Existing rule kept: with kidney disease, do not raise protein.

**What it does not do**

5. **Protein does not build muscle by itself.** In Morton 2018, extra protein added 0.15 kg of lean mass in untrained
   people (not significant) even with training. People eating 4.4 g/kg for 8 weeks with about 800 kcal a day extra and
   unchanged training saw no significant change in body composition (Antonio 2014, 30 trained men and women **[full,
   via subagent]**; supplement-industry links); the high-protein group's point estimate was +1.9 kg fat-free mass with
   a standard deviation of 2.4, so a small gain cannot be ruled out. Muscle needs a training stimulus, and visible size needs that plus a
   long run of eating more than she burns.
6. **Women gain muscle at the same relative rate as men** (Roberts 2020, meta-analysis **[abs, via subagent]**;
   Hagstrom 2020, 24 studies in women, a medium effect on muscle size **[abs]**; Molinari 2024, 40 RCTs in women aged
   18–35, standardised gain 0.4 **[abs]**), from a smaller starting muscle mass. No meta-analysis found gives women's
   gain in kg; in men, resistance training alone added about 1.5 kg of lean mass on average over programmes mostly of
   weeks to months (Benito 2020 **[full, via subagent]**). So a woman new to lifting, eating at maintenance or below,
   should expect firmer, stronger muscles and perhaps a kilogram or so of lean mass over months, not visible bulk
   (*inference* from these sources; no direct figure).
7. **Barrier.** Gender stigma and social perceptions are among the main reasons women give for not strength training
   (Vasudevan 2022, meta-synthesis **[abs, via subagent]**; Rosaini 2026, qualitative **[abs]**). No source was found that
   measured the fear of looking "bulky" itself.

**A target that fits the goal**

8. For health rather than muscle, **at least 1.2–1.6 g/kg** a day is a better target than the 0.8 RDA (Phillips 2016,
   expert review **[abs, via subagent]**). Athletes' stands are higher: 1.4–2.0 for exercising people (Jäger 2017, ISSN)
   and 1.2–2.0 for athletes (Thomas 2016, AND/DC/ACSM **[full, third-party PDF, via subagent]**). Over 65: 1.0–1.2,
   1.2 if active (Bauer 2013).

**What the coach should do**

- Give every target with its reason in one or two sentences: the inputs (weight × g/kg, goal, breastfeeding), what it
  will do for her goal, and what it will not do. Example: "About 110 g a day: roughly 1.4 g per kg for health, plus
  20 g for the milk you make. It keeps you full on less and protects the muscle you have while you lose fat; it won't
  make you bigger, because muscle only grows with training plus eating more than you burn."
- Fit the tier to the goal she gave: health or maintenance is 1.2–1.6 g/kg, not the athletes' 1.4–2.0.
- When she says she doesn't want to look muscular: say plainly that protein at this level does not add size, that
  lifting at her intake makes her stronger and firmer, and that she controls size through how much she eats and how
  she trains. Then let her choose a lower aim within the health range if she wants it.
- Never treat a person rejecting a target as an excuse to drop the subject: ask what put her off, once (§6).

*Code hook:* `_exercising` (1.4, 1.6, 2.0; Jäger 2017) is what a `keep` goal gets. The evidence above supports
(1.2, 1.2, 1.6) from Phillips 2016 for a health or maintenance goal.

---

## 6. Explaining a recommendation so a person takes it up

1. **Personalised beats generic.** In the Food4Me RCT (1,269 completers, 7 countries), advice personalised to a
   person's own diet improved diet quality more than general advice at 6 months; adding body measurements or genes made
   no further difference (Celis-Morales 2017 **[abs, via subagent]**).
2. **Motivational interviewing** (asking about the person's own reasons and concerns, rather than telling) added about
   1.5 kg of weight loss across 11 RCTs (Armstrong 2011, meta-analysis **[abs, via subagent]**). The dietetics evidence
   review rates it highly effective, alongside self-monitoring, structured meal plans, goal setting and problem solving
   (Spahn 2010, systematic review **[abs, via subagent]**).
3. **Patient-centred care.** Patients want individualised advice and more say in decisions (Sladdin 2017, integrative
   review **[abs, via subagent]**).
4. **Autonomy.** A practitioner's support for a person's own choice goes with more self-driven motivation and better
   health outcomes, across 184 data sets (Ng 2012, meta-analysis, mostly correlational **[abs, via subagent]**).
5. **If-then plans** ("if I'm making lunch, then I add eggs or yoghurt") help people eat more healthily (d = 0.51) and
   help less with cutting unhealthy food (d = 0.29) (Adriaanse 2011, meta-analysis **[abs, via subagent]**).

**What the coach should do**

- Show the inputs and the arithmetic in one line, using her figures: what she told it, and what number that makes.
- Tie each recommendation to the goal in her own words, say what she will notice and roughly when, and name the cost
  or trade-off.
- Offer a choice where the evidence allows one (an aim range, two ways to reach it), and turn each agreed change into
  one concrete if-then plan.
- If she rejects a recommendation, ask once what put her off and answer that concern; don't repeat the number.

---

## 7. Meal planning

1. **Planning goes with better diets.** Among 40,554 French adults, those who planned meals ate more varied diets,
   followed guidelines more closely, and (women) had lower odds of overweight and obesity (Ducrot 2017,
   cross-sectional **[abs, via subagent]**; association, not cause).
2. **Home cooking.** UK adults eating home-cooked meals more often had better diet quality and less body fat
   (Mills 2017, cross-sectional, about 11,400 people **[abs, via subagent]**).
3. **Cooking interventions** mostly report better diets and confidence, but the studies are weak (Reicks 2014, review
   of 28 **[abs, via subagent]**).
4. **Time is the barrier** working parents name for family meals (Fulkerson 2011, focus groups **[abs, via
   subagent]**). No study of planning meals as a household or with a partner was found.
5. **Protein at each meal.** Spreading protein evenly over three meals gave about 25 % more 24-hour muscle protein
   synthesis than loading it into dinner (Mamerow 2014, 8 adults, crossover **[abs, via subagent]**); the daily total
   matters most (`coach_evidence.md` §6.1, item 16).

**What the coach should do**

- When she asks for a plan, plan the week in one go: each day's meals with a protein source in every one, the day's
  protein and energy against her targets, and a shopping list (*Judgement* on form; planning is associated with better
  diets, not proven to cause them).
- Build it from her saved foods, the meals she already logs, her way of eating and her cooking time; with little time,
  favour batch cooking and no-cook protein (yoghurt, skyr, eggs, tinned fish, tofu) over recipes.
- Plan for the household where she says she cooks for others: one meal for everyone, with her protein added to her
  plate, not separate cooking (*Judgement*; no study found).
- While breastfeeding, include her extra energy and protein in the plan, and two easy snacks for feeds.

---

## Summary of changes the evidence supports

1. Ask whether she is breastfeeding (and roughly how: exclusively, partly), and months since birth; treat "I'm
   breastfeeding" said in chat as the same fact, and remember it.
2. No creatine line while breastfeeding; the one-sentence reason in §1 if asked.
3. Caffeine capped at 200 mg a day from all sources while breastfeeding; no stimulant pre-workouts or fat burners.
4. Energy: about +500 kcal exclusive feeding 0–6 months, about +400 for 7–12 months while still feeding substantially.
5. Weight loss while breastfeeding: not before about 6 weeks, deficit at most about 500 kcal, at most 0.5 kg a week; back
   to maintenance at once on any report of falling supply.
6. Protein: floor at least 1.3 g/kg while breastfeeding, aim = the goal's tier + 20 g (first six months) or + 15 g.
7. A health or maintenance goal gets 1.2–1.6 g/kg, not the athletes' 1.4–2.0.
8. Every target is given with its inputs, what it does, and what it does not do (including "it won't make you bigger").

## Not found or not opened

- The NASEM 2023 energy report, the IOM 2005 macronutrient report itself (its table read via Health Canada), the EFSA 2012 protein and 2013 energy opinions
  themselves (only press releases or snippets); NCBI Bookshelf pages directly (records read through Europe PMC).
- A full paper from the lactation IAAO study; any trial of protein with training in breastfeeding women.
- Any trial of deliberate weight loss in lean breastfeeding women; a source for a 1,500 or 1,800 kcal floor.
- A women-only figure in kg for lean-mass gain; a study measuring the fear of looking "bulky".
- LactMed records for whey, yohimbe, tribulus, beta-alanine or DMAA/DMHA (none found by title).
- McCrory 1999 (short-term energy restriction during lactation): not found; reported only through Dewey 1998 **[sec]**.

## References

Rows marked "via subagent" were opened by a research subagent working for this brief, which reported the URL and what
it read. Every DOI here was resolved through Crossref on 2026-12-13 and its title and first authors matched (some
Crossref years are the online-first year, one earlier than the print year given here).

- Adriaanse MA, Vinkers CDW, De Ridder DTD, Hox JJ, De Wit JBF. 2011. Do implementation intentions help to eat a healthy diet? Appetite 56(1):183–193. https://doi.org/10.1016/j.appet.2010.10.012 [abs, via subagent]
- Amorim Adegboye AR, Linne YM. 2013. Diet or exercise, or both, for weight reduction in women after childbirth. Cochrane Database Syst Rev (7):CD005627. https://doi.org/10.1002/14651858.CD005627.pub3 PMID 23881656 [abs]
- Antonio J, Peacock CA, Ellerbroek A, Fromhoff B, Silver T. 2014. The effects of consuming a high protein diet (4.4 g/kg/d) on body composition in resistance-trained individuals. J Int Soc Sports Nutr 11:19. https://doi.org/10.1186/1550-2783-11-19 [full, via subagent]
- Armstrong MJ, Mottershead TA, Ronksley PE et al. 2011. Motivational interviewing to improve weight loss in overweight and/or obese patients: a systematic review and meta-analysis of randomized controlled trials. Obes Rev 12(9):709–723. https://doi.org/10.1111/j.1467-789X.2011.00892.x [abs, via subagent]
- Bauer J, Biolo G, Cederholm T et al. 2013. PROT-AGE position paper. J Am Med Dir Assoc 14(8):542–559. https://doi.org/10.1016/j.jamda.2013.05.021 [abs, via subagent]
- Benito PJ, Cupeiro R, Ramos-Campo DJ, Alcaraz PE, Rubio-Arias JA. 2020. Resistance training and whole-body muscle growth in healthy adult males. Int J Environ Res Public Health 17(4):1285. https://doi.org/10.3390/ijerph17041285 [full, via subagent]
- Carey GB, Quinn TJ, Goodwin SE. 1997. Breast milk composition after exercise of different intensities. J Hum Lact 13(2):115–120. https://doi.org/10.1177/089033449701300211 [abs, via subagent]
- CDC. Maternal Diet (Breastfeeding special circumstances). Reviewed 2026-08-25. https://www.cdc.gov/breastfeeding-special-circumstances/hcp/diet-micronutrients/maternal-diet.html [full]
- Celis-Morales C, Livingstone KM, Marsaux CFM et al. 2017. Effect of personalized nutrition on health-related behaviour change: Food4Me. Int J Epidemiol 46(2):578–588. https://doi.org/10.1093/ije/dyw186 [abs, via subagent]
- Darling AL, Manders RJF, Sahni S et al. 2019. Dietary protein and bone health across the life-course. Osteoporos Int 30:741–761. https://doi.org/10.1007/s00198-019-04933-8 [sec]
- Davenport MH, Ruchat S-M, Garcia AJ et al. 2025. 2025 Canadian guideline for physical activity, sedentary behaviour and sleep throughout the first year post partum. Br J Sports Med 59:515–526. https://doi.org/10.1136/bjsports-2025-109785 [carried]
- Devries MC, Sithamparapillai A, Brimble KS et al. 2018. Changes in kidney function do not differ between healthy adults consuming higher- compared with lower- or normal-protein diets. J Nutr 148(11):1760–1775. https://doi.org/10.1093/jn/nxy197 [full, via subagent]
- Dewey KG, Lovelady CA, Nommsen-Rivers LA, McCrory MA, Lönnerdal B. 1994. A randomized study of the effects of aerobic exercise by lactating women on breast-milk volume and composition. N Engl J Med 330(7):449–453. https://doi.org/10.1056/NEJM199402173300701 PMID 8289849 [abs]
- Dewey KG, McCrory MA. 1994. Effects of dieting and physical activity on pregnancy and lactation. Am J Clin Nutr 59(2 Suppl):446S–453S. https://doi.org/10.1093/ajcn/59.2.446S [abs, via subagent]
- Dewey KG. 1998. Effects of maternal caloric restriction and exercise during lactation. J Nutr 128(2 Suppl):386S–389S. https://doi.org/10.1093/jn/128.2.386S [abs, via subagent]
- Ducrot P, Méjean C, Aroumougame V et al. 2017. Meal planning is associated with food variety, diet quality and body weight status in a large sample of French adults. Int J Behav Nutr Phys Act 14:12. https://doi.org/10.1186/s12966-017-0461-7 [abs, via subagent]
- Dusdieker LB, Hemingway DL, Stumbo PJ. 1994. Is milk production impaired by dieting during lactation? Am J Clin Nutr 59(4):833–840. https://doi.org/10.1093/ajcn/59.4.833 [abs, via subagent]
- EFSA. 2012. Press release: EFSA sets population reference intakes for protein (opinion: EFSA Journal 10(2):2557, https://doi.org/10.2903/j.efsa.2012.2557, not opened). https://www.efsa.europa.eu/en/press/news/120209 [full press release, via subagent]
- EFSA. 2013. Press release on dietary reference values for energy (opinion: EFSA Journal 11(1):3005, https://doi.org/10.2903/j.efsa.2013.3005, not opened). https://www.efsa.europa.eu/en/press/news/130110 [full press release, via subagent]
- Fulkerson JA, Kubik MY, Rydell S et al. 2011. Focus groups with working parents of school-aged children: what's needed to improve family meals? J Nutr Educ Behav 43(3):189–193. https://doi.org/10.1016/j.jneb.2010.03.006 [abs, via subagent]
- Hagstrom AD, Marshall PW, Halaki M, Hackett DA. 2020. The effect of resistance training in women on dynamic strength and muscular hypertrophy. Sports Med 50(6):1075–1093. https://doi.org/10.1007/s40279-019-01247-x PMID 31820374 [abs]
- Health Canada. Dietary reference intakes tables: reference values for macronutrients (IOM 2005 values). Modified 2026-11-03. https://www.canada.ca/en/health-canada/services/food-nutrition/healthy-eating/dietary-reference-intakes/tables/reference-values-macronutrients-dietary-reference-intakes-tables-2005.html [full]
- IOM. 2005. Dietary Reference Intakes for Energy, Carbohydrate, Fiber, Fat, Fatty Acids, Cholesterol, Protein, and Amino Acids. National Academies Press. https://doi.org/10.17226/10490 [not opened; values via Health Canada above]
- Jäger R, Kerksick CM, Campbell BI et al. 2017. ISSN position stand: protein and exercise. J Int Soc Sports Nutr 14:20. https://doi.org/10.1186/s12970-017-0177-8 [abs, via subagent]
- Kreider RB, Kalman DS, Antonio J et al. 2017. ISSN position stand: safety and efficacy of creatine supplementation in exercise, sport, and medicine. J Int Soc Sports Nutr 14:18. https://doi.org/10.1186/s12970-017-0173-z https://pmc.ncbi.nlm.nih.gov/articles/PMC5469049/ [full]
- LactMed. Drugs and Lactation Database (LactMed®). Bethesda (MD): National Institute of Child Health and Human Development; 2006–. Records read through the Europe PMC REST API, e.g.
  https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=EXT_ID:30000913&resultType=core&format=json (the PMID
  below in place of 30000913). Dates are Europe PMC record dates. The NCBI links are the canonical pages, not opened
  (they refused automated reading):
  - Creatine, 2025-07-15. NBK501853, PMID 30000913. https://www.ncbi.nlm.nih.gov/books/NBK501853/ [rec]
  - Caffeine, 2026-04-15. NBK501467, PMID 30000527. https://www.ncbi.nlm.nih.gov/books/NBK501467/ [rec]
  - Alcohol, 2026-11-15. NBK501469, PMID 30000529. https://www.ncbi.nlm.nih.gov/books/NBK501469/ [rec]
  - Vitamin D, 2024-07-15. NBK500914, PMID 29999973. https://www.ncbi.nlm.nih.gov/books/NBK500914/ [rec]
  - Iodine, 2026-09-15. NBK501477, PMID 30000537. https://www.ncbi.nlm.nih.gov/books/NBK501477/ [rec]
  - Marine Oils, 2026-11-15. NBK501898, PMID 30000958. https://www.ncbi.nlm.nih.gov/books/NBK501898/ [rec]
  - Vitamin B12, 2026-10-15. NBK534419, PMID 30489717. https://www.ncbi.nlm.nih.gov/books/NBK534419/ [rec]
  - Iron Salts, 2026-04-15. NBK575923, PMID 34958537. https://www.ncbi.nlm.nih.gov/books/NBK575923/ [rec]
  - Green Tea, 2025-05-15. NBK501847, PMID 30000907. https://www.ncbi.nlm.nih.gov/books/NBK501847/ [rec]
  - Bitter Orange, 2021-06-21. NBK501892, PMID 30000952. https://www.ncbi.nlm.nih.gov/books/NBK501892/ [rec]
  - Withania, 2024-12-15. NBK501905, PMID 30000965. https://www.ncbi.nlm.nih.gov/books/NBK501905/ [rec]
  - Fenugreek, 2026-10-15. NBK501779, PMID 30000838. https://www.ncbi.nlm.nih.gov/books/NBK501779/ [rec]
- Leidy HJ, Clifton PM, Astrup A et al. 2015. The role of protein in weight loss and maintenance. Am J Clin Nutr 101(6):1320S–1329S. https://doi.org/10.3945/ajcn.114.084038 [abs, via subagent]
- Longland TM, Oikawa SY, Mitchell CJ, Devries MC, Phillips SM. 2016. Am J Clin Nutr 103(3):738–746. https://doi.org/10.3945/ajcn.115.119339 [abs, via subagent]
- Lovelady CA, Garner KE, Moreno KL, Williams JP. 2000. The effect of weight loss in overweight, lactating women on the growth of their infants. N Engl J Med 342(7):449–453. https://doi.org/10.1056/NEJM200002173420701 PMID 10675424 [abs]
- Mamerow MM, Mettler JA, English KL et al. 2014. Dietary protein distribution positively influences 24-h muscle protein synthesis in healthy adults. J Nutr 144(6):876–880. https://doi.org/10.3945/jn.113.185280 [abs, via subagent]
- Mihatsch WA, Stahl B, Braun U. 2024. The umbilical cord creatine flux and time course of human milk creatine across lactation. Nutrients 16(3):345. https://doi.org/10.3390/nu16030345 https://pmc.ncbi.nlm.nih.gov/articles/PMC10857059/ [full, figure values not read]
- Millward DJ. 2024. Post-prandial tracer studies of protein and amino acid utilisation: what can they tell us about human amino acid and protein requirements? Br J Nutr 131:2005–2030. https://doi.org/10.1017/S0007114524000734 [sec]
- Mills S, Brown H, Wrieden W, White M, Adams J. 2017. Frequency of eating home cooked meals and potential benefits for diet and health. Int J Behav Nutr Phys Act 14:109. https://doi.org/10.1186/s12966-017-0567-y [abs, via subagent]
- Molinari T, Radaelli R, Rech A et al. 2024. Moderators of resistance training effects in healthy young women. J Strength Cond Res 38(4):804–814. https://doi.org/10.1519/JSC.0000000000004666 PMID 38090747 [abs]
- Morton RW, Murphy KT, McKellar SR et al. 2018. Protein supplementation and resistance training-induced gains in muscle mass and strength. Br J Sports Med 52(6):376–384. https://doi.org/10.1136/bjsports-2017-097608 https://pmc.ncbi.nlm.nih.gov/articles/PMC5867436/ [full, via subagent]
- Ng JYY, Ntoumanis N, Thøgersen-Ntoumani C et al. 2012. Self-determination theory applied to health contexts: a meta-analysis. Perspect Psychol Sci 7(4):325–340. https://doi.org/10.1177/1745691612447309 [abs, via subagent]
- NHS. Breastfeeding and diet. Reviewed 2026-05-15. https://www.nhs.uk/baby/breastfeeding-and-bottle-feeding/breastfeeding-and-lifestyle/diet/ [full]
- NICHD. How many calories does a breastfeeding mother need? https://www.nichd.nih.gov/health/topics/breastfeeding/conditioninfo/calories [full, via subagent]
- NASEM. 2023. Dietary Reference Intakes for Energy. National Academies Press. https://doi.org/10.17226/26818 [sec]
- Phillips SM, Chevalier S, Leidy HJ. 2016. Protein "requirements" beyond the RDA: implications for optimizing health. Appl Physiol Nutr Metab 41(5):565–572. https://doi.org/10.1139/apnm-2015-0550 [abs, via subagent]
- Quinn TJ, Carey GB. 1999. Does exercise intensity or diet influence lactic acid accumulation in breast milk? Med Sci Sports Exerc 31(1):105–110. https://doi.org/10.1097/00005768-199901000-00017 [abs, via subagent]
- Rasmussen B, Ennis M, Pencharz P, Ball R, Courtney-Martin G, Elango R. 2020. Protein requirements of healthy lactating women are higher than the current recommendations. Curr Dev Nutr 4(Suppl 2):653. https://doi.org/10.1093/cdn/nzaa049_046 https://pmc.ncbi.nlm.nih.gov/articles/PMC7257931/ [abs]
- Reicks M, Trofholz AC, Stang JS, Laska MN. 2014. Impact of cooking and home food preparation interventions among adults. J Nutr Educ Behav 46(4):259–276. https://doi.org/10.1016/j.jneb.2014.02.001 [abs, via subagent]
- Roberts BM, Nuckols G, Krieger JW. 2020. Sex differences in resistance training: a systematic review and meta-analysis. J Strength Cond Res 34(5):1448–1460. https://doi.org/10.1519/JSC.0000000000003521 [abs, via subagent]
- Rosaini ND, Gray SR, Oyebola E, Ryde GC. 2026. How women engage in muscle-strengthening exercises: a qualitative study from the WISH project. BMC Public Health. https://doi.org/10.1186/s12889-026-26207-9 PMID 41566458 [abs]
- Shams-White MM, Chung M, Du M et al. 2017. Dietary protein and bone health: NOF systematic review and meta-analysis. Am J Clin Nutr 105(6):1528–1543. https://doi.org/10.3945/ajcn.116.145110 [abs, via subagent]
- Sladdin I, Ball L, Bull C, Chaboyer W. 2017. Patient-centred care to improve dietetic practice: an integrative review. J Hum Nutr Diet 30(4):453–470. https://doi.org/10.1111/jhn.12444 [abs, via subagent]
- Smith-Ryan AE, DelBiondo GM, Brown AF, Kleiner SM, Tran NT, Ellery SJ. 2025. Creatine in women's health: bridging the gap from menstruation through pregnancy to menopause. J Int Soc Sports Nutr 22(1):2502094. https://doi.org/10.1080/15502783.2025.2502094 https://pmc.ncbi.nlm.nih.gov/articles/PMC12086928/ [full]
- Spahn JM, Reeves RS, Keim KS et al. 2010. State of the evidence regarding behavior change theories and strategies in nutrition counseling. J Am Diet Assoc 110(6):879–891. https://doi.org/10.1016/j.jada.2010.03.021 [abs, via subagent]
- Thomas DT, Erdman KA, Burke LM. 2016. Position of the Academy of Nutrition and Dietetics, Dietitians of Canada, and the American College of Sports Medicine: nutrition and athletic performance. J Acad Nutr Diet 116(3):501–528. https://doi.org/10.1016/j.jand.2015.12.006 [full, third-party PDF, via subagent]
- Vasudevan A, Ford E. 2022. Motivational factors and barriers towards initiating and maintaining strength training in women: a systematic review and meta-synthesis. Prev Sci 23:674–695. https://doi.org/10.1007/s11121-021-01328-2 [abs, via subagent]
- Wallace JP, Inbar G, Ernsthausen K. 1992. Infant acceptance of postexercise breast milk. Pediatrics 89(6 Pt 2):1245–1247. PMID 1306643 [abs, via subagent]
- Weigle DS, Breen PA, Matthys CC et al. 2005. A high-protein diet induces sustained reductions in appetite, ad libitum caloric intake, and body weight. Am J Clin Nutr 82(1):41–48. https://doi.org/10.1093/ajcn/82.1.41 [abs, via subagent]
- Weiler M, Hertzler SR, Dvoretskiy S. 2023. Is it time to reconsider the U.S. recommendations for dietary protein and amino acid intake? Nutrients 15(4):838. https://doi.org/10.3390/nu15040838 https://pmc.ncbi.nlm.nih.gov/articles/PMC9963165/ [full, via subagent]
- Woodroffe L, Slayman T, Paulson A et al. 2024. Sports Health 17(3):614–620. https://doi.org/10.1177/19417381241256973 [carried]
- Wright KS, Quinn TJ, Carey GB. 2002. Infant acceptance of breast milk after maternal exercise. Pediatrics 109(4):585–589. https://doi.org/10.1542/peds.109.4.585 PMID 11927700 [abs]
- Wycherley TP, Moran LJ, Clifton PM, Noakes M, Brinkworth GD. 2012. Effects of energy-restricted high-protein, low-fat compared with standard-protein, low-fat diets: a meta-analysis of randomized controlled trials. Am J Clin Nutr 96(6):1281–1298. https://doi.org/10.3945/ajcn.112.044321 [abs, via subagent]
