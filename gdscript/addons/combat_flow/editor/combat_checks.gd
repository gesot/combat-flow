@tool
extends RefCounted
# Finds setup mistakes while editing. It only reads the scene.

const ADDON := "res://addons/combat_flow/"


## The addon script of a class, such as CombatHealth.
static func script_of(type: String) -> Script:
	return load(ADDON + type.to_snake_case() + ".gd")


## True if the node or resource has this addon script, or one that extends it.
static func is_type(object: Object, type: String) -> bool:
	var wanted: Script = script_of(type)
	var script: Script = object.get_script()
	while script:
		if script == wanted:
			return true
		script = script.get_base_script()
	return false


static func find(parent: Node, type: String) -> Node:
	for child in parent.get_children():
		if is_type(child, type):
			return child
		var found := find(child, type)
		if found:
			return found
	return null


## What is wrong with one node. Empty for nodes that are fine or not from the addon.
static func problems(node: Node) -> PackedStringArray:
	if not node.get_script():
		return []
	var checks := {
		"CombatComboController": _combo,
		"CombatHitbox": _hitbox,
		"CombatHurtbox": _hurtbox,
		"CombatKnockback": _knockback,
		"CombatFlash": _flash,
	}
	for type: String in checks:
		if is_type(node, type):
			return checks[type].call(node)
	return []


## Problems in a whole scene, one line each.
static func scene_problems(root: Node) -> PackedStringArray:
	var result: PackedStringArray = []
	_collect(root, root, result)
	return result


static func _collect(node: Node, root: Node, result: PackedStringArray) -> void:
	for problem in problems(node):
		result.append("%s: %s" % [root.name if node == root else root.get_path_to(node), problem])
	for child in node.get_children():
		_collect(child, root, result)


static func _combo(node: Node) -> PackedStringArray:
	var result: PackedStringArray = []
	var sprite: AnimatedSprite2D = node.get("sprite")
	var player: AnimationPlayer = node.get("player")
	if not sprite and not player:
		result.append("Set Sprite or Player, or attacks cannot play.")
	if not node.get("hitbox"):
		result.append("Set Hitbox, or attacks do no damage.")

	var action: String = node.get("input_action")
	if action and not ProjectSettings.has_setting("input/" + action):
		result.append("There is no \"%s\" action. Add it in Project Settings > Input Map." % action)

	var attacks: Array = node.get("attacks")
	if attacks.is_empty():
		result.append("Attacks is empty. Add one CombatAttack for each hit of the combo.")
	for i in attacks.size():
		if attacks[i]:
			for problem in _attack(node, attacks[i], sprite, player):
				result.append("Attack %d: %s" % [i, problem])
		else:
			result.append("Attack %d is an empty slot." % i)
	return result


static func _attack(combo: Node, attack: Resource, sprite: AnimatedSprite2D, player: AnimationPlayer) -> PackedStringArray:
	var result: PackedStringArray = []
	var animation: StringName = attack.get("animation")
	var last_frame := -1
	var loops := false
	var exists := true
	if sprite:
		var frames := sprite.sprite_frames
		exists = frames != null and frames.has_animation(animation)
		if exists:
			last_frame = frames.get_frame_count(animation) - 1
			loops = frames.get_animation_loop(animation)
	elif player:
		exists = player.has_animation(animation)
		if exists:
			var played := player.get_animation(animation)
			last_frame = floori(played.length * combo.get("player_fps") + 0.001)
			loops = played.loop_mode != Animation.LOOP_NONE

	if not animation:
		result.append("choose an Animation.")
	elif not exists:
		result.append("there is no animation \"%s\"." % animation)
	elif loops:
		result.append("turn looping off for the animation \"%s\"." % animation)

	var start: int = attack.get("active_start")
	if last_frame >= 0 and start > last_frame:
		result.append("Active Start is %d, but \"%s\" ends on frame %d, so it cannot hit." % [start, animation, last_frame])

	var shape: StringName = attack.get("hitbox_shape")
	var hitbox: Node = combo.get("hitbox")
	if shape and hitbox and not hitbox.get_children().any(func(child: Node) -> bool:
			return child.name == shape and (child is CollisionShape2D or child is CollisionPolygon2D)):
		result.append("%s has no collision shape named \"%s\"." % [hitbox.name, shape])
	return result


static func _hitbox(node: Area2D) -> PackedStringArray:
	var result: PackedStringArray = []
	var flip: Node = node.get("flip_with")
	if flip and not (flip is AnimatedSprite2D or flip is Sprite2D):
		result.append("Flip With must be an AnimatedSprite2D or a Sprite2D.")
	if node.get("start_active") and not node.get("default_attack"):
		result.append("Start Active is on, but Default Attack is empty.")
	if not node.monitoring:
		result.append("Monitoring is off, so it cannot hit anything.")
	if node.collision_mask == 0:
		result.append("Collision Mask is empty, so it cannot hit anything.")
	return result


static func _hurtbox(node: Area2D) -> PackedStringArray:
	var result: PackedStringArray = []
	if not node.monitorable:
		result.append("Monitorable is off, so nothing can hit it.")
	if node.collision_layer == 0:
		result.append("Collision Layer is empty, so nothing can hit it.")
	return result


static func _knockback(node: Node) -> PackedStringArray:
	var body: Node = node.get("body")
	if not body:
		body = node.get_parent()
	if not body is CharacterBody2D:
		return ["Put it directly under a CharacterBody2D, or set Body."]
	if not node.get("hurtbox") and not find(body, "CombatHurtbox"):
		return ["There is no CombatHurtbox under %s, so it never reacts." % body.name]
	return []


static func _flash(node: Node) -> PackedStringArray:
	var result: PackedStringArray = []
	var parent := node.get_parent()
	if not node.get("target") and not parent is CanvasItem:
		result.append("Set Target to what should be tinted, such as the sprite.")
	if not node.get("hurtbox") and not (parent and find(parent, "CombatHurtbox")):
		result.append("There is no CombatHurtbox next to it, so it never reacts.")
	return result
