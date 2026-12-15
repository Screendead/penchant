# Mood capture and whole-life causal model: prior art survey

Written 2026-12-15 for the mood-tracker planning. Untracked, deliberately outside the public Penchant repo.

**Not legal advice.** This is an engineer's survey from web search, not a patentability opinion or a freedom-to-operate
search. A patent attorney decides novelty and inventive step, and a professional search (USPTO, EPO, Google Patents
full text by CPC class) would find filings this did not. Where a line says "inferred", it is my reading, not a source.

## 0. Two things to know before anything else

1. **Penchant's own public repo is prior art against Jack.** `docs/architecture/insights.md` (public) already
   discloses: reading Apple State of Mind valence as an outcome, per-person floors from the person's own SD,
   false-discovery-controlled habit-to-health comparisons with weekday, trend and day-before held fixed, calendar
   features as causes, cycle phase held fixed, and seeded randomised "none after 18:00" self-experiments with a Welch
   interval. Anything already pushed is public. The US allows a 1-year grace period for the inventor's own disclosure;
   Europe (EPO) has essentially none. Any new design must stay off GitHub until a filing (or a decision not to file).
2. **US software patents face Alice/§101.** Claims that read as "apply statistics to personal data" are routinely
   rejected as abstract ideas. What survives tends to be a specific technical mechanism (a particular data structure,
   sensor or UI interaction, or a concrete improvement to how the device works), not the idea of finding causes.
   (General knowledge of US practice; confirm with the attorney.)

## (a) Mood capture richer than a 0-5 scale

