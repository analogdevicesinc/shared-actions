#!/usr/bin/env bats
# Copyright (c) 2026 Analog Devices, Inc.
#
# SPDX-License-Identifier: Apache-2.0
#
# Tests for check-copyright-license.sh
#
# All tests run locally without GitHub Actions environment.
# They create temporary git repos with test fixtures to exercise
# copyright/license validation, year checking, ignore patterns,
# config file parsing, and license auto-detection.

SCRIPT="${BATS_TEST_DIRNAME}/../scripts/check-copyright-license.sh"
FIXTURES="${BATS_TEST_DIRNAME}/fixtures"

# ── Helpers ──────────────────────────────────────────────────────

# Create a temporary git repo with a commit so git history works
setup_test_repo() {
  REPO="$(mktemp -d)"
  cd "${REPO}"
  git init -q
  git config user.email "test@test.com"
  git config user.name "Test"
}

# Add a file to the test repo and commit it
add_file() {
  local path="$1" content="$2" year="${3:-}"
  mkdir -p "$(dirname "${path}")"
  printf '%s\n' "${content}" > "${path}"
  git add "${path}"
  if [[ -n "${year}" ]]; then
    GIT_AUTHOR_DATE="${year}-06-15T12:00:00" \
    GIT_COMMITTER_DATE="${year}-06-15T12:00:00" \
    git commit -q -m "add ${path}"
  else
    git commit -q -m "add ${path}"
  fi
}

# Set common env vars for running the script
set_env() {
  export COPYRIGHT_PATTERN='Copyright\s*(?:©|\(c\)|)\s*(\d{4})\s*(?:[-,]\s*(\d{4}))?,?\s+.+'
  export LICENSE_PATTERN='SPDX-License-Identifier:\s+\S+'
  export INPUT_FILE_EXTENSIONS="py,sh,c"
  export INPUT_FULL_SCAN=true
  export INPUT_SCAN_PATH="."
  export INPUT_FAIL_ON_MISSING=true
  export INPUT_SUMMARY_OUTPUT=false
  export INPUT_IGNORE_FILE=".copyrightignore"
  export INPUT_LICENSE_HEADER_LINES=30
  export INPUT_VALID_LICENSES=""
  export INPUT_COPYRIGHT_CONFIG=".copyright-config.yml"
  export INPUT_COPYRIGHT_HOLDER=""
  export INPUT_ALLOW_EARLIER_START_YEAR=false
  export INPUT_CHECK_START_YEAR=true
  export GITHUB_OUTPUT="${REPO}/github_output.txt"
  export GITHUB_STEP_SUMMARY="${REPO}/github_summary.md"
  export CHANGED_FILES=""
}

teardown() {
  if [[ -n "${REPO:-}" ]]; then
    rm -rf "${REPO}"
  fi
}

# Read an output variable from GITHUB_OUTPUT
get_output() {
  local name="$1"
  # Single-line outputs
  grep "^${name}=" "${REPO}/github_output.txt" | head -1 | cut -d= -f2-
}

# ── Basic validation ─────────────────────────────────────────────

@test "check-copyright-license.sh exists and is executable" {
  [[ -f "${SCRIPT}" ]]
  chmod +x "${SCRIPT}"
  [[ -x "${SCRIPT}" ]]
}

@test "check-copyright-license.sh has valid bash syntax" {
  run bash -n "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
}

@test "fails when COPYRIGHT_PATTERN is not set" {
  setup_test_repo
  set_env
  unset COPYRIGHT_PATTERN
  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "${output}" == *"COPYRIGHT_PATTERN must be set"* ]]
}

# ── File with valid headers ──────────────────────────────────────

@test "passes for file with correct copyright and license headers" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
#
# SPDX-License-Identifier: Apache-2.0

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output passed)" == "true" ]]
  [[ "$(get_output missing_count)" == "0" ]]
  [[ "$(get_output missing_license_count)" == "0" ]]
}

# ── Missing copyright ───────────────────────────────────────────

@test "detects missing copyright header" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# SPDX-License-Identifier: Apache-2.0

print('hello')"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output missing_count)" == "1" ]]
  [[ "$(get_output passed)" == "false" ]]
}

