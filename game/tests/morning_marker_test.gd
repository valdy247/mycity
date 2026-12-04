extends SceneTree
const Morning = preload("res://morning_story.gd")

class MinimalGame extends RefCounted:
	var player: Node3D

var failures := 0

func _check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL morning marker: ",message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var story := Morning.new()
	root.add_child(story)
	var game := MinimalGame.new()
	game.player = Node3D.new()
	root.add_child(game.player)
	story.game = game
	story.marker = Label3D.new()
	story.add_child(story.marker)
	var target := Vector3(2.0,110.86,-4.0)
	for radius in [1.5,1.1,1.45]:
		game.player.global_position = target+Vector3.RIGHT*(radius-.01)
		story.marker.show()
		story._mark(target,.016,radius)
		_check(not story.marker.visible,"hide within interaction radius %s" % radius)
		game.player.global_position = target+Vector3.RIGHT*(radius+.01)
		story._mark(target,.016,radius)
		_check(story.marker.visible,"show outside interaction radius %s" % radius)
		_check(story.marker.global_position.y>target.y+1.0,"retain distant target height")
	game.player.global_position = target
	story._mark(target,.016)
	_check(story.marker.visible,"default marker remains visible for caller-controlled door targeting")
	game.player.free()
	story.free()
	if failures==0: print("PASS morning marker: bed, sink and door interaction distances")
	quit(0 if failures==0 else 1)
