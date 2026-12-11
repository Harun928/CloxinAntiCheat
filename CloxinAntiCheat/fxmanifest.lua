fx_version "cerulean"
game "gta5"

author "Harun928"
description "CloxinAntiCheat - server-side anti-cheat scoring and checks for FiveM (no GUI)."
version "10.0.0"

lua54 "yes"

shared_scripts {
    "shared/presets.lua",
    "shared/config.lua",
    "shared/checks.lua",
}

client_scripts {
    "client/main.lua",
}

server_scripts {
    "server/secrets.lua",
    "server/main.lua",
}

-- bans.json is intentionally NOT listed in files: it is server-only ban
-- storage and must never be streamed to clients. LoadResourceFile on the
-- server still reads it from the resource folder on disk.
