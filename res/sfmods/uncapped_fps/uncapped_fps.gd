extends Node
## Uncapped FPS (autoload SFUncappedFps).
##
## Settings > Display gets two rows (through SFCore.add_settings):
##   Frame Rate  60 (Default) / 120 / 144 / 165 / 240 / 280 / 360 / 480 / Monitor
##   Show FPS    an FPS counter at the top right, under the timer and any other
##               mod's readouts (H hides it with the modded HUD)
## Saved in user://sf_uncapped_fps.cfg (the modded save folder).
##
## The physics tick rate follows the frame rate on its own: the smallest
## multiple of 60 at or above it (144 -> 180, 280 -> 300), at most 480. Above 60,
## the player runs sub-tick (subtick.gd, next to this file): the game's 60 Hz
## rules, moved in 1/S slices, with a jump starting when you press it. At 60 it
## is the game as shipped. This node owns the player's physics tick through the
## SF API (SFCore.set_player_tick_owner, SPEC 3.4; manifest claim "player_tick").
##
## The game stays at its own 60 ticks while TAS is on (TAS counts in 60 Hz
## frames and changes the tick rate itself to fast-forward; the frame rate is
## held at 60 too, so nothing draws in between), in the opening
## cutscene (Akamaru moves one frame per tick), and in levels with the Sir
## Downwell or April Fools player (their own player scripts, no sub-tick).

const RATES: = [60, 120, 144, 165, 240, 280, 360, 480, 0]     # 0 = the monitor's refresh rate
const LABELS: = ["60 (Default)", "120", "144", "165", "240", "280", "360", "480", "Monitor"]
const MAX_SLICES: = 8                                        # 480 ticks a second
const CFG_PATH: = "user://sf_uncapped_fps.cfg"
const OWN_TICK_SCENES: = ["res://levels/opening_scene.tscn"]
const OWN_PLAYER_SCENES: = [
	"res://levels/other_levels/sir_downwell/player_downwell.tscn",
	"res://levels/limited_time_levels/april_fools_levels/player_fools_2025.tscn",
]
# The right-hand HUD column (the 1920x1080 view): the speedrun timer is 16-77, and
# Practice's readouts start right under it at 75, 25 px a row.
const HUD_TOP: = 16
const HUD_ROW_0: = 75
const HUD_ROW: = 25
const SubTick = preload("res://sfmods/uncapped_fps/subtick.gd")

# TEST BUILD (2026-12-14): a jump log for comparing 60 FPS with sub-tick. One line
# per jump, wall-slide start, apex and landing goes to the game's log file
# (godot.log in the modded save's logs folder). Set false (and remove the Jump
# Timing row) before release.
const JUMP_LOG: = true
const TIMING_LABELS: = ["Instant", "On the Tick"]

# The settings rows read and write these two (the keys are their names).
var sf_frame_rate: = 0       # index into RATES
var sf_show_fps: = false
var sf_jump_timing: = 0      # TEST: 0 Instant, 1 On the Tick (presses wait for the 60 Hz tick)

var _slices: = 1             # engine ticks per 60 Hz tick, while not held at 60
var _tas_on: = false
var _scene_own_tick: = false
var _scene_id: = 0
var _started: = false        # first frame done: the tick rate is ours to set from here
var _applied_ticks: = -1
var _monitor_check: = 0.0
var _fps_label: Label
var _timer_label = null            # the speedrun timer in this scene's HUD, if any
var _engines: = {}                 # player instance id -> sub-tick engine (subtick.gd)


func _ready() -> void :
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	SFCore.add_settings("display", self, [
		{"type": "option", "label": "Frame Rate", "key": "sf_frame_rate", "items": LABELS},
		{"type": "toggle", "label": "Show FPS", "key": "sf_show_fps"},
		# TEST setting while the wall jump is checked against 60 FPS.
		{"type": "option", "label": "Jump Timing", "key": "sf_jump_timing", "items": TIMING_LABELS},
	])
	# The player's physics tick (SPEC 3.4). Core refuses it without the claim.
	SFCore.set_player_tick_owner("uncapped_fps", self)
	_make_fps_label()
	_apply_frame_rate()


# --- the player tick owner (SFCore.set_player_tick_owner, SPEC 3.4) -------------
# Core's player link asks these every tick. While active() each player gets a
# sub-tick engine, made the first time it is needed, that runs its tick.

func _engine(p, make: bool):
	var id: int = p.get_instance_id()
	if not _engines.has(id) and make:
		for k in _engines.keys():
			if not is_instance_valid(_engines[k].p):
				_engines.erase(k)
		_engines[id] = SubTick.new(p, self)
	return _engines.get(id)


func tick_active(_player) -> bool:
	return active()


