resource "o77_spawn"
version "0.3.1"
open77_version "*"
auto_start true

-- New players build their character with the first and then choose their clothes with the second.
dependency "open77_creator >=1.1.0"
dependency "open77_wardrobe_ui >=0.2.0"

-- "open77:session:gameplayReady" is sent by the platform (open77_appearance).
server_script "server/config.lua"
server_script "server/creator.lua"
server_script "server/main.lua"
client_script "client/creator.lua"

permissions {
    "local.events",         -- client: hears the creator and the wardrobe open and close
    "input.actions",        -- client: Open77.input.isCaptured
    "network.events",       -- RegisterNetEvent, TriggerClientEvent, TriggerServerEvent
    "database.access",      -- which players finished creating their character
    "players.life.read",    -- Open77.players.getLifeState
    "players.life.kill",    -- a placement is a kill -> respawn transaction, as in freeroam
    "players.life.respawn", -- Open77.players.respawn
}
