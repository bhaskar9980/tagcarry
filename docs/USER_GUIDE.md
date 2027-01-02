# TagCarry: user guide

TagCarry checks PDFs by the technical rules of PDF/UA-1. It compares a new export with the earlier version, puts lost tags back and shows that the pages still look the same.

> **What it does not do:** It does not certify that a PDF meets the law (ADA Title II, Section 508, European Accessibility Act). If a description fits its picture, or if the reading order makes sense, only a person can say. Test with a screen reader (NVDA, JAWS, VoiceOver) before you publish.

---

## 1. Quick start

### Windows, without Python

1. Download the newest `TagCarry-…-windows.zip` from [Releases](https://github.com/bhaskar9980/tagcarry/releases) and unpack it. GitHub shows the SHA-256 checksum next to the file, in case your IT department wants to compare it.
2. Double-click `tagcarry.exe`. Windows warns you the first time, because the program has no paid certificate. Click **More info**, then **Run anyway**. Your browser opens `http://127.0.0.1:8765`.
3. Close the black window to stop TagCarry.

Your checks and settings are in another folder, `%LOCALAPPDATA%\TagCarry`. Stop TagCarry before you do one of these:

- **Update:** replace the unpacked folder with the new one. Your checks and your license stay.
- **Back up:** copy `%LOCALAPPDATA%\TagCarry`.
- **Remove:** delete both folders.

In a terminal, `tagcarry.exe` knows all the [commands](#2-commands) below. In PowerShell, write `.\tagcarry.exe` instead of `tagcarry`.

### Mac and Linux

You need Python 3.11 or newer. The package is readable Python code, so your IT department can see what it does.

```bash
python3 -m venv ~/tagcarry
~/tagcarry/bin/pip install https://github.com/bhaskar9980/tagcarry/releases/download/v1.2.2/tagcarry-1.2.2-py3-none-any.whl
~/tagcarry/bin/tagcarry serve --open
```

To update, run the second line with the address of the new version. To remove TagCarry, delete `~/tagcarry` and `~/.local/share/tagcarry`.

### License

Checking and comparing is free. Saving a repaired PDF needs a license, or the free trial of 14 days. In the web app, both are on the page **Plans**. On the command line:

```bash
tagcarry license trial
tagcarry license activate YOUR-KEY
tagcarry license status
```

A build server reads the key from the environment variable `TAGCARRY_LICENSE_KEY`. TagCarry checks the key on your computer, without any connection. After its last day, a license still works for 14 days, so that a late payment does not stop your work.

### Optional: `veraPDF` as a second check

TagCarry works with its own rules. If `veraPDF 1.30.4` is installed, TagCarry also runs it for you (`verapdf --format json --flavour ua1`). It looks for it in this order:

1. The file named in the environment variable `TAGCARRY_VERAPDF_PATH`.
2. `verapdf` on your system `PATH`.
3. The folder `verapdf` in your user folder. The [installer of veraPDF](https://docs.verapdf.org/install/) suggests this folder, so a normal installation is found.

---

## 2. Commands

`tagcarry --help` shows all commands, and `tagcarry <command> --help` shows the options of one. The page **API & CLI** in the web app has the same lists.

#### `fixtures`: Generate reproducible `v1`/`v2` sample pairs
```powershell
tagcarry fixtures --out sample_corpus
```
Makes PDFs to try TagCarry with. It generates four synthetic InDesign/Word-style scenarios with embedded SIL OFL `Inter` TrueType fonts:
- `pair_01_annual_report`: Wiped `/Lang`, XMP `pdfuaid:part=1`, `/Alt`, `<TH> /Scope`, unwrapped graphic paths, and empty `<Span>` bloat.
- `pair_02_policy_notice`: Reading-order flip, `H2 → H3` role regression (triggering an `H1 → H3` heading skip), and wiped seal `/Alt`.
- `pair_03_clean_noop`: Identical content with reshuffled object IDs and MCIDs shifted by `+10` (proves zero false positives).
- `pair_04_indesign_split_spans`: Line-by-line `<P><Span>...</Span></P>` fragmentation plus wiped `/Alt`, unwrapped rule, and lost metadata.

#### `audit`: Deterministic PDF/UA-1 mechanical check (+ optional `veraPDF`)
```powershell
tagcarry audit sample_corpus\pair_01_annual_report\v2_reexported.pdf --json .local_jobs\audit.json
```
Separates `mechanical` findings (auto-fixable) from `semantic_review` findings (human judgment required), prints a reading-order readout, and attaches `veraPDF` output when detected.

#### `diff`: Structural `v1 → v2` tag-tree regression diff
```powershell
tagcarry diff `
  sample_corpus\pair_01_annual_report\v1_remediated.pdf `
  sample_corpus\pair_01_annual_report\v2_reexported.pdf `
  --json .local_jobs\diff.json
```
Aligns nodes by role, normalized text hash/similarity, page, and bounding-box geometry, never by regenerated PDF object IDs or raw MCIDs. Detects wiped `/Alt`, `/ActualText`, `/E`, `<TH> /Scope`, `/BBox`, role regressions, text and pictures that lost their tag (`LOST_TAG`), LIS reading-order shifts, document-metadata regressions, unwrapped graphics delta, and empty `<Span>` bloat delta.

#### `repair`: Safe mechanical fix + `v1` carry-forward + pixel-diff proof
```powershell
tagcarry repair sample_corpus\pair_01_annual_report\v2_reexported.pdf `
  --ref-v1 sample_corpus\pair_01_annual_report\v1_remediated.pdf `
  --lang en-US `
  --out .local_jobs\repaired.pdf `
  --diff-dir .local_jobs\px `
  --dpi 100 `
  --json .local_jobs\repair_report.json
```
Needs a license or the trial. Never overwrites the input PDF. Applies deterministic mechanical fixes, carries forward verified attributes from `--ref-v1`, gives headings and table headers that became normal text their tag back (`CARRY-ROLE`), gives links without a description (`/Contents`) the one from `--ref-v1` (`CARRY-LINK`) or else their visible text, lists pictures that changed and does not copy their old description (`CHECK-ALT`), rebuilds `/ParentTree`, verifies after-repair `audit` + `veraPDF`, and renders 3-panel pixel-diff proof PNGs (`Before | Repaired | Diff Heatmap`). `losses_left` in the output lists what from `v1` is still lost, like a heading with another level or a changed reading order, and new text that may need another tag (`NEW_TAG`).

#### `serve`: Start the local web workbench
```powershell
tagcarry serve --host 127.0.0.1 --port 8765
```
Accepts only `127.0.0.1` or `localhost`.

### More commands

- **`batch`**: Repairs all PDFs of a folder or ZIP file and writes a ZIP file with the results and a CSV list. With the earlier versions, lost tags come back, too:

  ```powershell
  tagcarry batch new_folder --ref-dir old_folder --out results
  ```

  A new PDF and its earlier version need the same file name. Only the year or the version may differ, for example `report-2026.pdf` and `report-2025.pdf`. TagCarry names every PDF without a partner. A new run replaces the results of the last one, but it stops if you changed one of them, so your work is not lost. `resume-batch results` continues a batch that was interrupted.
- **`watch`**: Repairs every PDF that arrives in a folder. See the [API reference](API_AND_CLI_WRAPPERS.md#3-commands).
- **`ci-gate`**: Stops a build when a PDF is not good enough. See [Build servers](#5-build-servers-and-docker).
- **`license`**: Starts the trial, or shows, enters and removes your license key.
- **`report`**: Makes an HTML or CSV report from the file of `repair --json`.
- **`rules`**: Print the built-in PDF/UA-1 / Matterhorn rule catalog (`UA-META-*`, `UA-PAGE-*`, `UA-FONT-*`, `UA-ANNOT-*`, `UA-TREE-*`, `UA-STRUCT-*`, `UA-LANG-*`, `UA-FILE-*`, `UA-CONT-*`, `UA-IMG-*`, `UA-TBL-*`, `UA-BLOAT-*`, `UA-HEAD-*`).
- **`doctor`**: Shows the version, the place of your data, and if `veraPDF` and Java were found.

---

## 3. Web UI Walkthrough

Navigate cleanly across the top-bar views and modal drawers:

1. **Check**
   - Choose the new PDF and, if you have it, the earlier version with good tags. Then click **Check and repair**, or try a sample.
   - **Options** holds the language for PDFs without one, joining of split lines (`merge_split_spans`) and `veraPDF`.
2. **Result** (opens after a check, or from **History**)
   - The top shows how many problems are left, the `veraPDF` result and if the pages still look the same. Download the repaired PDF and the reports here.
   - **Review:** pictures, headings and table headers. Lost tags that TagCarry put back are marked **Restored**. New text that looks like a heading, and the first cells of a new table without header cells, are marked **New, looks like H2** (or another tag), so that you choose their tag. A picture that changed does not get its earlier description back by itself: click **Use the earlier description** if it still fits. Type a new description, choose another tag or table header direction, or tick **Do not restore**. Then click **Save and check again**.
   - **Pages:** compare the pages with a slider, side by side, as a picture of the differences or with the tags on top. The list next to it shows what a screen reader says and reads it aloud.
   - **Changes:** what is different from the earlier version, with filters and a search.
   - **Problems and repairs:** open problems, what is still lost from the earlier version, new text that may need another tag, `veraPDF` rules that failed, and every repair.
3. **Batch**
   - Choose the new PDFs, as many files or as one ZIP file. In the second box, choose their earlier versions with good tags. TagCarry finds the pairs by the file names: only the year or the version may differ.
   - Then download the repaired PDFs and the HTML or CSV report. The column **Earlier version** shows the pairs, and how many tags are still lost.
   - **Review** opens one file of the batch as its own check, so that you can decide about new text and pictures. The files of the batch stay as they are, so download this one PDF from its own page.
4. **History**
   - Search, open or delete earlier checks. **Rules** lists every built-in rule and says if TagCarry or a person repairs it.

5. **API & CLI**
   - Pick a task and copy the code for the command line, Python, HTTP, Node, PowerShell or GitHub Actions. Below are all commands and all HTTP endpoints with their options.
6. **Plans**
   - Start the free trial, order the Team license or the repair service, or enter a license key. The page also shows until when your license is valid. You need no account.

**Settings** and **Help and about** (what TagCarry is, what it can and cannot do, keyboard shortcuts) are at the bottom of every page. The bar at the top has them, too, and the key `?` opens the help. If you control the computer with your voice, switch the keyboard shortcuts off there.

---

## 4. Human-in-the-Loop Overrides

Mechanical carry-forward handles safe metadata and previously verified attributes automatically, while keeping humans in charge of semantic decisions. On the **Review** tab of a result, or with `POST /api/v1/jobs/{job_id}/reapply`, you can supply:

| Override Field | Purpose |
|---|---|
| `alt_overrides` | Author or refine `/Alt` text on specific `<Figure>` nodes (e.g., when a figure is new in `v2` or `v1` alt text needs updating). |
| `scope_overrides` | Override `<TH>` `/Scope` (`Column`, `Row`, or `Both`) when table header geometry requires human judgment. |
| `role_overrides` | Choose the tag of an element yourself, for example another heading level. Your choice wins over the tag from the earlier version. |
| `skip_carry_indices` | Exclude specific `v1` matches from automatic carry-forward when content changed intentionally. |
| `merge_split_spans` | Toggle line-split `<Span>` folding during structural analysis. |

Over HTTP, send them as JSON. The numbers are the `v2_index` of the elements in `diff_before.items` of the check:

```json
{"overrides": {"alt_overrides": {"12": "Bar chart: sales by year"}, "role_overrides": {"3": "H2"}, "skip_carry_indices": [7]}}
```

After re-applying overrides, TagCarry regenerates `repaired.pdf`, re-runs the audit (and `veraPDF` if enabled), and recomputes pixel-diff proof so you immediately verify both structural and visual integrity.

---

## 5. Build servers and Docker

TagCarry runs on your own build server, so your PDFs never leave it. Every system works the same way: install the package, put the license key into `TAGCARRY_LICENSE_KEY` and run `tagcarry ci-gate`. For example with GitHub Actions:

```yaml
- uses: actions/setup-python@v7
  with:
    python-version: 3.12
- run: pip install https://github.com/bhaskar9980/tagcarry/releases/download/v1.2.2/tagcarry-1.2.2-py3-none-any.whl
- run: tagcarry ci-gate new.pdf --ref-v1 old.pdf --out-pdf repaired.pdf --require-zero-drift
  env:
    TAGCARRY_LICENSE_KEY: ${{ secrets.TAGCARRY_LICENSE_KEY }}
```

Publish `repaired.pdf`, not the original. Without `--out-pdf`, the command only checks, and that needs no license. To install without the internet, download the package once and give `pip` its file name. Its own requirements come from the Python Package Index or from the mirror of your company.

### Docker, with the network switched off

Save this as `Dockerfile`:

```dockerfile
FROM python:3.12-slim
RUN pip install https://github.com/bhaskar9980/tagcarry/releases/download/v1.2.2/tagcarry-1.2.2-py3-none-any.whl
ENTRYPOINT ["tagcarry"]
```

Then:

```bash
docker build -t tagcarry:1.2.2 .
mkdir -p out
docker run --rm --network none --user "$(id -u):$(id -g)" -e TAGCARRY_LICENSE_KEY \
  -v "$(pwd)/pdfs:/input:ro" -v "$(pwd)/out:/output" \
  tagcarry:1.2.2 repair /input/new.pdf --ref-v1 /input/old.pdf --out /output/repaired.pdf
```

`--network none` means that the program has no connection at all.

---

## 6. Where your data is

Everything is in one folder: `%LOCALAPPDATA%\TagCarry` on Windows, and `~/.local/share/tagcarry` on Mac and Linux. To use another one, set `TAGCARRY_DATA_DIR`.

- **`tagcarry.db`:** the list of your checks, your settings and your license
- **`jobs`** and **`batches`:** the PDFs and reports of each check
- **`tagcarry.log`:** errors. It can contain the names of your files.

TagCarry makes no connection to the internet. It has no updates of its own, no fonts from other servers and no statistics. Delete single checks or all of them in **History**.

---

## 7. Troubleshooting

| Issue | Resolution |
|---|---|
| `veraPDF was not found` | Install it with its [installer](https://docs.verapdf.org/install/) and keep the suggested folder, or put `verapdf` on `PATH`. It needs Java. |
| `refuses to bind non-loopback addresses` | TagCarry opens only on your own computer. Use `--host 127.0.0.1` or `localhost`. |
| `To save a repaired PDF, …` | Start the free trial or enter your license key, see [License](#license). |
| `This is not a complete license key` | Copy the whole key from the email, from `TC1` to the last letter. |
| Unembedded font error (`UA-FONT-01`) | TagCarry intentionally marks this `semantic_review` (`auto_fixable: false`). Re-export from the source app (InDesign/Word) with all fonts embedded. |
| Font does not name its letters (`UA-FONT-02`) | The letters are only shapes, so a screen reader can read nonsense. Export again with another font or with Unicode text. Sometimes the file names the letters next to the text. Then a screen reader can read them and the gate lets the file pass, but a PDF/UA checker still reports it. |
| Link or form field without a tag (`UA-ANNOT-01`) | A screen reader does not announce it. Tag it in your PDF editor. |
| Link, form field or comment without a description, or in the wrong tag (`UA-ANNOT-02`) | A screen reader reads the description of a link (`/Contents`) or field (`/TU`, often called tooltip). TagCarry gives a link its old description or its visible text. What is still reported after the repair needs you: add it in your PDF editor. |
| Tags in the wrong order (`UA-STRUCT-01`) | For example text directly in a list, or table rows with different numbers of cells. Repair the tags in your PDF editor. |
| Font or file settings (`UA-FONT-03`, `UA-FILE-01`) | The program that made the PDF wrote settings that PDF/UA does not allow. Update it, or choose other export settings. |
| Unknown language code (`UA-LANG-01`) | Use a code like `en` or `pt-BR` for the document or the marked text. |
| Untagged PDF (`UA-TREE-01`) | The PDF has no tags at all, for example a scan. TagCarry cannot invent them, so the gate fails. Export it again with tags (in InDesign: **Create Tagged PDF**), or tag it in your PDF editor first. |
| Text or picture outside every tag (`UA-CONT-02`) | A screen reader skips it. Tag it in your PDF editor, or mark it as decoration (artifact). |
| Text or picture lost its tag (`LOST_TAG`) | It had a tag in `v1` and is only decoration in `v2`, so a screen reader skips it now. Fix the export settings and export again. |
| Heading with another level (`ROLE_REGRESSED`) | TagCarry cannot know if the author wanted this. Choose the right tag on the **Review** tab. |
| Changed reading order (`ORDER_SHIFTED`) | A screen reader reads this part earlier or later than in `v1`. If that is wrong, repair the order in your PDF editor. |
| New heading or new table (`NEW_TAG`) | It was not in `v1`, so TagCarry cannot know its tag. It asks you if the text has the font and size of other headings, or if the table has no header cells. Choose the tag on the **Review** tab. A new heading that looks like normal text is not found: tag it in your PDF editor. |
| Picture changed (`CHECK-ALT`) | No checker finds a wrong description, so TagCarry does not copy the old one to a picture that changed. On the **Review** tab, click **Use the earlier description** if it still fits, or type a new one. Sometimes the PDF already has the old description: then check if it still fits. When all descriptions fit, use the repaired file as the new `v1`. |
| Description like `P57#yIS1` (`UA-IMG-01`) | The Acrobat add-in for Word can write such codes instead of your descriptions. For TagCarry, such a picture has no description, so it copies the one from `v1`. |
