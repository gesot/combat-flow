class_name CombatFlash
extends Node
## Optional. Tints something for a moment when it is hit.

const Util := preload("combat_util.gd")

## What to tint. Defaults to the parent.
@export var target: CanvasItem

## When empty, every hurtbox under the parent is used.
@export var hurtbox: CombatHurtbox

@export var color := Color(1, 0.35, 0.35)

@export_range(0.01, 1, 0.01, "suffix:s") var duration := 0.1

var _tinted: CanvasItem
var _original := Color.WHITE
var _left := 0.0


func _ready() -> void:
	if not target:
		target = get_parent() as CanvasItem
	Util.connect_hurt(self, hurtbox, get_parent(), _on_hurt)


func _exit_tree() -> void:
	_restore()


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		_restore()


func flash() -> void:
	if not is_instance_valid(target):
		return
	if not is_same(_tinted, target):
		_restore()
		_tinted = target
		_original = target.modulate
		target.modulate = color
	_left = duration


func _on_hurt(_hit: CombatHit) -> void:
	flash()


func _restore() -> void:
	# If something else changed the colour meanwhile, keep that.
	if is_instance_valid(_tinted) and _tinted.modulate == color:
		_tinted.modulate = _original
	_tinted = null
	_left = 0.0
