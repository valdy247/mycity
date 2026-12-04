extends SceneTree
const Bypass = preload("res://traffic_bypass.gd")
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL traffic sensor: ",label)

func _box(parent: Node3D,at: Vector3,size: Vector3,layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	parent.add_child(body)
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body

func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var car := CharacterBody3D.new()
	car.collision_layer = 4
	car.collision_mask = 1|4|8|32
	stage.add_child(car)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2,1.8,4)
	collision.shape = shape
	collision.position.y = 1.0
	car.add_child(collision)
	var wall := _box(stage,Vector3(0,1,9),Vector3(1,2,1),1)
	await physics_frame
	var forward := Vector3.BACK
	var gap := Bypass.clear_distance(car,forward,12,2,4,1.8)
	_check(gap>6.2 and gap<6.6,"lookahead stops before a solid wall across the vehicle's front")
	wall.position.x = .95
	await physics_frame
	_check(Bypass.clear_distance(car,forward,12,2,4,1.8)<6.6,"full width detects an obstacle away from the centre ray")
	car.rotation.y = PI*.5
	wall.position = Vector3(9,1,0)
	await physics_frame
	_check(Bypass.clear_distance(car,Vector3.RIGHT,12,2,4,1.8)<6.6,"sensor follows actual vehicle rotation")
	wall.position = Vector3(0,1,9)
	await physics_frame
	_check(is_equal_approx(Bypass.clear_distance(car,Vector3.RIGHT,12,2,4,1.8),12),"out-of-lane obstacle does not block another heading")
	car.rotation.y = 0
	wall.position = Vector3(0,1,9)
	wall.collision_layer = 0
	await physics_frame
	_check(is_equal_approx(Bypass.clear_distance(car,forward,12,2,4,1.8),12),"collision-layer changes are observed immediately")
	wall.collision_layer = 32
	await physics_frame
	_check(Bypass.clear_distance(car,forward,12,2,4,1.8)<6.6,"parked traffic remains an obstacle")
	wall.position = Vector3(0,1,1)
	await physics_frame
	_check(Bypass.clear_distance(car,forward,12,2,4,1.8)<.01,"a real starting overlap has zero safe advance")
	wall.position = Vector3(0,1,9)
	await physics_frame
	var samples: Array[float] = []
	var checksum := 0.0
	for batch in range(12):
		var started := Time.get_ticks_usec()
		for i in range(400):
			# Cars, taxis, vans and buses alternate; a shared sensor must never
			# reuse another vehicle's dimensions or cache a moving obstacle.
			var width := [1.83,2.18,2.35][i%3] as float
			var length := [4.25,5.12,9.4][i%3] as float
			checksum += Bypass.clear_distance(car,forward,12,width,length,1.8)
		samples.append(float(Time.get_ticks_usec()-started)/1000.0)
		await physics_frame
	samples.sort()
	var sum := 0.0
	for sample in samples: sum += sample
	print("Traffic sensor | calls=4800 | mean batch ms=",sum/samples.size()," | p95 batch ms=",samples[-1]," | checksum=",checksum)
	stage.free()
	print("Traffic sensor regression: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
