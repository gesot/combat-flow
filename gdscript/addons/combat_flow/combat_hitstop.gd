class_name CombatHitstop
extends RefCounted
## Briefly slows the whole game when a hit lands. Hitboxes call this for attacks
## with hitstop above 0. Set enabled to false to turn it off everywhere.

## Game speed during hitstop.
static var scale := 0.05

## Read only.
static var is_active := false

static var enabled := true:
	set(value):
		enabled = value
		if not value:
			stop()

static var _original_scale := 1.0
static var _applied_scale := 1.0
static var _timer: SceneTreeTimer


## Slows the game for this many real seconds. Overlapping requests last until the latest end.
static func request(seconds: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if not enabled or seconds <= 0.0 or not tree:
		return

	if not is_active:
		if Engine.time_scale <= scale:
			return
		_original_scale = Engine.time_scale
		_applied_scale = scale
		Engine.time_scale = scale
		is_active = true
	elif _timer.time_left >= seconds:
		return

	# Real time, and keeps running while the game is paused.
	_timer = tree.create_timer(seconds, true, false, true)
	var id := _timer.get_instance_id()
	_timer.timeout.connect(func() -> void:
		if _timer and _timer.get_instance_id() == id:
			stop())


## Ends hitstop now and restores the game's speed.
static func stop() -> void:
	if not is_active:
		return
	is_active = false
	_timer = null
	# If the game changed its own speed meanwhile, keep the game's choice.
	if is_equal_approx(Engine.time_scale, _applied_scale):
		Engine.time_scale = _original_scale
