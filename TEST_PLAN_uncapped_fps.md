> **Merged into [sf-sdk/TEST_PLAN.md](https://github.com/sir-fallen-modded/sf-sdk/blob/main/TEST_PLAN.md) (Wave 3, 2026-12-12). Follow that one; this file is kept for reference.**

# Test plan: Uncapped FPS on the SF API (area B, 2026-12-11) — ALL UNTESTED

Nothing here has run in the game. The agent never starts the game or Godot.

What changed: the sub-tick engine moved from Mod API (`sfmods/modapi/subtick.gd`)
into this mod (`sfmods/uncapped_fps/subtick.gd`). The mod now owns the
player's physics tick through `ModAPI.set_player_tick_owner` (SPEC 3.4), with
the claim `player_tick`. The engine's code is the same; only where it lives and
who hands it the tick changed. TAS is spotted through `ModAPI.input_active()`
instead of reading TASManager.

Use the next-edition manager with the new Mod API (Mod API no longer has the stubs or
the v1 bridge, so old v1 mods don't work with it).

**Checked without the game:** `sfmod check`, `sfmod build all`, the index
scanner (see the commit message / area B report). Every GDScript line was only
read, never run.

### U1. It loads and owns the tick (UNTESTED)
- [ ] Turn on Uncapped FPS only. Play. The game reaches a level.
- [ ] `sf_report.json`: `claims.player_tick` is `uncapped_fps`;
      `registrations.uncapped_fps` has `player_tick`; `after_startup.tick_owner`
      is `uncapped_fps`; no ModAPI warning about "without claiming".
- [ ] Settings > Display shows Frame Rate and Show FPS, as before.

### U2. Same play as before at 120 / 240 / 480 (SPEC 15.4) (UNTESTED)
Do this at Frame Rate **120**, **240** and **480** (and 60 once, which must be
the shipped game). Compare with how the friends-test Uncapped FPS felt. The
checks are the ones from `sir-fallen-frame-rate\FRAME_RATE.md`:
- [ ] Jump height: full jump, short hop (quick tap), double jump next to a known edge. Same as 60.
- [ ] Coyote and slope jump: same window.
- [ ] Bhop chain: top speed builds the same.
- [ ] Walls: slide, wall jump, detach; you stay on the wall.
- [ ] Steep slopes: land and jump at once (the 1-tick window).
- [ ] Moving platforms: ride one, jump off, keep its speed.
- [ ] Springs, stomps, ice, sand, spikes, death and respawn.
- [ ] Head bumps: you drop at once, no floating.
- [ ] Spike-edge bhop with no direction, coyote off an edge, an early press with the double jump used (jump buffer).
- [ ] Spikes and orbs at the edge of their reach.
- [ ] Show FPS on: the counter reads about the rate you picked and sits under the timer (and under Practice's readouts if Practice is on). H hides it.

### U3. Held at 60 where it must be (UNTESTED)
- [ ] The opening cutscene runs at normal speed (Akamaru one frame per tick).
- [ ] A Sir Downwell level plays normally.
- [ ] With TAS also on: open the TAS menu and pick a movie. Frame rate and ticks
      drop to 60 while the TAS is on, and go back up when you press T to turn it off.
- [ ] Change Frame Rate in the middle of a level (240 -> 60 -> 480): nothing
      breaks, the knight doesn't jump or teleport.

### U4. Without the mod (UNTESTED)
- [ ] Turn Uncapped FPS off. Play: the game runs at 60 as shipped, and
      `after_startup.tick_owner` is empty.

Fails? Send `sf_report.json` and `%APPDATA%\SirFallenModdedNext\logs\godot.log`.
