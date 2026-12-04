extends SceneTree
# Isolated fixture only. GL is needed for representative skin calibration and
# timing; headless can still exercise ownership/state without performance claims.
const Human = preload("res://daniel_humanoid.gd")
const Stream = preload("res://city_human_visual.gd")
const Person = preload("res://street_person.gd")
const MODEL := "res://characters/local/airport_worker.glb"
var failures := 0
var stage: Node3D
var fresh_ready_ms: Array[float] = []

class TestPerson extends Person:
	func _request_real_visual() -> void: pass

func _initialize() -> void:
	root.hide()
	var folder := OS.get_user_data_dir().replace("\\","/")
	if not folder.contains("/MyCityReview/") or folder.ends_with("/AirportPlaythrough") or not OS.get_cmdline_user_args().has("--no-human-scene-cache"):
		printerr("HUMAN POOL REFUSED: isolated MyCityReview profile and -- --no-human-scene-cache required")
		quit(1)
		return
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL human visual pool: ",label)

func _actor(style: int) -> Person:
	var actor := TestPerson.new()
	stage.add_child(actor)
	actor.setup(style,false,true)
	return actor

func _watcher(actor: Person) -> Stream:
	var watcher := Stream.new()
	watcher.person = actor
	actor.add_child(watcher)
	watcher.set_process(false)
	return watcher

func _load(actor: Person) -> Human:
	var human := Human.new()
	human.set_meta("city_visual",true)
	var started := Time.get_ticks_usec()
	if not human.attach_airport(actor,MODEL,false,0):
		_check(false,"real ambient source attaches")
		human.free()
		return null
	while is_instance_valid(human) and not human.initialized and Time.get_ticks_usec()-started<30000000:
		await process_frame
	if not is_instance_valid(human) or not human.initialized:
		_check(false,"real ambient source initializes")
		return null
	fresh_ready_ms.append(float(Time.get_ticks_usec()-started)/1000.0)
	human.set_process(false)
	return human

func _bone_poses(human: Human) -> Array:
	var result: Array = []
	for i in range(human.rig.get_bone_count()):
		result.append([human.rig.get_bone_pose_position(i),human.rig.get_bone_pose_rotation(i),human.rig.get_bone_pose_scale(i)])
	return result

func _blends(human: Human) -> Array:
	var result: Array = []
	for mesh in human.sources:
		var values := PackedFloat32Array()
		var geometry := mesh.mesh as ArrayMesh
		if geometry!=null:
			for i in range(geometry.get_blend_shape_count()): values.append(mesh.get_blend_shape_value(i))
		result.append(values)
	return result