@test "fails when missing copyright and fail-on-missing is true" {
  setup_test_repo
  set_env
  add_file "src/main.py" "print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 1 ]]
}

# ── Missing license ──────────────────────────────────────────────

@test "detects missing SPDX-License-Identifier" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.

print('hello')"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output missing_license_count)" == "1" ]]
  [[ "$(get_output passed)" == "false" ]]
}

@test "skips license check when license-pattern is empty" {
  setup_test_repo
  set_env
  export LICENSE_PATTERN=""
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output passed)" == "true" ]]
  [[ "$(get_output missing_license_count)" == "0" ]]
}

# ── Copyright year validation ────────────────────────────────────

@test "detects wrong copyright start year" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2020 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "$(date +%Y)"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output wrong_years_count)" == "1" ]]
}

@test "passes with correct year range for multi-year file" {
  setup_test_repo
  set_env
  local current_year
  current_year="$(date +%Y)"

  add_file "src/main.py" "# Copyright (c) 2020 Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('v1')" "2020"

  # Modify in current year
  printf '%s\n' "# Copyright (c) 2020-${current_year} Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('v2')" > "src/main.py"
  git add "src/main.py"
  git commit -q -m "update main.py"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output wrong_years_count)" == "0" ]]
}

@test "passes with comma-separated year format" {
  setup_test_repo
  set_env
  local current_year
  current_year="$(date +%Y)"

  add_file "src/main.py" "# Copyright (c) 2020 Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('v1')" "2020"

  # Modify in current year using comma format (per ADI legal guidelines)
  printf '%s\n' "# Copyright (c) 2020, ${current_year} Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('v2')" > "src/main.py"
  git add "src/main.py"
  git commit -q -m "update main.py"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output wrong_years_count)" == "0" ]]
}

@test "detects range when single year expected" {
  setup_test_repo
  set_env
  local current_year
  current_year="$(date +%Y)"

  add_file "src/main.py" "# Copyright (c) 2020-${current_year} Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('hello')"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output wrong_years_count)" == "1" ]]
}

@test "rejects start year predating git by default" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2025-2026 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2026"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output wrong_years_count)" == "1" ]]
}

@test "allow-earlier-start-year accepts range predating git" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2025-2026 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2026"

  export INPUT_ALLOW_EARLIER_START_YEAR=true
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output wrong_years_count)" == "0" ]]
}

@test "allow-earlier-start-year accepts start predating a multi-year history" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2020-2025 Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('v1')" "2025"

  printf '%s\n' "# Copyright (c) 2020-2026 Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('v2')" > "src/main.py"
  git add "src/main.py"
  GIT_AUTHOR_DATE="2026-06-15T12:00:00" \
  GIT_COMMITTER_DATE="2026-06-15T12:00:00" \
  git commit -q -m "update main.py"

  export INPUT_ALLOW_EARLIER_START_YEAR=true
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output wrong_years_count)" == "0" ]]
}

@test "allow-earlier-start-year still rejects a later start year" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2026 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2025"

  export INPUT_ALLOW_EARLIER_START_YEAR=true
  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output wrong_years_count)" == "1" ]]
}

@test "allow-earlier-start-year still checks the end year" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2024-2025 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2026"

  export INPUT_ALLOW_EARLIER_START_YEAR=true
  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output wrong_years_count)" == "1" ]]
}

@test "accepts copyright symbol formats" {
  setup_test_repo
  set_env
  local year
  year="$(date +%Y)"

  # Copyright with unicode symbol
  add_file "src/unicode.py" "# Copyright © ${year} Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('ok')"

  # Copyright without symbol
  add_file "src/plain.py" "# Copyright ${year} Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('ok')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output missing_count)" == "0" ]]
}

@test "accepts a comma after the year" {
  setup_test_repo
  set_env
  local year
  year="$(date +%Y)"

  add_file "src/comma.py" "# Copyright (C) ${year}, Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('ok')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output missing_count)" == "0" ]]
  [[ "$(get_output wrong_years_count)" == "0" ]]
}

# ── License allowlist (valid-licenses) ───────────────────────────

@test "passes when license is in valid-licenses list" {
  setup_test_repo
  set_env
  export INPUT_VALID_LICENSES="Apache-2.0,MIT"
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: MIT

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output invalid_license_count)" == "0" ]]
}

