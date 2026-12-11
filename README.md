# CloxinAntiCheat

> **Authorship:** Created by **Harun928** with an AI coding agent
> (OpenCode / Muse Ember) ? design, code, tests and docs were produced
> agent-side on a VPS at the maintainer's direction, reviewed and published
> by the maintainer. See the human/AI split below.

Server-side anti-cheat for FiveM: no GUI, no client executable ? a resource
you drop into `resources/`, tune, and let score violations server-side.

## Install (resource folder)

1. Download the release zip (or clone this repo).
2. Copy the **`CloxinAntiCheat/` folder** into your server's `resources/`
   directory. The result must look like:

   ```text
   resources/CloxinAntiCheat/fxmanifest.lua
   resources/CloxinAntiCheat/server/main.lua
   resources/CloxinAntiCheat/client/main.lua
   resources/CloxinAntiCheat/shared/config.lua
   resources/CloxinAntiCheat/shared/checks.lua
   resources/CloxinAntiCheat/bans.json
   ```

3. In `server.cfg`:

   ```cfg
   ensure CloxinAntiCheat
   set sv_entityLockdown relaxed   # recommended: clients may not spawn entities freely; only if your scripts spawn server-side
   add_ace group.admin cloxinanticheat.admin allow
   add_principal identifier.license:YOUR_LICENSE_HERE group.admin
   ```

4. Edit `shared/config.lua` for your server (thresholds below), restart the
   resource (`ensure CloxinAntiCheat` again or restart the server), and
   watch the server console for `[CloxinAntiCheat] loaded: ...`.

## What it checks (server-side, authoritative)

Every `sampleIntervalMs` (default 2000) each online player's ped is sampled
on the server and scored:

| Check | Signal | Points |
|---|---|---:|
| `invalid_health` | health above maxHealth or below 0 | 10 |
| `invalid_armour` | armour above maxArmour or below 0 | 10 |
| `sudden_heal` | health jump faster than maxHealPerSecond + tolerance | 5 |
| `heartbeat_mismatch` | client heartbeat position/health disagrees with server-sampled state beyond tolerance | 10 |
| `teleport` | implied speed above teleportSpeed (400 m/s default) | 10 |
| `speed` | implied speed above on-foot/vehicle caps | 5 |
| `banned_weapon` | equipped weapon (server-synced current weapon) in `bannedWeapons` | 15 |
| `suspicious_resource` | client-reported resource name matches a configured substring | 15 |
| `entity_spam` | entity creations over the window or per-type limit (opt-in, see below) | 10 |
| `blocked_entity` | creation of a model listed in `blockedEntityModels` (creation canceled) | 10 |
| `explosion_abuse` | blocked explosion type or damageScale over the limit (event canceled) | 10 |
| `explosion_spam` | explosion events over `maxExplosionsPerSecond` in a fixed 1s window (event canceled) | 10 |
| `fall_bypass` | large vertical drop between samples with no health/armour loss | 10 |
| `blacklisted_ped` | ped model in `blacklistedPedModels` | 10 |
| `banned_weapon` (damage) | damage dealt with a banned weapon (`weaponDamageEvent` canceled) | 15 |
| `damage_anomaly` | `weaponDamage` over the global or per-weapon cap (`maxWeaponDamageByWeapon`) when the client sends `overrideDefaultDamage` (event canceled) | 10 |
| `give_weapon` | client-originated `giveWeaponEvent` while `blockClientGiveWeapon` is on (canceled) | 10 |
| `aimbot_suspect` | headshot ratio/count over the window crosses configured suspicion thresholds (opt-in heuristic) | 5 |
| `snap_suspect` | repeated extreme heading snaps between consecutive damage events (opt-in heuristic) | 5 |
| `vehicle_godmode_suspect` | many damage events targeted at the player's vehicle while its health never drops (opt-in) | 10 |
| `rapid_fire` | damage events over `maxDamageEventsPerSecond` in a fixed 1s window (event canceled) | 10 |
| `impossible_distance` | claimed damage from beyond `maxDamageDistance` (per-weapon caps override the global) or across routing buckets (attacker and victim positions read server-side at event time, event canceled) | 10 |
| `dead_attacker` | damage claimed while the attacker's ped health is 0 (event canceled) | 10 |
| `godmode_suspect` | many damage events targeted at a player while their health+armour never drops between samples (opt-in) | 10 |
| `noclip_suspect` | sustained upward vertical speed on foot over consecutive samples | 10 |
| `invincible_flag` | server-side player invincible flag set (opt-in; spawn protection also sets this) | 15 |

