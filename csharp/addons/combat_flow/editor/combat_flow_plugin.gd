@tool
extends EditorPlugin
# The "Add Combat Setup" menu above the 2D view. Editor only, nothing here runs
# in the game. It is GDScript so that it loads, and can say what is wrong, even
# before the C# project has been built.

enum Kind { PLAYER, ENEMY, BREAKABLE }

const CHECK_SCENE := 3
const NOT_BUILT := "The C# project needs a build.\nPress the Build button (the hammer, top right) and try again.\nIf this message stays, use Rebuild Project in the MSBuild panel at the bottom.\n\nNo hammer? Use Project > Tools > C# > Create C# solution first."
const Checks := preload("combat_checks.gd")
const CombatInspector := preload("combat_inspector.gd")

var _menu: MenuButton
var _inspector: CombatInspector
var _dialog: AcceptDialog


func _enter_tree() -> void:
	_menu = MenuButton.new()
	_menu.text = "Add Combat Setup"
	_menu.tooltip_text = "Adds the Combat Flow nodes to the selected character. Undo with Ctrl+Z."
	var popup := _menu.get_popup()
	popup.add_item("Player", Kind.PLAYER)
	popup.add_item("Enemy", Kind.ENEMY)
	popup.add_item("Breakable object", Kind.BREAKABLE)
	popup.add_separator()
	popup.add_item("Check this scene", CHECK_SCENE)
	popup.id_pressed.connect(_on_menu_pressed)
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU, _menu)

	_dialog = AcceptDialog.new()
	_dialog.title = "Combat Flow"
	EditorInterface.get_base_control().add_child(_dialog)

	_inspector = CombatInspector.new()
	add_inspector_plugin(_inspector)


func _exit_tree() -> void:
	remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU, _menu)
	_menu.queue_free()
	_dialog.queue_free()
	remove_inspector_plugin(_inspector)


func _on_menu_pressed(kind: int) -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var root := EditorInterface.get_edited_scene_root()
	if kind == CHECK_SCENE:
		_dialog.dialog_text = check_scene(root)
	else:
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
	if not Checks.is_built():
		return NOT_BUILT
	return ""


func check_scene(root: Node) -> String:
	if not root:
		return "Open a scene first."
	if not Checks.is_built():
		return NOT_BUILT
	var found := Checks.scene_problems(root)
	if found.is_empty():
		return "No problems found in the Combat Flow nodes of this scene."
	return "\n".join(found)


## Adds what is missing as one undo step. Returns what was done, for the user.
func add_setup(kind: int, target: Node2D, root: Node) -> String:
	var fights := kind != Kind.BREAKABLE
	var old_hurtbox := Checks.find(target, "CombatHurtbox")
	var old_hitbox := Checks.find(target, "CombatHitbox")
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

	if not Checks.find(target, "CombatHealth"):
		_add(undo, target, root, _make(Node.new(), "CombatHealth"), added)

	var body_shape := _find_shape(target)
	var sprite: Node2D = _find_class(target, "AnimatedSprite2D")
	if not sprite:
		sprite = _find_class(target, "Sprite2D")
	var body := _body_rect(target, body_shape, sprite)
	if not old_hurtbox:
		var hurtbox := _make(Area2D.new(), "CombatHurtbox")
		hurtbox.set("Team", team)
		hurtbox.add_child(_make_hurt_shape(body_shape, body))
		_add(undo, target, root, hurtbox, added)

	if fights:
		var hitbox := old_hitbox
		if not hitbox:
			hitbox = _make(Area2D.new(), "CombatHitbox")
			hitbox.set("Team", team)
			_place_in_front(hitbox, target, sprite, body)
			_add(undo, target, root, hitbox, added)
			# Only for a new box. The user's script may already move an old one.
			_link(undo, hitbox, "FlipWith", sprite)

		var combo := Checks.find(target, "CombatComboController")
		if not combo:
			combo = _make(Node.new(), "CombatComboController")
			if kind == Kind.PLAYER and ProjectSettings.has_setting("input/attack"):
				combo.set("InputAction", &"attack")
			_add(undo, target, root, combo, added)
		_link(undo, combo, "Hitbox", hitbox)
		if sprite is AnimatedSprite2D:
			_link(undo, combo, "Sprite", sprite)
		elif not combo.get("Sprite"):
			_link(undo, combo, "Player", _find_class(target, "AnimationPlayer"))

		var knockback := Checks.find(target, "CombatKnockback")
		if not knockback:
			knockback = _make(Node.new(), "CombatKnockback")
			_add(undo, target, root, knockback, added)
		_link(undo, knockback, "ComboController", combo)

		if not Checks.find(target, "CombatFlash"):
			var flash := _make(Node.new(), "CombatFlash")
			_add(undo, target, root, flash, added)
			_link(undo, flash, "Target", sprite)

	undo.commit_action()
	return _describe(kind, target, added) + _body_shape_note(target)


func _describe(kind: int, target: Node, added: Array[String]) -> String:
	if added.is_empty():
		return "\"%s\" already has all of these nodes. Nothing was added." % target.name
	var text := "Added to \"%s\": %s.\nUndo with Ctrl+Z.\n\nNext:\n" % [target.name, ", ".join(added)]
	var steps: Array[String] = []
	if "CombatHurtbox" in added:
		steps.append("Check that the shape under CombatHurtbox covers the part that can be hit.")
	if kind == Kind.BREAKABLE:
		steps.append("Decide what happens when CombatHealth sends its Died signal.")
	else:
		if "CombatHitbox" in added:
			steps.append("Check that the shape under CombatHitbox covers where the weapon reaches.")
		var combo := Checks.find(target, "CombatComboController")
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
	return load(Checks.ADDON + type + ".cs")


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