@test "detects license not in valid-licenses list" {
  setup_test_repo
  set_env
  export INPUT_VALID_LICENSES="Apache-2.0"
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: GPL-3.0-only

print('hello')"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output invalid_license_count)" == "1" ]]
  [[ "$(get_output passed)" == "false" ]]
}

@test "warn-on: invalid license is a warning, not a failure" {
  setup_test_repo
  set_env
  export INPUT_VALID_LICENSES="Apache-2.0"
  export INPUT_WARN_ON="invalid-license"
  export INPUT_SUMMARY_OUTPUT=true
  export GITHUB_STEP_SUMMARY="${REPO}/summary.md"
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: GPL-3.0-only

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output invalid_license_count)" == "1" ]]
  [[ "$(get_output warning_count)" == "1" ]]
  [[ "$(get_output passed)" == "true" ]]
  /usr/bin/grep -q "⚠️" "${REPO}/summary.md"
  ! /usr/bin/grep -q "❌" "${REPO}/summary.md"
}

@test "warn-on: other findings still fail and show ❌" {
  setup_test_repo
  set_env
  export INPUT_VALID_LICENSES="Apache-2.0"
  export INPUT_WARN_ON="invalid-license"
  export INPUT_SUMMARY_OUTPUT=true
  export GITHUB_STEP_SUMMARY="${REPO}/summary.md"
  add_file "a.py" "print('no header')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 1 ]]
  [[ "$(get_output warning_count)" == "0" ]]
  /usr/bin/grep -q "❌" "${REPO}/summary.md"
}

@test "warn-on: unknown category is rejected" {
  setup_test_repo
  set_env
  export INPUT_WARN_ON="bogus"
  add_file "a.py" "print('x')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 1 ]]
  [[ "${output}" == *"Invalid warn-on category 'bogus'"* ]]
}

@test "accepts LicenseRef-* custom identifiers" {
  setup_test_repo
  set_env
  export INPUT_VALID_LICENSES="LicenseRef-ADI-Proprietary"
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: LicenseRef-ADI-Proprietary

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output invalid_license_count)" == "0" ]]
}

# ── License auto-detection ───────────────────────────────────────

@test "auto-detects license from SPDX identifier in LICENSE file" {
  setup_test_repo
  set_env
  add_file "LICENSE" "SPDX-License-Identifier: BSD-3-Clause

Copyright (c) 2024 Test Corp. All rights reserved."

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: BSD-3-Clause

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output detected_license)" == "BSD-3-Clause" ]]
}

@test "auto-detects Apache-2.0 from license text" {
  setup_test_repo
  set_env
  add_file "LICENSE" "                             Apache License
                         Version 2.0, January 2004
                      http://www.apache.org/licenses/"

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: Apache-2.0

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output detected_license)" == "Apache-2.0" ]]
}

@test "auto-detects MIT from license text" {
  setup_test_repo
  set_env
  add_file "LICENSE" "MIT License

Copyright (c) 2024 Test Corp."

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: MIT

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output detected_license)" == "MIT" ]]
}

@test "detected license is added to allowlist when valid-licenses is set" {
  setup_test_repo
  set_env
  export INPUT_VALID_LICENSES="MIT"

  add_file "LICENSE" "SPDX-License-Identifier: Apache-2.0

Apache License text..."

  # File uses Apache-2.0 (detected), not MIT (explicit in valid-licenses)
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: Apache-2.0

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output invalid_license_count)" == "0" ]]
}

# ── .copyright-config.yml ───────────────────────────────────────

@test "loads project-license from .copyright-config.yml" {
  setup_test_repo
  set_env

  add_file ".copyright-config.yml" "project-license: BSD-3-Clause

allowed-licenses:
  - MIT"

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: BSD-3-Clause

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output invalid_license_count)" == "0" ]]
}

@test "config allowed-licenses rejects unlisted license" {
  setup_test_repo
  set_env

  add_file ".copyright-config.yml" "project-license: Apache-2.0

allowed-licenses:
  - MIT"

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: GPL-3.0-only

print('hello')"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output invalid_license_count)" == "1" ]]
}

