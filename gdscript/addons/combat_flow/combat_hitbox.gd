class_name CombatHitbox
extends Area2D
## The area that deals hits. Overlaps only count while an attack is active.

signal hit_landed(hit: CombatHit)

## The target was invulnerable.
signal hit_blocked(hit: CombatHit)

const Util := preload("combat_util.gd")

## The same non-zero team cannot hurt itself. 0 hits and is hit by everyone.
@export var team := 0

## Who is attacking. It is never hit by this box, and knockback points away from it.
## When empty: the nearest parent that is a physics body or has a CombatHealth, else this box.
## Set it yourself for projectiles.
@export var attacker: Node

## Used by start_active and by [method activate] without an attack.
@export var default_attack: CombatAttack

## Always dangerous from the start, for spikes and contact damage. Usually paired with rehit_interval.
@export var start_active := false

## Seconds before the same target can be hit again. 0 means once per activation.
@export_range(0, 5, 0.05, "or_greater", "suffix:s") var rehit_interval := 0.0

## Optional. An AnimatedSprite2D or Sprite2D. Whenever its flip_h changes, this box moves to the
## other side of its parent. Place the box to match the sprite as it is in the scene. Leave
## empty if your script already moves the box.
@export var flip_with: Node2D

## Read only.
var is_active: bool:
	get:
		return _current != null

# Usually one entry. A closed window stays queued until it has been checked
# once, so even a window shorter than a physics tick can hit.
var _activations: Array[Activation] = []
var _current: Activation
var _warned_monitoring := false
var _flipped := false
var _warned_shape: StringName = &""

# Whether the scene had each shape disabled, from before an attack first chose its own.
var _scene_shapes := {}
var _shape_chosen := false


class Activation:
	var attack: CombatAttack
	var stale_until := 0
	var checked := false
	var closed := false
	var time := 0.0
	var hit_at := {}


func _ready() -> void:
	_flipped = _sprite_flipped()
	if flip_with and not (flip_with is AnimatedSprite2D or flip_with is Sprite2D):
		Util.warn(self, "flip_with must be an AnimatedSprite2D or a Sprite2D.")
	if start_active:
		activate()


func _exit_tree() -> void:
	_activations.clear()
	_current = null


func _enter_tree() -> void:
	if start_active and is_node_ready():
		activate()


## Starts dealing damage. Every call is a fresh activation that can hit each target again.
func activate(attack: CombatAttack = null) -> void:
	deactivate()
	if not attack:
		attack = default_attack
	if not attack:
		Util.warn(self, "activate was called without an attack and default_attack is empty.")
		return

	_follow_flip()
	_use_shape(attack.hitbox_shape)
	_current = Activation.new()
	_current.attack = attack
	_current.stale_until = Util.stale_until()
	_activations.append(_current)


func deactivate() -> void:
	if _current:
		_current.closed = true
		_current = null


func _physics_process(delta: float) -> void:
	_follow_flip()
	if _activations.is_empty():
		return

	# Copied because signal handlers may activate or deactivate this box.
	for activation: Activation in _activations.duplicate():
		# Overlaps are only up to date from the tick after the activation.
		if Engine.get_physics_frames() <= activation.stale_until:
			continue
		if not activation.closed or not activation.checked:
			activation.checked = true
			activation.time += delta
			if not _check(activation):
				return
	_activations = _activations.filter(func(a: Activation) -> bool: return not (a.closed and a.checked))


# The sprite's side, or the last known one when there is no sprite.
func _sprite_flipped() -> bool:
	if is_instance_valid(flip_with) and (flip_with is AnimatedSprite2D or flip_with is Sprite2D):
		return flip_with.flip_h
	return _flipped


# Mirrors the box and everything in it. A negative scale would be simpler,
# but Godot's physics does not support it.
func _follow_flip() -> void:
	var flipped := _sprite_flipped()
	if flipped == _flipped:
		return
	_flipped = flipped

	_mirror(self)
	for shape in Util.shapes(self):
		_mirror(shape)
		if shape is CollisionPolygon2D:
			var points: PackedVector2Array = shape.polygon
			for i in points.size():
				points[i].x = -points[i].x
			shape.polygon = points

	# What overlapped on the old side must not be hit.
	for activation in _activations:
		if not activation.closed:
			activation.stale_until = Util.stale_until()


