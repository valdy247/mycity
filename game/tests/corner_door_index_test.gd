extends SceneTree
const World = preload("res://cuba_world.gd")
const Services = preload("res://monte_services.gd")
var failures := 0

class TestServices extends Services:
	func _free_box(_p: Vector3,_d: Vector3,_size: Vector3) -> bool:
		return true
	func _litter(_root: Node3D,_small: bool) -> void:
		pass

class LegacyServices extends TestServices:
	func _corner_doors_clear(p: Vector3) -> bool:
		for entry in world.npc_doorways:
			var door: Vector3 = entry.threshold
			if door.distance_squared_to(p)>25.0: continue
			var normal: Vector3 = entry.normal
			var flat := Vector3(p.x,door.y,p.z)
			var closest := Geometry3D.get_closest_point_to_segment(flat,door,door+normal*2.5)
			if closest.distance_to(flat)<1.15: return false
		return true

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func _equivalent(service: Services,legacy: Services,probes: Array,label: String) -> void:
	service._refresh_corner_door_index()
	for p in probes:
		var expected: Array = []
		for i in range(service.world.npc_doorways.size()):
			if (service.world.npc_doorways[i].threshold as Vector3).distance_squared_to(p)<=25.0: expected.append(i)
		var found: Array = []
		var previous := -1
		for i in service._corner_door_candidates(p):
			_check(int(i)>previous,label+": original door order retained")
			previous = int(i)
			if (service.corner_door_snapshot[int(i)].threshold as Vector3).distance_squared_to(p)<=25.0: found.append(i)
		_check(found==expected,label+": every in-radius door retained")
		_check(service._corner_doors_clear(p)==legacy._corner_doors_clear(p),label+": legacy clearance result retained")

func _run() -> void:
	var world := World.new()
	var service := TestServices.new()
	var legacy := LegacyServices.new()
	root.add_child(world)
	root.add_child(service)
	root.add_child(legacy)
	service.world = world
	legacy.world = world
	var probes: Array = [Vector3.ZERO,Vector3(-.001,0,-.001),Vector3(5,0,5),Vector3(-5,0,-5),Vector3(10,0,0),Vector3(0,5,0),Vector3(1.149,0,0),Vector3(1.151,0,0)]
	for p in [Vector3.ZERO,Vector3(5,0,0),Vector3(-5,0,0),Vector3(-10,0,-10),Vector3(0,5,0),Vector3(0,5.001,0)]:
		world.npc_doorways.append({"threshold":p,"normal":Vector3.FORWARD})
	var rng := RandomNumberGenerator.new()
	rng.seed = 51038
	for i in range(3000):
		var p := Vector3(rng.randf_range(-500,500),rng.randf_range(-3,3),rng.randf_range(-500,500))
		world.npc_doorways.append({"threshold":p,"normal":Vector3(rng.randf_range(-1,1),0,rng.randf_range(-1,1)).normalized()})
	for i in range(350): probes.append(Vector3(rng.randf_range(-510,510),rng.randf_range(-3,3),rng.randf_range(-510,510)))
	_equivalent(service,legacy,probes,"cell boundaries, radius, height and seeded city")
	var started := Time.get_ticks_usec()
	for p in probes: legacy._corner_doors_clear(p)
	var legacy_usec := Time.get_ticks_usec()-started
	started = Time.get_ticks_usec()
	for p in probes: service._corner_doors_clear(p)
	var indexed_usec := Time.get_ticks_usec()-started
	started = Time.get_ticks_usec()
	service._refresh_corner_door_index()
	print("Corner doorway lookup | probes=",probes.size()," doors=",world.npc_doorways.size()," legacy_ms=",legacy_usec/1000.0," indexed_ms=",indexed_usec/1000.0," unchanged_snapshot_ms=",(Time.get_ticks_usec()-started)/1000.0)
	_check(service._corner_door_candidates(Vector3(400,0,400)).size()<world.npc_doorways.size()/10,"query examines local cells instead of the city")
	world.npc_doorways.append({"threshold":Vector3(400,0,400),"normal":Vector3.RIGHT})
	_equivalent(service,legacy,[Vector3(400,0,400)],"new door appended")
	world.npc_doorways[-1].threshold = Vector3(-400,0,-400)
	_equivalent(service,legacy,[Vector3(400,0,400),Vector3(-400,0,-400)],"in-place threshold edit crosses cells")
	world.npc_doorways[-1].normal = Vector3.LEFT
	_equivalent(service,legacy,[Vector3(-402,0,-400),Vector3(-398,0,-400)],"same-size normal edit")
	world.npc_doorways.reverse()
	_equivalent(service,legacy,[Vector3(-400,0,-400)],"array reordered")
	world.npc_doorways.pop_front()
	_equivalent(service,legacy,[Vector3(-400,0,-400)],"door removed")
	world.npc_doorways = [{"threshold":Vector3(5.5,0,-6.82),"normal":Vector3.FORWARD}]
	world.street_geometry._register(world.street_geometry.protected_index,PackedVector2Array([Vector2(-100,-100),Vector2(100,-100),Vector2(100,100),Vector2(-100,100)]))
	var edge := {"driveable":true,"a":Vector3.ZERO,"b":Vector3(30,0,0),"width":12.8}
	world.geography.points["fixture"] = Vector3.ZERO
	world.geography.junctions["fixture"] = [edge]
	_check(service._place_corner_bin("fixture") and legacy._place_corner_bin("fixture"),"both algorithms find a legal placement")
	_check(service.corner_sites.size()==1 and legacy.corner_sites.size()==1,"one bin per algorithm")
	_check(service.corner_sites[0].curb==legacy.corner_sites[0].curb,"exact first legal placement retained after door replacement")
	_check(service.corner_sites[0].root.rotation==legacy.corner_sites[0].root.rotation,"exact placement rotation retained")
	_check(float(service.corner_sites[0].curb.z)>0.0,"blocked first side is rejected")
	var bag := StaticBody3D.new()
	service.add_child(bag)
	bag.collision_layer = 1
	var pending := {"cleanup_at":0,"bags":[bag]}
	service.corner_pending.append(pending)
	service.review_corner_perf = true
	service._tick_corner_bins(.25)
	_check(service.corner_pending.is_empty() and pending.bags.is_empty(),"scheduled cleanup still runs in its normal update")
	_check(bag.collision_layer==0,"cleanup disables the real bag collision immediately")
	service.free()
	legacy.free()
	world.free()
	print("MyCity corner doorway index: ","PASS" if failures==0 else "FAIL"," | failures: ",failures)
	quit(0 if failures==0 else 1)
