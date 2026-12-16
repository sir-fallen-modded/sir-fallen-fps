# Uncapped FPS

## 1.0.0
- First release: Frame Rate (60 to 480, or Monitor) and Show FPS in Settings > Display.
- Above 60, sub-tick: the game's 60 Hz rules, drawn at your frame rate, with jumps starting when you press.
- Public version (still 1.0.0): manifest 2. The sub-tick engine is part of this
  mod now (it was in Mod API). The mod owns the player's physics tick through the
  SF API (claim `player_tick`). Spots the TAS through the SF API instead of
  naming its autoload.
- A tick that starts early (on a jump press, a spring or a stomp) now runs as a
  whole game tick (1/60 s), like every other tick. Wall jumps left about 2 px
  higher than in the normal game, springs bounced a little higher, and ground
  jumps lost a little less speed to friction.
- A jump press in the first tick of a wall slide waits for the tick, as in the
  normal game: a press anywhere in the two ticks after your head or side touches
  a wall gives the same wall jump, so head jump into foot jump lines up the same
  every time.
- Jumps keep the game's timing: every jump press and release is read on the
  next 60 Hz tick, as at 60 FPS. (Tested against starting the jump at the press;
  this felt better and gives the normal game's results.) The test setting and
  jump log are gone.
