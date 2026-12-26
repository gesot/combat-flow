extends RefCounted
# Helpers shared by the combat nodes.


## The first direct child of a type, such as CombatHealth.
static func find(parent: Node, type: Variant) -> Node:
	for child in parent.get_children():
		if is_instance_of(child, type):
			return child
	return null


static func find_all(root: Node, type: Variant) -> Array[Node]:
	var result: Array[Node] = []
	for child in root.get_children():
		if is_instance_of(child, type):
			result.append(child)
		result.append_array(find_all(child, type))
	return result


## Listens to one hurtbox, or to every hurtbox under root when none is given.
static func connect_hurt(listener: Node, hurtbox: CombatHurtbox, root: Node, method: Callable) -> void:
	var hurtboxes: Array[Node] = []
	if hurtbox:
		hurtboxes.append(hurtbox)
	else:
		hurtboxes = find_all(root, CombatHurtbox)

	if hurtboxes.is_empty():
		warn(listener, "Found no CombatHurtbox to listen to.")
	for found: CombatHurtbox in hurtboxes:
		found.hurt.connect(method)


## Average position of an area's enabled shapes, since the area itself often sits at the character's feet.
static func shape_center(area: Area2D) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for shape in shapes(area):
		if not shape.get(&"disabled"):
			sum += shape.global_position
			count += 1
	return sum / count if count > 0 else area.global_position


## The CollisionShape2D and CollisionPolygon2D children of an area.
static func shapes(area: Area2D) -> Array[Node2D]:
	var result: Array[Node2D] = []
	for child in area.get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			result.append(child)
	return result


## The last physics tick whose overlaps may not include a change made right now.
## Outside a physics tick, the change only takes effect during the next one.
static func stale_until() -> int:
	return Engine.get_physics_frames() + (0 if Engine.is_in_physics_frame() else 1)


static func warn(node: Node, message: String) -> void:
	var type: String = node.get_script().get_global_name()
	push_warning("[%s] %s: %s" % [type, node.get_path() if node.is_inside_tree() else NodePath(node.name), message])
