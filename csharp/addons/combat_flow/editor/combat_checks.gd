@tool
extends RefCounted
# Finds setup mistakes while editing. It only reads the scene.
#
# The nodes could show the usual yellow triangle instead, but for that they would
# have to run in the editor as [Tool] scripts. Godot then drops references to any
# class a user has derived from them, and saves the scene without those.

const ADDON := "res://addons/combat_flow/"

# The newest setting of each class. One that is missing means that the last build
# is older than the addon's files, as happens after an update.
const NEWEST := {
	"CombatComboController": "InputAction",
	"CombatHitbox": "FlipWith",
	"CombatAttack": "HitboxShape",
}


## True if the node or resource has this addon script, or one that extends it.
static func is_type(object: Object, type: String) -> bool:
	var wanted: Script = load(ADDON + type + ".cs")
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


## Godot only knows the settings that were there at the last build.
static func is_built() -> bool:
	for type: String in NEWEST:
		var script: Script = load(ADDON + type + ".cs")
		if not script or not script.get_script_property_list().any(
				func(property: Dictionary) -> bool: return property.name == NEWEST[type]):
			return false
	return true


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
			if not is_built():
				return ["The C# project needs a build. Press Build (the hammer, top right). If this message stays, use Rebuild Project in the MSBuild panel at the bottom."]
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
	var sprite: AnimatedSprite2D = node.get("Sprite")
	var player: AnimationPlayer = node.get("Player")
	if not sprite and not player:
		result.append("Set Sprite or Player, or attacks cannot play.")
	if not node.get("Hitbox"):
		result.append("Set Hitbox, or attacks do no damage.")

	var action: String = node.get("InputAction")
	if action and not ProjectSettings.has_setting("input/" + action):
		result.append("There is no \"%s\" action. Add it in Project Settings > Input Map." % action)

	var attacks: Array = node.get("Attacks")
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
	var animation: StringName = attack.get("Animation")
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
			last_frame = floori(played.length * combo.get("PlayerFps") + 0.001)
			loops = played.loop_mode != Animation.LOOP_NONE

	if not animation:
		result.append("choose an Animation.")
	elif not exists:
		result.append("there is no animation \"%s\"." % animation)
	elif loops:
		result.append("turn looping off for the animation \"%s\"." % animation)

	var start: int = attack.get("ActiveStart")
	if last_frame >= 0 and start > last_frame:
		result.append("Active Start is %d, but \"%s\" ends on frame %d, so it cannot hit." % [start, animation, last_frame])

	var shape: StringName = attack.get("HitboxShape")
	var hitbox: Node = combo.get("Hitbox")
	if shape and hitbox and not hitbox.get_children().any(func(child: Node) -> bool:
			return child.name == shape and (child is CollisionShape2D or child is CollisionPolygon2D)):
		result.append("%s has no collision shape named \"%s\"." % [hitbox.name, shape])
	return result


static func _hitbox(node: Area2D) -> PackedStringArray:
	var result: PackedStringArray = []
	var flip: Node = node.get("FlipWith")
	if flip and not (flip is AnimatedSprite2D or flip is Sprite2D):
		result.append("Flip With must be an AnimatedSprite2D or a Sprite2D.")
	if node.get("StartActive") and not node.get("DefaultAttack"):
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
	var body: Node = node.get("Body")
	if not body:
		body = node.get_parent()
	if not body is CharacterBody2D:
		return ["Put it directly under a CharacterBody2D, or set Body."]
	if not node.get("Hurtbox") and not find(body, "CombatHurtbox"):
		return ["There is no CombatHurtbox under %s, so it never reacts." % body.name]
	return []


static func _flash(node: Node) -> PackedStringArray:
	var result: PackedStringArray = []
	var parent := node.get_parent()
	if not node.get("Target") and not parent is CanvasItem:
		result.append("Set Target to what should be tinted, such as the sprite.")
	if not node.get("Hurtbox") and not (parent and find(parent, "CombatHurtbox")):
		result.append("There is no CombatHurtbox next to it, so it never reacts.")
	return result
