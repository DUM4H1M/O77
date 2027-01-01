# O77 roleplay server

A roleplay server for [Open//77](https://open2077.net), the Cyberpunk 2077 multiplayer platform, built
on the official Open//77 roleplay pack.

> **There are three servers here, and only one can run at a time.**
> - [`official/`](official/README.md): the official pack as it ships, to explore as a baseline. **Being tried out now.**
> - [`opx/`](opx/README.md): OPX//77 with our roles and inventory. On pause, nothing removed.
> - Everything below: the first server, on a reduced official pack with our own changes. Kept for reference.

**Status: first setup.** The local profile starts on the official server 2.51.0+op77.276 (Linux) with
MariaDB, and money is still there after a restart. It has been joined with the game by one player, so
test with two before inviting anyone. The pack calls several of its systems experimental.

## What is running

| Area | Resources |
|---|---|
| Characters | `rp_identity`, `open77_appearance`, `open77_creator`, `open77_playerstate` (last position), `o77_spawn` (ours) |
| Money and items | `rp_economy`, `rp_bank`, `rp_inventory`, `rp_shops`, on the `open77_transactions` ledger |
| Living in the city | `rp_jobs` (employment and pay), `rp_housing`, `rp_garage`, `rp_needs`, `rp_zones`, `rp_trauma` (death and medics) |
| Talking | `rp_chat`, `rp_phone`, `rp_radio`, proximity voice |
| Screen | `rp_hud` (needs, job, zone, clock), `o77_menu` (ours: name, money, job) |
| Staff | `rp_admin`, `rp_logs`, `rp_whitelist` (off by default), `rp_config` (live settings) |

Not included yet: the pack's individual job activities (fixer, netrunner, techie, nomad and others),
police, crime and gangs. They depend on how our own gameplay is designed.

## Set it up

You need Windows or Linux (x64), and MySQL or MariaDB. The game is not needed on the server machine.

1. **Clone this repository**, then download the server from <https://open2077.net/host> and unpack it
   into the same folder. Git ignores the server's files. If `git status` then shows changed files, a
   newer download replaced some of ours: `git checkout -- .` puts them back.
2. **Create the database.** Use your own password:

   ```sql
   CREATE DATABASE open77 CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
   CREATE USER 'open77'@'127.0.0.1' IDENTIFIED BY 'your-password';
   GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX ON open77.* TO 'open77'@'127.0.0.1';
   ```

   The tables are created at the first start.
3. **Copy `server.env.example` to `server.env`** and put the database password in it. This repository
   is public, so never commit `server.env` or `acl.jsonc`. Git ignores both.
4. **Check the setup** (optional, needs Python): `python tools/check_setup.py`

## Test it on your own machine

Run `start-o77.cmd local` on Windows or `./start-o77.sh local` on Linux. No licence key is needed, and only
this machine can connect. In the Open//77 launcher, keep
the normal **Open//77 Alpha** directory source, sign in, and use **Direct Connect** with
`127.0.0.1:11828`. The server is not shown in the list. Do not pick the *Local development* source: it
needs a local copy of the Open//77 login service.

At the first start the console prints a PIN for Warden, the admin panel at <http://127.0.0.1:11830>.
Give yourself the `owner` role there, under *In-game rights*, after joining once.

What to look for:

- The log says `[rp_economy] coordinator ready (store=sql)`.
- One `database_conflict (SQL 1062)` error from `open77_transactions` at each start is normal: the
  ledger causes it on purpose to prove that a failed payment is rolled back.
- `rp_selftest` runs before the bank is ready, so its first count is too low. Type
  `restart rp_selftest` in the console twice: the second run should say `31 passed, 2 failed`. The
  two are `rp_gangs` and `rp_crime`, which are not included.
- You arrive at Kabuki Market with a default body. Your character has your Open//77 login name; there is
  no form to fill in.
- About five seconds after you stand still, the character creator opens. Save your look and the
  wardrobe opens for your clothes. Close it, and the log says `character stage ready`. `/creator` and F2
  open them again.
- If the creator cannot take your mouse, it closes after three seconds and tries again, three times at
  most. The log then says which resource held the mouse. `/closecreator` closes it by hand.
- Name and money are not on screen. **F3** or `/character` shows them.
- `/money` shows 500, `/inv` opens your pockets, and both are the same after a restart.

## Go live

1. Create a licence key at <https://open2077.net/account/keys> and put it in `server.env`.
2. Set the lines marked `CHANGE` in `server.jsonc`: the name and both addresses.
3. Open port 11828 (UDP) for the game and 11829 (TCP) for downloads. Keep 11830 closed.
4. Run `start-o77.cmd` or `./start-o77.sh`. When everything works, change `visibility` to `public`.

## Commands

The pack's texts are in English, but many of its command names are French:

| Command | Does | Command | Does |
|---|---|---|---|
| `/character` or F3 | name, money, job | `/carte` | your ID card |
| `/creator`, `/wardrobe` or F2 | looks, clothes | `/closecreator` | leave the creator |
| `/interface` | hide the panel | `/agence` | job agency |
| `/money`, `/solde` | cash, bank balance | `/service` | clock in or out |
| `/pay`, `/virement` | give cash, bank transfer | `/embaucher`, `/virer` | hire, fire |
| `/inv` | your pockets | `/garage`, `/concession` | garage, car dealer |
| `/boutiques`, `/acheter` | shops, buy | `/agence_immo`, `/maison` | estate agent, your home |
| `/me`, `/do`, `/ooc` | roleplay chat | `/tel`, `/radio` | phone, radio |
| `/911`, `/respawn` | call a medic, wake up at the clinic | `/report` | ask staff for help |

Staff: `/rpadmin`, `/setjob`, `/givemoney`, `/giveitem`, `/config`, `/logs`, `/wl`.

## Adding to it

- Our own resources go in `resources/o77/`. The copied ones are described in [UPSTREAM.md](UPSTREAM.md).
- Give every resource a version of three plain numbers, such as `1.0.1`. No platform or pack resource
  uses anything else, and `1.0.0-o77.1` is the likely reason the game once refused the whole server.
- Add every new resource to `load` in **both** `server.jsonc` and `server.local.jsonc`.
- A resource that creates items or money needs a rule in `startup`, or the ledger refuses it.
- Do not load `freeroam`: it gives everyone free vehicles and weapons, and clashes with `o77_spawn`.

Use `start-o77`, not the `start.sh` or `Start.cmd` that come with the server: ours load `server.env`.

Tests: `pip install lupa`, then `python -m unittest discover -s tests`.

Open//77 is a community project, not affiliated with CD PROJEKT RED.
