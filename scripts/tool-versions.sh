#!/usr/bin/env bash
# Single source of truth for the pinned external tool versions used by
# scripts/build.sh, scripts/lint-webui.sh, and scripts/lint-html.sh. Source
# this file; do not duplicate the defaults elsewhere. Environment overrides
# win over the defaults below (same override contract as before).
#
# The repo deliberately tracks no package.json/node_modules (.gitignore);
# these pins fetched via bunx ARE the dependency manifest (same policy as
# ../7dtd-server-apm/scripts/lint-webui.sh).
#
# TSC_VERSION is load-bearing in two places: scripts/build.sh compiles the
# shipped WebMod/bundle.js with it and lint-webui.sh's freshness gate
# re-compiles with the same version to detect a stale bundle. Both read the
# one variable here, so they cannot drift apart.
#
# TERSER_VERSION is load-bearing in the same way, one step later: both callers
# minify through scripts/webmod-minify.sh, so a terser upgrade can never make
# the committed bundle.js differ from what the gate computes.

: "${TSC_VERSION:=5.9.3}"
: "${TERSER_VERSION:=5.51.2}"
: "${OXLINT_STANDARDS_VERSION:=0.8.1}"
: "${OXLINT_PLUGINS_VERSION:=1.79.0}"
: "${ANTI_SLOP_SHA:=6d538555cb151d4121ed51a27db81890eacf8ae9}"
# SHA-256 of the GitHub source archive for ANTI_SLOP_SHA, verified by
# lint-webui.sh on fetch and on every cached run. The commit pin says which
# revision is intended; the digest says the bytes on disk are that revision.
# A mismatch is a tampered mirror or cache, never a formatting change to
# update around: re-fetch, compare against the pinned commit, and only then
# replace this value. The npm pins above are exact versions fetched through
# bunx, which checks the downloaded tarball against the registry's own
# sha512 integrity metadata; there is no committed lockfile, so what that
# pins is the top-level version, not the dependency tree beneath it. This
# archive has no registry behind it, so the digest is the only integrity
# control it has.
: "${ANTI_SLOP_SHA256:=a720663fd2562e22e3da670769faa88dc34c9a761fdd9a7d285e20d92871848e}"
: "${VNU_VERSION:=26.8.20}"
# Python analysis gate (make lint-python / .github/workflows/ci.yml). Keep in
# lockstep with the locally installed ruff so local runs and CI enforce the
# same rule set and fixes (ruff.toml documents the selected rules).
: "${RUFF_VERSION:=0.17.8}"
# Python type gate (scripts/lint-types.sh). tools/ga/requirements.txt holds
# ranges, so the date fixes which package versions the check resolves to.
: "${TY_VERSION:=1.5.0}"
: "${TYPES_PYTHON_VERSION:=3.12}"
: "${TYPES_EXCLUDE_NEWER:=2026-12-24T00:00:00Z}"
# CI workflow lint gate (make lint-yaml / .github/workflows/ci.yml). Same
# lockstep contract as ruff above: CI installs the pin, the config that shapes
# the finding set is .yamllint.yml.
: "${YAMLLINT_VERSION:=1.38.0}"

export TSC_VERSION TERSER_VERSION OXLINT_STANDARDS_VERSION \
  OXLINT_PLUGINS_VERSION ANTI_SLOP_SHA \
  ANTI_SLOP_SHA256 VNU_VERSION \
  RUFF_VERSION TY_VERSION TYPES_PYTHON_VERSION TYPES_EXCLUDE_NEWER \
  YAMLLINT_VERSION