Scoring, not instant punishment: the same violation type scores at most
once per `violationCooldownMs`, scores accumulate, and at `kickThreshold`
(default 30) the player is dropped; at `banThreshold` (default 60) they are
auto-banned **only if** `enableAutoBan = true`. Bans persist in `bans.json`
and are enforced at `playerConnecting` by identifier (license etc.).

## Admin commands (ACE `cloxinanticheat.admin`, console always allowed)

| Command | Effect |
|---|---|
| `cloxinstatus` | tracked players, scored players, ban count |
| `cloxinscan` | run one sampling pass over all players now |
| `cloxinreport [limit]` | print the most recent scored violations (default 10) |
| `cloxinexportlogs` | write recent violations to `violations.json` in the resource folder |
| `cloxinreload` | re-read `shared/config.lua`, re-apply the profile and rebuild derived check sets without restarting the resource |
| `cloxinban <playerId> [reason...]` | ban + drop, persisted |
| `cloxinunban <identifier>` | remove bans containing that identifier |

## Exports for your own resources

```lua
local score = exports.CloxinAntiCheat:GetViolationScore(playerId)
local recent = exports.CloxinAntiCheat:GetRecentViolations(5)

-- after your own legitimate teleport of a player:
exports.CloxinAntiCheat:MarkTrustedTeleport(playerId)

local near = exports.CloxinAntiCheat:IsWithinDistanceOfPed(playerId, coords, 3.0)
```

### Tuning presets (`profile` in config)

Set `CloxinConfig.profile` to pick a starting point, then override any
single value below it in `shared/config.lua`:

| Preset | Sample | Heal/s | Foot cap | Vehicle cap | Teleport | Kick | Ban |
|---|---:|---:|---:|---:|---:|---:|---:|
| `relaxed` | 3000 ms | 100 | 35 m/s | 120 m/s | 600 m/s | 50 | 999 |
| `standard` | 2000 ms | 50 | 25 m/s | 95 m/s | 400 m/s | 30 | 60 |
| `strict` | 1000 ms | 25 | 18 m/s | 75 m/s | 250 m/s | 20 | 40 |

Presets are applied at resource start over the config values and never
change `enableAutoBan`. An unknown profile name logs a warning and keeps
the raw config values. Start `relaxed` on a busy framework-heavy server,
`standard` as the default, and treat `strict` as staging-only until you
have watched its FLAG lines for a while.

### Score decay, exemptions and Discord alerts

- Scores decay over clean time (`scoreDecayPerMinute`, default 1) instead of
  haunting a player forever after one borderline sample.
- Put trusted staff identifiers in `exemptIdentifiers` in
  `server/secrets.lua` (server-only file, never streamed to clients) to
  exempt them from scoring entirely.
- Set `discordWebhookUrl` in the same server-only file to get an embed per
  scored violation. Leave it empty to disable. Never move these secrets
  into `shared/config.lua`, which is sent to clients.

### Session integrity

With the defaults on, violation scores persist by license identifier in
`scores.json` (server-only, like `bans.json`) and are restored on
reconnect, so disconnecting does not reset a player's record. A second
simultaneous session for the same license is rejected at connecting.
Disable with `persistScores = false` / `enableDuplicateSessionCheck = false`
in `shared/config.lua` if your setup handles sessions differently.

### Weapon ownership hook (framework integration)

Set `weaponOwnershipExport` in `shared/config.lua` to the name of a
server resource exposing this export:

```lua
exports("IsWeaponOwned", function(playerId, weaponHash)
    -- return true (owned), false (definitely not owned), or nil (unknown)
end)
```

When the checker resource is started, sampled equipped weapons that the
checker explicitly reports as not-owned are scored (`unowned_weapon`).
Unknown/nil answers and a missing checker resource never score, so this
stays safe with ESX/QBCore/ox_inventory-style inventories behind your
own bridge resource. Config values are validated at startup (invalid
thresholds print `CONFIG WARN` lines), and the sampling interval widens
automatically on busy servers (x2 above 25 players, x3 above 50).