| Thing | What it does | What it lacks |
|---|---|---|
| **Plutchik's wheel** (1980) | 8 primary emotions in opposing pairs; intensity rises toward the centre; adjacent pairs blend (joy + trust = love). [positivepsychology.com](https://positivepsychology.com/emotion-wheel/), [Six Seconds PDF](https://www.uvm.edu/~mjk/013%20Intro%20to%20Wildlife%20Tracking/Plutchik's%20Wheel%20of%20Emotions%20-%202017%20Update%20_%20Six%20Seconds.pdf) | Theory of basic emotions, not a logging UI; too many rings for a phone; no energy axis; no link to data. |
| **Parrott's hierarchy** (2001) | ~6 primary, ~25 secondary, 100+ tertiary words in a tree. (General knowledge; not confirmed by these searches.) | A vocabulary list; drilling three levels is slow; no dimensional value to compute on. |
| **Junto wheel** | Redrawn wheel, 102 second- and third-order words, simplest of the common layouts. [WEF](https://www.weforum.org/stories/2021/04/what-is-the-best-way-to-visualise-human-emotion/) | Static poster; unusable at full density on a small screen; no intensity or energy; no data model. |
| **Russell circumplex / Affect Grid** (1980; Russell, Weiss & Mendelsohn 1989) | Two axes, pleasure and arousal; one tap on a 9x9 grid. Reliable and valid, but "little specificity" between qualities of affect (Killgore 1998). [Aalto](https://experience.aalto.fi/affect-grid-2-2-2-2/), [Arizona](https://experts.arizona.edu/en/publications/the-affect-grid-a-moderately-valid-nonspecific-measure-of-pleasur/), [Wisconsin ARC](https://arc.psych.wisc.edu/self-report/affect-grid-agrid/) | Two numbers lose what kind of feeling it was (anger and fear sit together). Quantified Self notes a bipolar grid cannot show mixed feelings. [QS](https://quantifiedself.com/blog/measuring-mood-current-resea/) |
| **Yale Mood Meter / How We Feel** (Brackett, nonprofit) | Circumplex split into four colour quadrants (pleasantness x energy), then pick a word from a grid; 144 words in the app; strategies to regulate; built for RULER. [Yale Medicine](https://medicine.yale.edu/news-article/the-how-we-feel-app-helping-emotions-work-for-us-not-against-us/), [App Store](https://apps.apple.com/app/how-we-feel/id1562706384), [marcbrackett.com](https://marcbrackett.com/how-we-feel-app-3/) | **Closest UI prior art to a "wheel easy on a small screen":** quadrant-then-word two-step already exists. Lacks: intensity separate from energy, multiple simultaneous feelings weighted, any link to wearables, habits, food or training beyond simple context tags; no causal analysis. |
| **Apple State of Mind** (HealthKit `HKStateOfMind`, iOS 18) | Kind (momentary emotion or daily mood), valence -1..1 on a slider whose shape changes, many labels, many associations (work, family, identity, ...). Third-party apps can read and write it with HealthKit authorisation; free-text context appears unreadable. [WWDC24 10109](https://developer.apple.com/videos/play/wwdc2024/10109/), [dev forum](https://developer.apple.com/forums/thread/824227), [Watch guide](https://support.apple.com/guide/watch/apd7de0f5610/watchos) | No arousal/energy axis stored; labels unweighted; analysis is display only. Penchant already reads its valence (public, insights.md). **Writing Penchant's richer entry back as an HKStateOfMind (valence + labels + associations) is possible but lossy.** |
| **Apple patent: "User interfaces for logging and interacting with emotional valence data"** WO2024253918A1, US 18/669,677 (US20240402889A1), priority 2023-06-04. Claims a shape whose appearance represents valence, text naming the valence range, changing on input; a chart of logged values with sub-period values. [Google Patents](https://patents.google.com/patent/WO2024253918) | Google lists the WO record as "Ceased" (its assumption; PCT phase ending is normal). A USPTO PDF link (`image-ppubs.uspto.gov/.../12669922`) suggests a granted US patent from this family may exist: **unverified, the attorney must check.** Any valence picker whose shape morphs with value sits near it. |
| **Daylio** | 5-face mood + activity icons in two taps; charts, year in pixels, mood-by-activity averages. [App Store](https://apps.apple.com/us/app/daylio-journal-mood-tracker/id1194023242), [daylio.net](https://daylio.net/) | 5-point scale; marginal averages only, no lag, no confounding, no direction. |
| **Bearable** | Mood, energy, symptoms, unlimited custom factors; "Effect on symptom" lists factors that correlate. Method undisclosed. [App Store](https://apps.apple.com/app/bearable/id1482581097), [support](https://bearable.app/support-archive/page/8/) | Pairwise correlation; no lags or adjustment disclosed; factors only as causes of symptoms (one direction). |
| **Finch** | Pet-gamified self-care, mood check-ins. | Little analysis by design. |
| **Moodfit** | CBT tools plus mood logging. (Not confirmed by search.) | Not surveyed in depth. |
| **Exist.io** | Daily 1-5 mood by nightly prompt; tags; pulls many services; pairwise correlations shown with "correlation is not causation". [kb](https://kb.exist.io/article/37-what-are-correlations), [mood](https://exist.io/about/mood/) | One rating a day (users complain); same-day pairwise correlations; months to useful results. |
| **Experience sampling / EMA** | Repeated momentary prompts in daily life; foundation of idiographic research. Adaptive EMA exists: skip low-information questions ("Ask Less, Learn More", ACM IMWUT 2024), learned timing (EMA-E4B preprint), context-aware delivery (WSU 2019); patent US 11019005 "Proximity triggered sampling". [PMC11633767](https://pmc.ncbi.nlm.nih.gov/articles/PMC11633767/), [arXiv 2609.06269](https://arxiv.org/html/2609.06269), [WSU](https://eecs.wsu.edu/~cook/pubs/jbi19.pdf), [USPTO 11019005](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/11019005) | Adaptive EMA targets survey length or response rate, not uncertainty in a causal model across many life streams (inferred from abstracts). |
| **Emotional granularity** | Finer distinctions between emotions associate with wellbeing; differentiating both within and across categories predicts best (Erbas et al. 2019, six datasets); training differentiation can help. [UvA PDF](https://pure.uva.nl/ws/files/34194610/_15_4_2019_Emotion_di.pdf), [Frontiers editorial](https://pmc.ncbi.nlm.nih.gov/articles/PMC9714615/), [Kashdan et al. 2015](https://www.psychologicalscience.org/journals/current-directions/0963721414550708/) | Measured from ESM ratings as an outcome; I found no consumer app that measures a person's own granularity over time and feeds it back (inferred; How We Feel teaches vocabulary but publishes no such metric). |

## (b) Personal multi-stream analysis

| Thing | What it does | What it lacks |
|---|---|---|
| **Whoop Journal / Monthly Performance Assessment** | Yes/no behaviours vs next-day recovery; adjusts for sleep, workouts and other logged behaviours; buckets effects; needs 5 yes and 5 no in 90 days. [Whoop](https://www.whoop.com/thelocker/monthly-performance-assessment), [enhanced](https://whoop.com/eu/en/thelocker/monthly-performance-assessment-now-features-enhanced-recovery-analysis) | Behaviour -> recovery only (one direction, one outcome family); no feedback loops; mood not a first-class node. |
| **Oura tags, Discovery Hub, Advisor** | Tags vs HRV, RHR, sleep stages; "community discoveries" are population averages; Advisor is an LLM over the data. [Oura support](https://support.ouraring.com/hc/articles/30697762898323), [Advisor](https://ouraring.com/blog/how-to-use-oura-advisor/) | Excludes custom tags; population, not personal; one direction (tag -> biometric). |
| **Gyroscope** | Health score, AI coach, "Labs" experiments tracking correlations. [Gyroscope newsletter](https://gyrosco.pe/timeline/2023-04-25/gyroscope-newsletter-april/), [AI](https://gyrosco.pe/ai) | Method undisclosed; correlations around an experiment. |
| **Google PH-LLM, PHIA, Personal Health Agent, Fitbit coach** | LLM agents doing code-based numerical analysis of wearable data; multi-agent (data scientist, domain expert, coach); PH-LLM suggests "potential causal factors" for sleep. [Google Research PHA](https://research.google/blog/the-anatomy-of-a-personal-health-agent/), [PH-LLM arXiv](https://arxiv.org/html/2406.06464v3), [Fitbit coach](https://research.google/blog/how-we-are-building-the-personal-health-coach/) | **LLM coach over personal data is now common and heavily published by Google.** Causality is narrated by the LLM, not estimated by a model with stated uncertainty. |
| **n-of-1 trials, StudyU / StudyMe** | Randomised within-person crossover; consumer app guides non-experts to design their own. [StudyU arXiv](https://arxiv.org/abs/2108.00320), [StudyMe Trials 2022](https://trialsjournal.biomedcentral.com/counter/pdf/10.1186/s13063-022-06893-7.pdf), [mHealth n-of-1 2020](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC7336867/) | User picks the question; nothing chooses which experiment is most worth running; one cause, one outcome at a time. |
| **Micro-randomised trials / JITAIs (HeartSteps)** | Randomise each decision point; estimate causal and context-moderated effects; HeartSteps V2 uses an online RL policy. [PMC6401341](https://pmc.ncbi.nlm.nih.gov/articles/PMC6401341), [MRT arXiv](https://arxiv.org/pdf/2107.03544.pdf) | Optimises delivery of one intervention for a reward, not learning the structure of a person's system. |
| **Digital twins / adaptive n-of-1 with LLM priors** (AAAI 2026) | Population model gives priors; when confidence is low, triggers an individual n-of-1 trial; Bayesian update. [arXiv 2601.03482](https://arxiv.org/html/2601.03482v1) | **Very close to "run an experiment where the model is unsure".** Published 2026, so prior art. Single intervention-outcome pairs, not a whole-life graph. |
| **Model-Twin Randomisation (MoTR); IV for n-of-1 (I-STOP-AFib)** | Individual recurring treatment effects from wearable data (g-formula under serial interference); instrumental-variable effects. [MoTR](https://arxiv.org/pdf/2208.00739), [IV n-of-1](https://arxiv.org/pdf/2306.14019), [counterfactual n-of-1](https://www.researchgate.net/publication/319164989_Causal_Analysis_of_Self-tracked_Time_Series_Data_Using_a_Counterfactual_Framework_for_N-of-1_Trials) | One exposure at a time. |
| **Granger causality / VAR** | Lagged predictability; e.g. wearable sleep score Granger-causes depressed and anxious mood. [arXiv 2510.02511](https://arxiv.org/pdf/2510.02511) | Linear, needs regular sampling, confounded by unobserved drivers; predictability is not intervention. |
| **Idiographic networks, graphicalVAR, mlVAR** | Per-person temporal and contemporaneous networks from ESM; multilevel pooling; FINA. [Epskamp PMC5952299](https://pmc.ncbi.nlm.nih.gov/articles/PMC5952299), [feasibility](https://dare.uva.nl/id/ab3510fd-0d06-41f3-b59d-c992d62ac031), [robustness 2025](https://link.springer.com/article/10.1007/s10608-025-10708-9) | **The academic version of "everything affects everything, per person" for mood items already exists.** Needs ~50-100+ evenly spaced points; mood items only, rarely mixed with wearables, meals, training; unstable estimates. |
| **PCMCI / PCMCI+ (Tigramite)** | Conditional-independence causal discovery with lags on large nonlinear time series; PCMCI+ adds same-time links. [Runge 2019 Sci Adv](https://pmc.ncbi.nlm.nih.gov/articles/PMC6881151), [PCMCI+](https://arxiv.org/pdf/2003.03685), [multi-dataset latent contexts](https://arxiv.org/pdf/2306.12896) | Built for climate-scale series; assumes regular sampling and causal sufficiency; low power on ~90-365 daily points with many variables (inferred, standard caveat). |
| **Convergent cross mapping** (Sugihara 2012) | Causality in weakly coupled deterministic nonlinear systems. Fails on short, noisy series and under strong coupling. [Mønster 2016](https://arxiv.org/pdf/1603.01155), [CCS 2021](https://www.nature.com/articles/s41598-021-98864-2), [Latent CCM](https://www.iclr.cc/virtual/2021/poster/2939) | Wrong fit for noisy, short, irregular personal data. |
| **Dynamic Bayesian networks, state-space models** | Latent state evolving over time with observations; handles irregular, missing data; Kalman / particle filtering. (General knowledge; not searched for personal-health applications here.) | Structure usually hand-specified; learning structure on short series is hard. |
| **Personalised dynamic causal graphs (research 2026)** | PerCaM-Health: personalised dynamic causal graphs for health reasoning; neuro-symbolic causal discovery over daily behaviour embeddings with mood and stress nodes (Sci Rep 2026). [arXiv 2605.07267](https://arxiv.org/pdf/2605.07267), [Nature Sci Rep](https://www.nature.com/articles/s41598-026-55866-2), [counterfactual wearables 2508.14432](https://arxiv.org/pdf/2508.14432) | **These are the nearest prior art to the analysis Jack asked for**, published 2025-26. The authors call edge scores model-derived, not interventional. None I found close the loop by choosing experiments or prompts from graph uncertainty, or feed a coach. Read them in full before claiming anything. |

### Patents found (thin search; the attorney's search will find more)

- WO2024253918A1 / US20240402889A1, Apple: valence-logging UI (above).
- WO2013088307A1: history log of user's activities and associated emotional states, correlated to drive recommendations. [Google Patents](https://patents.google.com/patent/WO2013088307A1/en)
- US20200245949: forecasting mood changes from digital biomarkers (passive phone data). [Justia](https://patents.justia.com/patent/20200245949)
- US20230411008: AI/ML on mobile inputs including self-reported mood to diagnose medical issues. [Justia](https://patents.justia.com/patent/20230411008)
- US 11019005: proximity-triggered experience sampling. [USPTO](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/11019005)
- Meta, published 2026-07-02: wearable inferring emotion from synchronised multimodal timelines. [AI Weekly](https://aiweekly.co/alerts/meta-patent-describes-wearable-that-tracks-user-emotions)
- I found no patent claiming adaptive self-experimentation chosen by causal-graph uncertainty. Absence in a web search means little.

## What is already common (do not expect to patent)

- Any emotion wheel, layered word wheel, quadrant-then-word picker, valence-arousal grid or slider; mood words with
  colours; "how intense" sliders. (Plutchik, Junto, Mood Meter, How We Feel, Affect Grid, Apple.)
- Tagging context/causes (associations) on a mood entry. (Apple, How We Feel, Daylio, Bearable.)
- Correlating mood or symptoms with activities, sleep, weather. (Daylio, Bearable, Exist, WO2013088307.)
- Behaviour -> recovery adjusted for other logged behaviours. (Whoop.)
- An LLM coach reading wearable data and doing code-based analysis. (Google PHA/PHIA, Fitbit, Oura Advisor, Gyroscope.)
- Per-person VAR / network models of mood, Granger tests, PCMCI on personal data. (Academic.)
- Randomised self-experiments, MRTs, bandit/RL intervention timing, "trigger an n-of-1 when confidence is low". (StudyMe, HeartSteps, AAAI 2026.)
- Adaptive EMA that skips low-information questions. (IMWUT 2024.)
- On-device analysis for privacy, as an idea.
- Penchant's already-public pieces (section 0).

## Gaps where a new combination could sit (inferred; for the attorney to test)

1. **One person-level model across heterogeneous clocks.** Prior work runs on one sampling grid (daily or ESM beeps).
   A model that takes events (habit uses, meals, sets), momentary states (mood entries at irregular times), nightly
   physiology, daily totals and calendar spans on their native timescales, with mood as both cause and effect and
   feedback loops allowed, plus a stated uncertainty per edge and lag, is not something I found shipped. The research
   (PerCaM-Health, Sci Rep 2026) is near, so novelty would have to sit in the specific mechanism.
2. **Mood as a measured latent, not a number.** Treating each wheel entry (several weighted words, energy, intensity)
   as noisy observations of a small latent affect state, with the word-to-dimension mapping learned for this person,
   so a sparse wheel tap and a full entry update the same state. I found granularity research and circumplex scoring,
   but no product that learns a person's own emotion space and uses it as model nodes.
3. **Closing the loop on uncertainty: what to ask and what to test.** Choosing (a) when to prompt for a mood entry
   and which part of the wheel to offer, and (b) which self-experiment to propose, by expected information gain on the
   person's causal graph, under a burden budget. Adaptive EMA (survey length) and confidence-triggered n-of-1
   (single pair) exist separately; graph-level active causal learning driving both capture and experiments in a
   consumer app was not found.
4. **Granularity as a tracked outcome.** Measuring a person's emotional differentiation over time from their own
   entries and putting it in the same model (does training, sleep or a habit change how finely they feel?). Not found
   in products.
5. **Coach constrained by the graph.** The coach reads edges with confidence and may only assert effects the model
   supports, proposes the experiments the model wants, and its own suggestions become randomised interventions that
   update the model. LLM coaches exist; a coach whose claims are gated by an estimated causal graph and whose advice
   doubles as experimental design was not found (inferred).
6. **Small-screen wheel mechanics.** The idea of a wheel is unpatentable, but a specific interaction (e.g. a
   radial gesture that sets family, word and intensity in one stroke, or rings that reorder by the person's own
   learned usage) could be a design patent or narrow utility claim. Check Apple's valence-shape claims first.

Strongest-looking candidate (inferred): 1 + 2 + 3 together as one concrete pipeline, claimed as a specific technical
method (data structures, update rules, the prompt/experiment scheduler), not as "find what affects mood".

## Sources not yet read in full (read before filing)

- Apple US20240402889A1 claims and whether `12669922` is its grant.
- PerCaM-Health (arXiv 2605.07267) and the Sci Rep 2026 causal-discovery-for-digital-phenotyping paper.
- AAAI 2026 adaptive digital twins (arXiv 2601.03482).
- Bearable's and Whoop's methods (undisclosed publicly).
