# AGENTS.md

Instructions for AI agents building Varibill Source Collectors in this repository.

A Source Collector reads billing data from a vendor or service provider and sends it to Varibill as BaseData records through the Source Collector API.

## Before you build a Source Collector

1. **Read [`source-collector-setup/source-collector-basedata-guide.md`](source-collector-setup/source-collector-basedata-guide.md) in full, every time, before you write any collector code.** It is the authority on the API contract, every BaseData field, validation, identity and de-duplication. Pay particular attention to:
   - its confidence markers, and the rule to ask the human instead of guessing where it says **[Unknown]**
   - what to establish with the human before building, and the field mapping to present for approval before you write code
   - the pre-submission checklist
2. **Read the samples in [`source-collector-setup/code-samples/`](source-collector-setup/code-samples/)** (start with its [README](source-collector-setup/code-samples/README.md)) for a basic understanding of how a collector authenticates, builds records, posts them and handles responses.

The samples only post dummy records. They show the basics; they are not a template you must follow. Design each collector around what its source and the human's requirements need: how it reads the data, how it selects, combines or calculates values, and how it is structured. That freedom ends at the BaseData guide: the records a collector sends must meet its rules.

## Where Source Collector code goes

Every Source Collector lives under `source-collectors/` at the repository root, grouped by **technology**, then by **vendor or service provider**, and then has a folder of its own:

```
varibill-integration/
└── source-collectors/
    ├── <technology>/
    │   ├── <vendor>/
    │   │   ├── <CollectorName>/
    │   │   │   └── <CollectorName>.<ext>
    │   │   └── <CollectorName>/
    │   │       └── <CollectorName>.<ext>
    │   └── <vendor>/
    │       └── <CollectorName>/
    │           └── <CollectorName>.<ext>
    └── <technology>/
        └── <vendor>/
            └── <CollectorName>/
                └── <CollectorName>.<ext>
```

For example, a PowerShell collector named `ExampleReseller` for a vendor named `ExampleVendor` is `source-collectors/powershell/ExampleVendor/ExampleReseller/ExampleReseller.ps1`.

- **`<technology>`**: the language or runtime the collector is written in, in lowercase. Use the same names as the folders in `source-collector-setup/code-samples/` (`powershell`, `python`, `javascript`). For a technology without a sample folder, use its common lowercase name.
- **`<vendor>`**: the vendor or service provider the collector reads from, named as the vendor writes its own name, without spaces.
- **`<CollectorName>`**: the name of this collector, without spaces. One vendor can have several collectors (for example, one per product, API or data feed), each in its own folder. Agree the name with the human.
- **`<CollectorName>.<ext>`**: the collector's main file has the same name as its folder, with the technology's file extension (`.ps1`, `.py`, `.js`).
- All of a collector's files (code, configuration, its README) go inside its own collector folder.
- Create the technology, vendor and collector folders when they don't exist yet. Never put collector code directly in `source-collectors/`, a technology folder or a vendor folder.
- If a collector folder with the name you plan to use already exists, ask the human whether to change that collector or choose a different name.

`source-collector-setup/` holds the guides, samples and reference files. Don't put collector code there.

## Files you must not change

Never change, rename, move or remove [`source-collector-setup/source-collector-basedata-guide.md`](source-collector-setup/source-collector-basedata-guide.md). It is the authority on what a collector sends to Varibill, and a changed copy would let a collector pass rules it should fail. If you think it is wrong, out of date or doesn't cover your case, tell the human; don't edit it or work around it.

The only exception is a workspace update: while you follow the official workspace update guide (`source-collector-setup/workspace-setup-update.md`, read from Varibill's repository, not from this workspace), you may replace this file with Varibill's official copy if the human approves it in that guide's plan. Never edit it in any other way.

## Secrets

The Tenant Key, Source Collector Key and Source Collector Secret are secrets, as are any credentials for the vendor's system. Never hard-code, commit, log or echo them. Read them at run time from wherever the human's environment keeps secrets.

## Workspace key

This key identifies a workspace made from Varibill's Source Collector repository. The workspace update guide (`source-collector-setup/workspace-setup-update.md`) compares it with the key in Varibill's own `AGENTS.md`, and only updates the workspace if the two match.

Varibill workspace key: 37c07fd5-83eb-41a6-948a-aabaa38d21dc

Never change, move or remove the key line above. The key is not a secret and doesn't protect anything; it only shows that this workspace and Varibill's repository belong together.
