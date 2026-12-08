'use strict';

// Builds functions/coach_evidence.md, the evidence bundle in the coach's
// system prompt, from docs/fitness/evidence.md (docs/ is not deployed). It
// keeps the Summary without its first point, the check-in rules of §1.4
// without the stop and pacing bullets, and §2 to §8; it drops the intro, the
// rest of §1, §9 and the References.
// Run: node functions/tools/coach-evidence.js (writes the file);
// coach_talk.test.js checks the committed file equals buildEvidence().

const fs = require('node:fs');
const path = require('node:path');

const SOURCE = path.join(__dirname, '..', '..', 'docs', 'fitness', 'evidence.md');
const TARGET = path.join(__dirname, '..', 'coach_evidence.md');

// The lines from the heading matching [start] up to, not including, the next
// heading matching [end].
function between(lines, start, end) {
  const from = lines.findIndex((l) => start.test(l));
  if (from < 0) throw new Error(`No heading ${start}`);
  const rel = lines.slice(from + 1).findIndex((l) => end.test(l));
  return lines.slice(from, rel < 0 ? lines.length : from + 1 + rel);
}

// Drops each top-level bullet starting with one of [prefixes], with the
// indented lines under it.
function dropBullets(lines, prefixes) {
  const out = [];
  let dropping = false;
  for (const line of lines) {
    if (/^- /.test(line)) dropping = prefixes.some((p) => line.startsWith(p));
    else if (!/^\s+\S/.test(line)) dropping = false;
    if (!dropping) out.push(line);
  }
  return out;
}

function trimRules(lines) {
  while (lines.length && /^(\s*|---)$/.test(lines[lines.length - 1])) lines.pop();
  return lines;
}

function buildEvidence(source = fs.readFileSync(SOURCE, 'utf8')) {
  const lines = source.split('\n');
  const summary = between(lines, /^## Summary/, /^## 1\. /).filter((l) => !/^1\. /.test(l));
  const checkIns = dropBullets(between(lines, /^### 1\.4 /, /^## 2\. /), [
    '- **STOP and see a doctor:**',
    '- **Move to PACING',
  ]);
  const body = between(lines, /^## 2\. /, /^## 9\. /);
  const parts = [summary, checkIns, body].map((p) => trimRules([...p]).join('\n'));
  return `${parts.join('\n\n')}\n`;
}

if (require.main === module) {
  fs.writeFileSync(TARGET, buildEvidence());
  console.log(`Wrote ${path.relative(process.cwd(), TARGET)}`);
}

module.exports = { SOURCE, TARGET, buildEvidence };
