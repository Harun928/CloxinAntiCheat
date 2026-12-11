# Tuning guide

CloxinAntiCheat ships with conservative defaults, but every server is
different. This page is the order of operations that finds the right
settings without false-positive storms.

## 1. Start staging, not production

Install the resource on a staging server (or a locked-down test slot on
production), keep `enableAutoBan = false`, and run it in log/kick mode:

- Start from the **`relaxed`** preset.
- Watch `cloxinreport` after real sessions (heists, races, jobs, admin
  duty) ? not after five idle minutes.
- Raise thresholds or add exemptions for the exact legitimate systems
  you observe, one change at a time, then re-observe.

## 2. Enable checks one family at a time

Recommended order:

1. Sampling bounds (health/armour), teleport/speed, banned weapons.
2. Damage distance, damage rate, explosion rate.
3. Entity spam (`enableEntitySpam`) ? only after a staging soak, with
   `entityTypeLimits` above your busiest legitimate spawner's burst.
4. Godmode / vehicle godmode / fall bypass heuristics.
5. Statistical heuristics last (aimbot, heading snap, invincible flag):
   log-review them for days before letting scores accumulate to kicks.

## 3. Common false positives and the knob for each

| Flag | Common legit cause | First knob to turn |
|---|---|---|
| `sudden_heal` | medkits, revive resources, hospital scripts | `healTolerance`, then `maxHealPerSecond` |
| `teleport` / `speed` | other resources teleporting players | call `MarkTrustedTeleport` there; raise caps |
| `fall_bypass` | parachute/glider landings, scripted falls | `fallDropThresholdM` |
| `godmode_suspect` | spawn protection, damage-canceling resources | keep opt-in off, or raise `godmodeMinDamageEvents` |
| `invincible_flag` | spawn protection, admin duty, cutscenes | keep opt-in off; exempt staff identifiers |
| `entity_spam` | housing/placement scripts spawning bursts | raise the per-type limit for that entity type |
| `suspicious_resource` | legit resource with a trigger keyword | remove the pattern; never widen blindly |
| `heartbeat_mismatch` | high latency, teleport resources | raise `heartbeatToleranceM` / health tolerance |
| `unowned_weapon` | checker bridge out of sync with inventory | fix the bridge; nil answers never score |

## 4. Rollback

If a check misbehaves in production:

```cfg
stop CloxinAntiCheat
```

Scores/bans already written to `scores.json`/`bans.json` stay on disk and
can be edited or emptied while the resource is stopped. Removing the
resource folder removes the data with it ? back up `bans.json` first if
you care about the list.
