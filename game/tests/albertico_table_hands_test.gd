extends SceneTree
# Run in an isolated MyCityReview project with -- --no-human-scene-cache.
# Use a Hidden GL Compatibility process: headless skin bounds differ from GL.
# Optional --table-hands-capture renders a SubViewport without showing a window.
const Human = preload("res://daniel_humanoid.gd")
const Person = preload("res://street_person.gd")
const Legacy = preload("res://albertico_story.gd")
const Business = preload("res://business_mission.gd")
const MODEL := "res://characters/local/albertico.glb"
const WRIST_TOLERANCE := .03
const REACH_TOLERANCE := .015
var failures := 0
var worst_wrist_error := 0.0
var worst_reach_shortfall := 0.0
var cases := 0

func _initialize() -> void:
	root.hide()
	var folder := OS.get_user_data_dir().replace("\\","/")
	if not folder.contains("/MyCityReview/") or folder.ends_with("/AirportPlaythrough"):
		printerr("TABLE HANDS REFUSED: use an isolated MyCityReview profile, not AirportPlaythrough; actual=",folder)
		quit(1)
		return
	if not OS.get_cmdline_user_args().has("--no-human-scene-cache"):
		printerr("TABLE HANDS REFUSED: pass -- --no-human-scene-cache to avoid persistent human-cache writes")
		quit(1)
		return
	if DisplayServer.get_name()=="headless":
		printerr("TABLE HANDS REFUSED: physical reach requires the real GL renderer; launch a Hidden process without --headless")
		quit(1)
		return
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL Albertico table hands: ",label)

func _joint(human: Human,side: int,part: String) -> Vector3:
	var index: int = human.bone_ids[str(side)+part]
	return human.rig.to_global(human.rig.get_bone_global_pose(index).origin)

func _check_pose(human: Human,actor: Person,table: Node3D,end: float,label: String) -> void:
	# Derive the expected contact points from physical tabletop dimensions,
	# independently of CarryGrip's rotated/scaled coordinate system.
	var targets: Array[Vector3] = [table.to_global(Vector3(-.22,.735,end*.31)),table.to_global(Vector3(.22,.735,end*.31))]
	if human.to_local(targets[0]).x>human.to_local(targets[1]).x: targets.reverse()
	human._process(1.0/30.0)
	human.rig.force_update_all_bone_transforms()
	var wrists: Array[Vector3] = []
	for side in range(2):
		var shoulder := _joint(human,side,"Arm")
		var elbow := _joint(human,side,"ForeArm")
		var wrist := _joint(human,side,"Hand")
		wrists.append(human.to_local(wrist))
		var error := wrist.distance_to(targets[side])
		var arm_length := shoulder.distance_to(elbow)+elbow.distance_to(wrist)
		var shortfall := maxf(0.0,shoulder.distance_to(targets[side])-arm_length)
		if label=="actual crossed-hands report":
			print("Albertico reported pose arm ",side," | wrist error m=",error," | physical arm length m=",arm_length," | shoulder-to-contact m=",shoulder.distance_to(targets[side])," | reach shortfall m=",shortfall," | shoulder actor local=",human.to_local(shoulder)," | wrist actor local=",wrists[side]," | target actor local=",human.to_local(targets[side]))
		worst_wrist_error = maxf(worst_wrist_error,error)
		worst_reach_shortfall = maxf(worst_reach_shortfall,shortfall)
		_check(error<=WRIST_TOLERANCE,"%s arm %d real wrist misses contact by %.4f m" % [label,side,error])
		_check(shortfall<=REACH_TOLERANCE,"%s arm %d contact exceeds physical arm length by %.4f m" % [label,side,shortfall])
		var lateral := -1.0 if side==0 else 1.0
		_check(wrists[side].x*lateral>.025,"%s arm %d crosses the actor's centreline; local wrist=%s" % [label,side,wrists[side]])
	_check(wrists[0].x<wrists[1].x,"%s real wrists remain on their own sides" % label)
	_check(actor.scale.is_equal_approx(Vector3(.89,1.07,.89)),"production Albertico proportions preserved")
	cases += 1

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960,720)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var actor := Person.new()
	stage.add_child(actor)
	actor.setup(810)
	actor.scale = Vector3(.89,1.07,.89)
	var human := Human.new()
	human.name = "AlberticoHumanoid"
	_check(human.attach_airport(actor,MODEL,true,0),"real dedicated Albertico model attaches")
	var started := Time.get_ticks_msec()
	while is_instance_valid(human) and not human.initialized and Time.get_ticks_msec()-started<30000:
		await process_frame
	if not is_instance_valid(human) or not human.initialized:
		_check(false,"real Albertico rig initializes within 30 seconds")
		stage.free()
		quit(1)
		return
	human.set_process(false)
	for side in range(2):
		for part in ["Arm","ForeArm","Hand"]:
			_check(human.bone_ids.has(str(side)+part),"real rig exposes arm chain "+str(side)+part)
	if failures>0:
		stage.free()
		quit(1)
		return
	var legacy := Legacy.new()
	var business := Business.new()
	legacy.business = business
	var table := legacy._table_model(stage)
	var grip := Node3D.new()
	grip.name = "CarryGrip"
	table.add_child(grip)
	grip.position.y = .79
	grip.basis = Basis(Vector3.UP,PI*.5).scaled_local(Vector3(.31/.63,1,1))
	actor.set_meta("mycity_grip_prop",grip)
	actor.set_meta("mycity_table_grip",true)
	# Includes the report's table yaw, both carrying ends and actor turn lag.
	for yaw in [0.0,.789594114,PI*.5,PI,-2.35]:
		for end in [-1.0,1.0]:
			for lag in [-.18,0.0,.18]:
				for locomotion in [Vector2.ZERO,Vector2(1,.73),Vector2(1,PI*.5),Vector2(1,PI*1.5)]:
					table.position = Vector3(-58.369629,.122820,-136.655304)
					table.rotation.y = yaw
					actor.global_position = table.to_global(Vector3(0,-.11,end*.73))
					actor.rotation.y = yaw+(PI if end>0.0 else 0.0)+lag
					actor.stride_weight = locomotion.x
					actor.phase = locomotion.y
					_check_pose(human,actor,table,end,"yaw=%.3f end=%.0f lag=%.2f stride=%.0f phase=%.2f" % [yaw,end,lag,locomotion.x,locomotion.y])
	# Exact positions and rotations from report_1796088916892_20256_2494492_1.
	table.rotation.y = .789594114
	actor.global_position = Vector3(-57.851280,.012820,-136.141296)
	actor.rotation = Vector3(-.005164204,-2.352417469,0)
	actor.stride_weight = 0.0
	_check_pose(human,actor,table,1.0,"actual crossed-hands report")
	if OS.get_cmdline_user_args().has("--table-hands-capture"):
		await _capture(viewport,stage,actor,table)
	_check_release_and_other_prop(human,actor,grip,stage)
	legacy.free()
	business.free()
	viewport.free()
	print("Albertico real-rig table hands: ","PASS" if failures==0 else "FAIL"," | cases=",cases," | worst wrist error m=",worst_wrist_error," | worst physical reach shortfall m=",worst_reach_shortfall," | failures=",failures)
	quit(0 if failures==0 else 1)

