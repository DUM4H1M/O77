# o77_spawn

Puts players at Kabuki Market when they join, and respawns them four seconds after a death.

The roleplay pack leaves spawning to a game mode. The stock one (`freeroam`) also gives every player
free vehicles, weapons and teleports, which would bypass the economy, so this server uses this small
resource instead. **Do not load `freeroam` next to it**: both would move the same player.

- Returning players keep the position `open77_playerstate` saved for them.
- New players fill in the citizen form first. The character creator (`open77_creator`) opens about five
  seconds later, once they stand still.
- After a death, `rp_trauma` takes over and holds the player down where they fell.
- The spawn point and delays are in `server/config.lua`.
