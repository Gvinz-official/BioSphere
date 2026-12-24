# BIOSPHERE — notes for Claude

Design source of truth: `docs/GDD.md` (Russian). Items marked УТВЕРЖДЕНО are owner decisions — do not change them without asking. ПРЕДЛОЖЕНИЕ/TBD may be refined.

## Engine & language
- Godot **4.5**, Mobile renderer, typed GDScript.
- `debug/gdscript/warnings/untyped_declaration=2`: every `var` needs a type (`: T` or `:=`), otherwise it is a compile error.
- Autoload scripts have **no** `class_name` (it would clash with the singleton name).
- Never name a method `_set`/`_get` on a Node — those are engine virtuals.
- Commit the generated `*.gd.uid` and `*.import` files; never commit `.godot/` or `build/`.

## Architecture rules
- Pure logic lives in `scripts/` as `RefCounted` classes and is unit-tested. Autoloads are thin wrappers that hold state and signals.
- UI (`scenes/`) only displays state and calls systems; no business logic.
- Content is data (`data/**/*.json`) referenced by stable lower_snake_case IDs. Effects are typed records validated by `ContentValidator.EFFECT_SCHEMAS`, never code. New content must pass validation and have keys in **every** localization table.
- All visible text goes through localization keys (`data/localization/{en,ru}.json`, identical key sets — a test enforces this). Use a key as a Control's `text` or `tr(key).format({...})`.
- Economy values are `BigNumber` (immutable). Formatting is only in `NumberFormatter`/`LocalizationManager.format_number`.
- Saves: change the schema only together with `SaveMigrations.CURRENT_SCHEMA_VERSION` + a migration step + a test. Save files store IDs and state, not definitions.
- Offline time: always go through `TimeValidator`; persist the claim immediately after crediting. Do not claim local clock protection is absolute (GDD §9.3).
- Tests must never touch real player data: swap `SaveManager.storage` to a temp `SaveStorage` (see `tests/integration`).

## Commands
```bash
GODOT=/path/to/godot tools/run_tests.sh       # headless tests, exit 1 on failure
godot --headless --path . --export-release "Linux" build/linux/biosphere.x86_64
```
