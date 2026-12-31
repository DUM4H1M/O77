# o77_spawn

Puts players at Kabuki Market when they join, takes new players through character creation, and respawns
players four seconds after a death.

The roleplay pack leaves spawning to a game mode. The stock one (`freeroam`) also gives every player
free vehicles, weapons and teleports, which would bypass the economy, so this server uses this small
resource instead. **Do not load `freeroam` next to it**: both would move the same player.

- Returning players keep the position `open77_playerstate` saved for them.
- After a death, `rp_trauma` takes over and holds the player down where they fell.
- The spawn point and delays are in `server/config.lua`.

## Character creation

| Stage | What happens | Ends when |
|---|---|---|
| `looks` | `open77_creator` opens about five seconds after the player stands still | the look is in the database. "Later" does not end it: the creator opens again at the next connection, or with `/creator` |
| `clothes` | `open77_wardrobe_ui` opens | the player closes the wardrobe, or it never opened |
| `ready` | nothing: the character is complete | |

**The role choice goes here**, on the server:

```lua
AddEventHandler("o77_spawn:characterReady", function(playerId, isNew)
    -- Looks and clothes are done. Fires once per connection.
    -- isNew is true only right after creation, false for a returning character.
end)

exports.o77_spawn:characterStage(playerId)   -- "looks", "clothes", "ready", or nil while joining
```

Handle `isNew == false` too: a player can disconnect before choosing.

## A creator that ignores clicks

`open77_creator` freezes the player and asks for the mouse once, without checking the answer. The game
refuses the mouse while another page holds it, and the player is then stuck. `client/creator.lua` checks
who holds the mouse while the creator is open. If the creator has not got it after three seconds, it
is closed and opened again once the mouse is free, three times at most. The server log names the holder.