## Tuning / false positives (read this)

- Framework teleports, revive/heal items, admin teleports and modded
  vehicle handling can trip the movement/heal heuristics. Start with the
  defaults on a staging server, raise `max*Speed`/`healTolerance` for your
  framework, and use `cloxinstatus` + console FLAG lines to tune.
- `bannedWeapons` ships **empty** on purpose ? only list weapons your
  server never legitimately grants.
- Entity-flood protection (`enableEntitySpam`) is **off by default**: it
  attributes creations via the event source and can false-positive on
  busy scripts. Enable it only after staging, with a window limit your
  heaviest legitimate spawner stays under.
- The aimbot and heading-snap heuristics are **off by default** and statistical only: it
  needs many headshot kills inside one window at a high ratio before it
  scores, and skilled players can cross loose thresholds. Treat it as a
  review flag (console/Discord), never as proof on its own.
- Godmode suspicion is **off by default** and opt-in: it counts
  damage events whose victim resolves (server-side, via network id and
  owner) to a player ped, then checks at the next sample whether that
  player's health+armour actually dropped. Spawn protection, healing and
  other resources canceling damage can imitate it, so review before
  trusting thresholds.
- The invincible-flag check is **off by default**: spawn protection,
  tutorials and admin states legitimately set player invincibility.
  The noclip streak uses MarkTrustedTeleport-friendly sampling: have
  elevator/teleport resources call the export so legitimate movement
  does not start a streak.
- The vehicle-godmode check is **off by default** and opt-in: it
  resolves damage-event victims to vehicle entities server-side and
  compares vehicle health between samples. Mission-invincible vehicles
  from other resources can imitate it, so review thresholds first.
- Vehicle-class speed caps are intentionally not implemented:
  `GetVehicleClass` is a client-only native, so the server only has the
  global vehicle cap plus the teleport threshold.
- The client resource report is rate-limited and capped
  (`reportResourcesCooldownMs`, `maxReportedResources`, 128-char names).
- `suspiciousResourcePatterns` ships tight on purpose ? widen only with
  care, client-reported names are the weakest signal here.

## Limitations (honest ones)

- This detects **effects visible to the server** (health, armour, positions,
  selected weapon, reported resources). A client-side cheat that hides its
  effects from the server can evade individual checks; scoring plus bans is
  damage control, not a silver bullet.
- The client resource reporter is bypassable by a tampered client by
  design; it is one scoring signal (15 points), never a sole ban reason.
- Verified here by syntax checks, pure-logic unit tests and a mock-FiveM harness; not yet run against a live FXServer, so test on staging first and watch console FLAG lines while tuning.
- Screenshot evidence is optional and off by default: enable
  `enableScreenshotEvidence`, ensure `screenshot-basic` is started before
  CloxinAntiCheat, and screenshots triggered at/above the kick threshold
  are saved through its server export (path logged in console). Console
  FLAG lines are always written regardless.

## Documentation

- [CHANGELOG.md](CHANGELOG.md) - every release at a glance
- [docs/TUNING.md](docs/TUNING.md) - staging order, false-positive table, rollback
- [examples/server.cfg.example](examples/server.cfg.example) - server.cfg additions

Config schema is **v1** (`schemaVersion` in `shared/config.lua`); startup
validation warns on unsupported schema versions and invalid thresholds.

## Development

Pure check helpers in `shared/checks.lua` are unit-tested outside FiveM:

```bash
apt install lua5.4   # or your platform equivalent
lua5.4 tests/run_tests.lua
lua5.4 tests/mock_fivem_test.lua
# ALL_LUA_TESTS_OK / MOCK_FIVEM_TESTS_OK
```

All Lua files are also syntax-checked with `luac5.4 -p`.

## Authorship

- **Harun928** ? maintainer: direction, servers/accounts, review, publication.
- **OpenCode AI agent (Muse Ember)** ? research, implementation, tests,
  live verification on a VPS, documentation.

This project does not pretend it was written by a human alone.

## License

MIT ? Copyright (c) 2026 Harun928. See LICENSE.