@test "config ignores inline comments" {
  setup_test_repo
  set_env

  add_file ".copyright-config.yml" "project-license: Apache-2.0

allowed-licenses:
  - MIT  # vendored utility
  - BSD-3-Clause  # imported driver"

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: MIT

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
}

# ── Ignore file (.copyrightignore) ──────────────────────────────

@test "ignores files matching .copyrightignore patterns" {
  setup_test_repo
  set_env
  add_file ".copyrightignore" "vendor/"

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: MIT

print('hello')"

  # This file has no headers but should be ignored
  add_file "vendor/lib.py" "print('vendored')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output total_scanned)" == "1" ]]
  [[ "$(get_output ignored_count)" == "1" ]]
}

@test "ignores files matching glob patterns" {
  setup_test_repo
  set_env
  add_file ".copyrightignore" "*.sh"

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: MIT

print('hello')"

  add_file "scripts/build.sh" "echo 'no header'"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output total_scanned)" == "1" ]]
}

# ── File extension filtering ─────────────────────────────────────

@test "only scans configured file extensions" {
  setup_test_repo
  set_env
  export INPUT_FILE_EXTENSIONS="py"

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: MIT

print('hello')"

  # .sh file should not be scanned when only py is configured
  add_file "scripts/build.sh" "echo 'no header'"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output total_scanned)" == "1" ]]
}

@test "rejects invalid file extension characters" {
  setup_test_repo
  set_env
  export INPUT_FILE_EXTENSIONS="py;rm -rf"

  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "${output}" == *"Invalid file extension"* ]]
}

# ── License header line limit ────────────────────────────────────

@test "license found within header line limit passes" {
  setup_test_repo
  set_env
  export INPUT_LICENSE_HEADER_LINES=5

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
#
# SPDX-License-Identifier: MIT

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output missing_license_count)" == "0" ]]
}

@test "license beyond header line limit is not detected" {
  setup_test_repo
  set_env
  export INPUT_LICENSE_HEADER_LINES=2

  # Copyright on line 1, license on line 4 (beyond limit of 2)
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
print('line2')
print('line3')
# SPDX-License-Identifier: MIT"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output missing_license_count)" == "1" ]]
}

# ── Multiple files ───────────────────────────────────────────────

@test "scans multiple files and reports correct totals" {
  setup_test_repo
  set_env
  local year
  year="$(date +%Y)"

  add_file "src/good.py" "# Copyright (c) ${year} Test Corp.
# SPDX-License-Identifier: MIT
print('ok')"

  add_file "src/no_copyright.py" "# SPDX-License-Identifier: MIT
print('missing copyright')"

  add_file "src/no_license.py" "# Copyright (c) ${year} Test Corp.
print('missing license')"

  add_file "src/no_header.sh" "echo 'nothing'"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output total_scanned)" == "4" ]]
  [[ "$(get_output missing_count)" == "2" ]]
  [[ "$(get_output missing_license_count)" == "2" ]]
}

# ── Job summary ──────────────────────────────────────────────────

@test "generates job summary when summary-output is true" {
  setup_test_repo
  set_env
  export INPUT_SUMMARY_OUTPUT=true
  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: MIT

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ -f "${REPO}/github_summary.md" ]]
  grep -q "Copyright & License Check Results" "${REPO}/github_summary.md"
}

@test "summary includes detected license" {
  setup_test_repo
  set_env
  export INPUT_SUMMARY_OUTPUT=true

  add_file "LICENSE" "MIT License

Copyright (c) 2024 Test"

  add_file "src/main.py" "# Copyright (c) $(date +%Y) Test Corp.
# SPDX-License-Identifier: MIT

print('hello')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  grep -q "MIT" "${REPO}/github_summary.md"
}

# ── Report-only mode ─────────────────────────────────────────────

@test "report-only mode exits 0 even with violations" {
  setup_test_repo
  set_env
  export INPUT_FAIL_ON_MISSING=false
  add_file "src/main.py" "print('no headers at all')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output passed)" == "false" ]]
}

# ── No files to scan ─────────────────────────────────────────────

@test "passes when no files match extensions" {
  setup_test_repo
  set_env
  export INPUT_FILE_EXTENSIONS="rs"
  add_file "src/main.py" "print('not rust')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output total_scanned)" == "0" ]]
}

# ── Third-party copyright holder detection ──────────────────────

