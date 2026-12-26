@tool
extends EditorPlugin
# Drives the "Add Combat Setup" menu in a real editor and then quits it. Run by
# tools/test_editor.sh in a temporary project, never enabled in this one.

const Setup := preload("res://addons/combat_flow/editor/combat_flow_plugin.gd")
const ALL := ["CombatHealth", "CombatHurtbox", "CombatHitbox", "CombatComboController", "CombatKnockback", "CombatFlash"]

var _failed := 0
var _path := ""
var _scenes := 0
var _setup: Setup


func _enter_tree() -> void:
	_run.call_deferred()


func _run() -> void:
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	await _wait(30)
	for node in get_parent().get_children():
		if node is Setup:
			_setup = node
	_check(_setup != null, "the plugin is running")
	if _setup:
		if OS.get_environment("EXPECT_UNBUILT"):
			await _test_unbuilt()
		else:
			await _test_player()
			await _test_reopened()
			await _test_keeps_existing()
			await _test_breakable()
			await _test_character_without_shape()
			await _test_fits_the_art()
			await _test_checks()
			await _test_refusals()
	print("EDITOR TESTS: %d failed" % _failed)
	get_tree().quit(mini(_failed, 100))


func _test_unbuilt() -> void:
	var root := await _open(_character())
	await _choose(Setup.Kind.PLAYER, root)
	_check("needs a build" in _setup._dialog.dialog_text, "asks for a build")
	_equal(2, root.get_child_count(), "nothing added")
	var combo := Node.new()
	combo.set_script(load("res://addons/combat_flow/CombatComboController.cs"))
	_check("Press Build" in "".join(Setup.Checks.problems(combo)), "the inspector asks for a build")
	combo.free()


func _test_player() -> void:
	var root := await _open(_character())
	await _choose(Setup.Kind.PLAYER, root)
	print(_setup._dialog.dialog_text)
	_equal(["Shape", "Sprite"] + ALL, _names(root), "nodes")
	var combo := root.get_node("CombatComboController")
	_check(combo.get("Hitbox") == root.get_node("CombatHitbox"), "combo has the hitbox")
	_check(combo.get("Sprite") == root.get_node("Sprite"), "combo has the sprite")
	_equal(&"attack", combo.get("InputAction"), "input action")
	_check(root.get_node("CombatKnockback").get("ComboController") == combo, "knockback has the combo")
	_check(root.get_node("CombatFlash").get("Target") == root.get_node("Sprite"), "flash has the sprite")
	_check(root.get_node("CombatHitbox").get("FlipWith") == root.get_node("Sprite"), "hitbox turns with the sprite")
	_equal(1, root.get_node("CombatHurtbox").get("Team"), "team")
	_equal(1, root.get_node("CombatHitbox").get("Team"), "team")
	var body: CollisionShape2D = root.get_node("Shape")
	var hurt: CollisionShape2D = root.get_node("CombatHurtbox/CollisionShape2D")
	_check(hurt.shape != body.shape and hurt.shape.size == body.shape.size and hurt.position == body.position, "hurtbox copies the body")
	_check(root.get_node("CombatHitbox").position.x > 0, "hitbox in front")
	_check(not "Note:" in _setup._dialog.dialog_text, "no note when the body has a shape")

	var undo := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(root))
	undo.undo()
	_equal(["Shape", "Sprite"], _names(root), "one undo removes it all")
	undo.redo()
	_equal(["Shape", "Sprite"] + ALL, _names(root), "redo")
	_check(combo.get("Hitbox") == root.get_node("CombatHitbox"), "links after redo")

	await _choose(Setup.Kind.PLAYER, root)
	_check("Nothing was added" in _setup._dialog.dialog_text, "a second time adds nothing")
	_equal(8, root.get_child_count(), "no duplicates")
	EditorInterface.save_scene()
	# Kept for the game to run, see run_check.gd.
	DirAccess.copy_absolute(_path, "res://player.tscn")


func _test_reopened() -> void:
	# Godot 4.6.2 crashes when a script reloads a scene that has undo history and a selected node.
	EditorInterface.get_selection().clear()
	await _wait(5)
	EditorInterface.reload_scene_from_path(_path)
	await _wait(5)
	var root := EditorInterface.get_edited_scene_root()
	_equal(8, root.get_child_count(), "saved with the scene")
	_check(root.get_node("CombatComboController").get("Hitbox") == root.get_node("CombatHitbox"), "link saved")
	_check(root.get_node("CombatHitbox").get_child_count() == 1, "shape saved")


