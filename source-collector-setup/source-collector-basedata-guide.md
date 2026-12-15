# Varibill Source Collector — BaseData Field and Validation Guide (for AI agents)

**Version 2.0**

## 0. How to read this guide

### 0.1 Reading order

1. Sections 1–3: what a Source Collector is, the vocabulary (record, reading, batch, identity), how each billing principle works (section 2.2), what the submitted data must achieve, and the freedom collectors have in how they produce it (section 3.1).
2. Section 4: the API contract (hosts, credentials, endpoints, limits, responses).
3. **Section 5: the BaseData fields, one by one.** This is the core of the guide.
4. **Section 6: how validation works, layer by layer**, while the HTTP request runs.
5. Section 7: identity, resubmission and de-duplication rules.
6. Sections 8–10: what to ask the human, a pre-submission checklist, and worked examples.
7. Section 11: open questions. **Never fill these with guesses.**

### 0.2 Confidence markers

Every rule carries one marker:

| Marker | Meaning | How to treat it |
|---|---|---|
| **[Confirmed]** | Stated in Varibill documentation or the API specification, or shown in Varibill's code. | Rely on it. |
| **[Inferred]** | Reasoned from confirmed facts (reason given). Very likely, not stated outright. | Rely on it, but design so a different answer would not break the collector. |
| **[Guidance]** | Recommended practice. Not enforced by Varibill. | A sensible default. The collector's requirements or the human may decide otherwise. |
| **[Unknown]** | Not known. | **Do not guess.** Ask the human, or design so the unknown does not matter. |

### 0.3 Rules for the AI reading this guide

- The collector's job is to **deliver correct BaseData records** to the Source Collector API. **How** it produces them is open: it may read values directly, select or leave out data, combine, split or aggregate, convert or calculate values, in whatever way the collector's requirements need (section 3.1). This guide defines what the records must look like when they arrive and what Varibill does with them; it does not limit how a collector gets there.
- What happens **after** the records arrive is Varibill's, from its own configuration: linking a `ClientIdentifier` to a client's contract, applying the Product's billing principle, pricing, proration, markup, currency conversion, tax and invoicing.
- Treat **Tenant Key, Source Collector Key and Source Collector Secret** as secrets. Never hard-code, log or echo them. Read them from wherever the human's environment keeps secrets.
- Present the field mapping (section 8.2) to the human **for approval before building**.
- Where this guide says **[Unknown]**, ask. Do not invent Varibill behaviour from general billing knowledge.

---

## 1. What a Source Collector is

**Varibill** is a usage-based billing platform. A Varibill customer is called a **tenant** (typically an MSP, reseller or service provider). Tenants use Varibill to invoice **their own end customers** (called **clients**) for licences, usage, subscriptions and resold services.

A **Source Collector** is the component that feeds billing data into Varibill. It:

1. **Reads** usage, allocation, subscription or charge data from a **source system**: a vendor API, a database, a CSV/SFTP/S3 file, a hypervisor, a PBX, a cloud marketplace, and so on.
2. **Turns** that data into Varibill **source data records** (internally called **BaseData**): mapping, selecting, combining, converting or calculating values as its requirements need.
3. **Submits** the records to the **Varibill Source Collector API** (`sc.varibill.com`).

Varibill then:

4. Stores each request as one **batch** of records.
5. At validation/billing time, **links** each record to a **Product** (by `ProductIdentifier`) and to a **Client** (by `ClientIdentifier` → Client Identification → Contract → Client).
6. Applies the product's **billing principle**, pricing, proration, currency conversion and tax, and produces invoice lines.
7. Raises **validation work items** for anything it cannot link (unknown product, unknown client identifier, and so on). The tenant fixes them in the Varibill UI.

[Confirmed]

> **Key principle:** Varibill bills **what arrives**. The records the collector submits (which data is included, the identifiers, quantities, dates and amounts) decide *what* is billed and *to whom*. The Product and Contract configuration in Varibill decides *how* it is billed (price, proration, which reading counts, markup, tax). [Confirmed] How the collector arrives at those records is up to the collector and its requirements (section 3.1).

### 1.1 Hosting modes

| Mode | Who runs the collector | Notes |
|---|---|---|
| **Varibill Cloud** | Varibill, in its own cloud, from Varibill's collector catalogue. | Parameters are configured in the Varibill UI and handed to the collector at run time. Packaging for the catalogue is out of scope here. [Confirmed] |
| **Self Hosted** | The tenant, on their own server, container platform or scheduler. | Calls the Source Collector API directly. This is the usual mode for custom-built collectors. [Confirmed] |
| **Private Cloud** | A tenant-run host managed by Varibill. | Not covered here. [Confirmed] |

**The field rules in this guide are the same for every hosting mode.** Every collector, however it is hosted or built, ends by sending BaseData records to the same two endpoints. [Confirmed]

### 1.2 End-to-end flow

```mermaid
sequenceDiagram
  participant V as Source system (vendor)
  participant C as Source Collector
  participant SC as Source Collector API (sc.varibill.com)
  participant VB as Varibill validation and billing
  C->>V: Read usage / allocations / charges
  C->>C: Produce BaseData records (section 5)
  C->>C: Pre-validate every record (section 9)
  C->>C: Split into chunks (<= 10,000 records)
  C->>SC: POST /api/v1/SourceCollectors/Unrated or /Rated (JSON array)
  SC->>SC: Request checks, then field validation of every record (all-or-nothing)
  SC->>SC: Create batch, merge records and readings (identity rules, section 7)
  SC-->>C: 201 Created (batch key) or 4xx/5xx
  Note over VB: Later, when the billing cycle is processed
  VB->>VB: Link ProductIdentifier -> Product
  VB->>VB: Link ClientIdentifier -> Client Identification -> Contract
  VB->>VB: Validation work items for anything unlinked or misconfigured
  VB->>VB: Apply billing principle, price, prorate, forex, tax -> invoice lines
```

---

## 2. Vocabulary

| Term | Meaning |
|---|---|
| **BaseData / source data** | The records a collector submits. "BaseData" is Varibill's internal name; the UI says "Source Data". Unrated BaseData and Rated BaseData are stored separately. [Confirmed] |
| **Record** | One distinct item being tracked over time: a user licence, a VM, a mailbox, an extension, a subscription line, a meter. Its identity is built from `ClientIdentifier` + `ProductIdentifier` + `RecordIdentifier` (unless ignored) + `UniqueIdentifier` (section 7). [Confirmed] |
| **Reading** | One observation of a record at one exact `LastSeenDate`, carrying a `Quantity` (and for rated data `Total` and `Cost`). A record collects many readings over time. [Confirmed] |
| **Batch** | Everything sent in one API request. Visible in the collector's *Batches* tab in Varibill with status and New / Updated / Duplicate counts. [Confirmed] |
| **Unrated data** | Quantities only. Varibill prices them from the contract's *Selling Rate* price list. Endpoint `/Unrated`. [Confirmed] |
| **Rated data** | Data that already carries money (`Total`, `Cost`). Varibill only applies a markup percentage. Endpoint `/Rated`. [Confirmed] |
| **Hybrid** | A source that yields both rated and unrated data. Send each kind to its own endpoint. [Confirmed] |
| **Product** | Configured by the tenant in Varibill. Its **Identifier** must equal the incoming `ProductIdentifier`. It decides billing principle, unit conversion, tax and pricing. [Confirmed] |
| **Client Identification** | A value on a client's **contract**. Incoming `ClientIdentifier` values are matched to it. [Confirmed] |
| **Billing principle** | Set per Product: Discrete, Average, Maximum, End of Cycle, Cumulative or Delta. Decides what `Quantity` means; each is explained in section 2.2. [Confirmed] One collector can send data for Products with different billing principles, and Products are often created only after the collector's first data arrives (section 12). [Confirmed — Varibill staff] |
| **Ignore Record Identifier** | A setting on the collector in Varibill. When on, `RecordIdentifier` is left out of the record identity. [Confirmed] |
| **Validation & Billing** | A switch on the collector in Varibill. When off, its data is stored but excluded from validation and billing. [Confirmed] |
| **Interim data** | Provisional readings that are never billed. Set per request by an optional header. [Confirmed existence; business use Unknown] |
| **Work item** | A validation problem shown to the tenant before billing (for example an unknown product). Errors block billing for what they affect. [Confirmed] |