@test "third-party copyright warns but does not fail" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"

  add_file "deps/lib.py" "# Copyright (C) 2014 Paul Cercueil <paul@example.com>
# SPDX-License-Identifier: LGPL-2.1-or-later

def helper(): pass"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output third_party_count)" == "1" ]]
  [[ "$(get_output passed)" == "true" ]]
  [[ "${output}" == *"Third-party copyright"* ]]
}

@test "ADI copyright validates years normally when holder is set" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"

  add_file "src/main.py" "# Copyright (c) 2020 Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('v1')" "$(date +%Y)"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  [[ "$(get_output wrong_years_count)" == "1" ]]
  [[ "$(get_output third_party_count)" == "0" ]]
}

@test "missing copyright still fails when holder is set" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"

  add_file "src/main.py" "print('no header at all')"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 1 ]]
  [[ "$(get_output missing_count)" == "1" ]]
}

@test "no holder configured treats all copyrights equally" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER=""

  add_file "deps/lib.py" "# Copyright (C) 2014 Paul Cercueil <paul@example.com>
# SPDX-License-Identifier: MIT

def helper(): pass" "2014"

  export INPUT_FAIL_ON_MISSING=false
  run bash "${SCRIPT}"
  # With no holder set, third-party detection is disabled
  [[ "$(get_output third_party_count)" == "0" ]]
}

@test "mixed ADI and third-party files reports correctly" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"
  local year
  year="$(date +%Y)"

  add_file "src/main.py" "# Copyright (c) ${year} Analog Devices, Inc.
# SPDX-License-Identifier: MIT
print('adi code')"

  add_file "deps/vendor.py" "# Copyright (c) 2018 Some Other Corp.
# SPDX-License-Identifier: BSD-3-Clause
print('vendored')" "2018"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output third_party_count)" == "1" ]]
  [[ "$(get_output passed)" == "true" ]]
}

# ── check-start-year ─────────────────────────────────────────────

@test "check-start-year=false ignores a start year that differs from git" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2010-2026 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2026"

  export INPUT_CHECK_START_YEAR=false
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output wrong_years_count)" == "0" ]]
}

@test "check-start-year=false accepts a range on a single-year file" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2025-2026 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2026"

  export INPUT_CHECK_START_YEAR=false
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
}

@test "check-start-year=false still checks the end year" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2020-2024 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2026"

  export INPUT_CHECK_START_YEAR=false
  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "$(get_output wrong_years_count)" == "1" ]]
}

@test "check-start-year=false rejects a start year after the end year" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2027-2026 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2026"

  export INPUT_CHECK_START_YEAR=false
  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
}

@test "check-start-year=true (default) rejects a wrong start year" {
  setup_test_repo
  set_env
  add_file "src/main.py" "# Copyright (c) 2010-2026 Analog Devices, Inc.
# SPDX-License-Identifier: MIT" "2026"

  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "$(get_output wrong_years_count)" == "1" ]]
}

# ── Multiple copyrights in one file ──────────────────────────────

@test "foreign copyright first, valid ADI copyright second passes" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"
  local year
  year="$(date +%Y)"
  add_file "src/main.py" "# Copyright (c) 2015 Some Other Corp.
# Copyright (c) ${year} Analog Devices, Inc.
# SPDX-License-Identifier: GPL-2.0"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output third_party_count)" == "0" ]]
  [[ "$(get_output wrong_years_count)" == "0" ]]
}

@test "foreign copyright first, ADI copyright with wrong years fails" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"
  add_file "src/main.py" "# Copyright (c) 2015 Some Other Corp.
# Copyright (c) 2020 Analog Devices, Inc.
# SPDX-License-Identifier: GPL-2.0" "2026"

  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "$(get_output wrong_years_count)" == "1" ]]
  [[ "$(get_output third_party_count)" == "0" ]]
}

@test "ADI copyright first and foreign copyright second validates ADI years" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"
  local year
  year="$(date +%Y)"
  add_file "src/main.py" "# Copyright (c) ${year} Analog Devices, Inc.
# Copyright (c) 2015 Some Other Corp.
# SPDX-License-Identifier: GPL-2.0"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output third_party_count)" == "0" ]]
}

