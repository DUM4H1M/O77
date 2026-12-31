resource "o77_menu"
version "0.1.1"
open77_version "*"
auto_start true

-- open77_uikit draws the menu. rp_hud's server half sends each player their own name, money and job.
dependency "open77_uikit"
dependency "rp_hud"

client_script "client/main.lua"

permissions {
    "network.events", -- receives the rp_hud snapshot, asks for a fresh one
    "input.actions",  -- the rebindable key, Open77.input.isCaptured
    "ui.vanilla.hud", -- Open77.hud.notify
}
