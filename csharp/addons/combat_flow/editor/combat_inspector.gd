@tool
extends EditorInspectorPlugin
# Shows what is wrong with a combat node at the top of the inspector.

const Checks := preload("combat_checks.gd")


func _can_handle(object: Object) -> bool:
	return object is Node and object.get_script() != null


func _parse_begin(object: Object) -> void:
	for type in ["CombatComboController", "CombatHitbox", "CombatHurtbox", "CombatKnockback", "CombatFlash"]:
		if Checks.is_type(object, type):
			add_custom_control(Warnings.new(object))
			return


class Warnings extends Label:
	var _node: Node
	var _wait := 0.0

	func _init(node: Node = null) -> void:
		_node = node
		name = "CombatWarnings"
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	func _ready() -> void:
		add_theme_color_override("font_color", get_theme_color("warning_color", "Editor"))
		_refresh()

	# Checked again and again, because the fix may be made anywhere, such as in the sprite's animations.
	func _process(delta: float) -> void:
		_wait -= delta
		if _wait <= 0.0:
			_refresh()

	func _refresh() -> void:
		_wait = 0.5
		if not is_instance_valid(_node) or not _node.is_inside_tree():
			return
		var found := Checks.problems(_node)
		visible = not found.is_empty()
		text = "\n".join(Array(found).map(func(problem: String) -> String: return "⚠ " + problem))