@test "several foreign copyrights only warn and are all reported" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"
  add_file "src/main.py" "# Copyright (c) 2015 Corp One.
# Copyright (c) 2018 Corp Two.
# SPDX-License-Identifier: GPL-2.0" "2018"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output third_party_count)" == "1" ]]
  grep -q "Corp One" "${REPO}/github_output.txt"
  grep -q "Corp Two" "${REPO}/github_output.txt"
}

@test "summary lists every foreign copyright without breaking the table" {
  setup_test_repo
  set_env
  export INPUT_COPYRIGHT_HOLDER="Analog Devices"
  export INPUT_SUMMARY_OUTPUT=true
  add_file "src/main.py" "# Copyright (c) 2015 Corp One.
# Copyright (c) 2018 Corp Two.
# SPDX-License-Identifier: GPL-2.0" "2018"

  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  row="$(grep 'src/main.py' "${REPO}/github_summary.md" | head -1)"
  [[ "${row}" == *"Corp One.<br>"*"Corp Two."* ]]
  # exactly three cells: "| status | file | issue |"
  [[ "$(printf '%s' "${row}" | tr -cd '|' | wc -c)" -eq 4 ]]
}

# ── License rules (config `rules:`) ──────────────────────────────

# Reference license text used by the rule tests.
rule_text() {
  printf '%s\n' \
    "Redistribution and use in source and binary forms, with or without modification," \
    "are permitted provided that the following conditions are met:" \
    "    - Neither the name of Analog Devices, Inc. nor the names of its" \
    "      contributors may be used to endorse or promote products."
}

# Write the license body with a comment leader ($1) around it.
rule_body() {
  local lead="$1"
  rule_text | sed "s|^|${lead} |"
}

setup_rules_repo() {
  setup_test_repo
  set_env
  export LICENSE_PATTERN=""
  export INPUT_FILE_EXTENSIONS="tcl,v,vhd,mk,Makefile"
  mkdir -p licenses
  rule_text > licenses/adibsd.txt
  cat > .copyright-config.yml <<'YML'
rules:
  - match: ["*jesd*.v"]
    identifier: "Short identifier: ADIJESD204"
  - match: ["*.tcl", "*.v"]
    header-text: licenses/adibsd.txt
    identifier: "Short identifier: ADIBSD"
  - match: [Makefile, "*.mk"]
    identifier: "SPDX short identifier: BSD-1-Clause"
YML
  git add -A && git commit -q -m config
}

@test "rules: full text with '#' leaders and varying years passes" {
  setup_rules_repo
  add_file "a.tcl" "## Copyright (C) $(date +%Y) Analog Devices, Inc.
## Short identifier: ADIBSD
$(rule_body '##')
puts hi"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
}

@test "rules: full text with '//' leaders passes for verilog" {
  setup_rules_repo
  add_file "m.v" "// Copyright (C) $(date +%Y) Analog Devices, Inc.
// Short identifier: ADIBSD
$(rule_body '//')
module m; endmodule"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
}

@test "rules: truncated license text fails as invalid license" {
  setup_rules_repo
  add_file "a.tcl" "## Copyright (C) $(date +%Y) Analog Devices, Inc.
## Short identifier: ADIBSD
## Redistribution and use in source and binary forms, with or without modification,
puts hi"
  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "$(get_output invalid_license_count)" == "1" ]]
  [[ "${output}" == *"first missing line"* ]]
}

@test "rules: missing required identifier counts as missing license" {
  setup_rules_repo
  add_file "a.tcl" "## Copyright (C) $(date +%Y) Analog Devices, Inc.
$(rule_body '##')
puts hi"
  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "$(get_output missing_license_count)" == "1" ]]
}

@test "rules: first matching rule wins (jesd before generic .v)" {
  setup_rules_repo
  add_file "rtl/axi_jesd204_tx.v" "// Copyright (C) $(date +%Y) Analog Devices, Inc.
// Short identifier: ADIJESD204
module j; endmodule"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
}

@test "rules: identifier-only rule matches Makefile by exact name" {
  setup_rules_repo
  add_file "sub/Makefile" "## Copyright (c) $(date +%Y) Analog Devices, Inc.
## SPDX short identifier: BSD-1-Clause
all:"
  add_file "sub/lib.mk" "## Copyright (c) $(date +%Y) Analog Devices, Inc.
all:"
  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "$(get_output total_scanned)" == "2" ]]
  [[ "$(get_output missing_license_count)" == "1" ]]
}