func player_tick(player, delta: float) -> void :
	_engine(player, true).step(delta)


func player_tick_leave(player) -> void :
	var e = _engine(player, false)
	if e != null:
		e.leave()


## Every timer the player starts while this mod is on. False: Core calls t.start().
func start_timer(player, t: Timer) -> bool:
	var e = _engine(player, false)
	if e == null:
		return false
	e.start_timer(t)
	return true


func bonus_left(player, t: Timer):
	var e = _engine(player, false)
	if e != null and e.on:
		return e.bonus_left(t)
	return null


func action_just_pressed(player, action: String):
	var e = _engine(player, false)
	if e != null and e.on:
		return e.just_pressed(action)
	return null


func action_just_released(player, action: String):
	var e = _engine(player, false)
	if e != null and e.on:
		return e.just_released(action)
	return null


# --- what Core asks: SFCore.tick_mult() / render_save_threshold() ----------------

func active() -> bool:
	return _started and _slices > 1 and not _held_at_60()


func slices() -> int:
	return _slices


func tick_mult() -> int:
	return _slices if active() else 1


## Jump Timing "On the Tick": every jump press waits for the 60 Hz tick, as in the
## game (subtick.gd asks). "Instant" starts the tick at the press.
func jumps_on_tick() -> bool:
	return sf_jump_timing == 1


func render_save_threshold() -> int:
	if Engine.max_fps == 60:
		return 60
	return maxi(60, roundi(Engine.get_frames_per_second()))


## Called by the settings rows after a change.
func settings_changed() -> void :
	_save()
	_apply_frame_rate()


# --- rates ---------------------------------------------------------------------

func _held_at_60() -> bool:
	return _tas_on or _scene_own_tick


func _target_fps() -> int:
	var r: int = RATES[clampi(sf_frame_rate, 0, RATES.size() - 1)]
	if r > 0:
		return r
	var hz: = DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	return roundi(hz) if hz > 0.0 else 60


func _apply_frame_rate() -> void :
	var r: int = RATES[clampi(sf_frame_rate, 0, RATES.size() - 1)]
	# Monitor: no cap of our own; vsync holds it to the refresh rate.
	# TAS: 60 FPS as well as 60 ticks (its frames are 60 Hz frames).
	Engine.max_fps = 60 if _tas_on else (r if r > 0 else 0)
	_slices = clampi(ceili(_target_fps() / 60.0 - 0.01), 1, MAX_SLICES)
	_apply_ticks()


func _apply_ticks() -> void :
	if not _started:
		return     # TAS reads the tick rate in its _ready: leave it at 60 until then
	var ticks: = 60 if _held_at_60() else 60 * _slices
	if ticks == _applied_ticks:
		return
	# While TAS is on it owns the tick rate (fast-forward changes it): hand it 60
	# once and stay out of the way.
	_applied_ticks = ticks
	Engine.physics_ticks_per_second = ticks
	Engine.max_physics_steps_per_frame = 8 * (ticks / 60)


func _process(delta: float) -> void :
	_started = true
	# An input provider (the TAS) drives the player in 60 Hz frames: hold at 60.
	var tas_now: bool = SFCore.input_active()
	if tas_now != _tas_on:
		_tas_on = tas_now
		_apply_frame_rate()
	var cs: = get_tree().current_scene
	var sid: = cs.get_instance_id() if cs != null else 0
	if sid != _scene_id:
		_scene_id = sid
		_scene_own_tick = _needs_own_tick(cs)
		_timer_label = cs.find_child("global_timer", true, false) if cs != null else null
		if _timer_label != null:
			_timer_label = _timer_label.get_node_or_null("Label")
	# Monitor: the window may move to a screen with another refresh rate.
	if RATES[clampi(sf_frame_rate, 0, RATES.size() - 1)] == 0:
		_monitor_check -= delta
		if _monitor_check <= 0.0:
			_monitor_check = 1.0
			_slices = clampi(ceili(_target_fps() / 60.0 - 0.01), 1, MAX_SLICES)
	_apply_ticks()
	_update_fps_label()


func _needs_own_tick(scene: Node) -> bool:
	if scene == null:
		return false
	if OWN_TICK_SCENES.has(str(scene.scene_file_path)):
		return true
	# Once per scene change; checks every node, whatever its type.
	for n in scene.find_children("*", "", true, false):
		if OWN_PLAYER_SCENES.has(str(n.scene_file_path)):
			return true
	return false


# --- the FPS counter (moved here from Practice: same place, same look) ---------