### 2.1 Classifying a collector

Varibill classifies collectors on two axes. Classify yours and tell the human; it decides what can be recovered after a failure. [Confirmed definitions]

| Axis | Values |
|---|---|
| **Rating model** | Rated · Unrated · Hybrid |
| **Collection behaviour** | **Point-in-Time** (only the current state is available; missed runs cannot be back-filled) · **Period-Based** (fetches a defined vendor billing period, e.g. an invoice month) · **Historically Capable** (can fetch past date ranges on demand) |

[Guidance] If the source supports it, give the collector a "from / to date" or "period" input so missed periods can be re-collected.

### 2.2 Billing principles

The billing principle is a **Product** setting chosen by the tenant; the collector does not send it. It decides how Varibill turns a record's readings in a billing cycle into a billed quantity. For unrated data that quantity, after the Product's unit conversion, is multiplied by the selling rate. The collector often cannot know the principle in advance, because Products are frequently created after the first data arrives (section 12). Knowing how each principle reads the data lets the collector send readings that bill correctly whichever principle is chosen. [Confirmed]

Terms used below:
- **Billing cycle:** the tenant's billing period, starting and ending at the tenant's local midnight.
- **Look-back:** a number of days before the cycle start that Varibill also reads (a tenant setting on the billing cycle).
- **Prorate:** a Product setting for the state principles. **On:** bill only from the first to the last reading in the cycle. **Off:** bill every day of the cycle (within the contract dates) once the record is seen.

#### How Varibill derives the billed quantity [Confirmed]

| Principle | Typical data | How the readings are used | Billed amount and proration |
|---|---|---|---|
| **Discrete** | State: licences, users, mailboxes, VMs | Each day takes the **last reading on that day**. A day without a reading keeps the previous day's value; days before the first reading in the cycle take the last reading before the cycle (look-back). Each day is billed at its own quantity, so a change mid-cycle gives separate invoice lines for each run of days with the same total. | Quantity × rate × billed days ÷ cycle days. Prorate on or off. |
| **Average** | State that varies during the cycle | The daily values (same daily rule as Discrete) **averaged** over the days of the cycle. | Average × rate × billed days ÷ cycle days. Prorate on or off. |
| **Maximum** | State billed at its peak | The **highest single reading** in the cycle, including the value in force at the cycle start (the last reading before the cycle). On a tie, the earliest reading counts. | Peak × rate × billed days ÷ cycle days. Prorate on or off. |
| **End of Cycle** | State billed at its closing value | The **last reading in the cycle**. A record with readings only before the cycle is not billed. | Always the whole cycle (within the contract dates). Prorate is not allowed. |
| **Cumulative** | Usage: minutes, GB transferred, calls | **Every reading is billed on its own** as usage. Zero and negative values are billed as sent (a negative value is a credit). Unbilled readings from the look-back period are also billed. | None. Quantity × rate. |
| **Delta** | A running meter or counter | Usage = this reading **minus the previous reading** of the same record. The first reading ever is only a baseline and bills nothing. A reading **lower** than the previous one is treated as a **counter reset**: the new value is billed in full. | None. Difference × rate. |

**Rated data** is not a billing principle. Every rated reading is billed on its own; the amount is `Total` plus the contract's markup percentage, and `Quantity` is shown on the invoice but does not affect the amount. Unbilled rated readings from the look-back period are also billed. [Confirmed]

#### What the readings should represent

| Principle | `Quantity` | `LastSeenDate` | Notes |
|---|---|---|---|
| Discrete, Average, Maximum, End of Cycle | The current count or size of the item when collected. | The collection date (section 5.6). | Send at least one reading per day while the item exists. [Confirmed mechanism; Guidance] When an item ends: with Prorate on, billing stops at its last reading. With Prorate off, the last value carries to the cycle end; a final reading with `Quantity` 0 lowers Discrete, Average and End of Cycle, but not Maximum, where the peak stands. [Inferred from the confirmed rules above] |
| Cumulative | The usage for that reading only, not a running total. | The usage date from the source, deterministic (section 5.6). | A resend with a different date is billed again. [Confirmed] |
| Delta | The running meter value (total so far). | The meter reading time from the source. | Readings must keep their order; a corrected value lower than the previous one is billed as a reset. [Confirmed] |
| Rated data | Informational; shown on the invoice. | The charge date from the source, deterministic (section 5.6). | `Total` drives the amount (section 5.8). Optional `StartDate` / `EndDate` set the period shown on the invoice line (section 5.10). [Confirmed] |

---

## 3. What the submitted data must achieve

These are outcomes the records must meet when they **arrive at Varibill**, because of how Varibill validates, stores and bills them. They say nothing about how the collector produces the values.

| The records that arrive must… | Because… |
|---|---|
| Carry identifiers that stay the same for the same item from run to run (stable IDs are the safest choice; put human-readable labels in `Tag`). | A changed identifier is a different record, and a renamed client or product value stops linking (sections 5.2–5.5, 7). [Confirmed] |
| Have `Quantity` in the unit the Varibill Product expects, whether the value was read, converted or calculated. | Varibill applies the Product's own conversion rule to what arrives (section 5.7). [Confirmed] |
| Have a deterministic `LastSeenDate` for usage and charges. | A resend with a different date creates a second reading, which is billed again (section 5.6). [Confirmed] |
| Hold one reading per record per date, already combined as intended. | Varibill keeps the highest value for duplicates in a request; it does not add them up (section 7.2). [Confirmed] |
| Pass every field rule before the request is sent. | One invalid record rejects the whole request (section 6.2). [Confirmed] |

Operational basics: treat any HTTP 2xx as success and log the response; do not resend a 400 or 401 unchanged (section 4.6); keep the credentials secret and out of logs. [Confirmed / Guidance]

### 3.1 Collector logic is open-ended

A collector is not limited to copying source values into fields. Collecting may involve any processing the collector's requirements call for, applied to any field: which data is included, how identifiers are built, how `Quantity`, `Total` and `Cost` are derived, what goes into `Tag`, and so on. Some collectors need very little processing, others a lot. This guide does not prescribe or limit that logic; the collector's requirements and the human decide it. [Confirmed — Varibill staff]

What Varibill does with the result, whatever processing produced it, is fixed. Keep these facts in mind when designing the logic: [Confirmed]

- **Varibill only knows what is submitted.** Data the collector does not send produces no reading, no work item and no billing.
- **`Quantity`** (unrated) is what Varibill prices, after the Product's conversion rule. For rated data it is shown on the invoice but does not affect the amount.
- **`Total`** (rated) is the basis of the billed amount. Varibill applies the contract's markup, converts the currency and adds tax on top, so `Total` is expected to exclude tax and to be in the agreed currency (section 5.8).
- **`Cost`** (rated) is used for cost and margin reporting only. It never changes the invoice.
- **`StartDate` / `EndDate`** (rated, optional) only set the period shown on the invoice line. They never change the amount.
- **Recalculated values** resent for the same reading overwrite the stored value while it is unbilled. A reading that is already billed is not billed again (section 7.2).

