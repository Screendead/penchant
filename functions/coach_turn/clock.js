'use strict';

// The local date and time of [ms] in [timeZone] as 'YYYY-MM-DD' and 'HH:MM'; UTC when the zone is unknown.
function localNow(ms, timeZone) {
  let parts;
  try {
    parts = new Intl.DateTimeFormat('en-CA', {
      timeZone, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
    }).formatToParts(new Date(ms));
  } catch {
    return localNow(ms, 'UTC');
  }
  const get = (type) => parts.find((p) => p.type === type).value;
  return { day: `${get('year')}-${get('month')}-${get('day')}`, time: `${get('hour')}:${get('minute')}` };
}

module.exports = { localNow };