func _make_fps_label() -> void :
	var canvas: = CanvasLayer.new()
	canvas.layer = 99
	_fps_label = Label.new()
	_fps_label.name = "FPSOverlay"
	_fps_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps_label.add_theme_constant_override("outline_size", 2)
	_fps_label.anchor_left = 1.0
	_fps_label.anchor_right = 1.0
	_fps_label.anchor_top = 0.0
	_fps_label.anchor_bottom = 0.0
	_fps_label.offset_left = -200
	_fps_label.offset_right = -16
	# Placed each frame in _update_fps_label (under the timer and Practice's readouts).
	_fps_label.offset_top = HUD_TOP
	_fps_label.offset_bottom = HUD_TOP + HUD_ROW
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.visible = false
	canvas.add_child(_fps_label)
	add_child(canvas)


func _update_fps_label() -> void :
	if _fps_label == null:
		return
	var show: = sf_show_fps and not SFCore.hud_hidden and not _tas_on
	_fps_label.visible = show
	if not show:
		return
	_fps_label.text = "%d fps" % Engine.get_frames_per_second()
	# The right-hand HUD builds from the top down: the game's speedrun timer, then
	# Practice's two speed readouts (75 and 100), then this.
	var top: = float(HUD_TOP)
	if _timer_label != null and is_instance_valid(_timer_label) and _timer_label.is_visible_in_tree():
		top = float(HUD_ROW_0)
	var speed_hud = get_node_or_null("/root/SFSpeedHud")
	if speed_hud != null and not SFCore.hud_hidden:
		top = float(HUD_ROW_0 + 2 * HUD_ROW)
	_fps_label.offset_top = top
	_fps_label.offset_bottom = top + HUD_ROW


# --- settings file ---------------------------------------------------------------

func _load() -> void :
	var cfg: = ConfigFile.new()
	if cfg.load(CFG_PATH) != OK:
		return
	sf_frame_rate = clampi(int(cfg.get_value("uncapped_fps", "frame_rate", 0)), 0, RATES.size() - 1)
	sf_show_fps = bool(cfg.get_value("uncapped_fps", "show_fps", false))
	sf_jump_timing = clampi(int(cfg.get_value("uncapped_fps", "jump_timing", 0)), 0, TIMING_LABELS.size() - 1)


func _save() -> void :
	var cfg: = ConfigFile.new()
	cfg.set_value("uncapped_fps", "frame_rate", sf_frame_rate)
	cfg.set_value("uncapped_fps", "show_fps", sf_show_fps)
	cfg.set_value("uncapped_fps", "jump_timing", sf_jump_timing)
	cfg.save(CFG_PATH)


# --- TEST: the jump log (JUMP_LOG) ----------------------------------------------
# Runs every physics tick (60 a second, or every sub-tick slice), before the
# player, so it sees where the last tick or slice left the knight. y is in the
# level's pixels: smaller is higher. A jump's "from" is where it started: the
# knight has already moved one tick (60) or one slice (sub-tick) since then.

var _lg_player = null
var _lg_vy: = 0.0
var _lg_state: = ""
var _lg_floor: = false


func _physics_process(_delta: float) -> void :
	if not JUMP_LOG:
		return
	var p = _log_player()
	if p == null or p != _lg_player:
		_lg_player = p
		if p != null:
			_lg_vy = p.velocity.y
			_lg_state = str(p.state)
			_lg_floor = p.is_on_floor()
		return
	var vy: float = p.velocity.y
	var st: = str(p.state)
	var fl: bool = p.is_on_floor()
	if vy < 0.0 and vy <= _lg_vy - 50.0:
		var kind: = "wall jump" if _lg_state == "wall_slide_state" else ("ground jump" if _lg_floor else "air jump")
		var from_y: float = p.global_position.y - vy / float(Engine.physics_ticks_per_second)
		_log("%-11s v.y %7.2f  from y %9.3f" % [kind, vy, from_y], p)
	if st == "wall_slide_state" and _lg_state != st:
		_log("wall slide starts", p)
	if _lg_vy < 0.0 and vy >= 0.0 and not fl and st != "wall_slide_state":
		_log("apex", p)
	if fl and not _lg_floor:
		_log("lands", p)
	_lg_vy = vy
	_lg_state = st
	_lg_floor = fl


func _log(what: String, p) -> void :
	var mode: = "60 FPS"
	if active():
		mode = "sub-tick %d (%s)" % [60 * _slices, TIMING_LABELS[sf_jump_timing]]
	print("[Uncapped FPS log] %8.3fs  %-28s  %-40s  x %9.3f  y %9.3f" % [
		Time.get_ticks_msec() / 1000.0, mode, what, p.global_position.x, p.global_position.y])


func _log_player():
	var root: = get_tree().current_scene
	if root == null:
		return null
	var nodes: = get_tree().get_nodes_in_group("local_player")
	return nodes[0] if nodes.size() > 0 else null
