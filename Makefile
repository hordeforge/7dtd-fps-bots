ROOT := $(CURDIR)
SCRIPTS := $(ROOT)/scripts
# Every script in scripts/ is bash, so recipes get bash rather than the
# /bin/sh a distro may point at dash. Resolved through PATH, not hardcoded:
# /bin/bash is absent where bash is installed under a prefix (Nix, Homebrew,
# some conda and distro layouts). An empty result fails the first recipe with
# a missing-shell error, which is the honest outcome when no bash is
# installed: every script here needs one anyway.
SHELL := $(shell command -v bash)
.DEFAULT_GOAL := help
.PHONY: help build build-mcs test test-list ci package verify-reproducible install uninstall backup backup-status restore verify-snapshot test-recovery clean coverage lint-html lint-webui lint-shell lint-python lint-types lint-yaml check preflight

# build needs the game's Managed DLLs (see scripts/build.sh for the two paths
# it probes and the SEVENDTD_DS_DIR / SEVENDTD_GAME_DIR overrides).
define HELP
Targets:
  make build        compile BotMod.dll + web bundle into dist/BotMod (needs game DLLs or dotnet SDK)
  make build-mcs    same, forcing the mono mcs backend
  make test         run tests/BotMod.Tests via scripts/test-idempotency.sh (needs mcs + mono; CI runs it after installing mono)
  make test SUITE=x run one suite by name (make test-list prints the names)
  make test SUITE="x y"  run several suites in one run
  make test-list    print the C# suite names SUITE= accepts
  make ci           everything CI runs: make check then make test
  make package      reproducible zip of dist/BotMod -> dist/BotMod-<version>.zip (needs zip; run build first)
  make verify-reproducible  build the payload twice (second time from another path) and package twice, then compare bytes
  make check        what CI runs: shellcheck + yamllint + vnu HTML lint + panel type check/lint/bundle freshness + ruff + Python types + backup/restore drill
  make coverage     line coverage of the pure-BCL suites into coverage.cobertura.xml (needs the dotnet SDK + dotnet-coverage; self-skips without them)
  make preflight    name the tools `make check` needs (shellcheck, yamllint, java, bun, ruff, uv, curl)
                    and fail on a ruff or yamllint that is not the CI pin
  make lint-shell   shellcheck over scripts/*.sh
  make lint-python  ruff defect-class gate over tools/ga + scripts (config: ruff.toml)
  make lint-types   uv check (ty) over the same Python, with tools/ga/requirements.txt installed
  make lint-yaml    yamllint over the CI workflows (config: .yamllint.yml, --strict)
  make lint-html    Nu HTML checker over shipped/generated HTML (needs java; tools via bunx)
  make lint-webui   strict bun check, bun lint, committed-bundle freshness gate (needs bun 1.5)
  make install      copy dist/BotMod into the dedicated server's Mods dir
  make uninstall    remove Mods/BotMod from the server (snapshots operator config first)
  make backup       snapshot operator config + champion weights into backups/<utc>/
  make backup-status  verify the newest snapshot and fail when it is missing,
                    unverifiable, or older than BOTMOD_BACKUP_MAX_AGE_HOURS (48).
                    Point a monitoring check at it to alert on a backup schedule
                    that stopped running.
  make verify-snapshot SNAPSHOT=backups/<utc>  check a snapshot's digests, write nothing
  make test-recovery  drive backup, verify, restore and their failure paths on scratch trees
  make restore SNAPSHOT=backups/<utc>  verify the snapshot, then put the config back
  make clean        remove dist/ and C# obj/bin intermediates
Overrides: SEVENDTD_DS_DIR (server root), SEVENDTD_GAME_DIR (client root),
SEVENDTD_BUILD_BACKEND=auto|mcs|dotnet, SOURCE_DATE_EPOCH (package zip
timestamps; defaults to the HEAD commit time). BOTMOD_STATE_BACKUP_DIR (where
`make backup` writes; defaults to ./backups, point it off-host for host-loss
protection), SNAPSHOT (directory passed to restore-state.sh),
BOTMOD_BACKUP_MAX_AGE_HOURS (staleness threshold for `make backup-status`,
default 48). CI runs `make check` plus
`scripts/test-idempotency.sh` (mono installed in the workflow; ruff via uv tool
for lint-python); `make build`
additionally needs the game install locally.
endef
export HELP
help:
	@echo "$$HELP"
build:
	bash "$(SCRIPTS)/build.sh"
build-mcs:
	SEVENDTD_BUILD_BACKEND=mcs bash "$(SCRIPTS)/build.sh"
# SUITE takes a quoted list for several suites: make test SUITE="lcg bottext"
# (a bare second word would be read as another make target, not a suite).
test:
	bash "$(SCRIPTS)/test-idempotency.sh" $(SUITE)
test-list:
	bash "$(SCRIPTS)/test-idempotency.sh" --list
ci: check test
package:
	bash "$(SCRIPTS)/package.sh"
verify-reproducible:
	bash "$(SCRIPTS)/verify-reproducible.sh"
lint-html:
	bash "$(SCRIPTS)/lint-html.sh"
lint-webui:
	bash "$(SCRIPTS)/lint-webui.sh"
lint-shell:
	shellcheck "$(SCRIPTS)"/*.sh
lint-python:
	ruff check .
lint-types:
	bash "$(SCRIPTS)/lint-types.sh"
lint-yaml:
	yamllint -c "$(ROOT)/.yamllint.yml" --strict "$(ROOT)/.github/workflows"

preflight:
	@missing=""; \
	for tool in shellcheck yamllint java bun ruff uv curl; do \
	  command -v "$$tool" > /dev/null || missing="$$missing $$tool"; \
	done; \
	if [ -n "$$missing" ]; then \
	  echo "make check needs these on PATH:$$missing" >&2; \
	  echo "Pinned versions for the fetched ones live in scripts/tool-versions.sh" >&2; \
	  exit 1; \
	fi; \
	. "$(SCRIPTS)/tool-versions.sh"; \
	for pin in "ruff:$$RUFF_VERSION" "yamllint:$$YAMLLINT_VERSION"; do \
	  tool="$${pin%%:*}"; want="$${pin#*:}"; \
	  have="$$("$$tool" --version 2>/dev/null | head -n1)"; \
	  [[ "$$have" =~ ([0-9]+\.[0-9]+\.[0-9]+) ]] && have="$${BASH_REMATCH[1]}"; \
	  if [ "$$have" != "$$want" ]; then \
	    echo "make check lints with the CI pins, and the installed $$tool is not one:" >&2; \
	    echo "  installed: $${have:-unknown}  CI: $$want" >&2; \
	    echo "  match CI:   uv tool install \"$$tool==$$want\"" >&2; \
	    exit 1; \
	  fi; \
	done
check: preflight lint-shell lint-yaml lint-html lint-webui lint-python lint-types test-recovery
coverage:
	bash "$(SCRIPTS)/coverage-cs.sh"
install:
	bash "$(SCRIPTS)/install.sh"
uninstall:
	bash "$(SCRIPTS)/uninstall.sh"
backup:
	bash "$(SCRIPTS)/backup-state.sh"
backup-status:
	bash "$(SCRIPTS)/backup-status.sh"
restore:
	@test -n "$(SNAPSHOT)" || { echo "usage: make restore SNAPSHOT=backups/<utc-stamp>" >&2; exit 1; }
	bash "$(SCRIPTS)/restore-state.sh" "$(SNAPSHOT)" --apply
verify-snapshot:
	@test -n "$(SNAPSHOT)" || { echo "usage: make verify-snapshot SNAPSHOT=backups/<utc-stamp>" >&2; exit 1; }
	bash "$(SCRIPTS)/restore-state.sh" "$(SNAPSHOT)"
test-recovery:
	bash "$(SCRIPTS)/test-state-recovery.sh"
clean:
	rm -rf "$(ROOT)/dist" "$(ROOT)/Source/BotMod/bin" "$(ROOT)/Source/BotMod/obj"
