extends Node
# Runs the character that the editor test built, to prove the result works in a
# game: press the attack button and see a target lose health.


func _ready() -> void:
	var player: Node2D = load("res://player.tscn").instantiate()
	var frames := SpriteFrames.new()
	frames.add_animation("attack")
	frames.set_animation_loop("attack", false)
	frames.set_animation_speed("attack", 20)
	for i in 6:
		frames.add_frame("attack", PlaceholderTexture2D.new())
	player.get_node("Sprite").sprite_frames = frames
	var attack: Resource = load("res://addons/combat_flow/CombatAttack.cs").new()
	attack.Animation = "attack"
	attack.ActiveStart = 1
	attack.ActiveEnd = 4
	player.get_node("CombatComboController").Attacks.append(attack)
	add_child(player)

	var target := StaticBody2D.new()
	target.position = Vector2(50, -36)
	var health: Node = load("res://addons/combat_flow/CombatHealth.cs").new()
	target.add_child(health)
	var hurtbox: Area2D = load("res://addons/combat_flow/CombatHurtbox.cs").new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	hurtbox.add_child(shape)
	target.add_child(hurtbox)
	add_child(target)

	await get_tree().create_timer(0.1).timeout
	var press := InputEventAction.new()
	press.action = "attack"
	press.pressed = true
	Input.parse_input_event(press)
	await get_tree().create_timer(0.6).timeout
	var ok: bool = health.Current == health.MaxHealth - 1
	print("%s the button attacks and the target is hit once (health %d of %d)" % ["PASS" if ok else "FAIL", health.Current, health.MaxHealth])
	get_tree().quit(0 if ok else 1)