func _test_keeps_existing() -> void:
	var body := _character()
	var hurtbox := Area2D.new()
	hurtbox.set_script(load("res://addons/combat_flow/CombatHurtbox.cs"))
	hurtbox.name = "MyHurtbox"
	hurtbox.set("Team", 7)
	body.add_child(hurtbox)
	hurtbox.owner = body
	var root := await _open(body)
	await _choose(Setup.Kind.ENEMY, root)
	_equal(8, root.get_child_count(), "only the missing five are added")
	_check(root.has_node("MyHurtbox") and not root.has_node("CombatHurtbox"), "keeps the hurtbox")
	_equal(7, root.get_node("CombatHitbox").get("Team"), "joins the existing team")
	_check(not root.get_node("CombatComboController").get("InputAction"), "enemies have no button")


func _test_breakable() -> void:
	var root := await _open(StaticBody2D.new())
	await _choose(Setup.Kind.BREAKABLE, root)
	_equal(["CombatHealth", "CombatHurtbox"], _names(root), "nodes")
	_equal(0, root.get_node("CombatHurtbox").get("Team"), "no team")
	_check("pass through" in _setup._dialog.dialog_text, "says that the body has no shape")
	_equal(Vector2(40, 40), root.get_node("CombatHurtbox/CollisionShape2D").shape.size, "a default shape when there is nothing to fit")


func _test_character_without_shape() -> void:
	var root := await _open(CharacterBody2D.new())
	await _choose(Setup.Kind.PLAYER, root)
	print(_setup._dialog.dialog_text)
	_check("cannot stand on floors" in _setup._dialog.dialog_text, "says that the character has no shape")
	await _choose(Setup.Kind.PLAYER, root)
	_check("cannot stand on floors" in _setup._dialog.dialog_text, "still says so when nothing is added")


# 100x100 art drawn at double size: a 20x50 body with its feet 10 above the bottom
# edge, a thin sword behind it, and an attack that reaches x = 90.
func _test_fits_the_art() -> void:
	var body := Rect2i(40, 40, 20, 50)
	var frames := SpriteFrames.new()
	frames.add_animation("idle")
	frames.add_frame("idle", _art([body, Rect2i(10, 60, 30, 4)]))
	frames.add_animation("Attack_1")
	frames.add_frame("Attack_1", _art([body]))
	frames.add_frame("Attack_1", _art([body, Rect2i(60, 30, 30, 8)]))
	for flipped in [false, true]:
		var character := CharacterBody2D.new()
		var sprite := AnimatedSprite2D.new()
		sprite.name = "Sprite"
		sprite.sprite_frames = frames
		sprite.animation = "idle"
		sprite.position = Vector2(0, -80)
		sprite.scale = Vector2(2, 2)
		sprite.flip_h = flipped
		character.add_child(sprite)
		sprite.owner = character
		var root := await _open(character)
		await _choose(Setup.Kind.PLAYER, root)
		var hurt: CollisionShape2D = root.get_node("CombatHurtbox/CollisionShape2D")
		_equal([Vector2(40, 100), Vector2(0, -50)], [hurt.shape.size, hurt.position], "hurtbox fits the body, not the sword")
		var hitbox: Area2D = root.get_node("CombatHitbox")
		var size: Vector2 = hitbox.get_child(0).shape.size
		if not flipped:
			# From the middle to 80 ahead, and from the raised sword down to the feet.
			_equal([Vector2(80, 120), Vector2(40, -60)], [size, hitbox.position], "hitbox fits the attacks")


