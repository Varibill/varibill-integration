# Source Collector code samples

Reference samples that post dummy **Unrated** and **Rated** records to the Varibill Source Collector API. They show the request shape, authentication and response handling in each language. They are a starting point, not a finished collector.

For the rules the records must follow, read [`../source-collector-basedata-guide.md`](../source-collector-basedata-guide.md).

## Samples

| Folder | File | Runtime | Dependencies |
|---|---|---|---|
| [`powershell/`](powershell/) | `SampleSourceCollector.ps1` | PowerShell 7+ | None. Calls the API directly. |
| [`powershell/`](powershell/) | `SampleSourceCollectorWithCoreModule.ps1` | PowerShell 7+ | The `Varibill.SourceCollector.Core` module from the PowerShell Gallery (installed for the current user on first run if missing). |
| [`python/`](python/) | `sample_source_collector.py` | Python 3.8+ | None. Standard library only. |
| [`javascript/`](javascript/) | `sample-source-collector.js` | Node.js 18+ | None. Uses the built-in `fetch`. |

File names follow each language's own convention (PascalCase for PowerShell, snake_case for Python, kebab-case for JavaScript).

### Which PowerShell sample?

- **`SampleSourceCollector.ps1`** builds the JSON and calls the API itself, like the Python and JavaScript samples.
- **`SampleSourceCollectorWithCoreModule.ps1`** uses the `Varibill.SourceCollector.Core` module instead. The module writes records to `.rdy` files under `SourceCollectorPath`, posts them, renames posted files to `.json` and saves each API response in a `log` folder. Files that fail to post stay as `.rdy` and are sent again on the next run.

## What every sample does

1. Reads its parameters. All values are read as text, because Varibill passes every parameter as text.
2. Builds `RowCount` Unrated records and posts them to `/api/v1/SourceCollectors/Unrated`.
3. Builds `RowCount` Rated records (adding `Total` and `Cost`) and posts them to `/api/v1/SourceCollectors/Rated`.
4. Prints each response and exits with `0` on success or `1` if any post failed.

`LastSeenDate` is set to today at midnight UTC, sent without an offset.

## Parameters

| Parameter | Required | Default | Purpose |
|---|---|---|---|
| `SourceCollectorAPI` | Yes | | API base URL, for example `https://stagingsc.varibill.com/` (staging) or `https://sc.varibill.com/` (production). |
| `TenantKey` | Yes | | Tenant Key from the Source Collector in Varibill. |
| `SourceCollectorKey` | Yes | | Source Collector Key. |
| `SourceCollectorSecret` | Yes | | Source Collector Secret. |
| `SourceCollectorPath` | No | | Working folder. Only the Core module sample uses it; the others accept and ignore it. |
| `RowCount` | No | `10` | Number of records of each kind to send. |
| `IdentifierPrefix` | No | `Demo` | Prefix for the generated client and product identifiers. |
| `SendUnrated` | No | `True` | `False` skips the Unrated records. |
| `SendRated` | No | `True` | `False` skips the Rated records. |
| `VerboseOutput` | No | `False` | `True` prints extra detail. |

The Core module sample also accepts:

| Parameter | Default | Purpose |
|---|---|---|
| `MaxRecordsPerFile` | Module default (`10000`) | Records per `.rdy` file and per API request. |
| `InterimData` | `False` | `True` marks the records as interim (stored, never billed). |
| `DeleteFileDays` | No clean-up | Deletes working files older than this many days. |

## Running a sample

Run from the sample's folder. Replace the `<...>` placeholders with your own values, and use **staging** first.

PowerShell:

```powershell
pwsh -f SampleSourceCollector.ps1 -RowCount 10 -IdentifierPrefix Demo `
  -TenantKey <guid> -SourceCollectorKey <guid> -SourceCollectorSecret <secret> `
  -SourceCollectorAPI https://stagingsc.varibill.com/
```

Python:

```shell
python sample_source_collector.py --RowCount 10 --IdentifierPrefix Demo \
  --TenantKey <guid> --SourceCollectorKey <guid> --SourceCollectorSecret <secret> \
  --SourceCollectorAPI https://stagingsc.varibill.com/
```

JavaScript (Node.js). Also accepts `--Name=Value`, `-Name Value` and `--context_param Name=Value`:

```shell
node sample-source-collector.js --RowCount 10 --IdentifierPrefix Demo \
  --TenantKey <guid> --SourceCollectorKey <guid> --SourceCollectorSecret <secret> \
  --SourceCollectorAPI https://stagingsc.varibill.com/
```

## Keep credentials out of the code

The Tenant Key, Source Collector Key and Source Collector Secret are secrets. Pass them in at run time from wherever your environment keeps secrets. Don't hard-code them, commit them or write them to logs.
