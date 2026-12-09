'use strict';

// Builds functions/coach_evidence.md, the evidence bundle in the coach's
// system prompt, from docs/fitness/evidence.md (docs/ is not deployed). It
// keeps the Summary without its first point, then everything from §1.2 up to
// §14 (Could not source), less §3.3 (the default track's machine-readable
// plan, which the §3.2 table already states). It drops the intro, §1.1 (the
// note that there is no gate), §14 and the References.
// Run: node functions/tools/coach-evidence.js (writes the file);
// coach_talk.test.js checks the committed file equals buildEvidence().

const fs = require('node:fs');
const path = require('node:path');

const SOURCE = path.join(__dirname, '..', '..', 'docs', 'fitness', 'evidence.md');
const TARGET = path.join(__dirname, '..', 'coach_evidence.md');

// The index of the first line matching [re] at or after [from].
function find(lines, re, from = 0) {
  const i = lines.findIndex((l, n) => n >= from && re.test(l));
  if (i < 0) throw new Error(`No heading ${re}`);
  return i;
}

function trimRules(lines) {
  while (lines.length && /^(\s*|---)$/.test(lines[lines.length - 1])) lines.pop();
  return lines;
}

function buildEvidence(source = fs.readFileSync(SOURCE, 'utf8')) {
  const lines = source.split('\n');
  const summaryAt = find(lines, /^## Summary/);
  const summary = lines
    .slice(summaryAt, find(lines, /^## 1\. /, summaryAt))
    .filter((l) => !/^1\. /.test(l));
  const bodyAt = find(lines, /^### 1\.2 /);
  const planAt = find(lines, /^### 3\.3 /, bodyAt);
  const strengthAt = find(lines, /^## 4\. /, planAt);
  const endAt = find(lines, /^## 14\. /, strengthAt);
  const parts = [summary, lines.slice(bodyAt, planAt), lines.slice(strengthAt, endAt)];
  return `${parts.map((p) => trimRules([...p]).join('\n')).join('\n\n')}\n`;
}

if (require.main === module) {
  fs.writeFileSync(TARGET, buildEvidence());
  console.log(`Wrote ${path.relative(process.cwd(), TARGET)}`);
}

module.exports = { SOURCE, TARGET, buildEvidence };
