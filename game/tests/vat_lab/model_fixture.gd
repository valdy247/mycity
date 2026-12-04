extends RefCounted
# Laboratory-only visual fixtures. No navigation, social groups, save data or
# automatic city streamer participates in these six controlled characters.
const Person = preload("res://street_person.gd")
const Human = preload("res://daniel_humanoid.gd")
const Baker = preload("res://tests/vat_lab/vat_baker.gd")
const MODEL := "res://characters/local/airport_worker.glb"
const FPS := 30.0
const DURATION := 2.0
const SNAP_DELTA := 1.0/15.0
var actors: Array = []
var humans: Array = []
var placements: Array = []
var phases: Array = []
var source_gaits: Array = []
var original_materials: Array = []
var template_actor
var template_human
var bake_data: Dictionary = {}
var ready := false
var vat_ready := false
var error := ""
var character_shadows := false
var root_node: Node3D
var full_vat_root: Node3D
var hybrid_vat_root: Node3D
var static_root: Node3D
var vat_nodes: Array = []
var mode := "empty"
var clock := 0.0
var pose_clock := 0.0
var current_actor_clock := 0.0
var pose_updates := 0
var material_family := "original"
var static_attribute_validation: Array = []

class TestPerson extends Person:
	func _request_real_visual() -> void: pass

func setup(parent: Node3D,transforms: Array,model_path: String = MODEL) -> bool:
	if not is_instance_valid(parent) or transforms.size()!=6:
		return _fail("fixture needs a live parent and exactly six placements")
	root_node = Node3D.new()
	root_node.name = "VATLaboratoryCharacters"
	parent.add_child(root_node)
	placements = transforms.duplicate()
	for i in range(6):
		var actor := TestPerson.new()
		actor.name = "LabPerson_%d" % i
		root_node.add_child(actor)
		actor.setup(201,false,true)
		for group in actor.get_groups(): actor.remove_from_group(group)
		actor.transform = placements[i]
		actor.set_process(false)
		actor.set_physics_process(false)
		var human := Human.new()
		human.set_meta("city_visual",true)
		if not human.attach_airport(actor,model_path,false,0):
			human.free()
			return _fail("could not attach laboratory model: "+model_path)
		# Keep laboratory actors outside all city-wide adapter queries even
		# during the asynchronous calibration frames in the city experiment.
		human.remove_from_group("mycity_humanoid_visuals")
		human.set_process(false)
		human.set_physics_process(false)
		var deadline := Time.get_ticks_msec()+45000
		while is_instance_valid(human) and not human.initialized:
			await parent.get_tree().process_frame
			if Time.get_ticks_msec()>deadline: return _fail("model initialization exceeded 45 seconds")
		if not is_instance_valid(human) or human.rig==null:
			return _fail("laboratory model has no calibrated skeleton")
		human.set_process(false)
		human.set_physics_process(false)
		human.remove_from_group("mycity_humanoid_visuals")
		human._set_detail(true)
		var materials: Array = []
		for source in human.sources:
			var surfaces: Array = []
			for surface in range(source.mesh.get_surface_count()): surfaces.append(source.get_active_material(surface))
			materials.append(surfaces)
			source.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if character_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		original_materials.append(materials)
		source_gaits.append(actor.gait)
		actors.append(actor)
		humans.append(human)
		phases.append(float(i*4)/FPS)
		human.sample_clock = 0.0
		pose(actor,human,0.0,"walk")
	template_actor = actors[0]
	template_human = humans[0]
	ready = true
	set_mode("static_original")
	set_time(0.0)
	return true

# A repeatable source pose produced by the project's actual pivot animation
# and calibrated humanoid adapter. The laboratory uses uniform 30 Hz rather
# than claiming this is the city's existing 15/6 Hz animation LOD.
# SNAP_DELTA makes Person.animate's interpolation factor exactly one, so every
# requested time is independent of prior captures and baking iteration order.
static func pose(actor,human,time: float,clip: String) -> void:
	var t := fposmod(time,DURATION)
	var moving := clip=="walk"
	var pace := 1.4
	var cadence := 5.2+pace*1.55
	actor.gait = TAU/cadence
	actor.phase = fposmod(TAU*t-SNAP_DELTA*cadence*actor.gait,TAU)
	actor.idle_phase = fposmod(PI*t-SNAP_DELTA*2.0,TAU)
	actor.stride_weight = 1.0 if moving else 0.0
	actor.animate(SNAP_DELTA,moving,pace)
	human.last_angles.clear()
	human._sample_pose()
	human.rig.force_update_all_bone_transforms()

