# Official pack test server

The [official Open//77 roleplay pack](https://github.com/Open2077/open77-resources/tree/main/rp) as its authors
ship it, to explore as a baseline next to the OPX//77 server. It has its own folder
(`%USERPROFILE%\O77-OFFICIAL`) and its own database (`open77_official`). The other servers are not touched, and none
of our roles, inventory or menus are in here.

**Status:** on server 2.51.0+op77.276 (Linux) with MariaDB, every part of the pack starts and all 33 checks of the pack's own
self-test pass. Nobody has joined it with the game yet.

## Set up and start (Windows)

1. Run `official\setup-official.cmd`. It asks once for the MariaDB **root** password to create the database. It can be
   run again after a failure.
2. Close any other O77 server: they all use the same ports.
3. Run `%USERPROFILE%\O77-OFFICIAL\start-official.cmd` and wait for `[rp_economy] coordinator ready (store=sql)`.
   One `database_conflict (SQL 1062)` error before it is normal.
4. In the launcher, keep the normal **Open//77 Alpha** source and connect to `127.0.0.1:11828`.

Build your character first. The citizen registration form opens after the creator closes (`/carte` opens it again).

## What is changed

- `patches.json` holds one fix: the registration form now waits for the character creator. Both open right after
  joining and both need the mouse, which is the likely reason the creator could not be clicked before.
- It runs on the stock Freeroam server, which the pack is written for. That adds `/car`, `/goto`, `/guns` and races. They
  are free, so ignore them when you judge the economy.
- Left out: `rp_drones` (its README says it failed in the game), `rp_medic` and `rp_shop` (replaced by newer parts),
  `rp_salvage` (the alternative to the scrapper job, only one may run) and the pack's developer tools.

## Trying things

Type commands without `/` in the **server window**, where you have every right. `1` is your player number; `players`
lists it. Commands with `/` go in the game chat. **E** uses what is in front of you, **ALT + click** opens the menu of
a player or car.

```
givemoney 1 50000
setjob 1 techie 1
tp 1 -1191 2007 7.9
```

After every `setjob`, type `/service` in the game to go on duty. The number at the end is the rank, 0 to 3 (3 is the
boss). `weather.time.set 23:00` makes it night.

### Jobs you can try alone

| Job | `setjob 1 ...` | Go there | Try |
|---|---|---|---|
| Techie | `techie 1` | `tp 1 -1237 1999 12.1` | Buy parts from Sparks, build at the two benches, sell to Wilson on East Row |
| Netrunner | `netrunner 1` | `tp 1 -1420 989 16.7` | `giveitem 1 chip 3`, take a contract with E, `/netrun` says where the terminal is, breach it |
| Fixer and contracts | `fixer 1` (posting only) | `tp 1 -1233 1983 8` | Anyone can take a contract at Regina's board; `/contract` shows it. A fixer on duty can also post one |
| Nomad | `nomade 1` | `tp 1 1790 2250 180.4` | Buy a Thorton Mackinaw first (below), take a run, load the crates, drive past the checkpoints |
| Fuel: farmhand | `farmhand 1` | `tp 1 -986 2998 16.1` | Harvest corn, load it into your Mackinaw |
| Fuel: refinery | `refinery 1` | `tp 1 -1470 4004 7.2` | Unload the corn, run a batch, sell the canisters |
| Mechanic | `mecano 1` | `tp 1 -1396 966 23.6` | `giveitem 1 toolkit 1`, `giveitem 1 component 4`, `giveitem 1 paint_can 1`, then `/reparer` and `/peindre red` next to a car |
| Scrapper | `ferrailleur 1` | `tp 1 1370 -1676 49.5` | Buy a crowbar from Rusty, search the wrecks, sell the scrap |
| Street cook | `cook 1` | `tp 1 -398 715 115.1` | `streetfood.lab.seed` in the server window fills the pantry, then grill with E |
| Bartender | `barman 3` | `tp 1 -1453 1017 16.7` | `/bar`: restock, mix a drink, `/use beer` |
| Security guard | `vigile 1` | `tp 1 -1453 1017 16.7` | `/garde`, take the Afterlife contract and stay inside the ring |
| NCPD | `ncpd 3` | anywhere | `/mdt` opens the police tablet; arrests need a second player |

### Jobs that need a second player

- **Ripperdoc** (`ripper 1`, Vik's clinic `tp 1 -1545 1233 11.7`): installs implants in a patient. `/ripper` shows the
  board and the stock.
- **Trauma Team** (`trauma 1`): revives players who are down. Alone you can try the other side: `/suicide`, then
  `/respawn` to wake up at Vik's.
- **Delamain** (`delamain 1`): drives a passenger who calls with `/delamain`. Alone, `/taxi` calls a driverless cab.
- **NCPD**: cuffs, searches, fines and prison.

### City life and crime

| Feature | Where | Try |
|---|---|---|
| Money and bank | ATM `tp 1 -1188 2007 7.9` | `/money`, `/bank` |
| Inventory | anywhere | `/inv`, `giveitem 1 burrito 2`, `/needs` for food and water |
| Shops | Kabuki Market `tp 1 -1191 2007 7.9` | `/boutiques` lists them. The gun stall wants a licence first |
| Buy a car | `tp 1 -1442 127 18.2` | `/concession`. The Thorton Mackinaw (28,000) is the truck for the hauling jobs |
| Store a car | `tp 1 -1408 960 23.6` | `/garage` |
| Apartments | `tp 1 -1218 2023 7.9` | E at the agency, then `/maison` |
| Phone and radio | anywhere | `giveitem 1 phone 1`, `/tel`; `giveitem 1 radio 1`, `/radio 95.5` |
| Gangs | `tp 1 -1150 2053 7.9` | First `setjob 1 none`, then `/gang creer maelstrom`, `giveitem 1 drug_pack 2`, E on the buyer. `/territoire` |
| Robbery | any market stall | Draw a weapon, `/braquer` |
| Fence | `tp 1 1380 -1670 49.5`, 22:00 to 06:00 | `giveitem 1 stolen_parts 2`, `/receler` |

Coordinates and commands come from the pack's own documentation. They have not been walked with this server version.
The full documentation of each part is in `%USERPROFILE%\O77-OFFICIAL\pack-download\rp`, one README per folder.

## Updating

`sources.json` pins the server and the version of the pack, so everyone gets what was tested. To update, change them,
test, and run the setup again. Everything in `resources\official` is replaced each time. The database is kept.
