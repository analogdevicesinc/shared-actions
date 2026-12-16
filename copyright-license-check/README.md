# Copyright & License Check

A GitHub Action that scans source files for copyright and license headers, and validates copyright years against Git history.

## Expected Header Format

Every source file should contain a copyright notice and a license identifier:

```python
# Copyright (c) 2026 Analog Devices, Inc.
#
# SPDX-License-Identifier: Apache-2.0
```

Year ranges are used when a file has been modified across multiple years:

```python
# Copyright (c) 2020-2026 Analog Devices, Inc.
#
# SPDX-License-Identifier: Apache-2.0
```

Comma-separated years are also supported (per ADI legal guidelines):

```python
# Copyright (c) 2020, 2026 Analog Devices, Inc.
#
# SPDX-License-Identifier: Apache-2.0
```

For custom or proprietary licenses, use `LicenseRef-` identifiers:

```python
# Copyright (c) 2026 Analog Devices, Inc.
#
# SPDX-License-Identifier: LicenseRef-ADI-Proprietary
```

Place the full license text in `LICENSES/LicenseRef-ADI-Proprietary.txt` in your repository.

### Accepted Copyright Formats

The default pattern matches any of these copyright styles:

- `Copyright (c) 2026 Analog Devices, Inc.`
- `Copyright © 2026 Analog Devices, Inc.`
- `Copyright 2026 Analog Devices, Inc.`
- `Copyright (c) 2026, Analog Devices, Inc.` (comma after the year)

These are **not** matched by the default pattern (set `copyright-pattern` if you need them): `Copyright 2026(c) Analog Devices, Inc.` (`(c)` after the year), `Copyright Analog Devices, Inc.` (no year) and `(c) 2026 Analog Devices, Inc.` (no word "Copyright").

### Header Position

The notice does not have to be on the first line (a shebang or a leading banner is fine), but the two checks look in different places:

- **Copyright**: searched in the **whole file**. Any line matching the copyright pattern counts, including one further down in the file, so keep notices in the header to avoid accidental matches.
- **License** (`SPDX-License-Identifier:`): searched only in the first `license-header-lines` lines (default `30`). A license line further down is reported as a missing license.
- **Per-file rules** (`rules:` in `.copyright-config.yml`): when a rule has `header-text`, the window is extended to the length of that text plus 30 lines. The `identifier` line must fall inside the same window.

## Usage

| Event | `full-scan` | Behavior |
|-------|-------------|----------|
| `pull_request` | `false` (default) | Scans changed files only |
| `pull_request` | `true` | Scans entire repository |
| `push` / `workflow_dispatch` | `false` (default) | Skips scan |
| `push` / `workflow_dispatch` | `true` | Scans entire repository |

### Default (PR mode, changed files only)

```yaml
name: Copyright & License Check
on: [pull_request]

jobs:
  copyright-check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - uses: analogdevicesinc/shared-actions/copyright-license-check@main
```

### Full Repository Scan

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
  with:
    full-scan: true
```

### Report-Only Mode (non-blocking)

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
  with:
    fail-on-missing: false
```

### Restrict to Specific Licenses

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
  with:
    valid-licenses: 'Apache-2.0,MIT,BSD-3-Clause'
```

Files with a license identifier not in this list will be flagged.

### Using `.copyright-config.yml` (recommended for repos with mixed licenses)

Instead of passing `valid-licenses` in the workflow, create a `.copyright-config.yml` in the repo root:

```yaml
# The repo's primary license
project-license: Apache-2.0

# Additional licenses allowed in individual files (e.g., vendored code)
allowed-licenses:
  - MIT           # third-party utility from project X
  - BSD-3-Clause  # imported driver code
  - LicenseRef-ADI-Proprietary  # internal components
```

The action auto-detects the repo license from the `LICENSE` file and merges it with the allowlist. You don't need to pass anything in the workflow:

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
```

### Custom File Extensions

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
  with:
    file-extensions: 'py,sh,groovy,tcl,pl'