---

## 4. Source Collector API contract

### 4.1 Hosts

| Environment | Base URL | Notes |
|---|---|---|
| Production | `https://sc.varibill.com` | [Confirmed] |
| Staging | `https://stagingsc.varibill.com` | Test here first if the tenant has staging access. [Confirmed] |
| Interactive docs | [https://stagingsc.varibill.com/index.html](https://stagingsc.varibill.com/index.html); machine-readable spec at [https://stagingsc.varibill.com/swagger/v1/swagger.json](https://stagingsc.varibill.com/swagger/v1/swagger.json) | [Confirmed] |

**`api.varibill.com` is a different API** (the OData/Report API). Never post source data there. [Confirmed]

### 4.2 Authentication

- **HTTP Basic authentication.** [Confirmed]
  - **Username** = `TenantKey#SourceCollectorKey` (the two values joined by a `#`).
  - **Password** = the **Source Collector Secret**.
- All three values come from the collector's *API Credentials* section in the Varibill UI. For a custom collector the collector's **Hosting Provider** must be **Self Hosted**. [Confirmed]
- Credentials belong to **one collector in one environment**. Production credentials fail on staging and vice versa. Everything posted with them is attributed to that collector. [Confirmed]
- The server takes the password as the text after the **last** `:` in the decoded Basic value. [Confirmed] So a secret containing `:` would fail. [Inferred — Varibill-generated secrets are not expected to contain one]

### 4.3 Endpoints a collector uses

| Method | Path | Use |
|---|---|---|
| `POST` | `/api/v1/SourceCollectors/Unrated` | Submit **unrated** BaseData records. [Confirmed] |
| `POST` | `/api/v1/SourceCollectors/Rated` | Submit **rated** BaseData records. [Confirmed] |

### 4.4 Request format

| Item | Rule | |
|---|---|---|
| Content type | `application/json` | [Confirmed] |
| Body | A **JSON array** of record objects. One object = one reading of one record. | [Confirmed] |
| Field names | PascalCase exactly as in section 5 (`ClientIdentifier`, not `clientIdentifier`). The server reads names case-insensitively, but use the documented spelling. | [Confirmed spelling; Inferred case-insensitivity] |
| Max records per request | **50,000**. More → HTTP 400 and nothing is stored. | [Confirmed] |
| Recommended chunk size | **10,000 records** per request. Smaller requests also limit the damage of one bad record (section 6.2) and avoid oversized bodies. | [Guidance] |
| Optional header `interimData` | `true` / `false`, default `false`. Marks every record in the request as **interim** (stored, never billed). Leave it out unless the requirements call for interim data. | [Confirmed existence; Unknown business use] |
| Empty array `[]` | Accepted. Creates an **empty Successful batch**, which counts as "the collector ran" for missed-run monitoring. | [Confirmed] — ask the human whether "nothing to report" runs should be reported this way (section 11). |

### 4.5 Rate limit

**900 requests per 5 minutes per credential**, in a fixed window. Over the limit the API answers **429** immediately, without a `Retry-After` header; wait for the window to pass, then retry. Sending many records per request, rather than many small requests, keeps a collector well under the limit. [Confirmed]

### 4.6 Responses

| Status | Meaning | What the collector must do |
|---|---|---|
| **201 Created** | The request was accepted **and fully processed**: the batch exists, the readings are stored and the batch is *Successful*. Body: `PKRecord` (batch key), `Successful` (true), `Message`, `TotalRecords` (records in the request, not records inserted), and possibly `ValidationResults` (messages about records that need attention). | Treat **any 2xx** as success. Log the full body, including the batch key and any `ValidationResults`. [Confirmed] |
| **400 Bad Request** | Refused. Causes: empty/null body or unparseable JSON, more than 50,000 records, **any single record that fails field validation**, or a tenant that could not be resolved. **No batch is created and nothing is stored.** | Do **not** retry unchanged. Log the body (`Message`, `ValidationResults`) and fail the run or the chunk. [Confirmed] |
| **401 Unauthorized** | Wrong username format, wrong secret, or credentials from the other environment. | Do not retry. Fail with a clear message (without printing the credentials). [Confirmed] |
| **413** (or similar) | The server refused the request body as too large. | Use smaller chunks. [Confirmed that server-refused requests pass their status through; Inferred trigger] |
| **429 Too Many Requests** | Rate limit reached. | Back off and retry. [Confirmed] |
| **500** | Unexpected server error. Body carries an `ExceptionId` (quote it to Varibill support). | Retry with backoff. Resending is safe (section 7). [Confirmed] |
| Network error / timeout | Transient. | Retry with backoff. [Guidance] |

Important details:

- **Check the HTTP status code, not the body.** On a 400 the body leaves out `Successful: false` (default values are omitted from the JSON), so a check that looks for `"Successful": false` will miss failures. [Confirmed]
- **Validation messages do not say which record failed.** A message names the field, not the record's position in the array. This is why the collector must pre-validate (section 9). [Confirmed]
- **A 500 can leave a *Pending* batch behind** (the batch row was created but the merge did not finish). Resending the same records is safe and idempotent. [Confirmed ordering; Inferred frequency]
- [Guidance] A workable retry policy for 429, 5xx and network errors only: exponential backoff starting at 1 second, doubling, up to 5 retries. If a chunk still fails, keep it and send it again on the next run.

### 4.7 What the API does **not** check when data arrives

- The collector's **Status**: an *Inactive* collector still accepts data. [Confirmed]
- The collector's **IP allow-list**. [Confirmed]
- Whether the `ProductIdentifier` or `ClientIdentifier` exists in Varibill. **Unknown identifiers are accepted** and only reported later as work items. [Confirmed]
- Whether the period is already billed. Data for a billed period is accepted silently (section 7.3). [Confirmed]

---

## 5. BaseData field reference

### 5.1 Summary

Both endpoints use the same fields; `Total`, `Cost`, `StartDate` and `EndDate` exist **only** on `/Rated`.

Each field below describes what the value must **represent and look like when it reaches Varibill**, and how Varibill validates and uses it. The collector may take a value straight from the source or produce it by any processing its requirements need (section 3.1). Example values are invented and show format only.

| Field | JSON type | Length / format | Required | Unrated | Rated | Part of record identity? |
|---|---|---|---|---|---|---|
| `ClientIdentifier` | string | 1–200 characters | **Yes** | ✓ | ✓ | Yes |
| `ProductIdentifier` | string | 1–200 characters | **Yes** | ✓ | ✓ | Yes |
| `RecordIdentifier` | string | 1–200 characters | **Yes** (even when ignored) | ✓ | ✓ | Yes, unless *Ignore Record Identifier* is on |
| `UniqueIdentifier` | string | 1–**100** characters | **Yes** | ✓ | ✓ | **Always** |
| `LastSeenDate` | string (date-time) | ISO 8601, UTC, e.g. `2026-11-24T00:00:00` | **Yes** | ✓ | ✓ | Identifies the **reading** (record + date) |
| `Quantity` | number | decimal; up to 10 decimal places kept | **Yes** | ✓ | ✓ | No |
| `Total` | number | decimal; up to 10 decimal places kept | **Yes (Rated)** | — | ✓ | No |
| `Cost` | number | decimal; up to 10 decimal places kept | **Yes (Rated)** | — | ✓ | No |
| `Tag` | string or null | 0–400 characters | No | ✓ | ✓ | No |
| `StartDate` | string (date-time) or null | ISO 8601, UTC | No (only with `EndDate`) | — | ✓ | No |
| `EndDate` | string (date-time) or null | ISO 8601, UTC; not before `StartDate` | No (only with `StartDate`) | — | ✓ | No |

[Confirmed: types, limits, required flags, identity]

**Values are stored exactly as sent:** no trimming, no case change. [Confirmed]

### 5.2 `ClientIdentifier` — who is the end customer?

**What it means.** The key that tells Varibill **which end customer (client) and which contract** the data belongs to.

**What Varibill does with it.** [Confirmed]
- At validation/billing time Varibill looks for **exactly one** Client Identification with the same value that:
  - is on a contract of the billing cycle being processed,
  - whose contract **product master** equals the product master of the record's Product,
  - and whose contract dates cover the reading's `LastSeenDate`.
- **Exactly one match** → the reading is linked and billed on that contract, using that contract's price lists.
- **No Client Identification with this value anywhere** → work item *the client identifier does not exist* (**Error**).
- **Two or more qualifying contracts** → the reading is **not linked**; work item for multiple active client identifiers (**Error**).
- Value exists, but no contract for it covers the product's product master → Error work item.
- Value exists, but the reading falls before the contract start or after its end → Error work item.
- Matching is case-insensitive. [Inferred from the database collation]

**What the value should represent.** [Confirmed — Varibill staff guidance]
- The source system's **stable, immutable ID** for the end customer or account: customer ID, tenant ID / GUID, account number, reseller sub-account ID, domain ID.
- **Stable IDs rather than names.** Names get renamed; a renamed value no longer matches its Client Identification and the data stops being billed. Put the name in `Tag`.

**How to format it.**
- Composite values: parts can be joined with a separator when one ID is not unique enough or a hierarchy is needed, e.g. `{partnerId}#{customerId}`. `#` is the usual separator. [Guidance]
- Optional vendor prefix (e.g. `ACME#123456`) keeps values from different vendors apart. Agree prefixes with the human. [Guidance]
- **Granularity decides invoicing.** The identifier decides which contract, and therefore which invoice, the data lands on. A finer value (subscription, department, site) is right only if the tenant wants to bill at that level and will configure a Client Identification for every value. Ask. [Inferred]
- Trim leading and trailing whitespace before sending. [Guidance — see 5.12]

**API validation.** [Confirmed]
- Required. `null`, empty `""` and whitespace-only values fail.
- Maximum 200 characters.
- Failure rejects **the whole request** with 400.

### 5.3 `ProductIdentifier` — what is being billed?

**What it means.** The code that tells Varibill **which Product** the data is. The Product carries everything about *how* it is billed.

**What Varibill does with it.** [Confirmed]
- It must **exactly equal** the `Identifier` of one Product in the tenant. Product identifiers are unique per tenant, so a match is unambiguous.
- No match → work item *the product identifier does not exist as seen in your billing data* (**Error**; a Warning if all of that identifier's readings are interim). The work item offers "create a new product" pre-filled with the identifier.
- The matched Product decides: billing principle, unit conversion, tax group, product master (which contracts can bill it) and selling rates.

**What the value should represent.** [Confirmed — Varibill staff guidance]
- A **code** that identifies the priced item or variant (SKU, plan code, meter ID, service code, licence type, or a value built from several of these), rather than a display name.

**How to format it.**
- Composite values: parts can be joined (e.g. with `#`) when the price depends on more than one attribute, e.g. `{productCode}#{term}#{billingFrequency}` → `PLAN-A#ANNUAL#MONTHLY`. [Guidance]
- **Every distinct value needs its own Product in Varibill.** Attributes that do not change the price multiply the Products the tenant must maintain, so agree the composition with the human. [Inferred]
- One item measured in several units (e.g. a VM's CPU cores and its memory) → can be sent as separate records with separate ProductIdentifiers (e.g. `VM#CPU`, `VM#RAM_GB`), each priced by its own Product. [Inferred]
- Optional vendor prefix, as for `ClientIdentifier`. [Guidance]
- If the tenant already has Products, the collector must reproduce **their exact identifiers**. Ask. [Guidance]

**API validation.** [Confirmed] Required, not empty or whitespace, maximum 200 characters. Failure rejects the whole request.

### 5.4 `RecordIdentifier` — which individual item?

**What it means.** A readable name for the **individual unit** being counted.

**What Varibill does with it.** [Confirmed]
- Part of the record identity **unless** the collector's *Ignore Record Identifier* setting is on.
- When it **is** part of the identity, a changed value is a **new record**: new billing lines, possibly split periods or double counting.
- When it is ignored, the latest value sent simply overwrites the stored one.

**What the value should represent.** [Guidance]
- The individual thing counted: licence assignment, user, mailbox, VM name, extension number, phone number, subscription description.
- For rated charge lines, including the charge period (e.g. `Renewal 2026-10-03 to 2026-11-02`) makes each period a separate record, which is often what is wanted.
- Example shapes: `vm-web-01`, `Licence for user {user id}`, `Extension 2001`.

**Rules.**
- **Never empty or whitespace, even when *Ignore Record Identifier* is on.** Such a record fails validation and rejects the whole request. [Confirmed]
- If the value can change for the same real item (renames, edited descriptions), *Ignore Record Identifier* should normally be **on** (tell the human), and make `UniqueIdentifier` carry the stable identity. [Guidance]
- The setting should be decided **before go-live** and not changed mid-cycle: changing it changes every record's identity. [Confirmed mechanism; Guidance]
- Avoid personal data (names, e-mail addresses, phone numbers) where an opaque ID works. [Guidance]

**API validation.** [Confirmed] Required, not empty or whitespace, maximum 200 characters. Failure rejects the whole request.

### 5.5 `UniqueIdentifier` — the stable key of the item

**What it means.** The **immutable key** of the source object. It is what makes two items with otherwise identical identifiers different.

**What Varibill does with it.** [Confirmed]
- **Always** part of the record identity, even when `RecordIdentifier` is ignored.
- Two different real items that end up with the same Client + Product + (Record) + Unique values are treated as **one record**, and their readings on the same date merge (section 7.2).

**What the value should represent.**
- A GUID, database primary key, subscription ID + line ID, licence assignment ID, device serial number. [Confirmed — staff guidance and code]
- It must be **identical on every run** for the same item. Anything that changes between runs (run time, a counter, a random value) would make the item a new record on every run. [Confirmed consequence]
- It must **differ for every separate line** that shares the other identifiers and the same `LastSeenDate`, or those lines are merged. [Confirmed]

**Length.** Maximum **100** characters (half the other identifiers). Two GUIDs joined by `#` = 73 characters (fits); three = 110 (too long). If the natural key is too long, hash it **deterministically**: SHA-256 in hexadecimal is 64 characters (safe). Shorter checksums (e.g. CRC32, 8 characters) also work but have a higher collision risk. [Confirmed limit; Guidance on hashing]

**API validation.** [Confirmed] Required, not empty or whitespace, maximum 100 characters. Failure rejects the whole request.

### 5.6 `LastSeenDate` — when?

**What it means.** The date and time the reading is valid for, or the usage/charge occurred.

**What Varibill does with it.** [Confirmed]
- Places the reading in a **billing cycle** and on specific **days** (for proration).
- **Identifies the reading:** a reading = record + exact `LastSeenDate`, down to the fraction of a second. The same record with the same date again **updates** that reading; a different date **creates a new reading**.
- Stored **exactly as sent** and treated as **UTC**. Billing cycles are tenant-local midnights stored in UTC; source dates are never shifted for the tenant's time zone.

**What the value should represent** — depends on the Product's billing principle (section 2.2):

| Data kind | Typical value | Why |
|---|---|---|
| **State / snapshot** (licences, users, VMs, extensions, mailboxes, storage size) | The **date of the collection run** (midnight of the run date, `yyyy-MM-ddT00:00:00`, is a common choice). | Each day uses that day's last reading. [Confirmed mechanism; Guidance on the value] |
| **Usage / consumption** (minutes, GB transferred, API calls, CDRs) | The **usage date from the source**, e.g. midnight of the usage day. | Must be deterministic, see below. [Confirmed mechanism] |
| **Rated charges** (invoice lines, charge lines) | The **charge date from the source** (charge start, invoice date, usage date). | Must be deterministic, see below. [Confirmed mechanism] |
| **Running meters** (Delta) | The **meter reading time from the source**. | Order of readings matters. [Confirmed] |

**Determinism is critical for usage and rated data.** If the date is derived from the run time, a resend or a re-run creates a **second reading**, and Cumulative and Rated products bill **every** reading. The same charge would be billed twice. [Confirmed mechanism]

**Format and time zone.**
- ISO 8601 date-time. Accepted forms: `2026-11-24T00:00:00`, `2026-11-24T06:27:36`, `2026-11-24T06:27:36Z`. A date-only value `2026-11-24` becomes midnight. [Confirmed]
- **Send UTC**, either without an offset or with `Z`. Both store the same wall-clock time. [Confirmed]
- **Never send a non-zero offset** (e.g. `+02:00`). The value is converted to the server's local time and the offset is lost. [Inferred from the framework's date handling]
- Use midnight for date-only data. Use one consistent precision; `06:27:36` and `06:27:36.5` are different readings. [Guidance]

**API validation.** [Confirmed]
- Required. A missing or default value fails with the message "Invalid Last Seen Date" and rejects the whole request.
- A string that cannot be parsed as a date makes the body unreadable → 400. [Inferred from framework behaviour]
- **No range check**: future dates and very old dates are accepted. [Confirmed by absence] Whether a future date makes sense depends on the data. [Guidance]
- Data older than the tenant's archiving threshold (at least 366 days) is later archived and removed, billed or not. [Confirmed]

### 5.7 `Quantity` — how many / how much?

**What it means.** The amount for this reading, in the Product's **collected (base) unit**.

**What Varibill does with it.** [Confirmed]
- A **conversion rule** on the Product converts it to the priced unit (e.g. seconds → minutes, bytes → GiB).
- Its meaning depends on the **billing principle** (section 2.2): a current count/size for state products, the usage for that date for Cumulative, the running meter value for Delta.
- For **Rated** data, `Quantity` is shown on the invoice but does **not** affect the amount; the amount comes from `Total` only (and the conversion rule is not applied to the amount).

**What the value should represent.**
- The count or amount, in **the unit the Varibill Product expects**. It can be read directly, converted, or calculated from other source values; the developer determines the unit from the source data and the requirements. [Confirmed mechanism; Guidance]
- For state data: one record per counted unit with `Quantity` 1 (e.g. one licence per assigned user), **or** one record per group with the count. Either model works; once data is being billed, switching changes record identities, so plan such a change with the human. [Guidance]

**Format.**
- JSON number, e.g. `3`, `347.5`, `0.0000001`. Stored as a decimal with 10 decimal places; more decimal places are cut. More than 18 digits before the decimal point overflow and cause a 500. [Confirmed storage; Inferred overflow]
- Send numbers, not numeric strings. Strings are probably accepted, but do not rely on it. [Inferred; Guidance]

**API validation.** [Confirmed]
- Required.
- **No range check**: negatives and zero are accepted.
- **Rated only:** if `Quantity` is 0, `Total` must also be 0. Otherwise the record fails with "A rated record cannot have a quantity of 0 with a total not equal to 0" and the whole request is rejected.

**Negative values.** Accepted by the API. Cumulative products bill negatives as credits; for other principles their effect is not defined, so agree with the human whether and how negatives are sent. [Confirmed: no filter; Guidance]

### 5.8 `Total` (Rated only) — the amount to bill

**What it means.** The **sell / charge amount** of the line, before Varibill's markup.

**What Varibill does with it.** [Confirmed]
- Bills `Total × (1 + markup% / 100)`. The markup comes from the contract's *Rated Data with Markup* price list. Varibill does not reprice rated data in any other way.
- Converts the marked-up amount with the forex (exchange rate) linked to that price list, at the reading's date, into the invoice currency, then adds tax from the Product's tax group.
- A missing markup, exchange rate or tax rate stops billing for that contract until the tenant fixes it (work items).

**What the value should represent.**
- The amount to bill for that record and date, before Varibill's markup. It can come straight from the source or be calculated by the collector (section 3.1).
- **Excluding tax.** [Confirmed] If the source amounts include tax, the collector removes it before sending.
- Whatever value arrives is the basis of the billed amount: Varibill only adds the contract's markup, converts the currency and adds tax. [Confirmed]
- **In the source currency of the exchange rate linked to the contract's *Rated Data with Markup* price list.** Ask the human which currency that is. [Confirmed rule; the value is tenant-specific]
- Full precision; Varibill rounds document totals to 2 decimals. [Confirmed]

**API validation.** [Confirmed] Required on `/Rated`. No range check (negatives accepted). Must be 0 when `Quantity` is 0.

### 5.9 `Cost` (Rated only) — the buy price

**What it means.** What the line costs the tenant (their buy price).

**What Varibill does with it.** [Confirmed]
- Stored as the cost of the line and used for profitability and margin reporting.
- It does **not** change the billed amount, is **not** marked up, and is **not** multiplied by `Quantity`. Send the cost of the **whole line**.
- Converted with the same exchange rate as `Total`, so send it in the same currency, excluding tax.

**What the value should represent.**
- The cost of that line to the tenant. It can come straight from the source or be calculated by the collector, as the requirements define (section 3.1). [Guidance]
- When the source has no cost, `Cost = Total` is a common choice. [Guidance]
- Because `Cost` never affects the billed amount, how it is derived changes cost and margin reporting only. [Confirmed]

**API validation.** [Confirmed] Required on `/Rated`. No range check.

### 5.10 `StartDate` and `EndDate` (Rated only, optional) — the period a charge covers

**What it means.** The period a rated charge line covers, such as a subscription term, renewal period or usage period.

**What Varibill does with it.** [Confirmed]
- The rated invoice line shows this period instead of the billing period, also for a Product billed in advance.
- It does **not** change the amount, `Quantity`, `Cost`, or which billing cycle bills the reading (`LastSeenDate` decides that).
- Readings with different periods, or with and without a period, appear on separate invoice lines.
- Not part of the record identity.

**What the value should represent.** The period the source gives for the charge line, e.g. its charge start and end dates. Leave both out when there is none; the line then shows the billing period. [Guidance]

**How to format it.** ISO 8601 date or UTC date-time, as for `LastSeenDate`, e.g. `2026-11-01` and `2026-11-30`. `EndDate` is the last day of the period. [Inferred]

**API validation.** [Confirmed]
- Optional, but send **both or neither**: "A rated record needs both a start date and an end date, or neither."
- `EndDate` must not be before `StartDate`: "A rated record cannot have an end date before its start date."
- Failure rejects the whole request with 400.

### 5.11 `Tag` — human-readable context

**What it means.** Free text for people. Its main purpose is to let the tenant **create missing Clients and Products** without going back to the vendor's portal. [Confirmed — Varibill staff]

**What Varibill does with it.** [Confirmed]
- Shown as a column in **Billing Data → Source Data**, where it is searchable and editable.
- Work items for a missing product or client identifier link to that grid, filtered by the identifier, so the tenant reads the Tag there.
- **Not** shown on invoices, reports or exports.
- **Not** part of the identity: a changed Tag (e.g. a customer rename) does not create a new record. The latest Tag sent overwrites the stored one.

**What the value should represent.** The **labels that go with the IDs** used in the identifiers: end-customer name, product name, plan/term. Further details can be added as the requirements need.

**Format.** [Guidance] Multi-line `Label: value` pairs joined with a newline (`\n` in JSON), maximum 400 characters in total. Example:
`"End Customer: Contoso Ltd\nProduct Name: Business Plan Standard\nTerm: Monthly"`

**API validation.** [Confirmed] Optional. `null` or missing is allowed and stored as empty. More than 400 characters fails and rejects the whole request, so **truncate to 400** before sending. [Guidance] Never put secrets in it.

### 5.12 Whitespace, case and separators (applies to all four identifiers)

- **Case:** identity comparison is **case-insensitive** (`ABC` and `abc` are the same record), but the original case is stored. [Confirmed]
- **Whitespace:** values are **not trimmed**. A trailing space produces a **different record** (different identity) that still matches the **same** product or client identifier (database comparisons ignore trailing spaces). Result: unexpected duplicates. **Trim every identifier before sending.** [Confirmed no trimming; Inferred effect; Guidance]
- **Separators between fields:** the identity hash joins the four fields **without a separator**, so `Client="AB", Product="C"` and `Client="A", Product="BC"` would collide. Real IDs make this very unlikely; do not design identifiers whose boundaries could shift. [Confirmed; Inferred risk]
- **Characters:** values are stored as Unicode text. No restricted character set is enforced. [Inferred] Keep identifiers to printable characters without control characters. [Guidance]

---

## 6. How validation and checks work, layer by layer

Validation happens in **three layers**, all **while the API request runs**.

```mermaid
flowchart TD
  A[HTTP request] --> L1{Layer 1: request checks<br/>auth, rate limit, body present, <= 50,000 records}
  L1 -- fail --> R1[401 / 429 / 400 - nothing stored]
  L1 -- pass --> L2{Layer 2: field validation<br/>every record, every field}
  L2 -- any record fails --> R2[400 - whole request rejected,<br/>no batch, nothing stored]
  L2 -- all pass --> L3[Layer 3: store and merge<br/>batch created, identity hash,<br/>de-duplication, upsert of readings]
  L3 -- server error --> R3[500 - batch may stay Pending;<br/>resend is safe]
  L3 -- done --> R4[201 Created - batch Successful]
```

### 6.1 Layer 1 — request checks (before any record is read)

| Check | Failure | Stored? | [Confirmed] |
|---|---|---|---|
| Basic credentials valid for this environment | 401 | No | ✓ |
| Rate limit per credential (section 4.5) | 429 | No | ✓ |
| Body present and readable as a JSON array | 400, message says the payload is null | No | ✓ (unparseable JSON or an unparseable date/number in any record lands here — Inferred) |
| At most 50,000 records | 400 with the limit in the message | No | ✓ |
| Tenant resolved | 400 | No | ✓ |
| Body size accepted by the server | 413-type status | No | Inferred |

Note that a single malformed value (a date string the server cannot parse, a number written as text that cannot be read) makes the **whole body** unreadable, which also gives a 400 for the whole request. [Inferred]

### 6.2 Layer 2 — field validation (all-or-nothing)

Every record in the array is validated against these rules **before anything is stored**: [Confirmed]

| Field | Rule | Failure message (shape) |
|---|---|---|
| `ClientIdentifier` | Required (not null, not empty, not whitespace); ≤ 200 characters | Names the field; standard required / maximum-length text |
| `ProductIdentifier` | Required; ≤ 200 | same |
| `RecordIdentifier` | Required; ≤ 200 (**also when *Ignore Record Identifier* is on**) | same |
| `UniqueIdentifier` | Required; ≤ 100 | same |
| `LastSeenDate` | Required; must not be the default/empty date | "Invalid Last Seen Date" |
| `Tag` | Optional; ≤ 400 | maximum-length text |
| `Quantity` | Required; any value | — |
| `Total`, `Cost` (Rated) | Required; any value | — |
| Rated cross-field rule | If `Quantity` = 0 then `Total` must be 0 | "A rated record cannot have a quantity of 0 with a total not equal to 0" |
| `StartDate`, `EndDate` (Rated) | Optional; both or neither; `EndDate` not before `StartDate` | "A rated record needs both a start date and an end date, or neither." · "A rated record cannot have an end date before its start date." |

How failures behave: [Confirmed]

- **One invalid record rejects the entire request.** No batch is created and no record is stored, including the valid ones.
- The response is **400** with the messages in `ValidationResults`. Messages name the field but **not the record's position**, so in a 10,000-record request you cannot tell which record failed from the response alone.
- There is no partial acceptance.
- **Not validated here:** negative numbers, date ranges, whether identifiers exist in Varibill, duplicates inside the request, the collector's Status and IP allow-list.

Consequence: **the collector must run the same checks itself before sending** (section 9), and should keep chunks reasonably small so one escaped bad record does not block a huge request.

### 6.3 Layer 3 — store and merge (identity, de-duplication, upsert)

When all records pass, the server — in the same request: [Confirmed]

1. Creates a **batch** (status *Pending*, batch date = arrival time in UTC).
2. Computes each record's **identity** (section 7.1).
3. Merges into stored data: new records and readings are inserted; existing readings are updated in place; duplicates inside the request are collapsed (section 7.2).
4. Sets the batch to **Successful** with **New / Updated / Duplicate** counts.
5. Answers **201**.

So a **201 means the data is stored**. It does **not** mean the identifiers are known to Varibill or that the data will be billed; that is decided later by Varibill's validation and billing.

If the server fails during this layer (500), a **Pending** batch may remain. Resend the same records; the merge rules make that safe. [Confirmed ordering; Inferred frequency]

The batch's *Duplicate* count is computed as New − Updated and is not reliable. Verify with the New / Updated counts and the Source Data screen. [Confirmed]

### 6.4 After billing

- A reading that is already **billed** and is resent with a different value is **overwritten silently** but **not billed again**, and no warning is raised. The tenant must rebill the invoice in Varibill. [Confirmed]
- Late data for a period already billed is **accepted but not billed** for state-type and Delta products (no warning). Cumulative and Rated readings that arrive late are still billed if they fall inside the next cycle's look-back window. [Confirmed]

---

## 7. Identity, resubmission and de-duplication

### 7.1 Identity

[Confirmed]

- **Record identity** = a hash of `lower(ClientIdentifier) + lower(ProductIdentifier) + [lower(RecordIdentifier), unless Ignore Record Identifier is on] + lower(UniqueIdentifier)`.
- **Reading identity** = record identity + exact `LastSeenDate`.

### 7.2 What happens when data is sent

| Situation | Unrated | Rated |
|---|---|---|
| New record or new date | Inserted as a new, unbilled reading | Same |
| Same record + same date again, **same values** | No change | No change |
| Same record + same date again, **different values** | `Quantity` overwritten in place | `Quantity`, `Total`, `Cost`, `Tag`, `StartDate`, `EndDate` overwritten in place |
| Same record, new `Tag` | Stored Tag replaced (also `RecordIdentifier` if it is ignored) | Same |
| Same record + same date **twice in one request** | Collapsed into one reading with the **highest** `Quantity` — **not summed** | **One** row kept (highest `Total`, then highest `Quantity`); the others are **dropped** |
| Reading already **billed**, resent with different values | Overwritten, **not billed again**, no warning | Same |
| Same records sent with the `interimData` header | Unbilled readings become interim (never billed); resending without the header turns them back into normal readings | Same |

[Confirmed]

### 7.3 Design consequences

1. **Resending is safe** (idempotent) for unbilled data. A failed or partial run can simply be re-run.
2. **Pre-aggregate in the collector.** If several source lines belong to the same record and date and should be added up, **sum them before sending**. Varibill keeps the highest, not the sum.
3. **Separate lines need separate identities.** If two charges for the same item on the same date must both be billed, give them different `UniqueIdentifier` values (e.g. include the source line ID).
4. **Deterministic `LastSeenDate`** for usage and rated data (section 5.6).
5. **Corrections after billing** do not flow through. Tell the human if the vendor issues late corrections.
6. **Deleting in Varibill:** *Delete unbilled* and *Delete interim* remove only unbilled data. Deleting a whole **batch or collector removes billed readings too**. Corrections should be sent as new submissions, not by deleting batches. [Confirmed]

---

## 8. What to establish with the human before building

### 8.1 Inputs to collect (do not assume them)

| # | Input | Why |
|---|---|---|
| 1 | Source system, its API/file documentation and its authentication method | To read the data. |
| 2 | Varibill environment: production `https://sc.varibill.com` or staging `https://stagingsc.varibill.com` | Base URL. Test in staging first if possible. |
| 3 | Where the **Tenant Key, Source Collector Key and Secret** will be kept | Secrets; never in code or logs. |
| 4 | **Rated or Unrated** for each data set | Chooses the endpoint. |
| 5 | Reuse existing Varibill Product identifiers / Client Identifications, or let the tenant create new ones from the `Tag` | If reused, the collector must reproduce the exact values. |
| 6 | Identifier prefixes and naming conventions | Keeps vendors apart. |
| 7 | Billing granularity for clients (account, subscription, department…) | Decides `ClientIdentifier`. |
| 8 | For rated data: the **currency** of `Total` / `Cost` expected (source currency of the rated price list's exchange rate) and whether the source amounts include tax | Section 5.8. |
| 9 | How `Cost` is obtained or calculated, and what to send when the source has none | Section 5.9. |
| 10 | Whether *Ignore Record Identifier* will be on | Section 5.4. |
| 11 | Run schedule and the tenant's billing cycle | State products need at least daily runs; missed-run monitoring uses the schedule. |
| 12 | Whether "nothing to report" runs should post an empty array | Sections 4.4 and 11. |
| 13 | Whether personal data may appear in identifiers or `Tag` | Privacy. |
| 14 | Collection behaviour (Point-in-Time, Period-Based, Historically Capable) and whether a back-fill date range is wanted | Recovery after failures. |
| 15 | Any selection, transformation or calculation the requirements call for: which data is included or left out, and how identifiers, `Quantity`, `Total`, `Cost` and `Tag` are derived | Section 3.1. Varibill only sees and bills what is submitted. |
| 16 | For rated data: whether the source gives a period for each charge line | Section 5.10. |

### 8.2 Mapping worksheet (present the answers for approval)

| Question to ask of the source data | Field | Rule of thumb |
|---|---|---|
| Who is the end customer, and what is their **stable ID**? | `ClientIdentifier` | ID / GUID, optional prefix, `#` for composites; ≤ 200 |
| What is sold, and what **code** identifies the priced variant? | `ProductIdentifier` | Code that identifies the priced item or variant; ≤ 200 |
| Which individual unit is it (user, VM, line)? | `RecordIdentifier` | Readable unit name; never empty; ≤ 200 |
| What never changes for that unit? | `UniqueIdentifier` | Immutable key; ≤ 100; deterministic hash if longer |
| On which date is it valid or did it occur? | `LastSeenDate` | Run date for state; source date for usage and charges; UTC |
| How many or how much, in the Product's unit? | `Quantity` | Read or calculated; meaning per billing principle |
| Is there a charge amount? (→ Rated) | `Total` | Sell amount, excluding tax, in the agreed currency |
| Is there a buy price? | `Cost` | From the source or calculated; often `Cost = Total` when there is none |
| Which human-readable names go with the IDs above? | `Tag` | `Label: value` lines; ≤ 400 |
| Does a rated charge line cover a period? | `StartDate` / `EndDate` | Both or neither; end not before start |

---

## 9. Pre-submission checklist (the collector's own validation)

Because one bad record rejects a whole request and the response does not say which record failed, the collector must check every record **before** sending. Records that fail should be logged with enough context to fix them (but no secrets) and **excluded or the run failed**, as agreed with the human. [Guidance]

**Per record:**

- [ ] `ClientIdentifier`, `ProductIdentifier`, `RecordIdentifier`, `UniqueIdentifier`: trimmed, not empty, not whitespace-only.
- [ ] Lengths: Client/Product/Record ≤ 200; Unique ≤ 100; Tag ≤ 400 (truncate Tag; hash Unique if too long; **never truncate** the other identifiers silently — truncation can merge different items).
- [ ] `LastSeenDate` present, valid ISO 8601, UTC (no offset or `Z`), no non-zero offset, consistent precision.
- [ ] `Quantity` present and numeric, in the Product's unit, at most 10 decimal places, no more than 18 integer digits.
- [ ] Negative values only where agreed with the human.
- [ ] Rated: `Total` and `Cost` present and numeric; **if `Quantity` = 0 then `Total` = 0**.
- [ ] Rated `StartDate` / `EndDate`: both or neither; `EndDate` not before `StartDate`.
- [ ] Unrated: no `Total` / `Cost` fields.
- [ ] Values the collector calculates or transforms still meet the field rules above, and the same input always gives the same output.
- [ ] No secrets in any field.

**Per request (chunk):**

- [ ] Rated and unrated records are in separate requests to their own endpoints.
- [ ] ≤ 10,000 records (hard limit 50,000).
- [ ] Records that share record identity **and** `LastSeenDate` have been **summed or deliberately de-duplicated** (otherwise Varibill keeps the highest and drops the rest).
- [ ] Records that are genuinely different lines have different `UniqueIdentifier` values.
- [ ] Sent to the right environment with that environment's credentials.
- [ ] `interimData` header sent only when the requirements call for interim data.

**Per run:**

- [ ] Every chunk's HTTP status checked; any 2xx = success; batch key (`PKRecord`) logged.
- [ ] 429 / 5xx / network errors retried with backoff; 400 / 401 not retried unchanged.
- [ ] Chunks that still failed are kept for the next run (resending is safe).
- [ ] Run outcome reported so missed runs and failures can be seen.

---

## 10. Worked examples

All examples are invented and illustrative. They show the format of the records only, not how a collector must derive the values.

### 10.1 Unrated, state (Discrete product): one licence per assigned user

Source returns a customer (`id`, `name`), a SKU (`code`, `name`) and the users assigned to it.

```json
[
  {
    "ClientIdentifier": "VENDORX#4b1c9a52-1f7e-4c1d-9a0e-2d6f8b3c7e11",
    "ProductIdentifier": "VENDORX#SKU-BUS-STD",
    "RecordIdentifier": "Licence for user 7f3e2d10",
    "UniqueIdentifier": "7f3e2d10-8a4b-4c2e-b1d0-5e6f7a8b9c0d#SKU-BUS-STD",
    "LastSeenDate": "2026-11-25T00:00:00",
    "Quantity": 1,
    "Tag": "End Customer: Contoso Ltd\nProduct Name: Business Standard"
  }
]
```

Sent on every daily run for every assigned licence. A user who loses the licence is no longer sent (Prorate on) or is sent once with `Quantity` 0 (Prorate off).

### 10.2 Unrated, usage (Cumulative product): call minutes per extension per day

```json
[
  {
    "ClientIdentifier": "PBX#100234",
    "ProductIdentifier": "PBX#OUTBOUND-MOBILE",
    "RecordIdentifier": "Extension 2001",
    "UniqueIdentifier": "100234#2001#OUTBOUND-MOBILE",
    "LastSeenDate": "2026-11-24T00:00:00",
    "Quantity": 347.5,
    "Tag": "End Customer: Fabrikam\nDestination: Mobile"
  }
]
```

`Quantity` = minutes for 24 November only, already summed over all calls that day. Re-running for 24 November updates the same reading, because the date is the usage date, not the run time.

### 10.3 Rated: a subscription charge line

```json
[
  {
    "ClientIdentifier": "VENDORY#ACC-20931",
    "ProductIdentifier": "VENDORY#PLAN-A#MONTHLY",
    "RecordIdentifier": "Subscription 88412 - 2026-11-01 to 2026-11-30",
    "UniqueIdentifier": "88412#INV-55031-L3",
    "LastSeenDate": "2026-11-01T00:00:00",
    "Quantity": 3,
    "Total": 206.64316,
    "Cost": 180.25,
    "StartDate": "2026-11-01",
    "EndDate": "2026-11-30",
    "Tag": "End Customer: Northwind Traders\nProduct Name: Plan A\nTerm: Monthly"
  }
]
```

IDs go in the identifiers and names in the `Tag`. `LastSeenDate` is the charge date from the source data, so a re-run produces the same reading. `Total` is the amount to bill, excluding tax; `Cost` is the cost of the whole line; `StartDate` / `EndDate` give the period the charge covers.

### 10.4 Requests that are rejected (and why)

| Payload problem | Result |
|---|---|
| One record in 10,000 has `"RecordIdentifier": ""` | 400; **none** of the 10,000 stored |
| `"UniqueIdentifier"` of three GUIDs joined by `#` (110 characters) | 400; whole request rejected |
| Rated record with `"Quantity": 0, "Total": 5` | 400; "A rated record cannot have a quantity of 0 with a total not equal to 0" |
| `LastSeenDate` missing | 400; "Invalid Last Seen Date" |
| `"LastSeenDate": "24/11/2026"` | 400 (body cannot be read) [Inferred] |
| 60,000 records in one request | 400; nothing stored |
| Rated record with `StartDate` but no `EndDate` | 400; "A rated record needs both a start date and an end date, or neither." |
| Production credentials sent to staging | 401 |

### 10.5 Requests that are accepted but will not be billed as intended

| Payload problem | What happens |
|---|---|
| `ProductIdentifier` not configured in Varibill | 201; work item "product identifier does not exist" at validation |
| `ClientIdentifier` is the customer **name**, later renamed | New value no longer matches; data stops linking; work item |
| Two source lines for the same item and date, sent separately in one request | 201; only the highest kept (not summed) → under-billing |
| Usage with `LastSeenDate` = run time, re-run an hour later | 201; two readings → **billed twice** (Cumulative / Rated) |
| `ClientIdentifier` with a trailing space | 201; a separate record that still links to the same client → possible double counting |
| `LastSeenDate` with `+02:00` | 201; time shifted to server local time, offset lost [Inferred] |
| Corrected value for an already billed reading | 201; stored value overwritten, **invoice not changed** |
| Delta meter value corrected downwards | 201; treated as a counter reset → the full new value billed |

---

## 11. Open questions — do not guess; ask the human

| Topic | Status | Safe default until answered |
|---|---|---|
| Business meaning and use of the `interimData` header | Unknown (interim data is never billed) | Leave it out unless the requirements call for interim data |
| Negative `Quantity` for non-Cumulative products | Accepted, effect undefined | Agree with the human |
| Currency of `Total` / `Cost` | Rule known (source currency of the rated price list's exchange rate, excluding tax); value is tenant-specific | Ask the human |
| Whether a run with no data should post `[]` | Possible; counts as a successful run for missed-run alerts | Ask the human |
| Exact text of the standard required / maximum-length messages | Not documented; messages name the field, not the record | Do not parse message text; rely on status codes and your own pre-validation |

---

## 12. Setup in Varibill (done by the human, not the collector)

1. **Billing Data → Source Collector → New.** Name, description, **Hosting Provider = Self Hosted** (for a custom collector), Status Active, *Validation & Billing* on. Decide **Ignore Record Identifier** before go-live. Set the schedule (CRON, read as UTC) and notification recipients for missed runs. Save, then copy the Tenant Key, Source Collector Key and Secret.
2. **Products:** one Product per distinct `ProductIdentifier`, with billing principle, unit conversion, tax group and product master. Products can be set up in advance, but often are not: the human may not know beforehand which `ProductIdentifier` values the source produces, and there can be many. The usual order is to run the collector first, then create the Products, and choose each one's billing principle, from the work items for unknown product identifiers, using the submitted fields and the `Tag` text for context. One collector can feed Products with different billing principles. [Confirmed — Varibill staff]
3. **Clients and contracts:** each end customer needs a contract (product master, billing cycle, a *Selling Rate* price list for unrated data and/or a *Rated Data with Markup* price list for rated data) and a **Client Identification** equal to the `ClientIdentifier` sent.
4. **Test** in staging, or with a small production batch. Check the collector's **Batches** tab (status, counts) and **Billing Data → Source Data** (filter by collector and date). Run validation and fix work items, using the `Tag` text to create missing Products and Client Identifications.
5. **Adjust and repeat.** Validation and billing can show gaps or additional needs in what the collector sends. The human then changes the collector, or asks for it to be changed, and the cycle repeats; this can go back and forth several times. A collector therefore has to exist and send data before this setup can be completed. Changing how identifiers are composed after data is billed changes record identities (section 7). [Confirmed — Varibill staff]
6. Schedule the collector and watch for missed-run e-mails.

---

## 13. Glossary

| Term | Meaning |
|---|---|
| Tenant | A Varibill customer (e.g. an MSP or reseller) who bills its own end customers. |
| Client / end customer | The tenant's customer, who receives the invoice. |
| BaseData / source data | Records submitted by collectors. |
| Record | One tracked item; identity = Client + Product + (Record) + Unique identifiers. |
| Reading | One observation of a record at one `LastSeenDate`. |
| Batch | One API request's worth of records. |
| Client Identification | Value on a contract that incoming `ClientIdentifier` values are matched to. |
| Product master | The group of Products a contract covers. |
| Price list | *Selling Rate* (prices unrated data) or *Rated Data with Markup* (markup % on rated `Total`). |
| Billing principle | The Product rule that turns readings into a billable quantity. |
| Prorate | Product setting: bill only the days an item was seen (on) or the whole cycle once seen (off). |
| Look-back / look-forward | Days before / after a billing cycle that validation and billing also search. |
| Work item | A validation problem shown to the tenant before billing. |
| Interim data | Readings marked as provisional; stored but never billed. |
| Missed run | No Successful batch arrived within the collector's schedule. |
