# AGENTS.md — how to work in this repo

This repository is the **local model-serving setup** for the Strata engine plus the Hermes model presets: the menu
rows, launch presets, run configs, fetch scripts, and the provider/alias blocks that go into every Hermes home.
Everything here is installed by `scripts/apply.sh`; the repo files are the source of truth, `~/bin`, `~/models` and
`~/.hermes` are the targets.

## Hard rules

- **Never start the inference engine.** No `strata serve`, no `strata launch`, no `strata-serve --serve`, no
  starting, restarting, or tuning a server. Read-only checks only: `./scripts/apply.sh --dry-run`,
  `./scripts/apply.sh --verify`, `./scripts/strata-serve --list`, `--presets`, `--check`.
- **Never run a download.** `models/fetch-*.sh` are written here and installed to `~/models`; the operator runs
  them. Do not fetch, resume, delete, or "repair" model files.
- **Presets mirror the installed engine.** A preset's `extra` block is the engine-written run config's own argument
  list (paths and context stripped), so `strata launch --preset "<model id> 128K"` starts exactly what the engine
  set up. Engine 0.1.92 writes presets with a `no_key` field; keep the schema in sync with the installed engine,
  never invent a flag.
- **Never invent flags for a build with no config and no base.** A build with neither a run config on this host nor
  a base/sibling config gets no invented preset: the row prints `ok-pending-config`/`HIDDEN`. Sibling-carried
  presets carry the block of the sibling that was installed here (family-level flags), and a 512K preset is its
  build's 256K block with `context` 524288 — the context is the only thing a context twin changes.
- **Context caps are the engine's, not ours.** A family gets rows and presets only at contexts its own
  `CONTEXTS` table in `setup.py` allows: hy4-flash tops out at 131072 (128K rows only), ling-3.2-air at 262144
  (128K and 256K). `ctx_cap()` in `scripts/strata-serve` and the `CTX_ENDS` row ranges must match.
- **Model ids come from the engine, never from the docs.** The provider ids in
  `hermes/model-presets/strata-providers.yaml` are the ids `strata serve` reports on `/v1/models`; `served_ids()`
  in `scripts/apply.sh` derives them from the family maps (`DSV41_FAMILIES`, `GLIMMER_FAMILIES`,
  `HY4_FAMILIES`, `LING32_FAMILIES`, …), and the ids a build's folder holds are the family name the engine prints.
  A `-256k`/`-512k` marker lives on the alias name and the provider's `context_length`, never in a model id.
- **Docs state measured counts.** 68 builds at 128K, 65 at 256K, 64 at 512K = 197 presets / 197 menu rows
  (rows 01-68, 69-133, 134-197); 67 served ids × 3 provider rows = 201 provider rows per home, across 19 homes.
  When the counts change, the numbers in `README.md`, `docs/setups.md`, `docs/why.md`, `docs/scripts.md`,
  `docs/quants.md`, `docs/getting-models.md`, `hermes/README.md` and `models/DOWNLOAD-COMMANDS.md` change with them.

## Adding a family (the order that keeps every check green)

1. Fetch script `models/fetch-<family>.sh` (flat family folder, shared sidecars fetched once, `set -e`, the quant
   list as an env var default) + the section and the `exp()` registration in `models/fetch-all.sh` + the env var in
   the header comment + the `REPOS`/`FALLBACK_REVS` entries.
2. `ENTRIES` rows in `scripts/strata-serve` (family, build, kind, folder, loader file, flags, size line) and, if the
   family is capped, `ctx_cap()` + the `CTX_ENDS` counts.
3. Launch presets `strata/launch-presets/<stem>-<context>.json` for every row the family supports: clone the build's
   existing preset, change `context` and `name`. `./scripts/strata-serve --presets` must print
   `0 row(s) missing a preset`.
4. Provider ids: extend `served_ids()` in `scripts/apply.sh` with the family's map, rebuild
   `hermes/model-presets/strata-providers.yaml` (the same id list on all three provider rows), then
   `./scripts/apply.sh --verify` for all homes.
5. Docs: the family row in `README.md` + `docs/setups.md`, the build sizes in `docs/quants.md`, the repo names in
   `docs/getting-models.md`, the pinned commands in `models/DOWNLOAD-COMMANDS.md`, the `--only`/env lists in
   `docs/scripts.md`, and the counts.
6. Install with `./scripts/apply.sh --hermes` when the operator asks for it.

## Checks that must pass before a change is done

```sh
./scripts/apply.sh --dry-run     # exit 0, plan lists the new fetch scripts + presets
./scripts/apply.sh --verify      # every home's 3 provider rows carry the ids, default is a served id
./scripts/strata-serve --presets # 0 row(s) missing a preset; footer prints the real block counts
bash -n models/fetch-all.sh; sh -n models/fetch-<family>.sh
```

Commit subjects follow the repo's style: one long `models:` / `strata:` / `docs:` line naming what was added and
what it does (`models: add X, serve every build at 128K/256K/512K, strata-512k provider and alias in every Hermes
home`). Do not commit, push, or start a download without being asked.