func _test_checks() -> void:
	var root := await _open(_character())
	await _choose(Setup.Kind.PLAYER, root)
	var combo := root.get_node("CombatComboController")
	var hitbox: Area2D = root.get_node("CombatHitbox")
	_problems(root, ["CombatComboController: Attacks is empty"], "a new setup only lacks attacks")

	var frames := SpriteFrames.new()
	frames.add_animation("slash")
	frames.set_animation_loop("slash", false)
	for i in 3:
		frames.add_frame("slash", _art([]))
	root.get_node("Sprite").sprite_frames = frames
	var attack := Resource.new()
	attack.set_script(load("res://addons/combat_flow/CombatAttack.cs"))
	var attacks: Array = combo.get("Attacks").duplicate()
	attacks.append(attack)
	combo.set("Attacks", attacks)
	_problems(root, ["Attack 0: choose an Animation"], "no animation")
	attack.set("Animation", &"typo")
	_problems(root, ["Attack 0: there is no animation \"typo\""], "wrong animation")
	attack.set("Animation", &"slash")
	_problems(root, [], "all good")
	frames.set_animation_loop("slash", true)
	attack.set("ActiveStart", 3)
	attack.set("HitboxShape", &"Heavy")
	combo.set("InputAction", &"nope")
	_problems(root, ["no \"nope\" action", "turn looping off", "ends on frame 2", "no collision shape named \"Heavy\""], "several at once")
	hitbox.collision_mask = 0
	hitbox.set("StartActive", true)
	hitbox.set("FlipWith", root)
	root.get_node("CombatHurtbox").monitorable = false
	root.get_node("CombatHurtbox").name = "Renamed"
	_check(Setup.Checks.scene_problems(root).size() == 8, "hitbox and hurtbox: %s" % Setup.Checks.scene_problems(root))
	root.get_node("Renamed").free()
	_check("so it never reacts" in "\n".join(Setup.Checks.problems(root.get_node("CombatKnockback"))), "knockback without a hurtbox")
	_check("so it never reacts" in "\n".join(Setup.Checks.problems(root.get_node("CombatFlash"))), "flash without a hurtbox")

	await _choose(Setup.CHECK_SCENE, root)
	_check("Collision Mask is empty" in _setup._dialog.dialog_text, "menu lists the problems")

	# The inspector shows them, and stops when they are fixed.
	EditorInterface.edit_node(hitbox)
	await _wait(5)
	var label: Label = EditorInterface.get_inspector().find_child("CombatWarnings", true, false)
	_check(label != null and label.visible and "Collision Mask is empty" in label.text, "inspector warns")
	hitbox.collision_mask = 1
	hitbox.set("StartActive", false)
	hitbox.set("FlipWith", null)
	label = EditorInterface.get_inspector().find_child("CombatWarnings", true, false)
	label._refresh()
	_check(not label.visible, "and stops when fixed")


func _problems(root: Node, expected: Array, what: String) -> void:
	var found := Setup.Checks.scene_problems(root)
	var ok := found.size() == expected.size()
	for i in mini(found.size(), expected.size()):
		ok = ok and expected[i] in found[i]
	_check(ok, "%s: %s" % [what, found])


func _art(parts: Array) -> ImageTexture:
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	for part: Rect2i in parts:
		image.fill_rect(part, Color.WHITE)
	return ImageTexture.create_from_image(image)


func _test_refusals() -> void:
	var level := Node2D.new()
	var player: Node = load("res://player.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	level.add_child(player)
	player.owner = level
	var root := await _open(level)
	await _choose(Setup.Kind.PLAYER, root)
	_check("CharacterBody2D" in _setup._dialog.dialog_text, "needs a character")
	await _choose(Setup.Kind.PLAYER, root.get_child(0))
	_check("another scene" in _setup._dialog.dialog_text, "not on an instance")
	await _choose(Setup.Kind.PLAYER, null)
	_check("Select one node" in _setup._dialog.dialog_text, "needs a selection")


func _character() -> Node:
	var body := CharacterBody2D.new()
	var shape := CollisionShape2D.new()
	shape.name = "Shape"
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(30, 72)
	shape.position = Vector2(0, -36)
	body.add_child(shape)
	var sprite := AnimatedSprite2D.new()
	sprite.name = "Sprite"
	body.add_child(sprite)
	for child in body.get_children():
		child.owner = body
	return body


func _open(root: Node) -> Node:
	root.name = "Root"
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	_scenes += 1
	_path = "res://test_%d.tscn" % _scenes
	ResourceSaver.save(scene, _path)
	EditorInterface.open_scene_from_path(_path)
	await _wait(5)
	return EditorInterface.get_edited_scene_root()


func _choose(kind: int, node: Node) -> void:
	EditorInterface.get_selection().clear()
	if node:
		EditorInterface.get_selection().add_node(node)
	await _wait(2)
	_setup._menu.get_popup().id_pressed.emit(kind)
	await _wait(2)
	_setup._dialog.hide()


func _names(root: Node) -> Array:
	return root.get_children().map(func(child: Node) -> String: return child.name)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _equal(expected: Variant, actual: Variant, what: String) -> void:
	_check(expected == actual, "%s: expected %s, got %s" % [what, expected, actual])


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print("%s %s" % ["PASS" if ok else "FAIL", what])