func _stable_pose(human: Human) -> Quaternion:
	# Reuse the same animation instant so release comparisons do not confuse
	# normal breathing with a table posture left behind.
	human.motion_time = 0.0
	human._process(1.0/30.0)
	human.rig.force_update_all_bone_transforms()
	return human.rig.get_bone_pose_rotation(human._bone("Spine"))

func _check_release_and_other_prop(human: Human,actor: Person,table_grip: Node3D,stage: Node3D) -> void:
	actor.stride_weight = 0.0
	actor.remove_meta("mycity_grip_prop")
	actor.remove_meta("mycity_table_grip")
	var idle_before := _stable_pose(human)
	actor.set_meta("mycity_seated",true)
	var seated_before := _stable_pose(human)
	actor.remove_meta("mycity_seated")
	_stable_pose(human)
	var crate := Node3D.new()
	stage.add_child(crate)
	crate.global_transform = actor.global_transform
	crate.global_position = actor.to_global(Vector3(0,1.08,.38))
	actor.set_meta("mycity_grip_prop",crate)
	var crate_before := _stable_pose(human)
	var crate_wrists := [_joint(human,0,"Hand"),_joint(human,1,"Hand")]
	_check(idle_before.angle_to(crate_before)<.001,"a generic carried prop preserves the normal torso")
	actor.set_meta("mycity_grip_prop",table_grip)
	actor.set_meta("mycity_table_grip",true)
	var carrying := _stable_pose(human)
	_check(idle_before.angle_to(carrying)>.2,"carrying the low table uses a distinct torso posture")
	actor.set_meta("mycity_seated",true)
	_check(seated_before.angle_to(_stable_pose(human))<.001,"sitting immediately after carrying restores the original seated torso")
	actor.remove_meta("mycity_seated")
	_stable_pose(human)
	actor.remove_meta("mycity_grip_prop")
	_check(idle_before.angle_to(_stable_pose(human))<.001,"releasing the table restores the torso even with an inactive table flag")
	actor.remove_meta("mycity_table_grip")
	actor.set_meta("mycity_grip_prop",crate)
	_check(crate_before.angle_to(_stable_pose(human))<.001,"another carried prop after the table restores its original torso")
	for side in range(2):
		_check(_joint(human,side,"Hand").distance_to(crate_wrists[side])<.001,"generic prop arm "+str(side)+" retains its original grip after table release")
	actor.remove_meta("mycity_grip_prop")
	_check(idle_before.angle_to(_stable_pose(human))<.001,"removing the final prop restores the original idle torso")
	crate.free()

func _capture(viewport: SubViewport,stage: Node3D,actor: Node3D,table: Node3D) -> void:
	if DisplayServer.get_name()=="headless":
		_check(false,"capture requires a Hidden renderer process, without --headless")
		return
	var camera := Camera3D.new()
	stage.add_child(camera)
	viewport.size = Vector2i(1280,720)
	camera.fov = 68.0
	camera.current = true
	var light := DirectionalLight3D.new()
	stage.add_child(light)
	light.rotation_degrees = Vector3(-45,-30,0)
	light.light_energy = 1.3
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#425263")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = .7
	stage.add_child(environment)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for view in ["report","close"]:
		if view=="report":
			camera.global_position = Vector3(-58.951885,1.522820,-137.232697)
			camera.global_rotation = Vector3(-.123844884,-2.351997137,-.000000241)
		else:
			camera.global_position = table.to_global(Vector3(-1.05,1.10,-.25))
			camera.look_at(actor.global_position+Vector3.UP*.95)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		_check(image!=null and not image.is_empty(),"offscreen capture contains an image")
		if image!=null and not image.is_empty():
			var destination := "user://albertico_table_hands"+("_close" if view=="close" else "")+".png"
			_check(image.save_png(destination)==OK,"offscreen pose capture saves")
			print("Albertico table hands capture: ",ProjectSettings.globalize_path(destination))
