/*
 * Sample Varibill Source Collector: posts dummy Unrated and Rated records to the Source Collector API.
 *
 * Reference sample only. Node.js 18+ (built-in fetch), no packages needed. Every parameter is read as text,
 * because Varibill passes all values as text.
 *
 * Accepted argument styles: --Name Value, --Name=Value, -Name Value, --context_param Name=Value
 *
 * Example:
 *   node sample-source-collector.js --RowCount 10 --IdentifierPrefix Demo --SendUnrated True --SendRated True --VerboseOutput False
 *     --TenantKey <guid> --SourceCollectorKey <guid> --SourceCollectorSecret <secret>
 *     --SourceCollectorPath /varibill/ --SourceCollectorAPI https://stagingsc.varibill.com/
 */

'use strict';

const REQUIRED = ['SourceCollectorAPI', 'TenantKey', 'SourceCollectorKey', 'SourceCollectorSecret'];
const MAX_ROWS = 50000; // the API accepts at most 50,000 records per request

let verbose = false;

function detail(message) {
  if (verbose) console.log(message);
}

/** Reads the command-line arguments into an object of name -> text. */
function parseArguments(args) {
  const result = {};
  const putPair = (pair) => {
    const split = pair.indexOf('='); // split at the first "=": values may contain "="
    if (split > 0) result[pair.slice(0, split)] = pair.slice(split + 1);
  };
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '--context_param' && i + 1 < args.length) {
      putPair(args[++i]);
    } else if (arg.startsWith('-')) {
      const name = arg.replace(/^-+/, '');
      if (name.includes('=')) putPair(name);
      else result[name] = i + 1 < args.length ? args[++i] : '';
    }
  }
  return result;
}

function value(p, name) {
  return (p[name] ?? '').trim();
}

async function sendRecords(p, endpoint, records) {
  const url = value(p, 'SourceCollectorAPI').replace(/\/+$/, '') + '/api/v1/SourceCollectors/' + endpoint;
  const pair = `${value(p, 'TenantKey')}#${value(p, 'SourceCollectorKey')}:${p.SourceCollectorSecret}`;
  const headers = {
    Authorization: 'Basic ' + Buffer.from(pair, 'utf8').toString('base64'),
    'Content-Type': 'application/json',
  };

  detail(`Posting ${records.length} ${endpoint} record(s) to ${url}`);
  try {
    const response = await fetch(url, {
      method: 'POST',
      headers,
      body: JSON.stringify(records),
      // Don't follow redirects: the records would go elsewhere, or be dropped while the answer is still 200.
      // The 3xx comes back as is, and response.ok is false.
      redirect: 'manual',
      signal: AbortSignal.timeout(120000),
    });
    console.log(`${endpoint} response: HTTP ${response.status}`);
    console.log(await response.text());
    return response.ok;
  } catch (error) {
    console.log(`${endpoint} post failed: ${error.cause?.message ?? error.message}`);
    return false;
  }
}

async function main() {
  // -------------------------------------------------------------------------
  // Step 1: read the parameters
  // The sample can run without a parameter schema, so it checks RowCount itself before sending
  // anything. The other values only need converting and defaults.
  // -------------------------------------------------------------------------
  const p = parseArguments(process.argv.slice(2));

  if (REQUIRED.some((name) => value(p, name) === '')) {
    console.log(`${REQUIRED.join(', ')} are required.`);
    return 1;
  }

  const rowText = value(p, 'RowCount') || '10';
  if (!/^[0-9]+$/.test(rowText) || Number(rowText) < 1 || Number(rowText) > MAX_ROWS) {
    console.log(`RowCount must be a whole number from 1 to ${MAX_ROWS}.`);
    return 1;
  }
  const rows = Number(rowText);
  const prefix = value(p, 'IdentifierPrefix') || 'Demo';
  const sendUnrated = value(p, 'SendUnrated').toLowerCase() !== 'false'; // empty = true
  const sendRated = value(p, 'SendRated').toLowerCase() !== 'false';     // empty = true
  verbose = value(p, 'VerboseOutput').toLowerCase() === 'true';          // empty = false

  // Today at midnight UTC, sent without an offset
  const lastSeenDate = new Date().toISOString().slice(0, 10) + 'T00:00:00';
  detail(`RowCount=${rows} IdentifierPrefix=${prefix} SendUnrated=${sendUnrated} SendRated=${sendRated} LastSeenDate=${lastSeenDate}`);

  let ok = true;

  // -------------------------------------------------------------------------
  // Step 2: create and post the Unrated records
  // -------------------------------------------------------------------------
  if (sendUnrated) {
    const unrated = [];
    for (let i = 1; i <= rows; i++) {
      unrated.push({
        ClientIdentifier: `${prefix}Client${i}`,
        ProductIdentifier: `${prefix}Prod${i}`,
        RecordIdentifier: `Rec${i}`,
        UniqueIdentifier: `UID${i}`,
        LastSeenDate: lastSeenDate,
        Quantity: i,
        Tag: `Sample record ${i}`,
      });
    }
    ok = (await sendRecords(p, 'Unrated', unrated)) && ok;
  }

  // -------------------------------------------------------------------------
  // Step 3: create and post the Rated records
  // -------------------------------------------------------------------------
  if (sendRated) {
    const rated = [];
    for (let i = 1; i <= rows; i++) {
      rated.push({
        ClientIdentifier: `${prefix}Client${i}`,
        ProductIdentifier: `${prefix}Prod${i}`,
        RecordIdentifier: `Rec${i}`,
        UniqueIdentifier: `UID${i}`,
        LastSeenDate: lastSeenDate,
        Quantity: i,
        Total: i * 2,
        Cost: i * 1.5,
        Tag: `Sample record ${i}`,
      });
    }
    ok = (await sendRecords(p, 'Rated', rated)) && ok;
  }

  // -------------------------------------------------------------------------
  // Step 4: report the result
  // -------------------------------------------------------------------------
  console.log(ok ? 'Completed successfully.' : 'Completed with errors.');
  return ok ? 0 : 1;
}

main().then((code) => {
  process.exitCode = code;
});
