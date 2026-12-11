# Changelog

All notable releases of CloxinAntiCheat. Dates are omitted on purpose:
the git tag for each version is the source of truth.

## 10.0.0

- Config schema v1 (`schemaVersion` in shared/config.lua, startup validation)
- TUNING.md guide and examples/server.cfg.example added
- Consolidation milestone: no new detection logic

## 9.0.0

- Client heartbeat cross-check against server-sampled state

## 8.0.0

- Admin command rate limiting; `cloxinreload` live config reload

## 7.0.0

- Fall-bypass suspicion; violation report/export (`cloxinreport`, `cloxinexportlogs`, `GetRecentViolations`)

## 6.0.0

- Weapon ownership hook export contract; startup config validation; adaptive sampling interval

## 5.0.0

- Scores persist by license across reconnects; duplicate-session rejection

## 4.0.0

- Per-type entity creation limits; blocked entity models

## 3.0.0

- Per-weapon damage distance caps; dead-attacker and cross-routing-bucket damage checks

## 2.4.0

- Explosion rate flood guard

## 2.3.0

- Vehicle godmode suspicion

## 2.2.0

- Heading-snap suspicion heuristic (opt-in)

## 2.1.0

- Noclip vertical streak; invincible-flag check (opt-in)

## 2.0.0

- Godmode suspicion from targeted damage vs health sampling (opt-in)

## 1.9.0

- Impossible damage distance check

## 1.8.0

- Damage-event rate guard; damage caps gated on overrideDefaultDamage

## 1.7.0

- Aimbot headshot heuristic (opt-in)

## 1.6.0

- Per-weapon damage caps; resource-start blocking

## 1.5.0

- Optional screenshot evidence; MarkTrustedTeleport export

## 1.4.0

- weaponDamageEvent and giveWeaponEvent server checks

## 1.3.0

- Entity spam protection; explosion blocking; ped model blacklist; report hardening

## 1.2.0

- Score decay; exempt identifiers; optional Discord webhook (server-only secrets file)

## 1.1.0

- Tuning presets: relaxed / standard / strict

## 1.0.0

- Server sampling and violation scoring core: health/armour bounds, sudden heal,
  teleport/speed, banned weapons, suspicious resources; bans, admin commands, exports
