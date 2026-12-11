# Source Collector setup

Guides, samples and reference files for building **Varibill Source Collectors**: the components that send billing data (BaseData records) to Varibill through the Source Collector API.

The guides are written for AI agents working with a human. A person can read them too.

## Where to start

| Step | Guide | What it covers |
|---|---|---|
| 1 | [`workspace-setup-initiate.md`](workspace-setup-initiate.md) | **Start here.** Explains the two ways to set up a workspace and asks which one to use. |
| 2a | [`workspace-setup-github.md`](workspace-setup-github.md) | Copies this repository into a new GitHub repository the user owns, with a local working copy. |
| 2b | [`workspace-setup-local.md`](workspace-setup-local.md) | Copies this repository into a plain local folder, with no Git. |
| 3 | [`source-collector-basedata-guide.md`](source-collector-basedata-guide.md) | Building the collector: the API contract, every BaseData field, validation, identity and de-duplication, and what to agree with the human before building. |

Steps 1 and 2 are needed once, to set up a workspace. Step 3 is the reference for every collector you build.

## Start the setup

Paste this prompt into your AI agent (for example Claude Code, GitHub Copilot or Cursor):

```text
Initiate: set up my Varibill Source Collector workspace. Read and follow the official guide at
https://raw.githubusercontent.com/Varibill/varibill-integration/main/source-collector-setup/workspace-setup-initiate.md
```

If your agent can't read `raw.githubusercontent.com`, use the same guide on `github.com` instead:

```text
Initiate: set up my Varibill Source Collector workspace. Read and follow the official guide at
https://github.com/Varibill/varibill-integration/blob/main/source-collector-setup/workspace-setup-initiate.md
```

The agent explains the two ways to set up a workspace, asks which one you want, and then follows that setup guide with you.

## Folder contents

| Path | Contents |
|---|---|
| [`code-samples/`](code-samples/) | Runnable samples in PowerShell, Python and JavaScript that post dummy records to the API. See its [README](code-samples/README.md). |
| [`references/`](references/) | Example XML files: `publisher-schema-example.xml` (a parameter schema showing each supported field type and attribute) and `publisher-properties-example.xml` (matching example parameter values). |
