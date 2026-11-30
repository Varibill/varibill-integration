"""
Sample Varibill Source Collector: posts dummy Unrated and Rated records to the Source Collector API.

Reference sample only. Standard library only (Python 3.8+). Every parameter is read as text,
because Varibill passes all values as text.

Example:
  python sample_source_collector.py --RowCount 10 --IdentifierPrefix Demo --SendUnrated True --SendRated True --VerboseOutput False
    --TenantKey <guid> --SourceCollectorKey <guid> --SourceCollectorSecret <secret>
    --SourceCollectorPath /varibill/ --SourceCollectorAPI https://stagingsc.varibill.com/
"""

import argparse
import base64
import json
import sys
import urllib.error
import urllib.request
from datetime import datetime, timezone

VARIBILL_PARAMETERS = ["SourceCollectorAPI", "TenantKey", "SourceCollectorKey", "SourceCollectorSecret", "SourceCollectorPath"]
SAMPLE_PARAMETERS = ["RowCount", "IdentifierPrefix", "SendUnrated", "SendRated", "VerboseOutput"]
REQUIRED = ["SourceCollectorAPI", "TenantKey", "SourceCollectorKey", "SourceCollectorSecret"]

verbose = False


def detail(message):
    if verbose:
        print(message)


def send_records(args, endpoint, records):
    url = args.SourceCollectorAPI.rstrip("/") + "/api/v1/SourceCollectors/" + endpoint
    pair = f"{args.TenantKey}#{args.SourceCollectorKey}:{args.SourceCollectorSecret}"
    headers = {
        "Authorization": "Basic " + base64.b64encode(pair.encode("utf-8")).decode("ascii"),
        "Content-Type": "application/json",
    }
    body = json.dumps(records).encode("utf-8")

    detail(f"Posting {len(records)} {endpoint} record(s) to {url}")
    request = urllib.request.Request(url, data=body, headers=headers, method="POST")
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            status, content = response.status, response.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as error:
        status, content = error.code, error.read().decode("utf-8", "replace")
    except (urllib.error.URLError, OSError) as error:
        print(f"{endpoint} post failed: {error}")
        return False

    print(f"{endpoint} response: HTTP {status}")
    print(content)
    return 200 <= status < 300


def main():
    global verbose

    # -----------------------------------------------------------------------
    # Step 1: read the parameters
    # The schema already checks ranges and types, so only convert the text and apply defaults here.
    # -----------------------------------------------------------------------
    parser = argparse.ArgumentParser(description="Sample Varibill Source Collector", allow_abbrev=False)
    for name in VARIBILL_PARAMETERS + SAMPLE_PARAMETERS:
        parser.add_argument(f"--{name}", default="")
    args, unknown = parser.parse_known_args()
    if unknown:
        print(f"Ignoring unknown argument(s): {' '.join(a for a in unknown if a.startswith('-'))}")

    if not all(getattr(args, name) for name in REQUIRED):
        print(f"{', '.join(REQUIRED)} are required.")
        return 1

    rows = int(args.RowCount or 10)
    prefix = args.IdentifierPrefix or "Demo"
    send_unrated = args.SendUnrated.lower() != "false"  # empty = True
    send_rated = args.SendRated.lower() != "false"      # empty = True
    verbose = args.VerboseOutput.lower() == "true"      # empty = False

    last_seen_date = datetime.now(timezone.utc).strftime("%Y-%m-%d") + "T00:00:00"
    detail(f"RowCount={rows} IdentifierPrefix={prefix} SendUnrated={send_unrated} "
           f"SendRated={send_rated} LastSeenDate={last_seen_date}")

    ok = True

    # -----------------------------------------------------------------------
    # Step 2: create and post the Unrated records
    # -----------------------------------------------------------------------
    if send_unrated:
        unrated = [
            {
                "ClientIdentifier": f"{prefix}Client{i}",
                "ProductIdentifier": f"{prefix}Prod{i}",
                "RecordIdentifier": f"Rec{i}",
                "UniqueIdentifier": f"UID{i}",
                "LastSeenDate": last_seen_date,
                "Quantity": i,
                "Tag": f"Sample record {i}",
            }
            for i in range(1, rows + 1)
        ]
        ok = send_records(args, "Unrated", unrated) and ok

    # -----------------------------------------------------------------------
    # Step 3: create and post the Rated records
    # -----------------------------------------------------------------------
    if send_rated:
        rated = [
            {
                "ClientIdentifier": f"{prefix}Client{i}",
                "ProductIdentifier": f"{prefix}Prod{i}",
                "RecordIdentifier": f"Rec{i}",
                "UniqueIdentifier": f"UID{i}",
                "LastSeenDate": last_seen_date,
                "Quantity": i,
                "Total": i * 2,
                "Cost": i * 1.5,
                "Tag": f"Sample record {i}",
            }
            for i in range(1, rows + 1)
        ]
        ok = send_records(args, "Rated", rated) and ok

    # -----------------------------------------------------------------------
    # Step 4: report the result
    # -----------------------------------------------------------------------
    print("Completed successfully." if ok else "Completed with errors.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
