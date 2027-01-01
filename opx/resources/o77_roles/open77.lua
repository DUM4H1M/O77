resource "o77_roles"
version "1.0.0"
open77_version ">=0.0.1"
auto_start true

-- The seven player roles: the character form (name, date of birth, role), the role saved on the
-- character, its starting items, and the moderator reset. Texts and items live in config.lua.
dependencies {
    "opx_core",
    "opx_inventory",
}

shared_script "config.lua"
server_script "server/main.lua"
client_script "client/main.lua"

files {
    "init.lua",
    "ui/form.rml",
    "ui/form.rcss",
    "ui/roles/*.png",
}

permissions {
    "network.events", -- the role choice and its answer
    "local.events",   -- open77:pauseKey (Escape closes the form)
    "world.effects",  -- menu sounds
}
