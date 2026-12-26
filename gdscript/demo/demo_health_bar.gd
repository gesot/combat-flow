extends Node2D
# Shows a CombatHealth by listening to health_changed.

@export var health: CombatHealth
@export var fill_color := Color("3abeb2")
@export var size := Vector2(54, 7)

var _shown := 1.0
var _trail := 1.0


func _ready() -> void:
	if health:
		health.health_changed.connect(_on_health_changed)


func _on_health_changed(current: int, maximum: int) -> void:
	_shown = float(current) / maximum
	queue_redraw()


func _process(delta: float) -> void:
	if is_equal_approx(_trail, _shown):
		return
	_trail = _shown if _shown > _trail else move_toward(_trail, _shown, delta)
	queue_redraw()


func _draw() -> void:
	var corner := Vector2(-size.x / 2.0, 0)
	draw_rect(Rect2(corner - Vector2(2, 2), size + Vector2(4, 4)), Color("181425"))
	draw_rect(Rect2(corner, Vector2(size.x * _trail, size.y)), Color.WHITE)
	draw_rect(Rect2(corner, Vector2(size.x * _shown, size.y)), fill_color)
