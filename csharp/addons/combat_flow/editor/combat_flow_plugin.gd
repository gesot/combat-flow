@tool
extends EditorPlugin
# The "Add Combat Setup" menu above the 2D view. Editor only, nothing here runs
# in the game. It is GDScript so that it loads, and can say what is wrong, even
# before the C# project has been built.

enum Kind { PLAYER, ENEMY, BREAKABLE }

const ADDON := "res://addons/combat_flow/"

var _menu: MenuButton
var _dialog: AcceptDialog


func _enter_tree() -> void:
	_menu = MenuButton.new()
	_menu.text = "Add Combat Setup"
	_menu.tooltip_text = "Adds the Combat Flow nodes to the selected character. Undo with Ctrl+Z."
	var popup := _menu.get_popup()
	popup.add_item("Player", Kind.PLAYER)
	popup.add_item("Enemy", Kind.ENEMY)
	popup.add_item("Breakable object", Kind.BREAKABLE)
	popup.id_pressed.connect(_on_menu_pressed)
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU, _menu)

	_dialog = AcceptDialog.new()
	_dialog.title = "Combat Flow"
	EditorInterface.get_base_control().add_child(_dialog)


func _exit_tree() -> void:
	remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU, _menu)
	_menu.queue_free()
	_dialog.queue_free()


func _on_menu_pressed(kind: int) -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var root := EditorInterface.get_edited_scene_root()
	var problem := find_problem(kind, selected, root)
	_dialog.dialog_text = problem if problem else add_setup(kind, selected[0], root)
	_dialog.reset_size()
	_dialog.popup_centered()


## Why the setup cannot be added, or an empty string.
func find_problem(kind: int, selected: Array[Node], root: Node) -> String:
	if selected.size() != 1:
		return "Select one node in the scene tree first: the character or object that should fight."
	var target := selected[0]
	if kind == Kind.BREAKABLE:
		if not target is PhysicsBody2D:
			return "\"%s\" is a %s.\nSelect a StaticBody2D or another physics body." % [target.name, target.get_class()]
	elif not target is CharacterBody2D:
		return "\"%s\" is a %s.\nSelect the CharacterBody2D of your character." % [target.name, target.get_class()]
	# Nodes added to an instance would only exist in this one level.
	if target != root and (target.owner != root or target.scene_file_path):
		return "\"%s\" comes from another scene.\nOpen that scene and add the setup there, so every copy gets it." % target.name
	if not _is_built():
		return "The C# project is not built yet.\nPress the Build button (the hammer, top right) and try again.\n\nNo hammer? Use Project > Tools > C# > Create C# solution first."
	return ""


## Adds what is missing as one undo step. Returns what was done, for the user.
func add_setup(kind: int, target: Node2D, root: Node) -> String:
	var fights := kind != Kind.BREAKABLE
	var old_hurtbox := _find(target, "CombatHurtbox")
	var old_hitbox := _find(target, "CombatHitbox")
	var team := 0
	if fights:
		team = 1 if kind == Kind.PLAYER else 2
		# Match a box that is already there, or the two would be on different sides.
		var old_box := old_hurtbox if old_hurtbox else old_hitbox
		if old_box:
			team = old_box.get("Team")

	var undo := get_undo_redo()
	# Undone in reverse, so references are cleared before their nodes are removed.
	undo.create_action("Add Combat Setup", UndoRedo.MERGE_DISABLE, target, true)
	var added: Array[String] = []

	if not _find(target, "CombatHealth"):
		_add(undo, target, root, _make(Node.new(), "CombatHealth"), added)

	var body_shape := _find_shape(target)
	if not old_hurtbox:
		var hurtbox := _make(Area2D.new(), "CombatHurtbox")
		hurtbox.set("Team", team)
		hurtbox.add_child(_make_hurt_shape(body_shape))
		_add(undo, target, root, hurtbox, added)

	if fights:
		var hitbox := old_hitbox
		if not hitbox:
			hitbox = _make(Area2D.new(), "CombatHitbox")
			hitbox.set("Team", team)
			_place_in_front(hitbox, body_shape)
			_add(undo, target, root, hitbox, added)

		var sprite := _find_class(target, "AnimatedSprite2D")
		var combo := _find(target, "CombatComboController")
		if not combo:
			combo = _make(Node.new(), "CombatComboController")
			if kind == Kind.PLAYER and ProjectSettings.has_setting("input/attack"):
				combo.set("InputAction", &"attack")
			_add(undo, target, root, combo, added)
		_link(undo, combo, "Hitbox", hitbox)
		if sprite:
			_link(undo, combo, "Sprite", sprite)
		elif not combo.get("Sprite"):
			_link(undo, combo, "Player", _find_class(target, "AnimationPlayer"))

		var knockback := _find(target, "CombatKnockback")
		if not knockback:
			knockback = _make(Node.new(), "CombatKnockback")
			_add(undo, target, root, knockback, added)
		_link(undo, knockback, "ComboController", combo)

		if not _find(target, "CombatFlash"):
			var flash := _make(Node.new(), "CombatFlash")
			_add(undo, target, root, flash, added)
			_link(undo, flash, "Target", sprite if sprite else _find_class(target, "Sprite2D"))

	undo.commit_action()
	return _describe(kind, target, added) + _body_shape_note(target)