```

### Third-Party Copyright Detection

When your repo contains vendored or third-party files with non-ADI copyrights, set `copyright-holder` to warn about them instead of failing:

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
  with:
    copyright-holder: 'Analog Devices'
```

Files with a copyright from a different holder will:
- Pass the check (the copyright exists)
- Skip year validation (you don't control third-party years)
- Appear as a warning in the job summary for manual review

A file can carry several copyright lines. With `copyright-holder` set, all of them are read: the years are validated on the holder's line wherever it sits, and foreign lines are ignored. A file with copyrights but none from the holder warns, and every copyright line is listed in the summary. Without `copyright-holder`, only the first copyright line is validated.

### Copyright-Only (no license check)

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
  with:
    license-pattern: ''
```

## Inputs

| Input | Description | Default |
|-------|-------------|---------|
| `scan-path` | Root path to scan for source files | `.` |
| `file-extensions` | Comma-separated list of file extensions to scan (without dots) | See [Supported Languages](#supported-languages) |
| `exclude-dirs` | Comma-separated list of additional directories to exclude | `''` |
| `ignore-file` | Path to ignore patterns file (like `.gitignore`) | `.copyrightignore` |
| `fail-on-missing` | Fail the action if files have copyright/license issues | `true` |
| `warn-on` | Findings reported as warnings (⚠️) instead of errors (❌): `missing-copyright`, `wrong-years`, `missing-license`, `invalid-license`. Warnings do not fail the action | `''` |
| `summary-output` | Whether to output a GitHub Actions job summary | `true` |
| `full-scan` | Scan all files. When `false`, only scan changed files in PR | `false` |
| `copyright-pattern` | Regex to match the copyright line | `Copyright\s*(?:©\|\(c\)\|)\s*(\d{4})\s*(?:[-,]\s*(\d{4}))?,?\s+.+` |
| `license-pattern` | Regex to match the license line. Empty to skip license checking (files matched by a config `rules:` entry are still checked) | `SPDX-License-Identifier:\s+\S+` |
| `license-header-lines` | Number of lines from top of file to scan for license | `30` |
| `valid-licenses` | Comma-separated list of accepted SPDX identifiers. Merged with `.copyright-config.yml`. Empty to accept any | `''` |
| `copyright-holder` | Expected copyright holder (e.g. `Analog Devices`). Files with a different holder warn instead of fail. Empty to skip | `''` |
| `allow-earlier-start-year` | Accept a header start year earlier than the file's first Git commit. The end year is still checked | `false` |
| `check-start-year` | Validate the header start year against the file's first Git commit. Set `false` for range-limited checkouts. The end year is still checked | `true` |
| `base-sha` | Base commit of the range to check on `pull_request` events. The base branch is not fetched when set | `''` |
| `head-sha` | Head commit of the range, used with `base-sha` | `HEAD` |
| `ignore-trivial-changes` | On pull requests, skip files that only have a pure rename, a mode change, or whitespace/blank-line changes | `false` |
| `copyright-config` | Path to YAML config file defining project-license and allowed-licenses | `.copyright-config.yml` |
| `pr-comment` | On `pull_request` events, post the results as one PR comment that is updated on each run and removed when the check passes. Needs `pull-requests: write` | `false` |
| `github-token` | Token used to post the PR comment | `github.token` |

## Outputs

| Output | Description |
|--------|-------------|
| `total-files-scanned` | Total number of source files scanned |
| `files-missing-copyright` | Number of files missing copyright header |
| `files-wrong-years` | Number of files with incorrect copyright years |
| `files-missing-license` | Number of files missing the license identifier |
| `files-invalid-license` | Number of files with a license identifier not in the valid-licenses list |
| `missing-files-list` | Newline-separated list of files missing copyright |
| `wrong-years-list` | Newline-separated list of files with wrong years |
| `missing-license-list` | Newline-separated list of files missing license |
| `invalid-license-list` | Newline-separated list of files with invalid license |
| `files-third-party-copyright` | Number of files with a non-matching copyright holder |
| `third-party-copyright-list` | Newline-separated list of files with third-party copyright holders |
| `ignored-files-list` | Newline-separated list of ignored files |
| `detected-license` | SPDX identifier auto-detected from the repo LICENSE file (empty if not detected) |
| `passed` | `true` if all scanned files have valid copyright/license headers |

## Pull Request Comment

Set `pr-comment: true` to post the results on the pull request, next to the job summary:

```yaml
permissions:
  contents: read
  pull-requests: write   # required to post the comment

steps:
  - uses: actions/checkout@v4
    with:
      fetch-depth: 0
  - uses: analogdevicesinc/shared-actions/copyright-license-check@main
    with:
      pr-comment: true
```

- The comment has the same content as the job summary and is posted through the [`pr-comment`](../pr-comment/README.md) action.
- There is a single comment per pull request. It is edited on every run, so pushes do not add new comments.
- It is posted only when the check finds issues. Once they are fixed, the next run removes it.
- Nothing is posted outside `pull_request` events, or when the scan is skipped.
- The comment ends with a link to the workflow run, where the job summary has the full report. Reports longer than the GitHub comment limit are cut at a line boundary.
- On pull requests from forks the token is read-only. The comment is skipped with a warning and the check result is not affected. The job summary is still written.
- A failure to post never fails the check.

## Repo License Auto-Detection

The action automatically detects the repository's license from the `LICENSE`, `LICENSE.md`, `LICENSE.txt`, `COPYING`, or `COPYING.md` file. Detection works two ways:

1. **SPDX identifier**: if the file contains `SPDX-License-Identifier: <id>`, that identifier is used directly
2. **Text matching**: common license texts (Apache-2.0, MIT, GPL, BSD, MPL, ISC) are recognized from their headers

The detected license is shown in the job summary and is automatically added to the allowed licenses list (if an allowlist is active). If detection fails, add `SPDX-License-Identifier:` to your LICENSE file or set the license explicitly in `.copyright-config.yml`.

## `.copyright-config.yml`

Create this file in your repo root to define which licenses are allowed:

```yaml
# The repo's primary license (overrides auto-detection)
project-license: Apache-2.0

# Additional licenses allowed in individual files
allowed-licenses:
  - MIT           # vendored utility
  - BSD-3-Clause  # imported driver code
  - LicenseRef-ADI-Proprietary  # internal components
```

The allowlist is merged from these sources (all optional):
1. `project-license` from `.copyright-config.yml`
2. `allowed-licenses` from `.copyright-config.yml`
3. `valid-licenses` action input
4. Auto-detected repo license (added automatically if any allowlist is active)

If none of these are set, any `SPDX-License-Identifier` is accepted.

### Per-file license rules (`rules:`)

For repos whose headers are not a single `SPDX-License-Identifier:` line (for example full license texts that differ per file type), add an ordered `rules:` list to `.copyright-config.yml`. The first rule whose `match` globs fit a file's path or basename (case-insensitive) decides how that file's license is checked. Files matching no rule keep using `license-pattern` / the allowlist. Rules work even when `license-pattern` is empty.

```yaml
rules:
  - match: ["*jesd*.v", "*jesd*.sv"]
    header-text: .github/licenses/adijesd204.txt   # full text that must appear in the header
    identifier: "Short identifier: ADIJESD204"      # line that must appear in the header
  - match: ["*.tcl", "*.xdc"]
    header-text: .github/licenses/adibsd.txt
    identifier: "Short identifier: ADIBSD"
  - match: ["Makefile", "*.mk"]
    identifier: "SPDX short identifier: BSD-1-Clause"
```

- `header-text` is a path (from the repo root) to a reference text. The file's header must contain it, in order and without gaps, after normalization: comment leaders (`//`, `/*`, `*`, `#`, `--`), banner lines and whitespace differences are ignored, and any `YYYY` or `YYYY-YYYY` is treated as `<year>`. Leave the copyright line out of the reference. The header window grows to fit the text.
- `identifier` is a literal line that must appear in the header (after the same comment-leader stripping).
- A rule needs `match` and at least one of `header-text` / `identifier`. A missing identifier counts as a missing license; a text mismatch counts as an invalid license, and the summary shows the first missing line.
- Every `file-extensions` entry matches `*.<entry>`. Entries containing an uppercase letter, such as `Makefile`, also match a file named exactly that, so extension-less files can be scanned. Plain lowercase entries (`sh`, `v`) never match a bare file name.

## Copyright Year Validation

The copyright year range must reflect the file's Git history:

- **Start year**: year of the first commit that introduced the file
- **End year**: year of the most recent commit that touched the file
- **Single year**: when first and last commit are in the same year, the header must use single-year format (not a range)

Git history follows file renames (`git log --follow`). Copy operations are treated as new files.

When a file's copyright predates the history the repository holds (it was imported, or the history was rewritten), Git reports a later start year than the header. Set `allow-earlier-start-year: true` to keep the existing start year: a header such as `2025-2026` then passes for a file Git first sees in 2026. A start year later than Git's still fails, and the end year must still match the most recent commit.

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
  with:
    allow-earlier-start-year: true
```

Requires `fetch-depth: 0` in your checkout step for full Git history access.

### Large repositories (range-limited checkouts)

On very large repositories, fetching the full history is impractical. Pass the commit range explicitly and disable the start-year check:

```yaml
- uses: analogdevicesinc/shared-actions/copyright-license-check@main
  with:
    base-sha: ${{ github.event.pull_request.base.sha }}
    head-sha: ${{ github.event.pull_request.head.sha }}
    check-start-year: false
```

- The changed files are `git diff base-sha head-sha`; the base branch is never fetched. `base-sha` is fetched with depth 1 only if it is missing locally.
- With `check-start-year: false` the first-commit lookup (`git log --follow`) is skipped, so the start year is not compared with Git and the single-year rule is not applied. The header start year must still not be later than the end year.
- The end year is still compared with the last commit touching the file, which is inside the range.
- Set `ignore-trivial-changes: true` to also skip files that were only renamed, had a mode change, or had whitespace/blank-line changes (files with 0 added and 0 deleted lines under `git diff -M -w --ignore-blank-lines`). An empty new file is skipped as well.
- Without `base-sha`, the base branch is fetched only when it is not already an ancestor of `HEAD`.

## Ignore File (`.copyrightignore`)

Create a `.copyrightignore` file in your repository root to exclude files from scanning. Uses gitignore syntax:

```gitignore
# Ignore specific files
LICENSE
README.md

# Ignore patterns
*.md
*.json
test/**/*.js

# Ignore directories
docs/
examples/
third_party/
```

## Supported Languages

The action scans the following file extensions by default:

- **JavaScript/TypeScript**: js, ts, jsx, tsx
- **Python**: py
- **Java/Kotlin**: java, kt
- **C/C++**: c, h, cpp, hpp
- **C#**: cs
- **Go**: go
- **Rust**: rs
- **Ruby**: rb
- **PHP**: php
- **Shell**: sh
- **PowerShell**: ps1
- **YAML**: yml, yaml
- **Groovy**: groovy
- **Terraform**: tf, tfvars
- **VHDL**: vhd, vhdl
- **Verilog/SystemVerilog**: v, sv
- **Tcl**: tcl
- **Devicetree**: dts, dtsi, dtso
- **SQL**: sql
- **CSS**: scss, css

Other types are opt-in through `file-extensions`, for example the extra HDL types `ttcl`, `pl`, `xdc`, `sdc`, `mk` and the extension-less `Makefile` (see [Per-file license rules](#per-file-license-rules-rules)).

## Default Excludes

The following directories are always excluded:

- `node_modules`
- `dist`
- `build`
- `.git`

## License

This action is licensed under Apache 2.0. See [LICENSE](../LICENSE).
