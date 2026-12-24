# BIOSPHERE — notes for Claude

Design source of truth: `docs/GDD.md` (Russian). Items marked УТВЕРЖДЕНО are owner decisions — do not change them without asking. ПРЕДЛОЖЕНИЕ/TBD may be refined.

## Engine & language
- Godot **4.8**, Mobile renderer, typed GDScript.
- `debug/gdscript/warnings/untyped_declaration=2`: every `var` needs a type (`: T` or `:=`), otherwise it is a compile error.
- Autoload scripts have **no** `class_name` (it would clash with the singleton name).
- Never name a method `_set`/`_get` on a Node — those are engine virtuals.
- Commit the generated `*.gd.uid` and `*.import` files; never commit `.godot/` or `build/`.

## Architecture rules
- Pure logic lives in `scripts/` as `RefCounted` classes and is unit-tested. Autoloads are thin wrappers that hold state and signals.
- All game rules live in `GameModel` (`scripts/economy/`). Derived state (rates, unlocked resources/eras, world flags) is rebuilt from research levels by `Modifiers`; never store it in saves. `GameState.model` is one persistent instance, reset in place.
- Prestige resets only what its data table says (`data/prestige/*.json` → `reset_eras`, `reset_meta`, `reset_currencies`, `changes_planet` or `resets_planet`). The encyclopedia, milestones, achievements, played planets and every meta tree/currency not listed there always survive. Achievements carry no gameplay bonus (GDD §11.2) unless the owner decides otherwise. Change those tables only with the owner's approval (GDD §10.4) and keep `docs/stage2.md` / `docs/stage3.md` / `docs/stage4.md` / `docs/stage6.md` in sync.
- Planets (`data/planets`) carry only production factors and visuals; colonies (`data/colonies`) are run state that grows by itself and is never paid for. Colony counts come from `colony_slot` research, so a reset that clears that research clears the colonies.
- Procedural worlds: a planet with a `generator` record is a template; `PlanetGenerator.generate(template, seed, depth)` must stay deterministic for one seed, depth and `GENERATOR_VERSION` (own `RandomNumberGenerator`, never the global one). Saves keep the seed, depth and generator version, never the generated world. Changing generator output means bumping `GENERATOR_VERSION`.
- Species are encyclopedia entries with a `requires` record (`Species` rules): they appear by themselves, never randomly, and give no bonuses (owner decision). One run must be able to find every common species; only `rare` ones may need another planet or a long game. Every living entry has an `art` record drawn by `SpeciesArt` (no image files). Planetary forms (`SpeciesVariants`) are cosmetic and a pure function of species, planet and seed: saves keep only where a species was met.
- Converters (`convert`) divert a share of the input's *production*, never its stock, so chains cannot dead-end; keep it that way.
- Developer panel (`DevPanel`, actions in `DevTools`) is a testing aid: secret (owner decision): off by default in every build, no menu item or hint, available only with `SettingsManager.developer_mode`; never needed to play, and every change goes through `DevPanel._change`, which keeps a copy of the save first.
- UI must not connect lambdas to long-lived objects (autoloads, `GameState.model`): connect methods, which Godot disconnects automatically when the node is freed.
- Sound is procedural: effects are recipes in `SoundSynth.RECIPES`, played with `AudioManager.play(id)`; an era's music mood is its `music` field (a `MusicSynth.MOODS` key). Do not add audio files without the owner's approval.
- Visual effects go through `ScreenFx` and respect `SettingsManager.effects_enabled` and `SettingsManager.motion_enabled()` (reduce motion); sizes of text go through `UiTheme.font()`.
- Rendering quality is set only by `QualityProfile`/`QualityManager`; a profile may drop decoration but never anything that shows progress, and never touches the interface.
- Every screen must pass `tests/integration/layout_test.gd` (both languages, large text, small screens): put long text in a scroll area and keep action buttons outside it. Add new screens to that test.
- The version lives in `project.godot` and `export_presets.cfg` (a test compares them); release steps are in `docs/release.md`.
- Time spent in the background on mobile is offline time: it goes through `SaveManager.resume_from_background()` → `TimeValidator`, never through online ticks.
- Pacing: after changing numbers in `data/`, run `tools/simulate.gd` and keep `tests/unit/balance_test.gd` green (GDD §4.3: first signs of life in ~15 min).
- UI (`scenes/`) only displays state and calls systems; no business logic.
- Content is data (`data/**/*.json`) referenced by stable lower_snake_case IDs. Effects are typed records validated by `ContentValidator.EFFECT_SCHEMAS`, never code. New content must pass validation and have keys in **every** localization table. A node's `unlocks` must mirror the other nodes' `prerequisites`; world flags must be in `ContentValidator.WORLD_FLAGS` and handled by `WorldView`.
- All visible text goes through localization keys (`data/localization/{en,ru}.json`, identical key sets — a test enforces this). Use a key as a Control's `text` or `tr(key).format({...})`.
- Economy values are `BigNumber` (immutable). Formatting is only in `NumberFormatter`/`LocalizationManager.format_number`.
- Saves: change the schema only together with `SaveMigrations.CURRENT_SCHEMA_VERSION` + a migration step + a test. Save files store IDs and state, not definitions.
- Offline time: always go through `TimeValidator`; persist the claim immediately after crediting. Do not claim local clock protection is absolute (GDD §9.3).
- Tests must never touch real player data: swap `SaveManager.storage` to a temp `SaveStorage` (see `tests/integration`).

## Commands
```bash
GODOT=/path/to/godot tools/run_tests.sh       # headless tests, exit 1 on failure; add file name parts to run a subset
godot --headless --path . --script res://tools/simulate.gd   # pacing report
godot --headless --path . --export-release "Linux" build/linux/biosphere.x86_64
```
