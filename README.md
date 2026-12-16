# Uncapped FPS

Play Sir Fallen at up to 480 FPS with the same physics.

A mod for the [Sir Fallen Mod Manager](https://github.com/sir-fallen-modded/sf-mod-manager/blob/main/README.md).
Repo: https://github.com/sir-fallen-modded/sir-fallen-fps

## What it does

- Adds two settings in **Settings > Display**:
  - **Frame Rate:** 60 (the normal game) up to 480, or Monitor.
  - **Show FPS:** an FPS counter. H hides it.
- Above 60 FPS it runs the game's 60 Hz rules in small steps ("sub-tick"), drawn
  at your frame rate, so the physics stays the same. Every press is read on the
  game's own 60 Hz ticks, so jumps keep their normal timing too.
- The TAS still runs at 60 FPS.

## Keys

| Key | What it does |
|---|---|
| H | Hides or shows the modded HUD, including the FPS counter |

## Requirements

- Sir Fallen on Steam, run through the Sir Fallen Mod Manager.
- Sir Fallen Mod API 1.0.0 or newer (built into the manager).
- It owns the player's physics tick, so it can't run with another mod that does
  the same.

## Build and test

From `../../sf-sdk` (see its README for setup):

```powershell
.\sfmod.ps1 check uncapped_fps
.\sfmod.ps1 build uncapped_fps      # dist\uncapped_fps-1.0.0.zip
```

To try a change in the game, add this folder in the manager with **Add mod
folder**. Modded play has its own save (see "Testing in the game safely" in
[sf-sdk/CONTRIBUTING.md](https://github.com/sir-fallen-modded/sf-sdk/blob/main/CONTRIBUTING.md)).

## Status

On the SF API (manifest 2, sf_api 2). The sub-tick engine is part of this mod
(`res/sfmods/uncapped_fps/subtick.gd`); the mod owns the player's physics tick
(claim `player_tick`). Not yet tested in the game: see
[TEST_PLAN_uncapped_fps.md](TEST_PLAN_uncapped_fps.md). Version stays `1.0.0`
until the public release.

## Contributing and rules

[CONTRIBUTING.md](CONTRIBUTING.md). Every listed mod follows the
[mod rules](https://github.com/sir-fallen-modded/sf-mod-manager/blob/main/index/MOD_RULES.md).

## Licence

MIT. See [LICENSE](LICENSE).
