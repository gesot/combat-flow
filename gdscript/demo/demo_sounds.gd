extends Node
# Plays demo sounds with a little pitch variation.


func play(sound: String, pitch := 1.0) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = load("res://demo/assets/%s.wav" % sound)
	player.pitch_scale = pitch * randf_range(0.93, 1.07)
	player.volume_db = -6.0
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()
