# Changelog

All notable changes to rsg-ranch. Newest first.

## 3.8.0

2026-12-05

### Changed
- **New dependency: rsg-gizmo.** Feed troughs, water troughs and chicken coops are placed and moved with the framework gizmo; the old camera placer and its locale keys are gone. `StartPropPlacement` / `IsPropPlacementActive` still work.
- Ranch menus keep push-to-talk working (`Config.AllowPushToTalkWhileOpen`, `Config.PushToTalkControls`).
- `getNearbyAnimalsForSale` no longer takes sale point coordinates.
- `getranchowner` returns the citizen ID only to the owner; everyone else gets `true` for an owned ranch.
- Up to 100 animals can be spawned per player (was 10).
- GPL-3.0-or-later licence line and source headers.

### Added
- Removing a trough returns the item with its remaining uses. Removing a coop returns the item and sells its chickens at `Config.ChickenRefundPercentage` (needs sell permission; collect eggs first).
- `rsg_ranch_owners.price_paid` column, added automatically (manual installs: see the line in `installation/rsg-ranch.sql`). Ranch sales refund from the price paid.

### Fixed
- Births no longer exceed `Config.MaxRanchAnimals`; a full ranch delays the birth.
- Two players using one trough or coop at once could both lose an item.
- Automatic feeding no longer overwrites a refill made while it was running.
- Herding control loop stopped as soon as it started. It now runs, requests network control and re-tasks only when needed; it only picks up your own ranch's animals; the menu counts are correct.
- Animal cleanup could delete wild or other resources' livestock. It now only removes peds this script spawned, and only from `/cleanupranchanimals`.
- Fire, promote, demote, staff list, staff limit and ranch sale/reset now include staff who are on another job (rsg-core multijob).
- Spawn system started twice; wandering ran on every client; duplicate target options.
- Duplicate buy/sale point blips and duplicate props when two spawns overlapped.
- Starved chicken coops could still give eggs or take new chickens; the egg catch-up loop is bounded.

### Security
- Moving a trough requires being near its current position.
- Animal position saves are speed limited, and network ID registration checks the entity's model, position and uniqueness.
- Placing props passes `rsg-gizmo:IsPlacementValid` on the server.
- Two staff buying at once can no longer exceed `Config.MaxRanchAnimals`.
- Animal status callbacks only answer for your own ranch's animals.
- Collecting produce enforces `Config.MinAgeForProduction`.

### Removed
- Unused code, duplicate helpers and debug logging.


### Fixed
- Automatic database setup no longer reads `installation/rsg-ranch.sql` while running, so a missing or empty file no longer stops it. The definitions are now in `server/database.lua`; the `.sql` file is for manual installs only. No schema changes.

## 3.7.1

### Fixed
- Replaced the last native `<select>` dropdowns (hire player and grade, ownership transfer, storage access), which can crash RedM, with the custom dropdown.
- The ranch sale message in de, el, es, fr, ja, nl, pl, pt-br and ro now shows the refund percentage and says the ranch was reset, as in English.

## 3.7.0

### Changed
- rsg-ranch now works fully with **rsg-society** (new required dependency, rsg-society 3.2.1+). Boss-only actions (storage, staff, ownership transfer) check `exports['rsg-society']:IsBoss`, and every ranch, config or admin-created, gets its own society on start. rsg-bossmenu and rsg-gangmenu are not used.
- Removed the `RSGCore.Shared.Jobs` and direct `multijob_jobs` fallbacks. Ranch jobs are read, created and deleted only through rsg-core's job definition functions.

## 3.6.0

### Added
- Optional rsg-economy integration: animal sales (sale point, bulk herd, direct ranch) are quoted with town tax and the standing price modifier (no market multiplier) and recorded after payout. `Config.Economy.Enabled`.

## 3.5.0

### Added
- **Herding key:** optional rebindable key that opens the herding menu (runs `/herd`, so job and ranch checks still apply) through rsg-core `RegisterKey`. New `Config.HerdingKey` (empty by default = unbound until the player binds it in the game's key settings; `nil` disables it) and locale key `cl_herding_key` in all 11 languages. Requires rsg-core 3.5.0 or newer.

### Fixed
- Removed the outdated "RegisterKeyMapping is not available in RedM" comment.

## 3.4.0

### Changed
- Well pumps moved to the standalone **rsg-wellpump** resource (now a required dependency). rsg-ranch no longer places pumps, fills buckets or stores pumps. Water trough refills take a bucket use through `exports['rsg-wellpump']:TakeBucketUse`, then commit it, or refund it if the trough update fails.
- Removed `Config.WellPump`, `Config.WaterReturnItem`, `Config.BucketUses`, the `*_wellpump_*` and `sv_bucket_uses` locale keys, and the `rsg_ranch_wellpumps` table from `installation/rsg-ranch.sql`. Existing pumps are imported by rsg-wellpump on its first start (the old table is left untouched). The `ranch_wellpump` item still places a pump through rsg-wellpump.

## 3.3.1

### Added
- `Config.AutoDatabase` (default `true`): the database tables are built automatically on start. Set it to `false` to skip the auto-build and import the bundled SQL file manually instead.

### Fixed
- `installation/rsg-ranch.sql` now includes the `rsg_ranch_wellpumps` table, so manual installs get every table.

### Documentation
- `DOCS.md`: added a generated technical reference (dependencies, database, configuration, exports, callbacks, events, commands, items, locales) with code examples, read straight from the source.
