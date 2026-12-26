extends RefCounted
# Small throwaway visuals for the demo.


static func spark(parent: Node, position: Vector2, heavy: bool) -> void:
	for i in 14 if heavy else 7:
		var size := 6.0 if randf() < 0.4 else 4.0
		var pixel := _box(Vector2(size, size) / 2.0)
		pixel.color = Color("ffb873") if i % 3 == 0 else Color("fafaff")
		pixel.z_index = 10
		parent.add_child(pixel)
		pixel.global_position = position
		var fly := Vector2.from_angle(randf_range(0, TAU)) * randf_range(20, 95 if heavy else 55)
		var tween := pixel.create_tween()
		tween.tween_property(pixel, "position", pixel.position + fly, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(pixel, "scale", Vector2.ZERO, 0.1)
		tween.tween_callback(pixel.queue_free)


static func debris(parent: Node, position: Vector2, push: Vector2, color: Color) -> void:
	for i in 9:
		var size := randf_range(4, 10)
		var piece := _box(Vector2(size, size / 2.0))
		piece.color = color
		piece.rotation = randf_range(0, TAU)
		parent.add_child(piece)
		piece.global_position = position
		var throw := push * 0.25 + Vector2(randf_range(-70, 70), randf_range(-60, 10))
		var tween := piece.create_tween().set_parallel()
		tween.tween_property(piece, "position", piece.position + throw, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(piece, "rotation", piece.rotation + randf_range(-6, 6), 0.5)
		tween.tween_property(piece, "modulate:a", 0.0, 0.5)
		tween.chain().tween_callback(piece.queue_free)


static func _box(half: Vector2) -> Polygon2D:
	var box := Polygon2D.new()
	box.polygon = [-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]
	return box
