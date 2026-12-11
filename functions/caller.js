'use strict';

// Whether a callable's caller may use Claude: signed in with a verified
// email, or with Sign in with Apple linked, never a guest. [auth] is the
// request's auth context. Firebase counts an Apple ID's email as always
// verified, but an email-and-password account that links Apple keeps its own
// address and claim, so the Apple identity itself is what counts.
function verifiedCaller(auth) {
  const token = auth && auth.token;
  if (token == null || typeof token !== 'object') return false;
  const provider = token.firebase && token.firebase.sign_in_provider;
  if (provider === 'anonymous') return false;
  return token.email_verified === true || hasAppleIdentity(token);
}

function hasAppleIdentity(token) {
  const identities = token.firebase && token.firebase.identities;
  if (identities == null || typeof identities !== 'object') return false;
  const apple = identities['apple.com'];
  return Array.isArray(apple) && apple.length > 0;
}

module.exports = { verifiedCaller };
