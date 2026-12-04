extends SceneTree
const Controller = preload("res://tests/review_player_controller.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var controller := Controller.new()
	var node := Node3D.new()
	root.add_child(node)
	node.position = Vector3(1,2,3)
	var retained: Variant = node
	if controller._safe(retained).position!=[1.0,2.0,3.0]:
		quit(1)
		return
	node.free()
	var nested := controller._safe({"actor":retained,"bags":[retained]}) as Dictionary
	if nested.actor!=null or nested.bags!=[null] or controller._read(retained,"position","gone")!="gone":
		quit(1)
		return
	controller.free()
	print("Review telemetry: freed scene references become null without interrupting observations: PASS")
	quit(0)