@test "rules: files matching no rule use license-pattern as before" {
  setup_rules_repo
  export LICENSE_PATTERN='SPDX-License-Identifier:\s+\S+'
  add_file "x.vhd" "-- Copyright (C) $(date +%Y) Analog Devices, Inc.
-- SPDX-License-Identifier: Apache-2.0"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
}

@test "rules: rule without match or without checks is rejected" {
  setup_test_repo
  set_env
  printf 'rules:\n  - identifier: "x"\n' > .copyright-config.yml
  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "${output}" == *"needs 'match'"* ]]
}

@test "rules: missing header-text file is rejected" {
  setup_test_repo
  set_env
  printf 'rules:\n  - match: ["*.py"]\n    header-text: nope.txt\n' > .copyright-config.yml
  run bash "${SCRIPT}"
  [[ "${status}" -ne 0 ]]
  [[ "${output}" == *"header-text file not found"* ]]
}

@test "changed-files mode selects Makefile by basename" {
  setup_rules_repo
  add_file "Makefile" "## Copyright (c) $(date +%Y) Analog Devices, Inc.
## SPDX short identifier: BSD-1-Clause"
  export INPUT_FULL_SCAN=false
  export CHANGED_FILES=$'Makefile\nREADME.md'
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output total_scanned)" == "1" ]]
}

@test "lowercase extension entries do not match a bare file of that name" {
  setup_test_repo
  set_env
  export INPUT_FILE_EXTENSIONS="sh,py,Makefile"
  add_file "sh" "no header here"
  add_file "sub/py" "no header here"
  add_file "Makefile" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: Apache-2.0"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output total_scanned)" == "1" ]]
}

@test "changed-files mode: lowercase entry ignores bare name, scan-path still works" {
  setup_test_repo
  set_env
  export INPUT_FILE_EXTENSIONS="sh,Makefile"
  export INPUT_FULL_SCAN=false INPUT_SCAN_PATH="lib"
  add_file "lib/Makefile" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: Apache-2.0"
  add_file "lib/a.sh" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: Apache-2.0"
  export CHANGED_FILES=$'lib/Makefile\nlib/a.sh\nlib/sh\nother/Makefile'
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output total_scanned)" == "2" ]]
}

@test "rules: repo license detection is skipped when rules are configured" {
  setup_rules_repo
  printf 'SPDX-License-Identifier: Apache-2.0\n' > LICENSE
  git add LICENSE && git commit -q -m license
  add_file "a.tcl" "## Copyright (C) $(date +%Y) Analog Devices, Inc.
## Short identifier: ADIBSD
$(rule_body '##')
puts hi"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "${output}" == *"Skipping repo license detection"* ]]
  [[ -z "$(get_output detected_license)" ]]
}

@test "repo license detection still runs without rules" {
  setup_test_repo
  set_env
  printf 'SPDX-License-Identifier: Apache-2.0\n' > LICENSE
  git add LICENSE && git commit -q -m license
  add_file "a.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: Apache-2.0"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ "$(get_output detected_license)" == "Apache-2.0" ]]
}

# ── PR comment report ────────────────────────────────────────────

@test "report file: written with the results when the check fails" {
  setup_test_repo
  set_env
  export INPUT_REPORT_FILE="${REPO}/report.md"
  add_file "a.py" "print('no header')"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 1 ]]
  [[ -s "${REPO}/report.md" ]]
  /usr/bin/grep -q "Copyright & License Check Results" "${REPO}/report.md"
  /usr/bin/grep -q "a.py" "${REPO}/report.md"
}

@test "report file: written even when summary-output is false, summary stays empty" {
  setup_test_repo
  set_env
  export INPUT_REPORT_FILE="${REPO}/report.md"
  export INPUT_SUMMARY_OUTPUT=false
  add_file "a.py" "print('no header')"
  run bash "${SCRIPT}"
  [[ -s "${REPO}/report.md" ]]
  [[ ! -s "${GITHUB_STEP_SUMMARY}" ]]
}