func _bake_pose(time: float,clip: String) -> void:
	pose(template_actor,template_human,time,clip)

func prepare_vat() -> bool:
	if not ready: return _fail("setup must finish before VAT preparation")
	bake_data = await Baker.bake(template_human,template_actor,{"fps":FPS,"duration":DURATION,"clips":["walk","idle"],"pose_callable":Callable(self,"_bake_pose")})
	if bake_data.is_empty() or not String(bake_data.get("error","")).is_empty():
		return _fail("VAT bake failed: "+String(bake_data.get("error","empty result")))
	if not bake_data.has("surfaces") or bake_data.surfaces.is_empty(): return _fail("VAT bake returned no surfaces")
	full_vat_root = Node3D.new()
	full_vat_root.name = "SixVAT"
	root_node.add_child(full_vat_root)
	var clips: Array = []
	for i in range(6): clips.append("walk")
	var full_nodes = Baker.create_instances(bake_data,full_vat_root,placements,clips,phases)
	if full_nodes is Array: vat_nodes.append_array(full_nodes)
	hybrid_vat_root = Node3D.new()
	hybrid_vat_root.name = "FourBackgroundVAT"
	root_node.add_child(hybrid_vat_root)
	var background_placements: Array = []
	var background_phases: Array = []
	var background_clips: Array = []
	for i in range(2,6):
		background_placements.append(placements[i])
		background_phases.append(phases[i])
		background_clips.append("walk")
	var hybrid_nodes = Baker.create_instances(bake_data,hybrid_vat_root,background_placements,background_clips,background_phases)
	if hybrid_nodes is Array: vat_nodes.append_array(hybrid_nodes)
	for node in vat_nodes:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if character_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await _prepare_static_meshes()
	if not error.is_empty(): return false
	Baker.release_cpu_images(bake_data)
	vat_ready = true
	set_mode("static")
	set_time(0.0)
	return true

func _prepare_static_meshes() -> void:
	_set_material_family(false)
	set_time(.4)
	await root_node.get_tree().process_frame
	await RenderingServer.frame_post_draw
	static_root = Node3D.new()
	static_root.name = "SixStaticBakedMeshes"
	root_node.add_child(static_root)
	for source in template_human.sources:
		var deformed: ArrayMesh = source.bake_mesh_from_current_skeleton_pose()
		var mesh := ArrayMesh.new()
		for surface in range(source.mesh.get_surface_count()):
			# The pose readback is authoritative only for deforming attributes.
			# Preserve UVs, vertex colours and triangle addresses from the source.
			var original: Array = source.mesh.surface_get_arrays(surface)
			var posed: Array = deformed.surface_get_arrays(surface)
			var rebuilt := original.duplicate()
			for attribute in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT]: rebuilt[attribute] = posed[attribute]
			rebuilt[Mesh.ARRAY_BONES] = null
			rebuilt[Mesh.ARRAY_WEIGHTS] = null
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,rebuilt)
			var uploaded: Array = mesh.surface_get_arrays(surface)
			static_attribute_validation.append({"surface":surface,"bake_uv_matches_source":original[Mesh.ARRAY_TEX_UV]==posed[Mesh.ARRAY_TEX_UV],"bake_colors_match_source":original[Mesh.ARRAY_COLOR]==posed[Mesh.ARRAY_COLOR],"bake_indices_match_source":original[Mesh.ARRAY_INDEX]==posed[Mesh.ARRAY_INDEX],"static_uv_matches_source":uploaded[Mesh.ARRAY_TEX_UV]==original[Mesh.ARRAY_TEX_UV],"static_colors_match_source":uploaded[Mesh.ARRAY_COLOR]==original[Mesh.ARRAY_COLOR],"static_indices_match_source":uploaded[Mesh.ARRAY_INDEX]==original[Mesh.ARRAY_INDEX]})
		var relative: Transform3D = template_actor.global_transform.affine_inverse()*source.global_transform
		for i in range(6):
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.transform = placements[i]*relative
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if character_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for surface in range(mesh.get_surface_count()): node.set_surface_override_material(surface,source.get_active_material(surface))
			static_root.add_child(node)