func _run() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var first_actor := _actor(201)
	var first_watcher := _watcher(first_actor)
	var human := await _load(first_actor)
	if human==null:
		stage.free()
		quit(1)
		return
	var human_id := human.get_instance_id()
	var original_bones := _bone_poses(human)
	var original_blends := _blends(human)
	var first_memory := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	human.set_ambient_activity("phone",1.2,first_actor)
	human._pose_ambient_activity(.4)
	human.face_yaw = .3
	human.face_pitch = .2
	human.speech_strength = .8
	human.sample_clock = 3.0
	human.blink_clock = 2.0
	human.motion_time = 4.0
	human.model_mount.position += Vector3(.1,.15,.05)
	human.rig.set_bone_pose_position(0,Vector3(.12,.34,.56))
	human.rig.set_bone_pose_rotation(0,Quaternion(Vector3.RIGHT,.8))
	human.rig.set_bone_pose_scale(0,Vector3.ONE*1.2)
	for mesh in human.sources:
		var geometry := mesh.mesh as ArrayMesh
		if geometry!=null:
			for i in range(geometry.get_blend_shape_count()): mesh.set_blend_shape_value(i,.6)
	_check(first_watcher._park_visual(human),"initialized ambient model can be retained")
	_check(human.person==null and human.legs.is_empty() and human.knees.is_empty() and human.arms.is_empty() and human.old_meshes.is_empty(),"pooled model releases every old actor/proxy reference")
	_check(not human.is_processing() and human.process_mode==Node.PROCESS_MODE_DISABLED and not human.is_visible_in_tree(),"pooled model has no active simulation or rendering")
	_check(not human.is_in_group("mycity_humanoid_visuals"),"pooled model does not receive scene-wide avatar commands")
	_check(human.activity_prop==null and human.activity_partner==null and human.ambient_activity.is_empty(),"pooled model releases previous activity, prop and partner")
	_check(human.sample_clock==0.0 and human.blink_clock==0.0 and human.motion_time==0.0 and human.face_yaw==0.0 and human.face_pitch==0.0 and human.speech_strength==0.0,"face and animation clocks are reset")
	var restored := _bone_poses(human)
	for i in range(restored.size()):
		_check(restored[i][0].is_equal_approx(original_bones[i][0]) and restored[i][1].is_equal_approx(original_bones[i][1]) and restored[i][2].is_equal_approx(original_bones[i][2]),"calibrated bone position/rotation/scale restored "+str(i))
	_check(_blends(human)==original_blends,"all original blendshape values are restored")
	first_actor.free()
	var second_actor := _actor(202)
	second_actor.phase = .9
	second_actor.stride_weight = .6
	var second_watcher := _watcher(second_actor)
	_check(second_watcher._take_pooled_visual("res://characters/local/airport_male_02.glb")==null and Stream.pooled_visuals.size()==1,"another model path cannot take this visual")
	var other_branch := Node3D.new()
	root.add_child(other_branch)
	var other_actor := _actor(203)
	other_actor.reparent(other_branch,false)
	var other_watcher := _watcher(other_actor)
	var preceding_scene := current_scene
	current_scene = stage
	_check(other_watcher._take_pooled_visual(MODEL)==null and Stream.pooled_visuals.size()==1,"a different scene branch cannot take the retained visual")
	current_scene = preceding_scene
	other_branch.free()
	set_meta("mycity_human_render_mode",1)
	var started := Time.get_ticks_usec()
	var reused := second_watcher._take_pooled_visual(MODEL) as Human
	var reuse_usec := Time.get_ticks_usec()-started
	remove_meta("mycity_human_render_mode")
	_check(reused!=null and reused.get_instance_id()==human_id,"matching source reuses the actual initialized instance")
	_check(reused.person==second_actor and reused.get_parent()==second_actor and reused.legs==second_actor.limbs and reused.knees==second_actor.knees and reused.arms==second_actor.arms,"reused model binds only the new actor and pivots")
	_check(second_actor.style_id==202 and second_actor.phase==.9 and second_actor.stride_weight==.6 and second_actor.carried==null,"rebind preserves the new actor's identity, gait state and carried object")
	_check(reused.render_mode==1 and reused.is_in_group("mycity_humanoid_visuals") and reused.is_processing(),"reuse respects current visual mode and rejoins active avatar ownership")
	for mesh in reused.old_meshes: _check(second_actor.is_ancestor_of(mesh),"captured proxy meshes belong to the new actor")
	reused.set_process(false)
	second_watcher.visual = reused
	second_watcher.counted = true
	Stream.active_count += 1
	var active_before := Stream.active_count
	second_watcher.release_ambient_visual()
	_check(Stream.active_count==active_before-1 and not second_watcher.counted,"returning a visual releases exactly one active slot")
	_check(Stream.MAX_MODELS==18,"active avatar cap is unchanged")
	var incident_visual := second_watcher._take_pooled_visual(MODEL) as Human
	incident_visual.remove_meta("city_visual")
	_check(not second_watcher._park_visual(incident_visual),"direct airport adapters remain outside ambient reuse")
	incident_visual.set_meta("city_visual",true)
	incident_visual.airport_priority = true
	_check(not second_watcher._park_visual(incident_visual),"priority airport or mission adapters cannot enter the pool")
	incident_visual.airport_priority = false
	second_actor.set_meta("incident_role","fixture")
	_check(not second_watcher._park_visual(incident_visual),"incident actors cannot enter the pool")
	second_actor.remove_meta("incident_role")
	second_actor.story_character = true
	_check(not second_watcher._park_visual(incident_visual),"story actors cannot enter the pool")
	second_actor.story_character = false
	incident_visual.queue_free()
	var incomplete := Human.new()
	second_actor.add_child(incomplete)
	_check(not second_watcher._park_visual(incomplete),"incomplete or failed avatars cannot enter the pool")
	incomplete.queue_free()
	await process_frame
	var cap_first: Human
	for i in range(5):
		var actor := _actor(220+i)
		var watcher := _watcher(actor)
		var ready := await _load(actor)
		if ready==null: continue
		if i==0: cap_first = ready
		_check(watcher._park_visual(ready),"another initialized ambient visual can be retained")
		_check(Stream.pooled_visuals.size()<=4,"reuse storage never exceeds four models")
		actor.free()
	await process_frame
	_check(Stream.pooled_visuals.size()==4 and not is_instance_valid(cap_first),"the oldest retained visual is released at capacity")
	var retained := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var warm_total := 0.0
	for value in fresh_ready_ms.slice(1): warm_total += value
	print("HUMAN POOL | renderer=",DisplayServer.get_name()," | cold_ready_ms=",fresh_ready_ms[0]," | warm_fresh_ready_mean_ms=",warm_total/maxi(1,fresh_ready_ms.size()-1)," | reuse_cpu_us=",reuse_usec," | retained_models=",Stream.pooled_visuals.size()," | static_memory_delta_bytes=",retained-first_memory)
	stage.free()
	Stream._prune_pool()
	_check(Stream.pooled_visuals.is_empty(),"ending the scene releases every retained model")
	_check(Stream.active_count==0,"fixture leaves no active slots reserved")
	print("Human visual pool identity, state reset, cap, ownership and teardown: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
