# rsg-ranch 3.8.0 - Technical Documentation

## Summary
Livestock ranching for RSG: buy a ranch, hire staff, raise, breed and sell animals. Server owners configure it in `shared/config.lua`; admins manage it with `/ranchadmin`. Money, items and permissions are decided on the server.

| | |
|---|---|
| Version | 3.8.0 |
| Dependencies | rsg-core (3.5.0+), rsg-inventory, rsg-target, rsg-wellpump, rsg-gizmo, rsg-society (3.2.1+), oxmysql |
| Optional | rsg-economy, rsg-skills |
| Database tables | 9 `rsg_ranch_*` tables |
| Exports | 11 server, 20 client |
| Commands | `/herd`, `/herdselectstatus`, `/herdclear`, `/cleanupranchanimals`, `/ranchadmin` |
| Interface | NUI ranch menu, admin panel, context menus; rsg-target |

## Contents
1. [Installation](#1-installation)
2. [Architecture](#2-architecture)
3. [How it works](#3-how-it-works)
4. [Configuration](#4-configuration)
5. [Items and commands](#5-items-and-commands)
6. [Exports](#6-exports)
7. [Events and callbacks](#7-events-and-callbacks)
8. [Data and database](#8-data-and-database)
9. [Security](#9-security)
10. [Integration examples](#10-integration-examples)
11. [Localisation](#11-localisation)
12. [Server owner how-tos](#12-server-owner-how-tos)
13. [Troubleshooting](#13-troubleshooting)
14. [Known limitations](#14-known-limitations)

## 1. Installation
Start order: `oxmysql`, `rsg-core`, `rsg-inventory`, `rsg-target`, `rsg-wellpump`, `rsg-gizmo`, `rsg-society`, then `rsg-ranch`.

3. **Items.** Copy the entries from `installation/shared_items.lua` into `rsg-core/shared/items.lua`. The script also uses these items, which most RSG servers already have. Add any that are missing:
   `bucket`, `fullbucket`, `milk`, `egg`, `fertilizer`.

4. **Images.** Add a PNG for each new item to `rsg-inventory/html/images/`, named after the item (for example `feedtrough.png`). The ranch menu uses these images too.

Jobs: each ranch needs a job named like its `ranchid` (see `installation/shared_jobs.lua`). Database: automatic, or set `Config.AutoDatabase = false` and import `installation/rsg-ranch.sql`.

## 2. Architecture
| File | Side | Purpose |
|---|---|---|
| `client/menu.lua` | client | Context menus, alerts, NUI focus and push-to-talk |
| `client/client.lua`, `client/npcs.lua` | client | Blips, ranch settings, ranch NPCs |
| `client/modules/animals.lua` | client | Spawning, wandering, animal menu, breeding |
| `client/modules/herding.lua` | client | Herding |
| `client/modules/feedtrough.lua`, `watertroughs.lua`, `chickencoop.lua`, `propplacer.lua` | client | Ranch props and rsg-gizmo placement |
| `client/modules/buypoint.lua`, `salepoint.lua` | client | Dealers and markets |
| `client/modules/ranchui.lua`, `admin.lua`, `ambientclear.lua` | client | Ranch menu, admin panel, ambient ped clearing |
| `client/exports.lua`, `server/exports.lua` | both | Public exports |
| `server/database.lua` | server | Table definitions |
| `server/server.lua` | server | Game logic, cron jobs, staff (`RanchStaff`) |
| `server/modules/orders.lua`, `admin.lua` | server | Supply orders, admin panel |
| `server/versionchecker.lua` | server | Version check |
| `html/` | NUI | Ranch menu and admin panel |

### Framework APIs
| Purpose | Used in rsg-ranch |
|---|---|
| Locales | `@rsg-core/shared/locale.lua` in `shared_scripts`, `locale('key')`. Language: `setr rsg:locale <code>` (falls back to `ox:locale`, then `en`). NUI strings read `locales/<lang>.json` with the same convar order (`GetUiLocales` in `client/modules/ranchui.lua`). |
| Notify (client) | `RSGCore.Functions.Notify({ title, description, type, duration })` (`exports['rsg-core']:Notify` where RSGCore isn't loaded) |
| Notify (server) | `TriggerClientEvent('RSGCore:Client:Notify', src, data)` |
| Server callbacks | Local `RegisterCallback(name, fn)` wrapper in each server file → `RSGCore.Functions.CreateCallback`; handlers simply `return` their values. Client side: `RSGCore.Functions.AwaitCallback(name, nil, ...)` |
| Client callback | `rsg-ranch:client:requestConsent` via `RSGCore.Functions.CreateClientCallback`, called with `RSGCore.Functions.TriggerClientCallback` |
| Cron | `RSGCore.Functions.CreateCron(Config.AnimalCronJob / AnimalFeedWaterCronJob / ChickenCoopFeedCronJob, job)` |
| Models | `RSGCore.Functions.RequestModel(model, timeout)` |
| Water bucket | `exports['rsg-wellpump']:TakeBucketUse / CommitBucketUse / RefundBucketUse` (water trough refills) |
| Targeting | `exports['rsg-target']:addLocalEntity / removeLocalEntity` |
| Multijob | `RSGCore.Functions.AddPlayerJob(citizenid, job, grade)` / `RemovePlayerJob(citizenid, job)` (wrapped as `MultijobAddJob`/`MultijobRemoveJob` in `server/server.lua`); ranch job definitions created/removed live with `RSGCore.Functions.SaveJobDefinition` / `DeleteJobDefinition` (rsg-core 3.1.6+, SQL fallback for older cores) |
| Society | `exports['rsg-society']:IsBoss(src, ranchid)` decides who is a ranch boss on the server (`IsRanchBoss` in `server/server.lua`, the ranch job must also be the active job). `exports['rsg-society']:EnsureJobSociety(ranchid)` gives every ranch (config and admin-created) its own society on start (treasury, members, ranks, storage, fines and audit are managed in rsg-society, not here). |
| Player ped | `PlayerPedId()` (replaces `cache.ped`) |
| Prop placement | `exports['rsg-gizmo']:Place / Cancel / IsActive` (client), `IsPlacementValid` (server) |

## 3. How it works
- **Survival:** `Config.AnimalCronJob` decays hunger, thirst and health and handles ageing; `Config.AnimalFeedWaterCronJob` feeds and waters animals from stocked ranch troughs.
- **Spawning:** each client spawns animals within 50 m and despawns them past 75 m; the server grants one creator per animal. Only the controlling client wanders it and saves its position.
- **Herding:** `/herd` (grade 1+) picks spawned animals of your ranch within `Config.HerdingDistance`. They follow until stopped or `Config.HerdingTimeout`.
- **Chicken coops:** feed and egg production are worked out from elapsed time; a coop whose feed runs out loses its chickens.
- **Staff:** staff are players with the ranch job active or held in rsg-core's multijob list.

## 4. Configuration
| Option | Default | Description |
|---|---|---|
| `Config.AutoDatabase` | `true` | Create tables on start; false = import the SQL manually. |
| `Config.Debug` | `false` | Console debug output. |
| `Config.AllowPushToTalkWhileOpen` | `true` | Keep push-to-talk working while a menu is open. |
| `Config.PushToTalkControls` | `table` | Controls left enabled while a menu is open. |
| `Config.ANIMAL_ID_MIN` | `100000` | Prefix/range used when generating IDs. |
| `Config.ANIMAL_ID_MAX` | `999999` | Prefix/range used when generating IDs. |
| `Config.FALLBACK_ID_SUFFIX_MIN` | `1000` | Prefix/range used when generating IDs. |
| `Config.FALLBACK_ID_SUFFIX_MAX` | `9999` | Prefix/range used when generating IDs. |
| `Config.MAX_ID_LENGTH` | `20` | Prefix/range used when generating IDs. |
| `Config.DistanceSpawn` | `50.0` | Spawn distance for NPCs. |
| `Config.FadeIn` | `true` | Fade NPCs in. |
| `Config.StorageMinJobGrade` | `1` | Default minimum grade for ranch storage. |
| `Config.RanchStorageMaxWeight` | `10000000` | Weight of the general storage. |
| `Config.RanchStorageMaxSlots` | `100` | Slots of the general storage. |
| `Config.RanchStorageSizes` | `table` | Purchasable storage sizes. |
| `Config.MaxAdditionalStorages` | `5` | See the comment in config.lua. |
| `Config.RanchStorageAccessLevels` | `table` | Grades a storage can be restricted to. |
| `Config.AnimalFadeIn` | `true` | Fade animals in. |
| `Config.ServerNotify` | `true` | Server console notices. |
| `Config.AnimalCronJob` | `'*/15 * * * *'` | every 15 minutes |
| `Config.AnimalFeedWaterCronJob` | `'*/15 * * * *'` | how often troughs feed/water animals (separate from the main survival cronjob above, so you can tune feed/water consumption rate without touching health decay/regen, breeding or production timing) |
| `Config.MaxRanchAnimals` | `10` | Animal limit per ranch (buying and births). |
| `Config.UpdateClientsOnCron` | `true` | Update client animal data when cronjob runs |
| `Config.RefreshAfterCron` | `true` | Full refresh of animal data after cronjob completion |
| `Config.AnimalBlipsEnabled` | `true` | See the comment in config.lua. |
| `Config.AnimalBlipSprite` | `'blip_ambient_companion'` | RDR3 blip sprite name used for animal blips |
| `Config.AnimalBlipScale` | `0.15` | Animal blip size. |
| `Config.AnimalBlipRefreshInterval` | `5000` | how often (ms) to re-check job/staff status and add/remove blips accordingly |
| `Config.HungerDecayRate` | `1` | hunger reduction per cronjob run |
| `Config.ThirstDecayRate` | `1` | thirst reduction per cronjob run |
| `Config.HealthDecayRate` | `1` | health reduction per cronjob run when starving/dehydrated |
| `Config.MinSurvivalStats` | `0` | minimum hunger/thirst before health starts decaying |
| `Config.HealthRegenerationRate` | `5` | health regeneration per cronjob run when well-fed and watered |
| `Config.MinStatsForRegeneration` | `80` | minimum hunger/thirst required for health regeneration |
| `Config.AutoFeedRestoreAmount` | `100` | hunger restored per cronjob run while the ranch has an active feed trough |
| `Config.AutoWaterRestoreAmount` | `100` | thirst restored per cronjob run while the ranch has an active water trough |
| `Config.AnimalWanderingEnabled` | `true` | Enable animals to wander naturally |
| `Config.WanderRadius` | `30.0` | Maximum distance animals can wander from spawn point |
| `Config.WanderMinDistance` | `3.0` | Minimum distance for a wander movement |
| `Config.WanderSpeed` | `1.0` | Movement speed while wandering (1.0 = walk, 2.0 = jog) |
| `Config.WanderIdleTimeMin` | `10000` | Minimum time (ms) standing still before wandering |
| `Config.WanderIdleTimeMax` | `30000` | Maximum time (ms) standing still before wandering |
| `Config.WanderMoveTimeMin` | `5000` | Minimum time (ms) spent moving |
| `Config.WanderMoveTimeMax` | `15000` | Maximum time (ms) spent moving |
| `Config.WanderCheckInterval` | `2000` | How often to update wander behavior (ms) |
| `Config.WanderPositionSaveInterval` | `30000` | How often (ms) a freely wandering animal's position is synced back to the database, so a script/server restart resumes it near where it actually wandered to instead of snapping back to its spawn point |
| `Config.WaterItem` | `'fullbucket'` | full water bucket used to refill water troughs (filled at a rsg-wellpump pump; must match rsg-wellpump's Config.FullItem) |
| `Config.FeedTroughItem` | `'feedtrough'` | item used to place a feed trough |
| `Config.FeedTroughModel` | `p_feedtroughsml01x` | prop model used for placed feed troughs |
| `Config.FeedTroughUses` | `100` | number of times a feed trough can be fed from before it is removed |
| `Config.FeedTroughFeedAmount` | `100` | hunger restored (up to 100) each time an animal feeds from a feed trough |
| `Config.FeedTroughHungerThreshold` | `10` | animals will only seek out a feed trough once hunger drops below this |
| `Config.FeedTroughSearchRadius` | `100.0` | radius (from an animal's position) to search for a usable feed trough |
| `Config.FeedTroughInteractDistance` | `2.0` | distance an animal must reach before it can feed from a feed trough |
| `Config.FeedTroughPlaceDistance` | `2.5` | distance in front of the player where a feed trough is placed |
| `Config.FeedTroughHeadingOffset` | `0.0` | degrees added to the stored heading when (re)spawning the prop, to correct for the model's default pivot facing |
| `Config.FeedBagItem` | `'feedbag'` | item used to refill a feed trough (consumed like the water bucket is for water troughs, minus the fill-up step) |
| `Config.FeedTroughRefillPerBagUse` | `100` | uses added to a feed trough per feedbag consumed when refilling |
| `Config.FEEDTROUGH_ID_MIN` | `100000` | Prefix/range used when generating IDs. |
| `Config.FEEDTROUGH_ID_MAX` | `999999` | Prefix/range used when generating IDs. |
| `Config.WaterTroughItem` | `'watertrough'` | item used to place a water trough |
| `Config.WaterTroughModel` | `p_watertrough01x` | prop model used for placed water troughs |
| `Config.WaterTroughUses` | `100` | number of times a water trough can be drunk from before it runs dry |
| `Config.WaterTroughDrinkAmount` | `100` | thirst restored (up to 100) each time an animal drinks from a trough |
| `Config.WaterTroughThirstThreshold` | `10` | animals will only seek out a water trough once thirst drops below this |
| `Config.WaterTroughSearchRadius` | `100.0` | radius (from an animal's position) to search for a usable water trough |
| `Config.WaterTroughInteractDistance` | `2.0` | distance an animal must reach before it can drink from a water trough |
| `Config.WaterTroughPlaceDistance` | `2.5` | distance in front of the player where a water trough is placed |
| `Config.WaterTroughRefillPerBucketUse` | `100` | uses added to a trough per water bucket use consumed when refilling |
| `Config.WaterTroughHeadingOffset` | `0.0` | degrees added to the stored heading when (re)spawning the prop, to correct for the model's default pivot facing |
| `Config.WATERTROUGH_ID_MIN` | `100000` | Prefix/range used when generating IDs. |
| `Config.WATERTROUGH_ID_MAX` | `999999` | Prefix/range used when generating IDs. |
| `Config.ChickenCoopItem` | `'chickencoop'` | item used to place a chicken coop cart |
| `Config.ChickenCoopModel` | `p_chickencoopcart01x` | prop model used for placed chicken coops |
| `Config.ChickenModel` | `A_C_Chicken_01` | ped model spawned for each chicken owned by a coop |
| `Config.ChickenCoopPlaceDistance` | `2.5` | distance in front of the player where a chicken coop is placed |
| `Config.ChickenCoopInteractDistance` | `2.5` | distance a player must be within to interact with a chicken coop |
| `Config.ChickenBuyPrice` | `15` | cash cost to buy a single chicken for a coop |
| `Config.ChickenRefundPercentage` | `0.5` | share of `ChickenBuyPrice` paid per chicken when a coop is removed (clamped 0.0 to 1.0) |
| `Config.MaxChickensPerCoop` | `20` | maximum number of chickens a single coop can hold |
| `Config.ChickenWanderRadius` | `10.0` | maximum distance chicken peds will wander from their coop |
| `Config.ChickenWanderCheckInterval` | `4000` | ms between wander decisions per chicken |
| `Config.EggProductionInterval` | `1800` | seconds per egg production cycle (30 minutes) |
| `Config.EggsPerChickenPerCycle` | `1` | eggs produced per chicken, per production cycle, if it successfully lays |
| `Config.ChickenEggChance` | `0.75` | probability (0.0-1.0) that a given chicken lays eggs on a given production cycle |
| `Config.MaxEggsStored` | `100` | cap on eggs a coop can bank before it needs collecting |
| `Config.EggItem` | `'egg'` | item given to players when collecting eggs |
| `Config.ChickenCoopHeadingOffset` | `0.0` | degrees added to the stored heading when (re)spawning the coop prop, to correct for the model's default pivot facing being ~90 degrees off |
| `Config.CHICKENCOOP_ID_MIN` | `100000` | Prefix/range used when generating IDs. |
| `Config.CHICKENCOOP_ID_MAX` | `999999` | Prefix/range used when generating IDs. |
| `Config.ChickenCoopMaxFeedLevel` | `100` | feed level a coop starts at / tops out at |
| `Config.ChickenCoopFeedDecayInterval` | `2592` | seconds per feed decay cycle (43.2 minutes) |
| `Config.ChickenCoopFeedDecayAmount` | `1` | feed level lost per decay cycle - at the defaults (100 feed, 1 point every 2592s) a full coop takes exactly 3 days (259200s) to starve out if left unfed |
| `Config.ChickenCoopFeedPerBag` | `100` | feed level restored per feed bag used to feed the coop |
| `Config.ChickenCoopFeedCronJob` | `'*/15 * * * *'` | how often the server checks coops for feed decay/starvation (every 15 minutes) - decay itself is time-based (see above), this just controls how often that gets checked/applied |
| `Config.HerdingEnabled` | `true` | See the comment in config.lua. |
| `Config.HerdingKey` | `''` | default key that opens the herding menu (like /herd). '' = unbound, players bind it in the game's key settings. nil = no key mapping at all |
| `Config.HerdingDistance` | `25.0` | maximum distance to detect animals for herding |
| `Config.HerdingMaxAnimals` | `10` | maximum number of animals that can be herded at once |
| `Config.HerdingFollowDistance` | `3.0` | distance animals maintain while following during herding |
| `Config.HerdingSpeed` | `1.5` | movement speed when herding animals |
| `Config.HerdingTimeout` | `300` | seconds before herding automatically stops (5 minutes) |
| `Config.RequireHerdingTool` | `false` | set to true if you want to require a specific item to herd |
| `Config.HerdingTool` | `'weapon_lasso'` | item required for herding (if RequireHerdingTool is true) |
| `Config.IndividualSelectionEnabled` | `true` | enable individual animal selection for herding |
| `Config.ShowAnimalDistance` | `true` | show distance to animals in selection menu |
| `Config.SelectionRangeMultiplier` | `1.5` | multiplier for selection range vs herding distance |
| `Config.BullBuyPrice` | `100` | Cash price of a bull. |
| `Config.CowBuyPrice` | `50` | Cash price of a cow. |
| `Config.PigBuyPrice` | `40` | Cash price of a pig. |
| `Config.PigDeliveryOnly` | `true` | pigs can only be bought with delivery to the ranch, no drive-yourself pickup option |
| `Config.PigChooseGenderOnBuy` | `true` | let the buyer pick male/female when purchasing a pig, instead of it being randomized |
| `Config.SheepBuyPrice` | `35` | See the comment in config.lua. |
| `Config.SheepDeliveryOnly` | `true` | sheep follow the same buy rules as pigs: delivery to the ranch only, no drive-yourself pickup option |
| `Config.SheepChooseGenderOnBuy` | `true` | let the buyer pick male/female when purchasing a sheep, instead of it being randomized |
| `Config.LivestockDeliveryPrice` | `10` | extra cost charged when the player pays to have a purchased animal delivered straight to their ranch spawnpoint instead of driving/herding it from the buy point |
| `Config.AnimalSpecies` | `table` | Models, names and prices per species. |
| `Config.PigSlaughterYield` | `{ min = 2, max = 4 }` | joints of pork produced when a pig is sent for slaughter |
| `Config.PorkJointItem` | `'porkjoint'` | item given for each joint of pork produced |
| `Config.CowSlaughterYield` | `{ min = 3, max = 6 }` | joints of beef produced when a cow is sent for slaughter |
| `Config.BullSlaughterYield` | `{ min = 4, max = 8 }` | joints of beef produced when a bull is sent for slaughter |
| `Config.BeefJointItem` | `'beefjoint'` | item given for each joint of beef produced |
| `Config.SheepSlaughterYield` | `{ min = 2, max = 4 }` | joints of mutton produced when a sheep is sent for slaughter (same yield as pigs) |
| `Config.MuttonJointItem` | `'muttonjoint'` | item given for each joint of mutton produced |
| `Config.MinAgeToSell` | `6` | minimum age in days to sell animals (set to 0 for testing) |
| `Config.PrimeAgeStart` | `6` | age when animals are considered prime |
| `Config.PrimeAgeEnd` | `30` | age when animals are no longer prime |
| `Config.OldAgeStart` | `31` | age when animals are considered old |
| `Config.AgePricing` | `table` | Price multipliers by age. |
| `Config.BaseSellPrices` | `table` | Base sale price per model. |
| `Config.DirectSalePercentage` | `0.8` | percentage of the normal sale price paid for a direct sale (0.8 = 80%, capped 0.0 - 1.0) |
| `Config.DirectSaleModels` | `table` | models the reduced direct-sale price applies to (pigs & sheep keep full price) |
| `Config.AnimalSaleDistance` | `15.0` | Distance animal must be within sale point to sell |
| `Config.RequireAnimalPresent` | `true` | Set to false to disable physical animal requirement (temporarily disabled for testing) |
| `Config.TransportMode` | `true` | Keep animals spawned when being herded, regardless of distance |
| `Config.SalePointInteractionDistance` | `20.0` | Max distance a player can be from a sale point NPC and still sell |
| `Config.AnimalInteractionDistance` | `6.0` | Max distance a player can be from an animal to feed/water/collect from it |
| `Config.BuyPointInteractionDistance` | `20.0` | Max distance a player can be from a buy point NPC and still buy |
| `Config.ProductionEnabled` | `true` | Animals produce items. |
| `Config.MinAgeForProduction` | `5` | days old before animals can produce (set to 0 for testing) |
| `Config.BreedingEnabled` | `true` | Breeding on or off. |
| `Config.MinAgeForBreeding` | `5` | days old before animals can breed (more realistic) |
| `Config.MaxBreedingAge` | `30` | days old after which animals can't breed (extended for more breeding time) |
| `Config.BreedingDistance` | `10.0` | maximum distance between animals to breed |
| `Config.BreedingCooldown` | `86400` | 1 days in seconds before animal can breed again (default for cows) |
| `Config.RequireHealthForBreeding` | `70` | minimum health required for breeding |
| `Config.RestrictMaleBreedingWhenFemalesPregnant` | `true` | prevent males from breeding when females are already pregnant |
| `Config.GenderSpecificCooldowns` | `table` | Breeding cooldown by gender. |
| `Config.RequireHungerForBreeding` | `50` | minimum hunger required for breeding |
| `Config.RequireThirstForBreeding` | `50` | minimum thirst required for breeding |
| `Config.AutomaticBreedingEnabled` | `true` | Enable automatic breeding between compatible animals |
| `Config.AutomaticBreedingCheckInterval` | `60` | Check interval in seconds (1 minute for testing) |
| `Config.AutomaticBreedingMaxDistance` | `5.0` | Maximum distance for automatic breeding (shorter than manual) |
| `Config.AutomaticBreedingNotifications` | `true` | Send notifications to ranch owners when automatic breeding occurs |
| `Config.PropPlacementMaxDistance` | `10.0` | Server limit on placement distance. |
| `Config.GenderRatios` | `table` | Chance of a male per model. |
| `Config.BreedingConfig` | `table` | Per-species breeding settings. |
| `Config.AnimalProducts` | `table` | Item, amount and timing per animal. |
| `Config.StaffManagement` | `table` | Management grade, employee limit and per-grade permissions. |
| `Config.RanchBossGrade` | `2` | the job grade level a player is set to once they purchase/own a ranch |
| `Config.RanchPurchaseDistance` | `3.0` | how close (in the world) a player must be to the ranch NPC to purchase it |
| `Config.RanchTransferDistance` | `5.0` | how close the current owner must be to the target player to transfer ownership |
| `Config.RanchMenuDistance` | `15.0` | server-enforced: how close a player must be to their ranch NPC to use the ranch menu (storage, market, orders, staff, sell/transfer) |
| `Config.RanchConsentTimeout` | `20` | seconds a player has to accept a job offer or ranch transfer before it is cancelled |
| `Config.RanchSellGracePeriodHours` | `24` | cooling-off period (hours) after buying a ranch; selling within it refunds Config.RanchSellGraceRefundPercentage (0 = disable) |
| `Config.RanchSellGraceRefundPercentage` | `1.0` | refund when sold within the cooling-off period (1.0 = 100% of the buy price) |
| `Config.RanchSellRefundPercentage` | `0.8` | refund when sold after the cooling-off period has passed (0.8 = 80% of the buy price) |
| `Config.RanchAmbientClear` | `table` | Removes ambient peds around ranches. |
| `Config.Admin` | `table` | Admin panel command, permissions and logging. |
| `Config.RanchLocations` | `table` | Ranch definitions: id, NPC, blip, spawnpoint, price. |
| `Config.OrderSupplies` | `table` | Supply catalogue, prices and delivery times. |
| `Config.WaterProps` | `table` | World props treated as water sources. |
| `Config.BuyPointLocations` | `table` | Livestock dealers. |
| `Config.SalePointLocations` | `table` | Livestock markets. |
| `Config.Economy` | `table` | rsg-economy integration. |
| `Config.Skills` | `table` | rsg-skills integration. |

## 5. Items and commands
Items: `feedtrough`, `watertrough`, `chickencoop` (usable, place a prop), `feedbag`, `fullbucket`, `milk`, `egg`, `wool`, `fertilizer`, `porkjoint`, `beefjoint`, `muttonjoint`.

| Command | Who | Purpose |
|---|---|---|
| `/herd` | Ranch Hand and above | Herding menu (key rebindable, `Config.HerdingKey`) |
| `/herdselectstatus`, `/herdclear` | Ranchers | Herd selection |
| `/cleanupranchanimals` | Ranch staff | Respawn local ranch animals |
| `/ranchadmin` | `Config.Admin` permissions | Admin panel |
| `/testproduction`, `/validatemenu` | Only with `Config.Debug` | Debugging |

Targets: ranch NPCs, dealers, markets, animals, troughs and coops through rsg-target.

## 6. Exports
**Server**

### `isPlayerRanchStaff(playerId)`
Returns `true, ranchid`, or `false`.
```lua
local staff, ranchid = exports['rsg-ranch']:isPlayerRanchStaff(source)
```
### `getPlayerRanchId(playerId)`
Returns the ranch id or `nil`.
```lua
local ranchid = exports['rsg-ranch']:getPlayerRanchId(source)
```
### `getRanchAnimalCount(ranchid)`
Returns a number.
```lua
local count = exports['rsg-ranch']:getRanchAnimalCount('macfarlaneranch')
```
### `getRanchAnimals(ranchid)`
Returns a list of `rsg_ranch_animals` rows.
```lua
local animals = exports['rsg-ranch']:getRanchAnimals('macfarlaneranch')
```
### `getAnimalData(animalid)`
Returns one row or `nil`.
```lua
local animal = exports['rsg-ranch']:getAnimalData(animalid)
```
### `addAnimalToRanch(ranchid, model, gender, x, y, z, w)`
Returns the new animal id or `false`. Does not check `Config.MaxRanchAnimals`.
```lua
local id = exports['rsg-ranch']:addAnimalToRanch('macfarlaneranch', 'a_c_cow', 'female', x, y, z, 0.0)
```
### `removeAnimalFromRanch(animalid)`
Returns boolean.
```lua
exports['rsg-ranch']:removeAnimalFromRanch(animalid)
```
### `updateAnimalStats(animalid, stats)`
Returns boolean. `stats` may hold health, hunger, thirst, age.
```lua
exports['rsg-ranch']:updateAnimalStats(animalid, { health = 100 })
```
### `getStaffCount(ranchid)`
Returns number of staff, online or offline, including those on another job. Queries the database, so call it from a thread or event handler.
```lua
local n = exports['rsg-ranch']:getStaffCount('macfarlaneranch')
```
### `getRanchStatistics(ranchid)`
Returns table (total, byType, byGender, pregnant, unhealthy, needsFood, needsWater, producing) or `nil`.
```lua
local stats = exports['rsg-ranch']:getRanchStatistics('macfarlaneranch')
```
### `CreateAnimalId()`
Returns an unused animal id.
```lua
local id = exports['rsg-ranch']:CreateAnimalId()
```

**Client**

### `isLocalPlayerRanchStaff()`
Returns `true, ranchid` or `false`.
```lua
local result = exports['rsg-ranch']:isLocalPlayerRanchStaff()
```
### `getLocalPlayerRanchId()`
Returns ranch id or `nil`.
```lua
local result = exports['rsg-ranch']:getLocalPlayerRanchId()
```
### `getRanchLocation(ranchid)`
Returns ranch config entry or `nil`.
```lua
local result = exports['rsg-ranch']:getRanchLocation(ranchid)
```
### `getAllRanchLocations()`
Returns `Config.RanchLocations`.
```lua
local result = exports['rsg-ranch']:getAllRanchLocations()
```
### `getAllSalePointLocations()`
Returns `Config.SalePointLocations`.
```lua
local result = exports['rsg-ranch']:getAllSalePointLocations()
```
### `getAllBuyPointLocations()`
Returns `Config.BuyPointLocations`.
```lua
local result = exports['rsg-ranch']:getAllBuyPointLocations()
```
### `getNearestRanch()`
Returns `ranch, distance`.
```lua
local result = exports['rsg-ranch']:getNearestRanch()
```
### `canInteractWithAnimal(animalid)`
Returns `allowed, reason` (job check only).
```lua
local result = exports['rsg-ranch']:canInteractWithAnimal(animalid)
```
### `getAnimalProductInfo(model)`
Returns `Config.AnimalProducts[model]`.
```lua
local result = exports['rsg-ranch']:getAnimalProductInfo(model)
```
### `getBreedingConfig(model)`
Returns `Config.BreedingConfig[model]`.
```lua
local result = exports['rsg-ranch']:getBreedingConfig(model)
```
### `getPlayerJobGrade()`
Returns number.
```lua
local result = exports['rsg-ranch']:getPlayerJobGrade()
```
### `hasPermission(name)`
Returns boolean from `Config.StaffManagement.Permissions` for your grade.
```lua
local result = exports['rsg-ranch']:hasPermission(name)
```
### `getNearestWaterSource()`
Returns `object, distance`.
```lua
local result = exports['rsg-ranch']:getNearestWaterSource()
```
### `isNearRanch(maxDistance)`
Returns `near, ranch, distance`.
```lua
local a, b, c = exports['rsg-ranch']:isNearRanch(maxDistance)
```
### `GetAnimalEntityById(animalid)`
Returns the spawned ped or `nil`.
```lua
local result = exports['rsg-ranch']:GetAnimalEntityById(animalid)
```
### `GetAnimalDataCache()`
Returns list of animals this client knows about.
```lua
local result = exports['rsg-ranch']:GetAnimalDataCache()
```
### `GetNearestFeedTrough(coords, ranchid)`
Returns nearest usable feed trough, see `client/modules/feedtrough.lua`.
```lua
local result = exports['rsg-ranch']:GetNearestFeedTrough(coords, ranchid)
```
### `GetNearestWaterTrough(coords, ranchid)`
Returns nearest usable water trough, see `client/modules/watertroughs.lua`.
```lua
local result = exports['rsg-ranch']:GetNearestWaterTrough(coords, ranchid)
```
### `StartPropPlacement(model, opts)`
Returns `true` if placement started (rsg-gizmo). `opts`: maxDistance, onConfirm(coords, heading), onCancel.
```lua
local result = exports['rsg-ranch']:StartPropPlacement(model, opts)
```
### `IsPropPlacementActive()`
Returns boolean.
```lua
local result = exports['rsg-ranch']:IsPropPlacementActive()
```

## 7. Events and callbacks
These are internal. Other resources should not fire them. Server handlers re-check the player and arguments.

### Callbacks
| Name | Side | Arguments | File |
|---|---|---|---|
| `rsg-ranch:server:getSupplyOrders` | server | `source, cb, ranchid` | `server/modules/orders.lua` |
| `rsg-ranch:server:getranchstorages` | server | `source, cb, ranchid` | `server/server.lua` |
| `rsg-ranch:server:getChickenCoopStatus` | server | `source, cb, coopid` | `server/server.lua` |
| `rsg-ranch:server:countanimals` | server | `src, cb, ranchid` | `server/server.lua` |
| `rsg-ranch:server:getAnimalProductionStatus` | server | `src, cb, animalid` | `server/server.lua` |
| `rsg-ranch:server:getAnimalOverview` | server | `src, cb, ranchid` | `server/server.lua` |
| `rsg-ranch:server:getBreedingStatus` | server | `src, cb, animalid` | `server/server.lua` |
| `rsg-ranch:server:getPregnancyProgress` | server | `src, cb, animalid` | `server/server.lua` |
| `rsg-ranch:server:getAvailableAnimalsForBreeding` | server | `src, cb, ranchid, animalid` | `server/server.lua` |
| `rsg-ranch:server:getNearbyAnimalsForSale` | server | `src, cb, ranchid` | `server/server.lua` |
| `rsg-ranch:server:getranchowner` | server | `source, cb, ranchid` | `server/server.lua` |
| `rsg-ranch:server:getRanchSellQuote` | server | `source, cb, ranchid` | `server/server.lua` |
| `rsg-ranch:server:getStaffList` | server | `source, cb, ranchid` | `server/server.lua` |
| `rsg-ranch:server:getNearbyPlayers` | server | `src, cb` | `server/server.lua` |
| `rsg-ranch:server:getRanchMarket` | server | `src, cb, ranchid` | `server/server.lua` |
| `rsg-ranch:client:requestConsent` | client | `cb, header, content, timeout` | `client/modules/ranchui.lua` |
| `rsg-ranch:server:getRanchSettings` | server | none | `server/modules/admin.lua` |
| `rsg-ranch:admin:getOverview` | server | `src` | `server/modules/admin.lua` |
| `rsg-ranch:admin:getRanch` | server | `src, ranchid` | `server/modules/admin.lua` |
| `rsg-ranch:admin:createRanch` | server | `src, data` | `server/modules/admin.lua` |
| `rsg-ranch:admin:action` | server | `src, ranchid, kind, data` | `server/modules/admin.lua` |
| `rsg-ranch:admin:searchPlayers` | server | `src, query` | `server/modules/admin.lua` |

### Net events
| Name | Side | Arguments | File |
|---|---|---|---|
| `rsg-ranch:client:applyRanchSettings` | client | `settings` | `client/client.lua` |
| `rsg-ranch:client:openranch` | client | `ranchid, jobaccess` | `client/client.lua` |
| `rsg-ranch:client:openAdmin` | client | none | `client/modules/admin.lua` |
| `rsg-ranch:client:forceRespawnAnimal` | client | `animalId` | `client/modules/animals.lua` |
| `RSGCore:Client:OnPlayerLoaded` | client | none | `client/modules/animals.lua` |
| `rsg-ranch:client:spawnAnimals` | client | `animalData, isFullList` | `client/modules/animals.lua` |
| `rsg-ranch:client:spawnAnimalGranted` | client | `animalId, animalData, networkId, isCreator` | `client/modules/animals.lua` |
| `rsg-ranch:client:spawnAnimalDenied` | client | `animalId, reason` | `client/modules/animals.lua` |
| `rsg-ranch:client:removeAnimal` | client | `animalid` | `client/modules/animals.lua` |
| `rsg-ranch:client:refreshSingleAnimal` | client | `animalid, updatedData` | `client/modules/animals.lua` |
| `rsg-ranch:client:refreshAnimalsBatch` | client | `updates` | `client/modules/animals.lua` |
| `rsg-ranch:client:setAnimalTransporting` | client | `animalIds, transporting` | `client/modules/animals.lua` |
| `rsg-ranch:client:animalmenu` | client | `animal, data` | `client/modules/animals.lua` |
| `rsg-ranch:client:actionsmenu` | client | `data` | `client/modules/animals.lua` |
| `rsg-ranch:client:animalsendfeed` | client | `data` | `client/modules/animals.lua` |
| `rsg-ranch:client:animalsendwater` | client | `data` | `client/modules/animals.lua` |
| `rsg-ranch:client:animalfollow` | client | `data` | `client/modules/animals.lua` |
| `rsg-ranch:client:checkProducts` | client | `data` | `client/modules/animals.lua` |
| `rsg-ranch:client:collectProduct` | client | `data` | `client/modules/animals.lua` |
| `rsg-ranch:client:findBreedingPartner` | client | `data` | `client/modules/animals.lua` |
| `rsg-ranch:client:confirmBreeding` | client | `data` | `client/modules/animals.lua` |
| `rsg-ranch:client:startChickenCoopPlacement` | client | none | `client/modules/chickencoop.lua` |
| `RSGCore:Client:OnPlayerLoaded` | client | none | `client/modules/chickencoop.lua` |
| `rsg-ranch:client:spawnChickenCoops` | client | `coopList` | `client/modules/chickencoop.lua` |
| `rsg-ranch:client:spawnChickenCoop` | client | `data` | `client/modules/chickencoop.lua` |
| `rsg-ranch:client:removeChickenCoop` | client | `coopid` | `client/modules/chickencoop.lua` |
| `rsg-ranch:client:updateChickenCoop` | client | `coopid, chickens` | `client/modules/chickencoop.lua` |
| `rsg-ranch:client:startFeedTroughPlacement` | client | none | `client/modules/feedtrough.lua` |
| `rsg-ranch:client:startFeedTroughMove` | client | `feedtroughid` | `client/modules/feedtrough.lua` |
| `rsg-ranch:client:moveFeedTrough` | client | `feedtroughid, pos_x, pos_y, pos_z, pos_w` | `client/modules/feedtrough.lua` |
| `RSGCore:Client:OnPlayerLoaded` | client | none | `client/modules/feedtrough.lua` |
| `rsg-ranch:client:spawnFeedTroughs` | client | `feedtroughList` | `client/modules/feedtrough.lua` |
| `rsg-ranch:client:spawnFeedTrough` | client | `data` | `client/modules/feedtrough.lua` |
| `rsg-ranch:client:removeFeedTrough` | client | `feedtroughid` | `client/modules/feedtrough.lua` |
| `rsg-ranch:client:updateFeedTroughUses` | client | `feedtroughid, uses` | `client/modules/feedtrough.lua` |
| `rsg-ranch:client:openHerdingMenu` | client | none | `client/modules/herding.lua` |
| `rsg-ranch:client:showTypeMenu` | client | none | `client/modules/herding.lua` |
| `rsg-ranch:client:showIndividualSelectionMenu` | client | none | `client/modules/herding.lua` |
| `rsg-ranch:client:toggleAnimalSelection` | client | `data` | `client/modules/herding.lua` |
| `rsg-ranch:client:clearAnimalSelection` | client | none | `client/modules/herding.lua` |
| `rsg-ranch:client:startSelectedHerding` | client | none | `client/modules/herding.lua` |
| `rsg-ranch:client:startDistanceHerding` | client | none | `client/modules/herding.lua` |
| `rsg-ranch:client:startTypeHerding` | client | `data` | `client/modules/herding.lua` |
| `rsg-ranch:client:stopHerding` | client | none | `client/modules/herding.lua` |
| `rsg-ranch:client:openmanagermenu` | client | `ranchid` | `client/modules/ranchui.lua` |
| `rsg-ranch:client:openranchhandmenu` | client | `ranchid` | `client/modules/ranchui.lua` |
| `rsg-ranch:client:opentraineemenu` | client | `ranchid` | `client/modules/ranchui.lua` |
| `rsg-ranch:client:openpurchasemenu` | client | `ranchid` | `client/modules/ranchui.lua` |
| `rsg-ranch:client:openSaleMenu` | client | `salePointData` | `client/modules/salepoint.lua` |
| `rsg-ranch:client:startWaterTroughPlacement` | client | none | `client/modules/watertroughs.lua` |
| `rsg-ranch:client:startWaterTroughMove` | client | `watertroughid` | `client/modules/watertroughs.lua` |
| `rsg-ranch:client:moveWaterTrough` | client | `watertroughid, pos_x, pos_y, pos_z, pos_w` | `client/modules/watertroughs.lua` |
| `RSGCore:Client:OnPlayerLoaded` | client | none | `client/modules/watertroughs.lua` |
| `rsg-ranch:client:spawnWaterTroughs` | client | `watertroughList` | `client/modules/watertroughs.lua` |
| `rsg-ranch:client:spawnWaterTrough` | client | `data` | `client/modules/watertroughs.lua` |
| `rsg-ranch:client:removeWaterTrough` | client | `watertroughid` | `client/modules/watertroughs.lua` |
| `rsg-ranch:client:updateWaterTroughUses` | client | `watertroughid, uses` | `client/modules/watertroughs.lua` |
| `rsg-ranch:server:placeSupplyOrder` | server | `itemName, amount` | `server/modules/orders.lua` |
| `rsg-ranch:server:collectSupplyOrder` | server | `orderid` | `server/modules/orders.lua` |
| `rsg-ranch:server:openranchstorage` | server | `data` | `server/server.lua` |
| `rsg-ranch:server:purchaseranchstorage` | server | `data` | `server/server.lua` |
| `rsg-ranch:server:renameranchstorage` | server | `data` | `server/server.lua` |
| `rsg-ranch:server:setstorageaccess` | server | `data` | `server/server.lua` |
| `rsg-ranch:server:placeFeedTrough` | server | `pos_x, pos_y, pos_z, pos_w` | `server/server.lua` |
| `rsg-ranch:server:refreshFeedTroughs` | server | none | `server/server.lua` |
| `rsg-ranch:server:refillFeedTrough` | server | `feedtroughid` | `server/server.lua` |
| `rsg-ranch:server:requestMoveFeedTrough` | server | `feedtroughid` | `server/server.lua` |
| `rsg-ranch:server:confirmMoveFeedTrough` | server | `feedtroughid, pos_x, pos_y, pos_z, pos_w` | `server/server.lua` |
| `rsg-ranch:server:deleteFeedTrough` | server | `feedtroughid` | `server/server.lua` |
| `rsg-ranch:server:placeWaterTrough` | server | `pos_x, pos_y, pos_z, pos_w` | `server/server.lua` |
| `rsg-ranch:server:refreshWaterTroughs` | server | none | `server/server.lua` |
| `rsg-ranch:server:refillWaterTrough` | server | `watertroughid` | `server/server.lua` |
| `rsg-ranch:server:requestMoveWaterTrough` | server | `watertroughid` | `server/server.lua` |
| `rsg-ranch:server:confirmMoveWaterTrough` | server | `watertroughid, pos_x, pos_y, pos_z, pos_w` | `server/server.lua` |
| `rsg-ranch:server:deleteWaterTrough` | server | `watertroughid` | `server/server.lua` |
| `rsg-ranch:server:placeChickenCoop` | server | `pos_x, pos_y, pos_z, pos_w` | `server/server.lua` |
| `rsg-ranch:server:refreshChickenCoops` | server | none | `server/server.lua` |
| `rsg-ranch:server:buyChicken` | server | `coopid` | `server/server.lua` |
| `rsg-ranch:server:collectEggs` | server | `coopid` | `server/server.lua` |
| `rsg-ranch:server:deleteChickenCoop` | server | `coopid` | `server/server.lua` |
| `rsg-ranch:server:feedChickenCoop` | server | `coopid` | `server/server.lua` |
| `rsg-ranch:server:requestAnimalSpawn` | server | `animalId, animalData` | `server/server.lua` |
| `rsg-ranch:server:registerAnimalNetworkId` | server | `animalId, networkId` | `server/server.lua` |
| `rsg-ranch:server:refreshAnimals` | server | none | `server/server.lua` |
| `rsg-ranch:server:saveAnimalPosition` | server | `animalid, pos_x, pos_y, pos_z, pos_w` | `server/server.lua` |
| `rsg-ranch:server:respawnAnimal` | server | `animalId` | `server/server.lua` |
| `rsg-ranch:server:reportDespawn` | server | `animalId` | `server/server.lua` |
| `rsg-ranch:server:collectProduct` | server | `animalid` | `server/server.lua` |
| `rsg-ranch:server:sendAnimalToFeed` | server | `animalid, feedtroughid` | `server/server.lua` |
| `rsg-ranch:server:sendAnimalToWater` | server | `animalid, watertroughid` | `server/server.lua` |
| `rsg-ranch:server:sellAnimal` | server | `animalid` | `server/server.lua` |
| `rsg-ranch:server:sellAllAnimals` | server | `animalIds` | `server/server.lua` |
| `rsg-ranch:server:buyAnimal` | server | `purchaseData` | `server/server.lua` |
| `rsg-ranch:server:purchaseRanch` | server | `ranchid` | `server/server.lua` |
| `rsg-ranch:server:transferRanchOwnership` | server | `ranchid, targetId` | `server/server.lua` |
| `rsg-ranch:server:sellRanch` | server | `ranchid` | `server/server.lua` |
| `rsg-ranch:server:startBreeding` | server | `animal1id, animal2id` | `server/server.lua` |
| `rsg-ranch:server:hireEmployee` | server | `ranchid, targetId, grade` | `server/server.lua` |
| `rsg-ranch:server:fireEmployee` | server | `ranchid, targetCitizenid` | `server/server.lua` |
| `rsg-ranch:server:promoteEmployee` | server | `ranchid, targetCitizenid` | `server/server.lua` |
| `rsg-ranch:server:demoteEmployee` | server | `ranchid, targetCitizenid` | `server/server.lua` |
| `rsg-ranch:server:sellAtRanch` | server | `animalid` | `server/server.lua` |
| `rsg-ranch:server:slaughterAtRanch` | server | `animalid` | `server/server.lua` |

### NUI callbacks
| Name | Side | Arguments | File |
|---|---|---|---|
| `menu:select` | client | `data, cb` | `client/menu.lua` |
| `menu:back` | client | `_, cb` | `client/menu.lua` |
| `menu:close` | client | `_, cb` | `client/menu.lua` |
| `alert:result` | client | `data, cb` | `client/menu.lua` |
| `admin:close` | client | `_, cb` | `client/modules/admin.lua` |
| `admin:overview` | client | `_, cb` | `client/modules/admin.lua` |
| `admin:getRanch` | client | `data, cb` | `client/modules/admin.lua` |
| `admin:action` | client | `data, cb` | `client/modules/admin.lua` |
| `admin:createRanch` | client | `data, cb` | `client/modules/admin.lua` |
| `admin:searchPlayers` | client | `data, cb` | `client/modules/admin.lua` |
| `admin:teleport` | client | `data, cb` | `client/modules/admin.lua` |
| `close` | client | `_, cb` | `client/modules/ranchui.lua` |
| `refresh` | client | `_, cb` | `client/modules/ranchui.lua` |
| `action` | client | `data, cb` | `client/modules/ranchui.lua` |
| `openStorage` | client | `data, cb` | `client/modules/ranchui.lua` |
| `openHerding` | client | `_, cb` | `client/modules/ranchui.lua` |
| `transferRanch` | client | `data, cb` | `client/modules/ranchui.lua` |
| `sellRanch` | client | `_, cb` | `client/modules/ranchui.lua` |
| `purchaseRanch` | client | `data, cb` | `client/modules/ranchui.lua` |
| `getNearbyPlayers` | client | `_, cb` | `client/modules/ranchui.lua` |

`rsg-ranch:server:getranchowner` returns `nil` (unowned), the citizen ID (you are the owner) or `true` (owned by someone else).

## 8. Data and database
| Table | Columns |
|---|---|
| `rsg_ranch_animals` | id, ranchid, animalid, model, pos_x, pos_y, pos_z, pos_w, age, health, thirst, hunger, born, scale, last_production, product_ready, gender, pregnant, gestation_end_time, breeding_ready_time, breeding_attempts, mother_id |
| `rsg_ranch_feedtroughs` | id, feedtroughid, ranchid, pos_x, pos_y, pos_z, pos_w, uses, placed_by, created_at |
| `rsg_ranch_storages` | id, storageid, ranchid, size, label, maxweight, slots, min_grade, purchased_by, created_at |
| `rsg_ranch_owners` | ranchid, citizenid, purchased_at, price_paid |
| `rsg_ranch_watertroughs` | id, watertroughid, ranchid, pos_x, pos_y, pos_z, pos_w, uses, placed_by, created_at |
| `rsg_ranch_orders` | id, orderid, ranchid, citizenid, item, amount, price, ordered_at, ready_at |
| `rsg_ranch_chickencoops` | id, coopid, ranchid, pos_x, pos_y, pos_z, pos_w, chickens, eggs_stored, feed_level, last_feed_update, last_production, placed_by, created_at |
| `rsg_ranch_settings` | ranchid, name, blipname, price, showblip, updated_by, updated_at |
| `rsg_ranch_custom` | ranchid, name, price, npcmodel, npc_x, npc_y, npc_z, npc_w, spawn_x, spawn_y, spawn_z, spawn_w, blipsprite, blipscale, created_by, created_at |

rsg-core's `player_jobs` and `players` tables are read for staff. Tables are only created, never dropped. `price_paid` is added to existing installs on start when `Config.AutoDatabase` is on; manual installs run the `ALTER TABLE` line in `installation/rsg-ranch.sql`.

`price_paid` is set when a ranch is bought and kept on transfer. It is `NULL` for ranches bought before 3.8.0 or assigned by an admin, and a sale then refunds from the current price.

A removed trough that was part used is returned with item info `{ uses = n }`; items without it place full.

## 9. Security
Prices, items and rewards come from server config. Handlers check the player's job, grade permission (`Config.StaffManagement.Permissions`) and distance where they act on something. Purchases are locked per player and per ranch. Placement is validated with rsg-gizmo. Refill, feed, remove, chicken and egg events run one at a time per ranch.

Animal position saves use the server's own entity position when it has one, and are refused if the animal would have moved faster than 15 m/s (plus 5 m) since the last accepted save; without a server entity one save moves at most 25 m. A network ID is only accepted from the granted creator, for a ped of the right model within 50 m of the stored position, not already used by another animal. Other resources using the server exports must do their own permission checks.

## 10. Integration examples
```lua
-- server: give a ranch a cow after your own checks
local RSGCore = exports['rsg-core']:GetCoreObject()
RSGCore.Commands.Add('givecow', 'Add a cow to a ranch', {{ name = 'ranchid', help = 'Ranch ID' }}, true, function(source, args)
    local coords = GetEntityCoords(GetPlayerPed(source))
    local id = exports['rsg-ranch']:addAnimalToRanch(args[1], 'a_c_cow', 'female', coords.x, coords.y, coords.z, 0.0)
    RSGCore.Functions.Notify(source, { description = id and ('Cow ' .. id) or 'Failed', type = id and 'success' or 'error' })
end, 'admin')
```

### rsg-economy
`RanchEcon.Quote(src, price)` calls `exports['rsg-economy']:Quote(src, { region = GetRegionAt(player coords), mode = 'sell', base = price, qty = 1, market = false })` and returns the new price plus the quote; `RanchEcon.Record(src, quote)` runs after `AddMoney`. Used in the three sale paths (`sellAnimal`, bulk herd sale, `sellAtRanch`). Region is derived server-side from the player's position. Config: `Config.Economy.Enabled`.

### rsg-skills
`Config.Skills = { Enabled, Skill, SellXP, SellBonus }`. The global table `RanchSkills` (top of `server/server.lua`, a table because the file is close to Lua's local-variable limit) has `Active()`, `Price(src, price)` and `SoldXP(src, count)`. `Price` multiplies the server-computed price by `1 + GetPerk(src, 'ranching', 'sell_bonus') / 100`, rounded to the cent, before the money is paid and shown. `SoldXP` calls `AddXP(src, 'ranching', SellXP * count, 'ranch animal sale')`. The `extra_yield` perk is not applied by this script. Skipped when rsg-skills is not started.

## 11. Localisation
`en`, `de`, `el`, `es`, `fr`, `ja`, `nl`, `pl`, `pt-br`, `ro`, `ru`, `zh-cn`, `zh-tw`. Set with `setr rsg:locale de`. The NUI uses the same files.

## 12. Server owner how-tos
- **Add a ranch:** `/ranchadmin` then **+ New Ranch**, or add to `Config.RanchLocations` with a matching job.
- **Let trainees move or remove props:** set `canManageProps = true` for grade 0 in `Config.StaffManagement.Permissions`.
- **Turn off push-to-talk passthrough:** `Config.AllowPushToTalkWhileOpen = false`.

## 13. Troubleshooting
| Problem | Cause / fix |
|---|---|
| Resource will not start | A dependency is missing; since 3.8.0 this includes rsg-gizmo |
| `rsg-ranch:server:getPumps` timeout | Left over from a version before 3.4.0; replace the whole resource folder |
| "No animals" when herding | Animals must be spawned, belong to your ranch and be within range |
| Trainee cannot move a trough | Needs `canManageProps` (placing does not) |

## 14. Known limitations
- The client that controls a networked animal can still move it. Saves are only speed limited, not proof that the animal walked there.
- Ranches bought before 3.8.0 have no recorded price and refund from the current one.
- Selling or resetting a ranch deletes its troughs and coops without returning items or chickens.
- The `addAnimalToRanch` export does not check `Config.MaxRanchAnimals`.
- Animals spawned before 3.8.0 are not tagged, so `/cleanupranchanimals` ignores them. Stopping the old resource normally removes them.

## License
GPL-3.0-or-later. See [LICENSE](LICENSE).

Support: https://rexshack.tebex.store
