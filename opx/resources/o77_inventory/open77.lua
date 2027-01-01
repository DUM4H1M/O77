resource "o77_inventory"
version "1.0.0"
open77_version ">=0.0.1"
auto_start true

-- The inventory screen (categories, item options, drag out to drop) and the items lying on the ground.
-- The contents, weights and weapons stay in opx_inventory: this only shows them and asks it to act.
-- The ground items are drawn by open77_props, which must be in the load list.
dependencies {
    "opx_core",
    "opx_inventory",
}

shared_script "config.lua"
server_script "server/main.lua"
client_script "client/main.lua"

files {
    "ui/inventory.rml",
    "ui/inventory.rcss",
}

permissions {
    "network.events",    -- both: item actions and their answers
    "local.events",      -- client: open77:pauseKey (Escape closes the screen)
    "input.actions",     -- client: RegisterKeyMapping / keyFor (pick up)
    "world.effects",     -- client: menu sounds
    "world.props",       -- server: the objects on the ground
    "players.life.read", -- server: nobody picks things up while down
}