func _set_material_family(original: bool) -> void:
	var family := "original" if original else "common_shader"
	if family==material_family: return
	for i in range(humans.size()):
		var human = humans[i]
		if original:
			for source_index in range(human.sources.size()):
				var source = human.sources[source_index]
				source.material_override = null
				for surface in range(source.mesh.get_surface_count()):
					source.set_surface_override_material(surface,original_materials[i][source_index][surface])
		else:
			var applied: Dictionary = Baker.apply_reference_materials(human)
			if applied.has("error"):
				_fail(String(applied.error))
				return
	material_family = family

func set_mode(value: String) -> bool:
	if value not in ["empty","static_original","static","rig","rig_control","rig_current","vat","hybrid"]:
		return _fail("unsupported fixture mode: "+value)
	if value in ["vat","hybrid"] and not vat_ready: return _fail("VAT mode requested before preparation")
	mode = "rig" if value=="rig_control" else value
	_set_material_family(mode in ["static_original","rig_current","empty"])
	if not error.is_empty(): return false
	if is_instance_valid(full_vat_root): full_vat_root.visible = mode=="vat"
	if is_instance_valid(hybrid_vat_root): hybrid_vat_root.visible = mode=="hybrid"
	if is_instance_valid(static_root): static_root.visible = mode=="static"
	for i in range(actors.size()):
		actors[i].visible = mode in ["static_original","rig","rig_current"] or (mode=="hybrid" and i<2)
	pose_clock = 0.0
	current_actor_clock = 0.0
	return true

func set_time(value: float) -> void:
	clock = value
	pose_clock = 0.0
	current_actor_clock = 0.0
	for i in range(actors.size()):
		pose(actors[i],humans[i],clock+float(phases[i]),"walk")
		humans[i].sample_clock = 0.0
		if mode=="rig_current": actors[i].gait = source_gaits[i]
	_set_vat_time()

func _set_vat_time() -> void:
	for surface in bake_data.get("surfaces",[]):
		var material: ShaderMaterial = surface.material
		material.set_shader_parameter("lab_time",clock)

func tick(delta: float) -> float:
	if not ready or mode in ["empty","static","static_original"]: return 0.0
	var started := Time.get_ticks_usec()
	clock += delta
	if mode=="rig_current":
		current_actor_clock += delta
		if current_actor_clock>=.065:
			for actor in actors: actor.animate(current_actor_clock,true,1.4)
			current_actor_clock = 0.0
		for human in humans: human._process(delta)
	elif mode in ["rig","hybrid"]:
		pose_clock += delta
		if pose_clock>=1.0/FPS:
			pose_clock = fposmod(pose_clock,1.0/FPS)
			var sampled_time := floorf(clock*FPS)/FPS
			for i in range(2 if mode=="hybrid" else 6):
				pose(actors[i],humans[i],sampled_time+float(phases[i]),"walk")
				pose_updates += 1
	if mode in ["vat","hybrid"]: _set_vat_time()
	return float(Time.get_ticks_usec()-started)/1000.0

func metrics() -> Dictionary:
	var validation: Dictionary = bake_data.get("validation",{})
	return {"mode":mode,"model":MODEL,"actor_count":actors.size(),"active_rigs":2 if mode=="hybrid" else (6 if mode in ["rig","rig_current","static_original"] else 0),"active_vat":6 if mode=="vat" else (4 if mode=="hybrid" else 0),"static_baked_meshes":6 if mode=="static" else 0,"static_attribute_validation":static_attribute_validation,"uniform_control_pose_hz":FPS,"original_city_pose_lod":"15 Hz near / 6 Hz far; proxy clock 65 ms","source_animation":"StreetPerson.animate + DanielHumanoid._sample_pose; canonical periodic body-only control","clip_seconds":DURATION,"phase_seconds":phases,"material_family":material_family,"character_shadows":character_shadows,"texture_bytes":bake_data.get("texture_bytes",0),"baked_frames":bake_data.get("frames",0),"surface_count":bake_data.get("surfaces",[]).size(),"pose_updates":pose_updates,"validation":validation,"residency_note":"All representations remain resident across timed cases; static mode renders baked MeshInstance3D without a Skeleton. Hidden objects are not a per-mode memory saving."}

func _fail(message: String) -> bool:
	error = message
	printerr("VAT MODEL FIXTURE: ",message)
	return false

func dispose() -> void:
	if is_instance_valid(root_node): root_node.free()
	actors.clear()
	humans.clear()
	vat_nodes.clear()
	original_materials.clear()
	bake_data.clear()
	template_actor = null
	template_human = null
	root_node = null
	ready = false
	vat_ready = false
