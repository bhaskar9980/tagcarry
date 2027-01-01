# TagCarry: API, commands and wrappers

Everything runs on your own computer or build server. The HTTP API answers only on `127.0.0.1`. Checking and comparing is free. Saving a repaired PDF needs a license or the free trial, see [License](USER_GUIDE.md#license). Without one, the HTTP API answers with the status 402.

---

## 1. Python

`TagCarryClient()` does the work itself, without a server. `TagCarryClient("http://127.0.0.1:8765")` sends it to a TagCarry that is already running, and tries again by itself if that one is busy.

```python
from tagcarry.client import TagCarryClient

# Direct in-process mode
cli = TagCarryClient()
audit = cli.audit("v2_reexported.pdf", run_verapdf=False)
diff = cli.diff("v1_remediated.pdf", "v2_reexported.pdf")
manifest = cli.repair("v2_reexported.pdf", out_pdf="repaired.pdf", ref_v1="v1_remediated.pdf")

# Loopback HTTP API mode with idempotent async batch
with TagCarryClient("http://127.0.0.1:8765") as remote:
    task = remote.submit_async_batch(
        zip_file="docs.zip", earlier_files=["last_year.zip"], idempotency_key="nightly-2026-12-28"
    )
    done = remote.wait_task(task["task_id"], timeout=180)
```

---

## 2. HTTP API

It runs as long as the web app runs. `tagcarry serve` starts both.

- Send files as form data, for example `curl -F "file=@report.pdf" http://127.0.0.1:8765/api/v1/audit`.
- An error comes as JSON with a text in `detail`. The status 402 means that saving needs a license or the trial, 409 that something else is running with the same files, and 429 that too much is waiting already.
- The page **API & CLI** in the web app shows the fields of every endpoint. For other tools, there is an OpenAPI file at `/api/v1/openapi.json`.
- The web app itself also uses paths without `v1`. Do not build on them, because they can change.

| Method | Path | What it does |
|---|---|---|
| `GET` | `/api/v1/reference` | All commands and endpoints, as on the page API & CLI. |
| `GET` | `/api/v1/health` | Shows that TagCarry is running, and its version. |
| `GET` | `/healthz` | Shows that TagCarry is running, and its version. |
| `GET` | `/readyz` | Shows that the saved checks can be read, and how many background tasks are running. |
| `GET` | `/api/v1/metrics` | Numbers for monitoring: uptime, checks, batches, tasks and disk space. |
| `GET` | `/api/v1/doctor` | Shows the version, the place of your data, and if veraPDF and Java were found. |
| `GET` | `/api/v1/rules` | All built-in rules. |
| `GET` | `/api/v1/fixtures` | The sample PDFs that come with TagCarry. |
| `POST` | `/api/v1/fixtures/{fixture_id}/run` | Repairs one of the samples and saves it as a check. Takes lang, merge_split_spans and run_verapdf, like analyze. |
| `POST` | `/api/v1/analyze` | Checks and repairs a PDF and saves it as a check. |
| `POST` | `/api/v1/audit` | Checks one PDF and lists every problem. Saves nothing. |
| `POST` | `/api/v1/diff` | Compares two versions and lists what got lost in the new one. Saves nothing. |
| `POST` | `/api/v1/repair` | Repairs a PDF. With download=true, the answer is the repaired PDF, and nothing is saved. Otherwise the same as analyze. |
| `POST` | `/api/v1/jobs/async` | Starts a check in the background and answers at once with a task_id. With the header Idempotency-Key, the same upload starts only once. |
| `POST` | `/api/v1/batches/async` | Starts a batch in the background and answers at once with a task_id. With the header Idempotency-Key, the same upload starts only once. |
| `GET` | `/api/v1/tasks` | The last background tasks. |
| `GET` | `/api/v1/tasks/{task_id}` | State, progress and result of a background task. |
| `GET` | `/api/v1/tasks/{task_id}/wait` | Waits until a background task is finished. The status 202 means that it still runs, so ask again. |
| `GET` | `/api/v1/jobs` | The saved checks, the newest first. |
| `POST` | `/api/v1/jobs/purge` | Deletes all saved checks and batches with their PDFs. |
| `GET` | `/api/v1/jobs/{job_id}` | The whole result of a check. |
| `DELETE` | `/api/v1/jobs/{job_id}` | Deletes a check with its PDFs. |
| `POST` | `/api/v1/jobs/{job_id}/reapply` | Repairs the PDF of a check again, with the decisions of a person. Part 4 of the user guide shows the JSON for it. |
| `GET` | `/api/v1/jobs/{job_id}/repaired.pdf` | The repaired PDF. Needs a license or the free trial. |
| `GET` | `/api/v1/jobs/{job_id}/manifest.json` | The whole result of a check as a file. |
| `GET` | `/api/v1/jobs/{job_id}/report.html` | The report of a check as a web page. |
| `GET` | `/api/v1/jobs/{job_id}/report.csv` | The report of a check as a table. |
| `POST` | `/api/v1/batches` | Repairs many PDFs. The answer comes when all are finished. |
| `GET` | `/api/v1/batches` | The saved batches, the newest first. |
| `GET` | `/api/v1/batches/{batch_id}` | The result of a batch, with one entry for each PDF. |
| `DELETE` | `/api/v1/batches/{batch_id}` | Deletes a batch with its PDFs. |
| `POST` | `/api/v1/batches/{batch_id}/resume` | Continues a batch that was interrupted. |
| `POST` | `/api/v1/batches/{batch_id}/files/{number}/review` | Opens one PDF of a batch as its own check, so that a person can decide about tags and descriptions. |
| `GET` | `/api/v1/batches/{batch_id}/download.zip` | The repaired PDFs of a batch in one ZIP file. Needs a license or the free trial. |
| `GET` | `/api/v1/batches/{batch_id}/report.csv` | The report of a batch as a table. |
| `GET` | `/api/v1/batches/{batch_id}/report.html` | The report of a batch as a web page. |
| `GET` | `/api/v1/settings` | The settings. |
| `PUT` | `/api/v1/settings` | Changes settings. Send them as JSON, with the names that the GET request shows. |
| `GET` | `/api/v1/plans` | The prices and the ways to pay. |
| `GET` | `/api/v1/license` | The license of this computer, and if you can save repaired PDFs. |
| `DELETE` | `/api/v1/license` | Removes the license key from this computer. |
| `POST` | `/api/v1/license/trial` | Starts the free trial. This works once. |
| `POST` | `/api/v1/license/activate` | Enters a license key. Send it as JSON in license_key. |
| `GET` | `/api/v1/license/export` | The license key as a file, for another computer. |
| `GET` | `/api/v1/billing/orders` | The orders that were written on this computer. |
| `POST` | `/api/v1/billing/checkout` | Writes an order and an email with it. Nothing is sent. Send plan_id, seats, customer_name, customer_email, country and accepted_terms as JSON. |
| `GET` | `/api/v1/billing/orders/{order_id}/invoice.html` | An order as a page to print. |

---

## 3. Commands

`tagcarry <command> --help` and the page **API & CLI** in the web app show the options. The [user guide](USER_GUIDE.md#2-commands) has examples.

| Command | What it does |
|---|---|
| `tagcarry repair` | Repairs a PDF. With the earlier version, lost tags come back. |
| `tagcarry audit` | Checks one PDF and lists every problem. |
| `tagcarry diff` | Compares two versions and lists what got lost in the new one. |
| `tagcarry batch` | Repairs many PDFs at once. Exit code 2: a PDF failed. |
| `tagcarry resume-batch` | Continues a batch that was interrupted. |
| `tagcarry ci-gate` | Checks a PDF in a build. Exit code 0: passed, 2: not good enough, 1: the check could not run. |
| `tagcarry watch` | Repairs every PDF that arrives in a folder, until you stop it with Ctrl+C. |
| `tagcarry report` | Makes a report from the file of repair --json. |
| `tagcarry license` | Starts the free trial, or shows, enters or removes your license key. |
| `tagcarry doctor` | Shows the version, the place of your data, and if veraPDF and Java were found. |
| `tagcarry rules` | Lists all built-in rules. |
| `tagcarry fixtures` | Makes sample PDFs to try TagCarry with. |
| `tagcarry serve` | Starts the web app and the HTTP API on this computer. |

- **Remote API mode on CLI:** Pass `--api-url http://127.0.0.1:8765` (or set `TAGCARRY_API_URL`) to route `audit`, `diff`, `repair`, `batch`, `resume-batch`, `doctor`, or `ci-gate` through a warm server daemon with retries.
- **CI Regression Gate (`ci-gate`):**

```bash
tagcarry ci-gate build/manual_v2.pdf \
  --ref-v1 baseline/manual_v1.pdf \
  --out-pdf build/manual_repaired.pdf \
  --require-zero-drift \
  --sarif artifacts/tagcarry.sarif \
  --junit artifacts/tagcarry.xml \
  --github-summary "$GITHUB_STEP_SUMMARY"
```

The gate checks the repaired copy, so publish the file from `--out-pdf` and not the original. Without `--out-pdf`, the gate fails if the original still needs repairs. The [troubleshooting table](USER_GUIDE.md#7-troubleshooting) explains what to do about `UA-CONT-02`, `UA-TREE-01`, `CHECK-ALT` and `LOST_TAG`.

Exit codes: `0` = passed, `2` = gate failed thresholds, `1` = runtime error. `batch` and `resume-batch` also return `2` if a PDF failed. If new text looks like a heading, or a new table has no header cells, the gate still passes and lists it under `warnings`, because a person has to decide that.

- **Fault-Tolerant Hotfolder Watcher (`watch`):**

```bash
tagcarry watch ./inbox_pdfs \
  --ref-dir ./baseline_v1 \
  --out ./repaired_out \
  --interval 2.0
```

Verifies file write stability before ingesting, records atomic `.tagcarry_watch_state.json`, emits `<name>_repaired.pdf` + `<name>_report.html`, and isolates corrupted PDFs in `_failed/` without stopping the watcher. If the server from `--api-url` is away for a moment, the watcher tries the same PDF again.

---

## 4. Cross-Platform Wrappers (`wrappers/`)

- **GitHub Action:** [`wrappers/github-action/action.yml`](../wrappers/github-action/action.yml), for TagCarry in a build with many options. Install the package first, and put the license key into `TAGCARRY_LICENSE_KEY` in the `env` of the job. The [short way](USER_GUIDE.md#5-build-servers-and-docker) needs no action.
- **Node 20/22+ ESM Client & CLI:** [`wrappers/node/tagcarry-wrapper.mjs`](../wrappers/node/tagcarry-wrapper.mjs) (`zero` npm dependencies)
- **PowerShell Module:** [`wrappers/powershell/TagCarry.psm1`](../wrappers/powershell/TagCarry.psm1)
- **POSIX Bash Wrapper:** [`wrappers/bash/tagcarry.sh`](../wrappers/bash/tagcarry.sh)
