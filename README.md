# Great Sword Boost

This mod is no longer maintained. Use [Ascendance](https://github.com/LumineBot/Ascendance) instead. It ports the same beta moves for the great sword and other weapons, with the beta's own hit data. What it lacked from here, showing the moves to other players online, was sent there as a pull request.

A REFramework mod for Monster Hunter Wilds that ports the Boost Bracer greatsword moves from the Ascendance beta to the current version of the game, with the beta's animations, effects, sounds and boost gauge.

This came out of my Surge mod (Surge Slash Combo and Rage Slash from Sunbreak). It's more of a research project to get that moveset working with boost mode, as any work I do here should carry over when Ascendance comes out.

Download the Fluffy Mod Manager zip from [Releases](https://github.com/cerroverb/GreatSwordBoost/releases). It needs REFramework.

This repo has the source only. The game files the mod needs are not included, because they belong to Capcom.

The whole script is `reframework/autorun/gs_bracer.lua`. It needs the animation, effect, sound and menu files that go with it. `tools/parts` has the pieces the script is put together from, plus two simulations that test it without the game. `tools/motport` and `tools/guiport` convert animations and the gauge to the format of the current game. They need RE-Engine-Lib with the changes in `tools/ree-lib-local.patch`. The other scripts in `tools` build the effect, sound and action guide files and the package.

You have to supply your own game files. Copy `tools/paths.example.json` to `tools/paths.json` and set your folders. The scripts expect the extracted files under `out/` and are the ones I used, not a one-click build. The action guide build also starts from the files of my Surge mod.

To run the simulations, copy `tools/parts` to `out/bracer` and run `join.py` there, then `dry.py` and `dry_both.py`. They also need the built sound lists, a text dump of the animation bank in `out/side/all_v15.txt` and the type file `dl/rszw_fixed/rszmhwilds.json`. `dry_both.py` needs Surge Slash Combo installed in the game folder.

`tools/pk.py` reads files out of the game's archives through a module called `pak`, which is not included. Any PAK extractor for RE Engine games can replace it.

praydog for REFramework. Long Sword Boost, Switch Axe Boost and Charge Blade Boost for showing how this could be done. Loading the animations and running the boost motion on a spare layer follow their approach.

MIT, see LICENSE. It covers the code in this repo, not Capcom's files.
