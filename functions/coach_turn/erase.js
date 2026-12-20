// The Swift erase's step after it deletes keys/{uid}: removes allowances/{uid},
// which the rules let no client delete. Refused while the key still exists, so
// a person cannot reset their own daily allowance by calling it.
async function eraseAllowance(uid, db) {
  if (typeof uid !== 'string' || uid === '') return 'unauthenticated';
  const key = await db.collection('keys').doc(uid).get();
  if (key.exists) return 'keyPresent';
  await db.collection('allowances').doc(uid).delete();
  return null;
}

module.exports = { eraseAllowance };
