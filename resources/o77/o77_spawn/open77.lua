resource "o77_spawn"
version "0.2.0"
open77_version "*"
auto_start true

dependency "open77_creator >=1.1.0"   -- new players build their character with it

-- Server only. "open77:session:gameplayReady" is sent by the platform (open77_appearance).
server_script "server/config.lua"
server_script "server/creator.lua"
server_script "server/main.lua"

permissions {
    "network.events",       -- RegisterNetEvent (the client's "I am in the world" signal)
    "players.life.read",    -- Open77.players.getLifeState
    "players.life.kill",    -- a placement is a kill -> respawn transaction, as in freeroam
    "players.life.respawn", -- Open77.players.respawn
}