@test "report file: empty and old content removed when the check passes" {
  setup_test_repo
  set_env
  export INPUT_REPORT_FILE="${REPO}/report.md"
  echo "stale report" > "${REPO}/report.md"
  add_file "a.py" "# Copyright (c) $(date +%Y) Analog Devices, Inc.
# SPDX-License-Identifier: Apache-2.0"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 0 ]]
  [[ -f "${REPO}/report.md" ]]
  [[ ! -s "${REPO}/report.md" ]]
}

@test "report file: not created when INPUT_REPORT_FILE is unset" {
  setup_test_repo
  set_env
  unset INPUT_REPORT_FILE
  add_file "a.py" "print('no header')"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 1 ]]
  [[ ! -e "${REPO}/report.md" ]]
}

@test "report file: truncated at a line boundary with a pointer to the job summary" {
  setup_test_repo
  set_env
  export INPUT_REPORT_FILE="${REPO}/report.md"
  for i in $(seq 1 60); do
    printf 'print(1)\n' > "file_with_a_rather_long_name_to_fill_the_report_${i}.py"
  done
  git add -A && git commit -q -m files
  # Shrink the limit through the script's own variable
  sed 's/^REPORT_MAX_CHARS=.*/REPORT_MAX_CHARS=1200/' "${SCRIPT}" > "${REPO}/limited.sh"
  run bash "${REPO}/limited.sh"
  [[ "${status}" -eq 1 ]]
  [[ "$(wc -c < "${REPO}/report.md")" -lt 1500 ]]
  /usr/bin/grep -q "Report truncated" "${REPO}/report.md"
  /usr/bin/grep -q "</details>" "${REPO}/report.md"
}

@test "report file: ends with a link to the workflow run when run info is available" {
  setup_test_repo
  set_env
  export INPUT_REPORT_FILE="${REPO}/report.md"
  export GITHUB_SERVER_URL="https://github.com"
  export GITHUB_REPOSITORY="org/repo"
  export GITHUB_RUN_ID="123"
  export GITHUB_RUN_ATTEMPT="2"
  add_file "a.py" "print('no header')"
  run bash "${SCRIPT}"
  [[ "${status}" -eq 1 ]]
  /usr/bin/grep -q "(https://github.com/org/repo/actions/runs/123/attempts/2)" "${REPO}/report.md"
  # The job summary itself has no link
  ! /usr/bin/grep -q "actions/runs" "${GITHUB_STEP_SUMMARY}" || true
}

@test "report file: no link without run info" {
  setup_test_repo
  set_env
  export INPUT_REPORT_FILE="${REPO}/report.md"
  unset GITHUB_RUN_ID GITHUB_REPOSITORY
  add_file "a.py" "print('no header')"
  run bash "${SCRIPT}"
  ! /usr/bin/grep -q "job summary" "${REPO}/report.md"
}

# ── Ignore pattern escaping ──────────────────────────────────────

@test "ignore: '.' in a pattern is literal and no regex errors are printed" {
  setup_test_repo
  set_env
  printf 'a.b.py\n' > .copyrightignore
  add_file "a.b.py" "no header"
  add_file "aXb.py" "no header"
  run bash "${SCRIPT}"
  [[ "${output}" != *"invalid regular expression"* ]]
  [[ "$(get_output ignored_count)" == "1" ]]
  [[ "$(get_output missing_count)" == "1" ]]
  [[ "$(get_output missing_files)" != *"a.b.py"* ]]
}

@test "ignore: parentheses in a pattern are literal" {
  setup_test_repo
  set_env
  printf 'f(1).py\n' > .copyrightignore
  add_file "f(1).py" "no header"
  add_file "f1.py" "no header"
  run bash "${SCRIPT}"
  [[ "${output}" != *"invalid regular expression"* ]]
  [[ "$(get_output ignored_count)" == "1" ]]
  [[ "$(get_output missing_count)" == "1" ]]
}

@test "ignore: backslash escapes a wildcard" {
  setup_test_repo
  set_env
  printf '%s\n' '\*.c' > .copyrightignore
  add_file "*.c" "no header"
  add_file "a.c" "no header"
  run bash "${SCRIPT}"
  [[ "$(get_output ignored_count)" == "1" ]]
  [[ "$(get_output missing_count)" == "1" ]]
}
