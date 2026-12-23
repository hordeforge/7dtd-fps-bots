# AGENTS.md: 7dtd-fps-bots

Clanker, the dedicated-server FPS combat bots mod for 7 Days to Die (Quake 3 inspired).

Canonical modding guide: [MODDING_BEST_PRACTICES.md](https://github.com/hordeforge/.github/blob/main/MODDING_BEST_PRACTICES.md)

## Owns

| Owns | Does not own |
|---|---|
| Server-side FPS combat bots (spawn, pathfinding, combat AI, neural brains, Web UI) | LiteNetLib demand bots (`7dtd-loadgen`) |
| Mod-local unit/integration tests for this mod | Stock-fidelity playtest suites (`7dtd-playtest/suites/*.json`) |
| Mod-specific playtest cases, local to this repo | Lab isolation / `sb` CLI (`7dtd-sandbox`) |
| Dedicated-server install surface for Clanker | Anti-cheat evidence pipeline (`7dtd-server-guard`) |

## Scope & Boundaries

- Builds against 7 Days to Die **V3.5.0 b16** (dedicated `Assembly-CSharp.dll`). The stock names the mod relies on are present in V3.5.0 `Data/Config`: the `zombieSoldier` body class (`entityclasses.xml`), the `zombieBoe`/`npcTraderJoel`/`npcSurvivorRanged` fallbacks, and the six `LoadoutPool` weapons (`items.xml`).
- A live V3.5.0 b16 dedicated run (2026-12-21) loads the mod, applies its Harmony patches, loads the neural champion, and spawns 6/6 DM bots with weapons. Hits still never land: `EntityAlive.DamageEntity` is byte-identical to b18 and V3.4.0 and returns -1 through the `FriendlyFireCheck` early-out, so bot fire on zombie-flag bodies is refused before health is touched. No horizontal movement was observed, though the no-player run also had unstreamed chunks. The b18 and V3.4.0 runs produced the same result. Evidence: [`docs/research/REPORT-2026-12-21-v350-live.md`](docs/research/REPORT-2026-12-21-v350-live.md), [`docs/research/REPORT-2026-11-05-v340-live.md`](docs/research/REPORT-2026-11-05-v340-live.md), and [`docs/research/REPORT-2026-11-05-b18-live.md`](docs/research/REPORT-2026-11-05-b18-live.md).
- The negative EntityClass ids for appended classes and the trader-body render failure were observed on V3.1.0 b14 and remain unverified on V3.5.0.
- Requires Easy Anti-Cheat off (`<property name="EACEnabled" value="false"/>` in the server config; see README Install).
- Vanilla clients require no client-side mod to play.
- Keep performance overhead bounded: physics raycasts, vision cone calculations, and GA neural network inference must run efficiently within the 20 TPS (50 ms) tick budget.
- Do not add declarative `suites/*.json` here for stock fidelity; those stay in `7dtd-playtest`.

## Source layout

`Source/BotMod/`, one namespace per directory, dependencies pointing down:

| Directory | Holds | May reference |
|---|---|---|
| `Foundation/` | engine-free primitives every layer shares: `Lcg`, `BotClock`, `BotText`, `LogSanitizer`, `LogRedactor`, `AtomicTextFile`, `SpawnPointXml` | nothing else in the mod |
| `Config/` | the operator-config layer: `BotConfig`, `BotCharacter`, `WeaponProfile`, `CombatGates` | `Foundation` |
| `AI/` | decision-making: `BotBrain`, `BotCombat`, `BotNeuralBrain` | `Core`, `Config`, `Foundation` |
| `Core/` | runtime: `Bot`, `BotManager`, `BotSpawner`, `BotModVersion` | `AI`, `Config`, `Foundation` |
| `Commands/`, `Web/` | transport: console commands and the `/api/bot` handler | `Core`, `AI`, and below |
| `Patches/` | Harmony patches onto game types | `Config`, `Core`, `ModApi` |

`ModApi.cs` at the root is the mod entry point (load, config read, Web API
and console command registration). `WebMod/` holds the dashboard's TypeScript,
not C#; `scripts/build.sh` compiles it into the shipped `Mods/BotMod/WebMod/`.

## Commands

- `make check` is what CI runs: shellcheck, yamllint, vnu HTML lint, bun check + bun lint +
  committed-bundle freshness, ruff, and `make test-recovery` (the backup/verify/
  restore drill in `scripts/test-state-recovery.sh`, no game install needed).
  `make preflight` names the tools it needs;
  `make ci` is `make check` plus `make test`, the full local gate.
- `make test` is not part of `make check`. CI installs mono and runs
  `bash scripts/test-idempotency.sh` separately. `make test SUITE=<name>` (names
  from `make test-list`) runs one suite, which is the edit-test loop; the script
  fails if its suite list drifts from the `run_suite` calls. `make lint-yaml` is
  `yamllint --strict` over `.github/workflows` (config: `.yamllint.yml`); CI
  installs the pin from `scripts/tool-versions.sh`.
- C# is `net48` at `LangVersion 7.2` (mcs `-langversion:7.2 -warnaserror`).
  Nullable reference types and post-7.2 syntax do not compile; the csproj
  carries the same constraints for the dotnet backend.
- `make build` needs the game Managed DLLs. Override the probe with
  `SEVENDTD_DS_DIR` or `SEVENDTD_GAME_DIR`.
- `make verify-reproducible` builds the payload twice, the second time from a
  different absolute path, then packages twice and compares bytes. Both build
  backends ship no debug symbols; `scripts/build.sh` fails the build if a `.pdb`
  or `.mdb` reaches the payload. The payload is the released mod dir, so it also
  carries the repo `LICENSE`. CI cannot run it (no game install).
- Suites needing the game install (config parsers, full-mod compile) skip with a
  message instead of failing when no install is found. A skip is not a pass.
- `scripts/digest.sh` is the shared SHA-256 tool pick (`sha256sum` on Linux,
  `shasum -a 256` on macOS) behind every MANIFEST writer and verifier:
  `backup-state.sh`, `restore-state.sh`, `package.sh`,
  `verify-reproducible.sh`, `install.sh`. Source it instead of probing again.
  Three more values are sourced rather than recomputed at each call site, so
  no two scripts can name a different one: `scripts/tool-versions.sh` (the
  pinned external tool versions), `scripts/mod-version.sh` (`$MOD_VERSION`,
  the anchored parse of `BotModVersion.cs` behind `build.sh`, `package.sh` and
  `verify-reproducible.sh`), and `scripts/required-payload.sh`
  (`$REQUIRED_PAYLOAD`, the files `make package` refuses to archive and
  `make install` refuses to deploy).
  `make install` refuses to deploy without the TFP Harmony mod
  (`Mods/0_TFP_Harmony/0Harmony.dll`, a runtime dependency the mod does not
  bundle), without the files the mod cannot run without (`$REQUIRED_PAYLOAD`),
  or when an extracted release zip fails its `MANIFEST.sha256`.

## Known deviations from the root rules

Recorded so they stay visible instead of being rediscovered as "someone forgot".

- **Empty `catch` blocks: 33 sites**, counted by
  `rg -U 'catch\s*(\(Exception\))?\s*\{\s*\}' Source/BotMod`
  (`BotSpawner.cs` 17, `BotBrain.cs` 8, `BotCombat.cs` 6, and 2 in
  `MainThreadDispatch.cs`). They guard
  7DTD/Unity calls whose failure must not abort a bot tick or a spawn attempt.
  The root rule wants each one to name what it swallows and to wrap exactly one
  statement; most name nothing, and many wrap a whole loop. Fix them where a
  swallow can hide a defect, one file per change, never as a sweep: a bare
  `catch` removed from the tick path is a behavior change, not a comment
  change. `AtomicTextFile.cs`, `IdempotencyLedger.cs`, `BotPatches.cs`,
  `BotConsoleCommands.cs` and `Bot.cs` are done: none of them has an empty
  catch left, and the ones they had reported through a `Warn` sink
  (`ModApi.Warn` / `ModApi.WarnRateLimited`), wired to `ModApi.Warn` in
  `InitMod`. What is left in `BotSpawner.cs`, `BotBrain.cs` and
  `BotCombat.cs` is deliberate and documented at each site: per-statement
  probes into engine calls that throw routinely for a body that died or was
  unlinked this tick (`MoveEntityHeaded`, `SetLookPosition`, `SetRotation`,
  `FindPath`, `StartJump`, `SetEntityName`), and reflect-and-try-the-next-path
  lookups whose miss is already reported downstream. Logging those would cost
  a line per frame to say nothing an operator can act on; the enclosing
  per-tick and per-step catch reports the failure that actually costs a frame.
- **Inline tuning constants** in the AI and spawner code (distances, score
  weights, timings) sit at their use site with a comment rather than as named
  constants. `BotCombat.cs` and `BotSpawner.cs` declare none at all. Promote
  them when the file they live in is next touched for behavior.
