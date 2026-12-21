export const meta = {
  name: 'constitution-audit',
  description: 'Audit Penchant code against CONSTITUTION.md: each owner brings one area into line and commits; nothing is only reported',
  whenToUse: 'Between waves, when no other worker edits the code: every few waves, or when the suite or the code has grown. Args: {base: "<ref>", tag: "<short id, e.g. a1>"}. Then open each branch as a PR and merge under CLAUDE.md.',
  phases: [{ title: 'Audit', detail: 'nine owners, one area each, fixing in their own worktree' }],
}
const base = (args && args.base) || 'origin/rebuild'
const tag = (args && args.tag) || 'a1'
const REPO = '~/development/tracker'
const ROOT = '~/development/tracker-worktrees'
const common = (name) => `
You are a senior owner at the studio making Penchant, a habit journal for iPhone and Apple Watch in Swift (the \`rebuild\` branch) over Firebase: the app in App/, packages in Packages/ (Wire, Store, Engine, CoachPhone, Kit), tools in tools/. Read CONSTITUTION.md first, then CLAUDE.md's hard rules, then the global code rule: comments state constraints the code cannot show, and nothing else; an abstraction exists only to remove a repeated idea; notes and analysis stay out of tracked files unless they are a document someone asked for.

Your piece: bring one area of the code into line with the constitution and that rule. You fix what you find and commit it; nothing is only reported. You are not reviewing anyone: you own this area's fitness now.

Set up: from ${REPO} run \`git worktree add -b agent/${name} ${ROOT}/${name} ${base}\` with the Bash sandbox disabled; work only in ${ROOT}/${name}. Run git add and git commit, \`swift test\`, \`xcodegen\` and \`xcodebuild\` with the sandbox disabled (the sandbox cannot write the repository's git metadata, and the Swift tools run their own sandbox). Commit as you go (plain messages, no attribution, no model names); do not push or open a PR. Do not edit CONSTITUTION.md, HANDOVER.md, docs/rebuild/plan/, tech-debt/, ideas/, functions/, fixtures/, test/, tests/firestore-rules/, firestore.rules or firestore.indexes.json. Other owners audit other areas at the same time: stay in yours.

Never contact production and never install anything on Jack's iPhone. Heavy commands run once, at the end, not in a loop: nine owners share Jack's Mac. Trash, never rm.

Behaviour must not change. Prove it the cheapest way that could fail, once at the end: a package's owner runs \`swift test --package-path Packages/<name>\`; every other owner runs \`xcodegen generate\` and \`xcodebuild build-for-testing -project Penchant.xcodeproj -scheme Penchant -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO -quiet\`. For a change to what draws, render it before and after (\`tools/render-screens.sh $TMPDIR/${name}/before|after <name-prefix>\`) and look with Read.

Hand-in: what you removed or changed and why, in numbers where they exist (tests, lines, seconds); anything you judged should stay against first appearance and why; what you left, with the reason; commit ids.
`
const testOwner = (files) => `YOUR AREA: these tests: ${files}. The constitution: "The eye is the test." Time them first, once. For each test decide: does it guard something the eye cannot see (rules, sealing and the journal key, backup and restore, stored-document parsing, migrations, query shapes and indexes, writes that must settle or surface, what leaves the device, the statistics behind Insights, a crash) that would be costly to break unnoticed? Keep those, made fast. Delete tests that only prove a piece was done, pin a layout, copy string or today's numbers the eye already checks, duplicate another test, or are stale or skipped for good; merge near-duplicates; cut the cost of slow ones without losing what they guard. Tests of the rules, the crypto and the journal key are never deleted: make them faster at most. Report the before and after count and time.`
const codeOwner = (area) => `YOUR AREA: ${area}. Read every file. Remove comments that narrate, restate the code, record history ("was", "before", "now", "used to", a PR, round or milestone number with no constraint), or hold analysis; keep and sharpen those stating a constraint the code cannot show. Remove dead code (unused types, functions, parameters, properties, flags, branches no caller reaches: prove with a search across App/, Packages/, Surfaces/, Widgets/, Watch/, WatchWidgets/ and the test folders), and abstractions that wrap one use. Code that only tests call stays this run, since test files belong to other owners. Do not rename for taste; never change a stored field name, a collection name, an App Group or Watch wire format, a route, or anything read from disk or Firestore.`
const parts = {
  [`${tag}-store-tests`]: testOwner('Packages/Store/Tests/'),
  [`${tag}-store-code`]: codeOwner('Packages/Store/Sources/. This is the journal\'s data and its encryption: a removal must be provably unreachable, never judged likely so'),
  [`${tag}-engine-tests`]: testOwner('Packages/Engine/Tests/'),
  [`${tag}-engine-code`]: codeOwner('Packages/Engine/Sources/'),
  [`${tag}-packages-tests`]: testOwner('Packages/Wire/Tests/, Packages/CoachPhone/Tests/, Packages/Kit/Tests/; run swift test for each of the three'),
  [`${tag}-packages-code`]: codeOwner('Packages/Wire/Sources/, Packages/CoachPhone/Sources/, Packages/Kit/Sources/; run swift test for each of the three'),
  [`${tag}-app-tests`]: testOwner('the Swift files under tests/ (the PenchantTests target; never tests/firestore-rules/), Renders/ and UITests/. Renders and the UI-test clips exist to put screens in front of the eye: they stay as tools for it but must cost next to nothing in CI. Prove with one `xcodebuild test-without-building -only-testing:PenchantTests` on an available iPhone Simulator after the build'),
  [`${tag}-app-code`]: codeOwner('App/'),
  [`${tag}-platform-tools`]: `${codeOwner('Surfaces/, Widgets/, Watch/, WatchWidgets/, ScreenTime/ (Swift only, never project.yml, plists or entitlements)')} Also tools/: delete scripts nothing uses any more (search the repo, the docs, .github/ and .claude/ for callers; a pitch or trial write-up is history, not a caller). And CLAUDE.md's Layout and Commands sections: make them match the code, cut repeats.`,
}
const picks = {
  // Opus at high: the journal's safety tests, where a wrong deletion is costly and subtle.
  [`${tag}-store-tests`]: ['opus', 'high'],
  // Opus: crypto and data code, where a removed line can change what is stored or sealed.
  [`${tag}-store-code`]: ['opus', 'medium'],
  // Opus: which tests guard real risk is judgement a plausible wrong deletion would hide; medium: one bounded set each.
  [`${tag}-engine-tests`]: ['opus', 'medium'],
  [`${tag}-packages-tests`]: ['opus', 'medium'],
  [`${tag}-app-tests`]: ['opus', 'medium'],
  // Sonnet: comment and dead-code removal is checked by the compiler and a search; medium: many files to read.
  [`${tag}-engine-code`]: ['sonnet', 'medium'],
  [`${tag}-packages-code`]: ['sonnet', 'medium'],
  [`${tag}-app-code`]: ['sonnet', 'medium'],
  // Sonnet: unused scripts and stale docs are found by searching; medium: broad but shallow.
  [`${tag}-platform-tools`]: ['sonnet', 'medium'],
}
phase('Audit')
const results = await parallel(Object.keys(parts).map(name => () =>
  agent(common(name) + parts[name], { label: name, phase: 'Audit', model: picks[name][0], effort: picks[name][1] })
    .then(r => ({ name, branch: `agent/${name}`, report: r }))))
return results.filter(Boolean)
