# OPX//77 test server

[OPX//77](https://github.com/opx77-framework/opx_docs) on the official Open//77 server, in its
own folder (`%USERPROFILE%\O77-OPX`) and its own database (`opx77`). The older server is not touched. Only the
corrections listed below are changed.

**Status:** all 46 resources start without errors on server 2.51.0+op77.276 (Linux) with MariaDB. Joining and the
character screen work in the game. Finishing the character creator has not been confirmed in the game yet.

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
  lists, and creating characters at Kabuki Market. If a correction no longer matches, the setup stops and says so.
- One of them, `Config.identifierFallback = true`, is for local testing only. A local server does not verify
  accounts, and without it OPX//77 never shows the character screen. It must be `false` on a public server, where
  characters made in this test will not appear.
- No ArchiveXL or other mod is needed. That applied to `opx_infinity`, the earlier version of OPX//77.
