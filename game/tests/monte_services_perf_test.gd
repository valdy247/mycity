extends SceneTree
const Services = preload("res://monte_services.gd")
const World = preload("res://cuba_world.gd")
var failures := 0

class LegacyService extends Services:
	func _free_box(p: Vector3,d: Vector3,size_value: Vector3) -> bool:
		var shape := BoxShape3D.new()
		shape.size = size_value
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis(Vector3.UP,atan2(d.x,d.z)),p+Vector3.UP*(size_value.y*.5+.09))
		query.collision_mask = 1|4|8|16|32
		return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _initialize() -> void:
	if not (OS.get_user_data_dir().replace("\\","/").ends_with("/MyCityReview/AirportCapture") or OS.get_user_data_dir().replace("\\","/").ends_with("/MyCityReview/RecoveryIntegration")):
		printerr("REFUSED: use isolated AirportCapture")
		quit(1)
		return
	_run.call_deferred()

func _check(value: bool,label: String) -> void:
	if value: return
	failures += 1
	printerr("FAIL Monte services perf: ",label)

func _solid(stage: Node3D,p: Vector3,size_value: Vector3,layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	stage.add_child(body)
	body.position = p
	body.collision_layer = layer
	var shape := BoxShape3D.new()
	shape.size = size_value
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	return body

func _time_boxes(service: Services,count: int) -> float:
	var began := Time.get_ticks_usec()
	for i in range(count): service._free_box(Vector3(-5,0,0),Vector3.FORWARD,Vector3(.65,.95,.86))
	return (Time.get_ticks_usec()-began)/1000.0

func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var world := World.new()
	stage.add_child(world)
	var service := Services.new()
	var legacy := LegacyService.new()
	stage.add_child(service)
	stage.add_child(legacy)
	service.world = world
	service.review_corner_perf = false
	_check(world.get_npc_doorways_revision()==-1,"new direct-call world starts unversioned")
	for i in range(25000):
		world.npc_doorways.append({"threshold":Vector3((i%200)*5,0,(i/200)*5),"normal":Vector3.FORWARD,"kind":"home","width":1.1})
	var began := Time.get_ticks_usec()
	service._refresh_corner_door_index()
	var build_ms := (Time.get_ticks_usec()-began)/1000.0
	began = Time.get_ticks_usec()
	for i in range(20): service._refresh_corner_door_index()
	var compare_ms := (Time.get_ticks_usec()-began)/1000.0/20
	began = Time.get_ticks_usec()
	for i in range(20): world.npc_doorways.hash()
	var hash_ms := (Time.get_ticks_usec()-began)/1000.0/20
	print("Monte doors 25000 | build_ms=",build_ms," exact_compare_ms=",compare_ms," hash_ms=",hash_ms," old_two_job_compare_ms=",compare_ms*2," one_batch_compare_ms=",compare_ms)
	world.npc_doorways[0].threshold = Vector3(-20,0,-20)
	service._refresh_corner_door_index()
	_check(service._corner_door_candidates(Vector3(-20,0,-20)).has(0),"unversioned in-place edit still rebuilds exact index")
	world.npc_doorways[0].normal = Vector3.RIGHT
	service._refresh_corner_door_index()
	_check(service.corner_door_snapshot[0].normal==Vector3.RIGHT,"unversioned same-size normal edit remains visible")
	world.invalidate_npc_doorways()
	service.invalidate_corner_door_index()
	service.corner_jobs = ["not-yet-placed"]
	var pending_bag := StaticBody3D.new()
	service.add_child(pending_bag)
	pending_bag.collision_layer = 1
	var pending := {"cleanup_at":0,"bags":[pending_bag]}
	service.corner_pending.append(pending)
	service._tick_corner_bins(.25)
	_check(service.corner_cursor==0 and not service.corner_door_index_ready and service.corner_build_revision==world.get_npc_doorways_revision(),"no placement uses an incomplete index")
	_check(service.corner_pending.is_empty() and pending.bags.is_empty() and pending_bag.collision_layer==0,"cleanup runs during index preparation and disables live collider")
	# Interrupt a partial build with a same-size in-place doorway edit.
	world.npc_doorways[2].threshold = Vector3(-40,0,-40)
	world.invalidate_npc_doorways()
	var slices := 0
	while not service._prepare_corner_door_index_slice() and slices<300:
		slices += 1
		await physics_frame
	_check(slices>0 and slices<300,"large versioned index is prepared across physics frames")
	_check(service.corner_door_revision==world.get_npc_doorways_revision() and service.corner_door_snapshot.size()==25000,"only latest complete revision is published")
	_check(service._corner_door_candidates(Vector3(-40,0,-40)).has(2),"revision change during construction restarts from current data")
	var previous := -1
	for i in service._corner_door_candidates(Vector3(5,0,5)):
		_check(int(i)>previous,"spatial candidates retain original array order")
		previous = int(i)
	print("Monte versioned index | slices=",service.corner_build_slices," work_ms=",service.corner_build_work_usec/1000.0," max_slice_ms=",service.corner_build_max_slice_usec/1000.0)
	began = Time.get_ticks_usec()
	for i in range(5000): service._refresh_corner_door_index()
	print("Monte versioned unchanged | calls=5000 total_ms=",(Time.get_ticks_usec()-began)/1000.0)
	var revision_before := world.get_npc_doorways_revision()
	world.npc_doorways[3].threshold = Vector3(-60,0,-60)
	world.invalidate_npc_doorways()
	service._refresh_corner_door_index()
	_check(service.corner_door_revision>revision_before and service._corner_door_candidates(Vector3(-60,0,-60)).has(3),"direct-call revision invalidation rebuilds same-size edit")
	var other_world := World.new()
	stage.add_child(other_world)
	other_world.npc_doorways = [{"threshold":Vector3(-80,0,-80),"normal":Vector3.FORWARD}]
	service.world = other_world
	service._refresh_corner_door_index()
	_check(service.corner_door_snapshot.size()==1 and service._corner_door_candidates(Vector3(-80,0,-80)).has(0),"changing world identity cannot reuse another world's index")
	service.world = world
	service.corner_jobs.clear()
	var blocker := _solid(stage,Vector3(2,1,0),Vector3(1,2,6),1)
	_solid(stage,Vector3(0,-.1,0),Vector3(20,.2,20),2)
	await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 74021
	var clear_count := 0
	var blocked_count := 0
	for i in range(1200):
		var p := Vector3(rng.randf_range(-2,5),0,rng.randf_range(-4,4))
		var direction := Vector3.FORWARD.rotated(Vector3.UP,rng.randf_range(-PI,PI))
		var size_value: Vector3 = [Vector3(.65,.95,.86),Vector3(1.94,1.8,4.9),Vector3(2.3,2.7,6.2)][i%3]
		var expected := legacy._free_box(p,direction,size_value)
		_check(service._free_box(p,direction,size_value)==expected,"exact physics result for rotated footprint "+str(i))
		if expected: clear_count += 1
		else: blocked_count += 1
	_check(clear_count>0 and blocked_count>0,"fixture covers clear and blocked queries")
	_check(service._free_box(Vector3.ZERO,Vector3.FORWARD,Vector3(.65,.95,.86)),"initial query is clear")
	blocker.position = Vector3(0,1,0)
	await physics_frame
	_check(not service._free_box(Vector3.ZERO,Vector3.FORWARD,Vector3(.65,.95,.86)),"cached shape still tests live moved obstacle")
	for layer in [1,4,8,16,32]:
		blocker.collision_layer = layer
		await physics_frame
		_check(not service._free_box(Vector3.ZERO,Vector3.FORWARD,Vector3(.65,.95,.86)),"all existing collision layers retained "+str(layer))
	var legacy_times: Array = []
	var candidate_times: Array = []
	for i in range(5):
		if i%2==0:
			legacy_times.append(_time_boxes(legacy,2000))
			candidate_times.append(_time_boxes(service,2000))
		else:
			candidate_times.append(_time_boxes(service,2000))
			legacy_times.append(_time_boxes(legacy,2000))
	legacy_times.sort()
	candidate_times.sort()
	print("Monte free_box 2000 | legacy_median_ms=",legacy_times[2]," candidate_median_ms=",candidate_times[2]," clear_cases=",clear_count," blocked_cases=",blocked_count)
	stage.free()
	print("Monte services performance fixture: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
