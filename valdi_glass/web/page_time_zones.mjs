// The time zones of the browser as the files that a system has for them (TZif, RFC 9636), for an app
// module's C library and Foundation: a date formatter knows a zone from its file only.
//
//   timeZoneNames()        the zones that the browser knows, the reader's own among them
//   readersTimeZone()      the reader's own
//   timeZoneFile(name)     -> bytes; asks the browser some thousand times, so only for a zone that is read

const DAY = 86400;
// Before 1900 zones had the time of their own sun; what is after the last year goes on as it was.
const FIRST = Date.UTC(1900, 0, 1) / 1000, LAST = Date.UTC(2100, 0, 1) / 1000;
// No zone is known to have changed twice within less.
const STEP = 20 * DAY;

export const readersTimeZone = () => Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC';
export const timeZoneNames = () => [...new Set([...(Intl.supportedValuesOf?.('timeZone') ?? []), 'UTC', readersTimeZone()])];

/** What is said of a moment there: how far it is ahead of UTC in seconds, and its short name. */
function askerOf(name) {
  const clock = new Intl.DateTimeFormat('en-US', { timeZone: name, hourCycle: 'h23', era: 'short', year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: 'numeric', second: 'numeric' });
  const label = new Intl.DateTimeFormat('en-US', { timeZone: name, timeZoneName: 'short' });
  return {
    offset(seconds) {
      const at = Object.fromEntries(clock.formatToParts(seconds * 1000).map(({ type, value }) => [type, Number(value)]));
      return Date.UTC(at.year, at.month - 1, at.day, at.hour, at.minute, at.second) / 1000 - seconds;
    },
    label(seconds, offset) {
      const short = label.formatToParts(seconds * 1000).find(({ type }) => type === 'timeZoneName').value;
      if (/^[A-Z]{3,5}$/.test(short)) return short;
      const minutes = Math.round(Math.abs(offset) / 60), two = (number) => String(number).padStart(2, '0');
      return `${offset < 0 ? '-' : '+'}${two(Math.floor(minutes / 60))}${minutes % 60 ? two(minutes % 60) : ''}`;
    },
  };
}

export function timeZoneFile(name) {
  const asks = askerOf(name);
  const changes = [];
  let before = asks.offset(FIRST);
  const first = before;
  for (let at = FIRST; at < LAST; at += STEP) {
    const next = asks.offset(at + STEP);
    if (next === before) continue;
    let same = at, other = at + STEP;
    while (other - same > 1) {
      const middle = Math.floor((same + other) / 2);
      if (asks.offset(middle) === before) same = middle; else other = middle;
    }
    changes.push({ at: other, offset: next });
    before = next;
  }

  const kinds = [], labels = [];
  const kind = (at, offset, isSummer) => {
    const text = asks.label(at, offset);
    if (!labels.includes(text)) labels.push(text);
    const place = kinds.findIndex((known) => known.offset === offset && known.isSummer === isSummer && known.text === text);
    return place >= 0 ? place : kinds.push({ offset, isSummer, text }) - 1;
  };
  kind(FIRST, first, false);
  const places = changes.map(({ at, offset }, index) => {
    // Summer time ends within the year, and what comes after it is an hour behind.
    const next = changes[index + 1];
    return kind(at, offset, next !== undefined && next.offset === offset - 3600 && next.at - at < 300 * DAY);
  });

  const letters = labels.map((label) => `${label}\0`).join('');
  // Twice: once with nothing in it for readers that know 32 bits only, and once with everything.
  const HEAD = 44, body = changes.length * 9 + kinds.length * 6 + letters.length;
  const file = new Uint8Array(HEAD + 7 + HEAD + body + 2), view = new DataView(file.buffer);
  const head = (at, counts) => {
    file.set(new TextEncoder().encode('TZif2'), at);
    counts.forEach((count, index) => view.setUint32(at + 20 + index * 4, count));
  };
  const writeKind = (at, { offset, isSummer, text }) => {
    view.setInt32(at, offset);
    file[at + 4] = isSummer ? 1 : 0;
    file[at + 5] = labels.slice(0, labels.indexOf(text)).reduce((sum, label) => sum + label.length + 1, 0);
  };
  head(0, [0, 0, 0, 0, 1, 1]);
  writeKind(HEAD, { ...kinds[0], text: labels[0] });
  let at = HEAD + 7;
  head(at, [0, 0, 0, changes.length, kinds.length, letters.length]);
  at += HEAD;
  for (const change of changes) { view.setBigInt64(at, BigInt(change.at)); at += 8; }
  for (const place of places) file[at++] = place;
  for (const known of kinds) { writeKind(at, known); at += 6; }
  file.set(new TextEncoder().encode(letters), at);
  // No rule for the time after the last change.
  file.set([10, 10], file.length - 2);
  return file;
}
