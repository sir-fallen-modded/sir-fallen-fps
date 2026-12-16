extends RefCounted
## Uncapped FPS: the sub-tick engine (it was in Mod API until the public version).
## The mod owns the player's physics tick through the SF API (SPEC 3.4):
## uncapped_fps.gd makes one of these per player and hands it the tick while
## active() (a frame rate above 60). With the mod off, or at 60, it is never
## made and the player runs the game's own code. The player's side (the
## _move_pre / _move_post halves, _sf_k, _sf_start, ...) is in Mod API's player link.
##
## The engine ticks S times per 60 Hz tick (S = the mod's slices(): 120 FPS
## is 2, 240 is 4, 480 is 8). The player's logic still runs once per 60 Hz tick,
## with delta = 1/60 and every one of the game's numbers. The body then moves a
## 1/S slice every engine tick, so a tick's move is spread over its 1/60 s and
## the knight moves smoothly at the frame rate.
##
## Every jump press and release is read at the next 60 Hz tick, exactly as in
## the game, so jumps start on the game's own ticks and every jump, timer and
## one-tick window comes out as at 60 FPS: only the drawing is sliced. (Until
## 2026-12-14 a press started a tick at once; Frogorian compared the two in game
## and chose this.) Velocity, position or state changed by something else
## between slices (springs, stomps, death, respawn, sand) still starts the
## next tick at once: the slices after it would move with the old velocity.
##
## Where one 60 Hz move has to come out as the game's single move_and_slide():
##   - every slice moves with the tick's velocity (walls and floors stay pressed);
##   - a head hit kills the upward speed for the rest of the tick;
##   - floor snap is 2/S px per slice (the game's 2 px per move);
##   - the hurt box, stomp box and orb box sample the world where each tick
##     starts, the points the game checks, not the in-between ones;
##   - timers keep the game's tick counts; the bhop and ledge bonuses never pay
##     more than the game's earliest jump can.
##
## Developed and tested by hand in the sir-fallen-frame-rate fork (FRAME_RATE.md).

const DT60: = 1.0 / 60.0

## The bhop and ledge bonuses are read off timers. A tick started early (by a
## spring or a stomp) can read them sooner than the game does: never pay more.
const KEEP_VANILLA_BONUS_CEILING: = true

const _ACTIONS: = ["jump", "left", "right"]
const _SPLIT: = {
	"move_state": ["_move_pre", "_move_post"],
	"sand_state": ["_sand_pre", ""],
	"wall_slide_state": ["_wall_pre", "_wall_post"],
	"slope_state": ["_slope_pre", "_slope_post"],
}

var p                         # the player (untyped: its members are script members)
var ufps                      # the mod's autoload (uncapped_fps.gd): slices()
var on: = false              # sub-tick ran this physics tick (the player's hooks read it)
var timer_offset: = 0.0       # time already gone when an after-move half starts a timer

var _base_wait: = {}          # Timer -> wait_time as shipped
var _reads: = {}              # Timer -> ticks the shipped timer stays above zero at 60 Hz
var _area_base: = {}          # Area2D -> its position in player.tscn
var _snap_base: = 2.0         # floor_snap_length in player.tscn

var _started: = false         # a 60 Hz tick is in progress (its after-move half still to run)
var _sub: = 0                 # engine ticks (slices) since it started
var _moves: = false           # it moves the body each slice
var _post: = ""               # its after-move half
var _state_after_pre: = ""
var _latch: = {}              # presses / releases since the current tick started
var _tick_latch: = {}         # the ones the current tick reads
var _tick_vel: = Vector2.ZERO # the velocity this tick moves with
var _tick_start_pos: = Vector2.ZERO
var _last_vel: = Vector2.ZERO
var _last_pos: = Vector2.ZERO
var _last_state: = ""


func _init(player, mod_node) -> void :
	p = player
	ufps = mod_node
	for t in [p.coyote_jump_timer, p.coyote_wall_timer, p.jump_timer, p.jump_buffer_timer, p.b_hop_timer, p.drop_timer]:
		_base_wait[t] = t.wait_time
		_reads[t] = _count_reads(t.wait_time)
	for a in [p.hurt_box, p.hit_box, p.get_node("air_recovery_detection")]:
		_area_base[a] = a.position
	_snap_base = p.floor_snap_length


## Back to the game's own code (the frame rate went to 60, TAS came on, a
## minigame started). Puts back what the slices changed.
func leave() -> void :
	if not on and not _started:
		return
	on = false
	_started = false
	_latch.clear()
	_tick_latch.clear()
	for a in _area_base:
		a.position = _area_base[a]
	p.floor_snap_length = _snap_base
	p._sf_k = 1.0


# --- what the player's hooks call -------------------------------------------

func start_timer(t: Timer) -> void :
	if not on:
		t.start(_base_wait[t])        # same as t.start(): wait_time is put back
		return
	t.start(maxf(_eff_wait(t) - timer_offset, 0.0001))


## time_left as the bhop and ledge bonuses use it.
func bonus_left(t: Timer) -> float:
	var base: float = _base_wait[t]
	var v: float = t.time_left - (_eff_wait(t) - base)
	if KEEP_VANILLA_BONUS_CEILING:
		v = minf(v, base - DT60)
	return maxf(v, 0.0)


func just_pressed(action: String) -> bool:
	return _tick_latch.has("p" + action)


