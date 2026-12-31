# rp_identity

The citizen registry of the roleplay pack, **changed for O77**: a character's name is the player's
Open//77 login name, and there is no registration form. The original resource asked for a name, a birth
date, a sex and an origin in game.

- A new player gets a citizen record on arrival. Its number is printed on the ID card and is also their
  phone number (`rp_phone`).
- If a player's login name changes, the record follows at their next connection.
- Records made with the old form keep their number and take the login name.
- Table `rp_identity_citizens`. The columns `birth`, `sex` and `origin` stay empty for new records.
  Without a database there are no records, and so no phone numbers.

| Command | Does |
|---|---|
| `/carte` | shows your ID card |
| `/montrercarte <playerId>` | shows your card to a player within 5 m; ALT+click > **Show ID** does the same |

The original staff command `/civil`, which edited the form's fields, is gone with them.

```lua
exports.rp_identity:fullName(playerId)     -- the name, or "Unknown citizen"
exports.rp_identity:isRegistered(playerId) -- true once the record is loaded
exports.rp_identity:get(playerId)          -- { id, firstName, lastName = "" } or nil
AddEventHandler("rp_identity:changed", function(playerId) end)   -- new record, or a new name
```
