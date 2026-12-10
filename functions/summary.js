'use strict';

// The same middle as typicalQuantity in lib/data/dial_layout.dart, so a stored
// typical and the app's own fallback agree on the same entries.
function typicalQuantity(quantities) {
  const sorted = quantities.filter((q) => q > 0).sort((a, b) => a - b);
  if (sorted.length === 0) {
    return 1;
  }
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
}

// Activities as { viceID, quantity }. Only viceID and quantity are read: under
// end-to-end encryption habit names and units are sealed, amounts are not.
function summarise(activities) {
  const byVice = new Map();
  for (const { viceID, quantity } of activities) {
    if (typeof viceID !== 'string' || viceID === '') continue;
    if (typeof quantity !== 'number' || !Number.isFinite(quantity) || quantity <= 0) continue;
    let list = byVice.get(viceID);
    if (!list) {
      list = [];
      byVice.set(viceID, list);
    }
    list.push(quantity);
  }
  const vices = {};
  for (const [viceID, quantities] of byVice) {
    vices[viceID] = { typical: typicalQuantity(quantities), count: quantities.length };
  }
  return vices;
}

const PAGE = 500;
// 20,000 entries a user in 90 days; past it the summary covers the newest.
const MAX_PAGES = 40;

// One query a user over the window, paged on the activities (ownerID asc,
// createdAt desc) index the app's day query already uses. createdAt is selected
// because startAfter reads the ordering field from the last snapshot.
async function recentActivities(db, uid, since) {
  const rows = [];
  let last = null;
  for (let pages = 0; pages < MAX_PAGES; pages++) {
    let q = db
      .collection('activities')
      .where('ownerID', '==', uid)
      .where('createdAt', '>=', since)
      .orderBy('createdAt', 'desc')
      .select('viceID', 'quantity', 'createdAt')
      .limit(PAGE);
    if (last) q = q.startAfter(last);
    const page = await q.get();
    for (const doc of page.docs) {
      rows.push({ viceID: doc.get('viceID'), quantity: doc.get('quantity') });
    }
    if (page.size < PAGE) return { rows, truncated: false };
    last = page.docs[page.size - 1];
  }
  return { rows, truncated: true };
}

module.exports = { recentActivities, summarise, typicalQuantity };