func _mirror(node: Node2D) -> void:
	node.position.x = -node.position.x
	node.rotation = -node.rotation


# Leaves the shapes alone until an attack asks for one, so a script may still switch them.
func _use_shape(shape_name: StringName) -> void:
	var wanted: Node2D = null
	if shape_name:
		for shape in Util.shapes(self):
			if shape.name == shape_name:
				wanted = shape
		if not wanted and _warned_shape != shape_name:
			Util.warn(self, "Has no collision shape named '%s'. The attack uses the shapes as set in the scene." % shape_name)
			_warned_shape = shape_name

	if not wanted and not _shape_chosen:
		return
	_shape_chosen = wanted != null
	for shape in Util.shapes(self):
		if not _scene_shapes.has(shape):
			_scene_shapes[shape] = shape.get(&"disabled")
		# Deferred, because an attack may start from a physics signal. It still happens before the next physics step.
		shape.set_deferred(&"disabled", shape != wanted if wanted else _scene_shapes[shape])


# False when a signal handler freed this box, which must then not be touched again.
func _check(activation: Activation) -> bool:
	if not monitoring:
		if not _warned_monitoring:
			Util.warn(self, "Monitoring is off, so nothing can be hit. Use activate and deactivate instead.")
		_warned_monitoring = true
		return true

	var from := _resolve_attacker()
	var targets := _find_targets(from)
	for id: int in targets:
		# An earlier hit this tick may have freed this one.
		if not is_instance_valid(targets[id]) or not targets[id].is_inside_tree():
			continue
		var hurtbox: CombatHurtbox = targets[id]
		if activation.hit_at.has(id) and (rehit_interval <= 0.0
				or activation.time - activation.hit_at[id] < rehit_interval - 0.0001):
			continue

		var hit := _create_hit(activation.attack, from, hurtbox)
		var result := hurtbox.receive_hit(hit)
		# A handler may have freed the attacker, and this box with it.
		if not is_instance_valid(self):
			return false
		if not is_instance_valid(from):
			return true
		if result == CombatHit.Result.IGNORED:
			continue

		activation.hit_at[id] = activation.time
		if result == CombatHit.Result.BLOCKED:
			hit_blocked.emit(hit)
			if not is_instance_valid(self):
				return false
			continue

		hit_landed.emit(hit)
		CombatHitstop.request(activation.attack.hitstop)
		if not is_instance_valid(self):
			return false
		if not is_instance_valid(from):
			return true
	return true


# One hurtbox per target. When several overlap, a vulnerable one wins, then
# the one with the highest multiplier, so results never depend on node order.
func _find_targets(from: Node) -> Dictionary:
	var targets := {}
	for area in get_overlapping_areas():
		var hurtbox := area as CombatHurtbox
		if not hurtbox or from == hurtbox or from.is_ancestor_of(hurtbox):
			continue
		if team != 0 and team == hurtbox.team:
			continue

		var health := hurtbox._resolve_health()
		if health and health._just_revived():
			continue
		var id := health.get_instance_id() if health else hurtbox.get_entity().get_instance_id()
		if not targets.has(id) or _is_better(hurtbox, targets[id]):
			targets[id] = hurtbox
	return targets


func _is_better(a: CombatHurtbox, b: CombatHurtbox) -> bool:
	if a.invulnerable != b.invulnerable:
		return b.invulnerable
	return a.damage_multiplier > b.damage_multiplier


func _create_hit(attack: CombatAttack, from: Node, hurtbox: CombatHurtbox) -> CombatHit:
	var box_center := Util.shape_center(self)
	var target_center := Util.shape_center(hurtbox)
	var entity := hurtbox.get_entity()
	var start: Vector2 = from.global_position if from is Node2D and from != self else box_center
	var end: Vector2 = entity.global_position if entity is Node2D and from != self else target_center

	var hit := CombatHit.new()
	hit.attack = attack
	hit.damage = attack.damage
	hit.attacker = from
	hit.target = hurtbox
	hit.team = team
	hit.position = (box_center + target_center) / 2.0
	hit.knockback = CombatHit.resolve_knockback(attack, start, end, box_center - start)
	return hit


func _resolve_attacker() -> Node:
	if is_instance_valid(attacker):
		return attacker
	var node := get_parent()
	while node:
		if node is PhysicsBody2D or Util.find(node, CombatHealth):
			return node
		node = node.get_parent()
	return self