func just_released(action: String) -> bool:
	return _tick_latch.has("r" + action)


# --- timers ----------------------------------------------------------------

## How many ticks a shipped Timer of this length reads above zero after start(),
## with the same double maths Godot's Timer does: 0.2 s gives 12, 0.1 s gives 6.
static func _count_reads(wait: float) -> int:
	var t: = wait - DT60
	var n: = 0
	while t > 0.0 and n < 1000000:
		n += 1
		t -= DT60
	return n


## The shipped number of 60 Hz ticks, plus half an engine tick so float error
## can't drop the last one.
func _eff_wait(t: Timer) -> float:
	return _reads[t] * DT60 + 0.5 / float(Engine.physics_ticks_per_second)


# --- input -------------------------------------------------------------------

func _collect_inputs() -> void :
	for a in _ACTIONS:
		if Input.is_action_just_pressed(a) or Input.is_action_just_pressed("controller_" + a):
			_latch["p" + a] = true
		if Input.is_action_just_released(a) or Input.is_action_just_released("controller_" + a):
			_latch["r" + a] = true


func _ceiling_normal() -> Vector2:
	for i in p.get_slide_collision_count():
		var c: KinematicCollision2D = p.get_slide_collision(i)
		if c.get_angle(- p.up_direction) <= p.floor_max_angle + 0.01:
			return c.get_normal()
	return Vector2.ZERO


# --- the physics tick ----------------------------------------------------------

func step(edelta: float) -> void :
	on = true
	var s: int = ufps.slices()
	_collect_inputs()
	var start: = false
	var gap: = DT60
	if _started and p.global_position != _last_pos:
		# teleported (respawn, checkpoint, level script): start clean, skip the old after-move half
		_started = false
	if not _started:
		start = true
	elif _sub >= s:
		start = true
	elif p.velocity != _last_vel or p.state != _last_state:
		start = true
		gap = _sub * edelta
	if start:
		# A tick that starts early (a spring, a stomp) is still a whole game tick,
		# just started sooner: delta = 1/60 and the game's once-per-tick amounts,
		# as in every other tick. (Until 2026-12-14 it used the time since the
		# last tick began instead. In a wall jump, wall_jump_check sets
		# velocity.y = -135 and apply_wall_slide_gravity(delta) then takes
		# gravity * delta off it in the same tick: the game's 1/60 leaves -130, a
		# few ms left nearly -135, about 2 px higher every time. Springs bounced
		# higher the same way, and ground jumps lost less speed to friction.)
		# Only the timers count the time that really passed (timer_offset).
		p._sf_k = 1.0
		if _started:
			if _post != "" and p.state == _state_after_pre:
				timer_offset = gap
				p.call(_post)
				timer_offset = 0.0
			p._apply_chain_leash(DT60)
		_tick_latch = _latch
		_latch = {}
		_tick_start_pos = p.global_position
		p.current_velocity = abs(p.velocity.x)
		var split = _SPLIT.get(p.state)
		if split != null:
			_post = split[1]
			_moves = true
			p.call(split[0], DT60)
			if split[0] == "_move_pre":
				_moves = p._mv_moves
		else:
			_post = ""
			_moves = false
			Callable(p, p.state).call(DT60)
		_state_after_pre = p.state
		_tick_vel = p.velocity
		_started = true
		_sub = 0
		p._sf_k = 1.0
	if _moves:
		# Every slice moves with the tick's velocity, as the game's one move would:
		# a slice that kept the slid velocity would stop pressing into the wall or
		# floor, and is_on_wall() would be false after it.
		if _sub > 0:
			p.velocity = _tick_vel
		var pv: = Vector2.ZERO
		var floor_before: bool = p.is_on_floor()
		if floor_before or p.is_on_wall():
			pv = p.get_platform_velocity()
		# Floor snap is per move_and_slide(). The game's move covers 1/60 s and snaps
		# up to 2 px (run down a slope faster than that and you leave the floor: no
		# slope_state, coyote starts). A slice is 1/S of the move: 2/S px, same rule.
		p.floor_snap_length = _snap_base / float(s)
		var v_in: Vector2 = p.velocity
		p.move_and_slide()
		p.tas_clear_contact_override()
		# Godot adds the platform's velocity on the move that leaves it; keep it.
		if pv != Vector2.ZERO and not p.is_on_floor() and not p.is_on_wall():
			_tick_vel += pv
		# A head hit kills the upward speed, and it has to stay killed for the rest
		# of the tick, as in the game's one move (the next slice would put it back).
		# Godot skips the slide when the hit leaves no motion over: do it here.
		if v_in.y < 0.0 and p.is_on_ceiling():
			if p.velocity.is_equal_approx(v_in):
				var n: = _ceiling_normal()
				if n != Vector2.ZERO:
					p.velocity = p.velocity.slide(n)
			_tick_vel = p.velocity
	# The hurt box, stomp box and orb box check the world where each tick starts,
	# the points the game checks. The body still moves (and collides) smoothly.
	# Without this they would also catch spike corners the game steps past
	# (head jump into foot jump).
	var hold: Vector2 = _tick_start_pos - p.global_position
	for a in _area_base:
		a.position = _area_base[a] + hold
	_sub += 1
	_last_vel = p.velocity
	_last_pos = p.global_position
	_last_state = p.state
