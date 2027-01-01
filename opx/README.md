# OPX//77 test server

[OPX//77](https://github.com/opx77-framework/opx_docs) on the official Open//77 server, in its
own folder (`%USERPROFILE%\O77-OPX`) and its own database (`opx77`). The older server is not touched. Only the
corrections listed below are changed.

**Status:** all 49 resources start without errors on server 2.51.0+op77.276 (Linux) with MariaDB. Creating a
character, the roles and the clothes step work in the game. The inventory screen is tested in simulation, not yet
in the game.

## Set up and start (Windows)

1. Run `opx\setup-opx.cmd`. It downloads the server and OPX//77, and asks once for the MariaDB **root** password
   to create the database. It can be run again after a failure.
2. Close the older server: both use the same ports.
3. Run `%USERPROFILE%\O77-OPX\start-opx.cmd` and wait for `[opx_core] database ready`.
4. In the launcher, keep the normal **Open//77 Alpha** source and connect to `127.0.0.1:11828`.

## What it does

- `sources.json` pins the server and the commit of each OPX//77 resource, so everyone gets what was tested. To
  update, change the commits there, test, and run the setup again.
- OPX//77 publishes no licence file, so its code is downloaded from its authors and **not copied into this
  repository**.
- `patches.json` lists the small corrections the setup applies to OPX//77, each with its reason: opening the
  character creator only after the respawn has finished, recovering when it closes early, loading the clothing
  lists, creating characters at Kabuki Market, and the steps described under Roles. If a correction no longer matches, the setup stops and says so.
- One of them, `Config.identifierFallback = true`, is for local testing only. A local server does not verify
  accounts, and without it OPX//77 never shows the character screen. It must be `false` on a public server, where
  characters made in this test will not appear.
- No ArchiveXL or other mod is needed. That applied to `opx_infinity`, the earlier version of OPX//77.

## Roles

Our own resource `resources/o77_roles` replaces the name form of OPX//77 with one that also asks for a role: Solo,
Tech, Media, Netrunner, Medtech, Nomad or Fixer. The order of a creation is: name, date of birth and role, then the
body, then the clothes, then the city with the starting items of the role.

- Texts, colours and starting items are in `resources/o77_roles/config.lua`, pictures in
  `resources/o77_roles/ui/roles/` (300 x 400). Edit them here and run `setup-opx.cmd` again: the copy in
  `O77-OPX` is replaced every time.
- The role is permanent. `/role` shows it, or opens the choice for a character that has none.
- Staff can let a player choose again with `/resetrole <player id|me> [reason]` or from the player's page in the
  staff menu (F10). It needs the right `command.resetrole`. The server log keeps who did it and the old role.
  Money, belongings and looks stay, and the new role brings its own starting items.
- A message names each starting item that arrived, and each that did not and why. `/role` tries the missing ones again.
- The role's own items (toolkit, camera, cyberdeck and so on) have no effect yet.
- Other resources can read the role with `exports.o77_roles:GetRole(playerId)` on the server.

## Inventory

Our own resource `resources/o77_inventory` replaces the menu wheel of the inventory key (I) with a full screen. The
contents, weights and weapons stay in `opx_inventory`, which still checks every action.

- The tabs are All, Weapons, Consumables, Cyberdeck, Cyberware, Wardrobe and Miscellaneous. `config.lua` decides
  where an item goes: by its id, by the start of its id (`cyberware_`, `clothes_` and so on), or by what it is.
- Click an item for its options, double-click a weapon to equip it or put it away, and drag an item out of the panel
  to drop it. **Drop** puts it on the ground. **Destroy** is what OPX//77 called drop: the item is gone.
- Anyone close to an item on the ground can pick it up with E. It disappears after an hour
  (`Config.ground.keepMinutes`) and when the server restarts. The server log keeps who dropped and picked up what.
- The objects on the ground are drawn by `open77_props`, which is in the load list for this.
- If the screen cannot open, the menu wheel of OPX//77 opens instead. The trunk of a vehicle still uses that wheel.
- `python -m unittest tests.test_o77_inventory` plays all of this against the real `opx_inventory` code.
