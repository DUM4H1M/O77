# Where the copied code comes from

`resources/rp/` and `resources/system/` are copies from
[Open2077/open77-resources](https://github.com/Open2077/open77-resources), MIT licensed
([licence](licenses/open77-resources-LICENSE), [third-party notice](licenses/open77-resources-NOTICE.md)).

- Commit: `51e226ed630c5cd0fcfea1bd3b354148ec299ef0` (`main`, 8 November 2026)

Everything is unmodified except:

- `rp_identity` (all files): no registration form, the character's name is the player's Open//77 login name.
- `rp_hud` (`shared/config.lua`, `client/main.lua`, `html/index.html`): the setting `showIdentity`, off,
  hides the name and the money. Both are marked `O77` in the files.

Keep these folders unmodified where possible and put our own code in `resources/o77/`, so that a newer
version can be copied over them. Prices, salaries and positions can be changed in game with `/config`.

The five `resources/system/` folders are here because the server download does not include them
(checked with 2.51.0+op77.276). If a later download does, delete our copy.