# The hurtbox starts as a copy of the body's own shape, or else covers the drawn body.
func _make_hurt_shape(body_shape: CollisionShape2D, body: Rect2) -> CollisionShape2D:
	if not body_shape:
		return _make_box(body.size, body.get_center())
	var node := _make_box(Vector2.ONE, Vector2.ZERO)
	# A copy, so that resizing it does not resize the body.
	node.shape = body_shape.shape.duplicate()
	node.transform = body_shape.transform
	return node


# From the middle of the body to as far as the attack animations are drawn, facing
# right, or one body length ahead when there are none. The hitbox itself is moved,
# not its shape, so turning around only has to mirror its position.
func _place_in_front(hitbox: Area2D, target: Node, sprite: Node2D, body: Rect2) -> void:
	var middle := body.get_center().x
	var length := maxf(body.size.x, body.size.y)
	var area := Rect2(middle, body.position.y, length, body.size.y)
	var drawn := _attack_art(target, sprite)
	if drawn.end.x > middle:
		area = Rect2(middle, drawn.position.y, drawn.end.x - middle, drawn.size.y)
	hitbox.position = area.get_center().round()
	hitbox.add_child(_make_box(area.size, Vector2.ZERO))


func _make_box(size: Vector2, position: Vector2) -> CollisionShape2D:
	var node := CollisionShape2D.new()
	node.name = "CollisionShape2D"
	node.shape = RectangleShape2D.new()
	node.shape.size = size.round().max(Vector2.ONE)
	node.position = position.round()
	return node


# Where the body is, relative to target: its own shape, else what the sprite draws.
func _body_rect(target: Node, body_shape: CollisionShape2D, sprite: Node2D) -> Rect2:
	if body_shape:
		return body_shape.transform * body_shape.shape.get_rect()
	var drawn := Rect2()
	if sprite is AnimatedSprite2D and sprite.sprite_frames:
		var frames: SpriteFrames = sprite.sprite_frames
		if frames.has_animation(&"idle") and frames.get_frame_count(&"idle") > 0:
			drawn = _drawn_rect(target, sprite, frames.get_frame_texture(&"idle", 0), true)
		elif frames.has_animation(sprite.animation):
			drawn = _drawn_rect(target, sprite, frames.get_frame_texture(sprite.animation, sprite.frame), true)
	elif sprite is Sprite2D and sprite.hframes * sprite.vframes == 1 and not sprite.region_enabled:
		drawn = _drawn_rect(target, sprite, sprite.texture, true)
	return drawn if drawn.has_area() else Rect2(-20, -20, 40, 40)


# Everything drawn by the animations with "attack" in their name.
func _attack_art(target: Node, sprite: Node2D) -> Rect2:
	var result := Rect2()
	if not sprite is AnimatedSprite2D or not sprite.sprite_frames:
		return result
	var frames: SpriteFrames = sprite.sprite_frames
	for animation in frames.get_animation_names():
		if not "attack" in animation.to_lower():
			continue
		for i in frames.get_frame_count(animation):
			var drawn := _drawn_rect(target, sprite, frames.get_frame_texture(animation, i), false)
			if drawn.has_area():
				result = result.merge(drawn) if result.has_area() else drawn
	return result


# The part of a sprite's texture that is not transparent, relative to target.
func _drawn_rect(target: Node, sprite: Node2D, texture: Texture2D, body_only: bool) -> Rect2:
	var image := texture.get_image() if texture else null
	if not image or image.is_empty():
		return Rect2()
	if image.is_compressed() and image.decompress() != OK:
		return Rect2()
	var used := image.get_used_rect()
	if not used.has_area():
		return Rect2()
	if body_only:
		used = _without_thin_parts(image, used)

	var size := Vector2(image.get_size())
	var rect := Rect2(used)
	if sprite.flip_h:
		rect.position.x = size.x - rect.end.x
	if sprite.flip_v:
		rect.position.y = size.y - rect.end.y
	rect.position += sprite.offset
	if sprite.centered:
		rect.position -= size / 2.0
	var to_target := Transform2D.IDENTITY
	var node: Node = sprite
	while node is Node2D and node != target:
		to_target = node.transform * to_target
		node = node.get_parent()
	return to_target * rect


# Cuts away the sides where little is drawn, such as a sword or an outstretched arm.
func _without_thin_parts(image: Image, used: Rect2i) -> Rect2i:
	# Large art is sampled, so that this stays instant.
	var step := maxi(1, maxi(used.size.x, used.size.y) / 128)
	var columns: Array[int] = []
	for x in range(used.position.x, used.end.x, step):
		var count := 0
		for y in range(used.position.y, used.end.y, step):
			if image.get_pixel(x, y).a > 0.5:
				count += 1
		columns.append(count)
	var enough: int = columns.max() / 2
	var first := 0
	var last := columns.size() - 1
	while first < last and columns[first] < enough:
		first += 1
	while last > first and columns[last] < enough:
		last -= 1
	var left := used.position.x + first * step
	var right := mini(used.position.x + (last + 1) * step, used.end.x)
	return Rect2i(left, used.position.y, right - left, used.size.y)