func _describe(kind: int, target: Node, added: Array[String]) -> String:
	if added.is_empty():
		return "\"%s\" already has all of these nodes. Nothing was added." % target.name
	var text := "Added to \"%s\": %s.\nUndo with Ctrl+Z.\n\nNext:\n" % [target.name, ", ".join(added)]
	var steps: Array[String] = []
	if "CombatHurtbox" in added:
		steps.append("Fit the shape under CombatHurtbox to the part that can be hit.")
	if kind == Kind.BREAKABLE:
		steps.append("Decide what happens when CombatHealth sends its Died signal.")
	else:
		if "CombatHitbox" in added:
			steps.append("Fit the shape under CombatHitbox to where the weapon reaches.")
		var combo := _find(target, "CombatComboController")
		if not combo.get("Sprite") and not combo.get("Player"):
			steps.append("Set Sprite or Player in CombatComboController.")
		if not combo.get("Attacks"):
			steps.append("Add your attacks to Attacks in CombatComboController.")
		if kind == Kind.PLAYER and not combo.get("InputAction"):
			steps.append("Add an attack action in Project Settings > Input Map,\n    then choose it in CombatComboController's Input Action.")
		steps.append("In your script, only play other animations while the combo's IsAttacking is false.")
	for i in steps.size():
		text += "%d. %s\n" % [i + 1, steps[i]]
	return text.strip_edges()


# The addon leaves the body's own shape to the user, but a beginner may take the
# hurtbox for it and then wonder why the character falls through the floor.
func _body_shape_note(target: Node) -> String:
	for child in target.get_children():
		if child is CollisionPolygon2D or (child is CollisionShape2D and child.shape):
			return ""
	var result := "other bodies will pass through it"
	if target is CharacterBody2D:
		result = "it cannot stand on floors or be stopped by walls"
	return "\n\nNote: \"%s\" has no collision shape of its own, so %s.\nAdd a CollisionShape2D directly under it. The hurtbox and hitbox only detect hits." % [target.name, result]


# Queues adding a new node and its children to the scene.
func _add(undo: EditorUndoRedoManager, target: Node, root: Node, node: Node, added: Array[String]) -> void:
	undo.add_do_method(target, &"add_child", node, true)
	undo.add_do_method(node, &"set_owner", root)
	for child in node.get_children():
		undo.add_do_method(child, &"set_owner", root)
	undo.add_do_reference(node)
	undo.add_undo_method(target, &"remove_child", node)
	added.append(String(node.name))


# Fills in a reference, but never replaces one the user has set.
func _link(undo: EditorUndoRedoManager, node: Node, property: StringName, value: Node) -> void:
	if value and not node.get(property):
		undo.add_do_property(node, property, value)
		undo.add_undo_property(node, property, null)


func _make(node: Node, type: String) -> Node:
	node.set_script(_script(type))
	node.name = type
	return node


func _script(type: String) -> Script:
	return load(ADDON + type + ".cs")


# Without a build, Godot does not know the exported properties.
func _is_built() -> bool:
	var script := _script("CombatComboController")
	return script != null and script.get_script_property_list().any(
			func(property: Dictionary) -> bool: return property.name == "InputAction")


# The first node under parent with this addon script, or one that extends it.
func _find(parent: Node, type: String) -> Node:
	var wanted := _script(type)
	for child in parent.get_children():
		var script: Script = child.get_script()
		while script:
			if script == wanted:
				return child
			script = script.get_base_script()
		var found := _find(child, type)
		if found:
			return found
	return null


func _find_class(parent: Node, type: String) -> Node:
	for child in parent.get_children():
		if child.is_class(type):
			return child
		var found := _find_class(child, type)
		if found:
			return found
	return null


func _find_shape(target: Node) -> CollisionShape2D:
	for child in target.get_children():
		if child is CollisionShape2D and child.shape:
			return child
	return null


# The hurtbox starts as a copy of the body's own shape.
func _make_hurt_shape(body_shape: CollisionShape2D) -> CollisionShape2D:
	var node := CollisionShape2D.new()
	node.name = "CollisionShape2D"
	if body_shape:
		# A copy, so that resizing it does not resize the body.
		node.shape = body_shape.shape.duplicate()
		node.transform = body_shape.transform
	else:
		node.shape = RectangleShape2D.new()
		node.shape.size = Vector2(40, 40)
	return node


# From the middle of the body to one body length ahead, facing right. The hitbox
# itself is moved, not its shape, so turning around only has to mirror its position.
func _place_in_front(hitbox: Area2D, body_shape: CollisionShape2D) -> void:
	var body := Rect2(-20, -20, 40, 40)
	if body_shape:
		body = body_shape.transform * body_shape.shape.get_rect()
	var reach := maxf(body.size.x, body.size.y)
	var node := CollisionShape2D.new()
	node.name = "CollisionShape2D"
	node.shape = RectangleShape2D.new()
	node.shape.size = Vector2(reach, body.size.y).round()
	hitbox.position = (body.get_center() + Vector2(reach / 2.0, 0)).round()
	hitbox.add_child(node)
