extends Node3D
# Shared two-character pilot. The original gameplay pivots/colliders remain
# authoritative. Bake only during initialization to measure and capture the
# fallback pose. During play the renderer deforms the original skinned mesh.
const MODEL_PATH := "res://characters/local/daniel.glb"
const PLAYER_PATH := "res://characters/local/human_realistic.glb"
const HumanSceneCache = preload("res://human_scene_cache.gd")
const AIRPORT_TEXTURE_CAP := 1024
const NEAR_DISTANCE := 16.0
const FAR_DISTANCE := 21.0
const SAMPLE_INTERVAL := 1.0/30.0
# 0 = native skinning, 1 = static diagnostic, 2 = original low-poly baseline.
var render_mode := 0
static var airport_scenes: Dictionary = {}
static var airport_bone_maps: Dictionary = {}
# Cache actual standing skin bounds, never the unskinned bind-box.
static var airport_pose_bounds: Dictionary = {}
var airport_role := false
var airport_priority := false
var airport_delay := 0
var face_head := -1
var face_rest := Quaternion.IDENTITY
var face_yaw := 0.0
var face_pitch := 0.0
var mouth_meshes: Array[MeshInstance3D] = []
var mouth_indices: Array[int] = []
var speech_strength := 0.0
var officer_pose := false
var officer_document := false
var officer_returning := false
var officer_grip: Node3D
var officer_targets: Array[Vector3] = []
var ambient_activity := ""
var activity_clock := 0.0
var activity_prop: Node3D
var activity_offset := 0.0
var activity_partner: Node3D

var person: Node3D
var model: Node3D
var model_mount: Node3D
var snapshot: Node3D
var rig: Skeleton3D
var source_path := MODEL_PATH
var player_role := false
var base_offset := 0.0
var old_meshes: Array[MeshInstance3D] = []
var old_visibility: Array[bool] = []
var sources: Array[MeshInstance3D] = []
var copies: Array[MeshInstance3D] = []
var legs: Array[Node3D] = []
var knees: Array[Node3D] = []
var arms: Array[Node3D] = []
var bone_ids: Dictionary = {}
var baseline: Dictionary = {}
var bone_axes: Dictionary = {}
var human_names: Dictionary = {}
var detail_visible := false
var initialized := false
var suppress_initial_proxy := false
var dedicated_albertico := false
var mount_rest := Vector3.ZERO
var motion_time := 0.0
var sample_clock := 0.0
var blink_clock := 0.0
var last_angles: Array[float] = []
var blink_meshes: Array[MeshInstance3D] = []
var blink_indices: Array[Vector2i] = []
var pool_rest_positions: Array[Vector3] = []
var pool_rest_rotations: Array[Quaternion] = []
var pool_rest_scales: Array[Vector3] = []
var pool_rest_blends: Array[PackedFloat32Array] = []
var pooled := false

static func available(path: String = MODEL_PATH) -> bool:
	return not OS.get_cmdline_user_args().has("--classic-people") and FileAccess.file_exists(ProjectSettings.globalize_path(path))

func attach_to(actor: Node3D) -> bool:
	return _attach(actor,MODEL_PATH,actor.get("limbs"),actor.get("knees"),actor.get("arms"),false)

func attach_player(actor: Node3D,leg_pivots: Array[Node3D],arm_pivots: Array[Node3D]) -> bool:
	return _attach(actor,PLAYER_PATH,leg_pivots,[],arm_pivots,true)

func attach_airport(actor: Node3D,path: String,priority: bool,delay_frames: int) -> bool:
	airport_role = true
	officer_pose = path.ends_with("airport_officer.glb")
	airport_priority = priority
	airport_delay = delay_frames
	return _attach(actor,path,actor.get("limbs"),actor.get("knees"),actor.get("arms"),false)

func _attach(actor: Node3D,path: String,leg_pivots: Array,knee_pivots: Array,arm_pivots: Array,is_player: bool) -> bool:
	if not available(path): return false
	source_path = path
	player_role = is_player
	base_offset = -.80 if player_role else 0.0
	dedicated_albertico = path.ends_with("/albertico.glb")
	suppress_initial_proxy = dedicated_albertico or has_meta("city_visual") or name==&"MissionHumanoid"
	_bind_motion_proxy(actor,leg_pivots,knee_pivots,arm_pivots)
	actor.add_child(self)
	add_to_group("mycity_humanoid_visuals")
	render_mode = _requested_render_mode(actor)
	if not airport_role or airport_delay>=0: _initialize_model.call_deferred()
	return true

func _requested_render_mode(actor: Node3D) -> int:
	var tree := actor.get_tree()
	if tree!=null and tree.has_meta("mycity_human_render_mode"):
		return clampi(int(tree.get_meta("mycity_human_render_mode")),0,2)
	return 1 if OS.get_cmdline_user_args().has("--static-humans") else 0

func _bind_motion_proxy(actor: Node3D,leg_pivots: Array,knee_pivots: Array,arm_pivots: Array) -> void:
	person = actor
	legs.assign(leg_pivots)
	knees.assign(knee_pivots)
	arms.assign(arm_pivots)
	old_meshes.clear()
	old_visibility.clear()
	for item in actor.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		old_meshes.append(mesh)
		old_visibility.append(mesh.visible)
	if suppress_initial_proxy:
		_set_proxy_suppressed(true)
		for mesh in old_meshes: mesh.hide()

# Capture after standing calibration, before any actor's activity changes it.
# Pooling is restricted to ambient city adapters; story/airport rigs stay owned.
func _capture_pool_rest() -> void:
	if not has_meta("city_visual") or not airport_role or airport_priority or dedicated_albertico or officer_pose: return
	for i in range(rig.get_bone_count()):
		pool_rest_positions.append(rig.get_bone_pose_position(i))
		pool_rest_rotations.append(rig.get_bone_pose_rotation(i))
		pool_rest_scales.append(rig.get_bone_pose_scale(i))
	for mesh in sources:
		var values := PackedFloat32Array()
		var geometry := mesh.mesh as ArrayMesh
		if geometry!=null:
			for i in range(geometry.get_blend_shape_count()): values.append(mesh.get_blend_shape_value(i))
		pool_rest_blends.append(values)

func prepare_for_pool() -> bool:
	if not initialized or pooled or not airport_role or airport_priority or player_role or dedicated_albertico or officer_pose or not has_meta("city_visual"): return false
	if not is_instance_valid(person) or person.has_meta("incident_role") or bool(person.get("story_character")): return false
	if pool_rest_rotations.size()!=rig.get_bone_count(): return false
	set_process(false)
	process_mode = Node.PROCESS_MODE_DISABLED
	hide()
	remove_from_group("mycity_humanoid_visuals")
	if is_instance_valid(activity_prop): activity_prop.free()
	activity_prop = null
	ambient_activity = ""
	activity_partner = null
	activity_clock = 0.0
	activity_offset = 0.0
	face_yaw = 0.0
	face_pitch = 0.0
	speech_strength = 0.0
	motion_time = 0.0
	sample_clock = 0.0
	blink_clock = 0.0
	last_angles.clear()
	for i in range(pool_rest_rotations.size()):
		rig.set_bone_pose_position(i,pool_rest_positions[i])
		rig.set_bone_pose_rotation(i,pool_rest_rotations[i])
		rig.set_bone_pose_scale(i,pool_rest_scales[i])
	for i in range(sources.size()):
		for blend in range(pool_rest_blends[i].size()): sources[i].set_blend_shape_value(blend,pool_rest_blends[i][blend])
	model_mount.position = mount_rest
	person = null
	legs.clear()
	knees.clear()
	arms.clear()
	old_meshes.clear()
	old_visibility.clear()
	pooled = true
	return true

func reuse_airport(actor: Node3D,path: String) -> bool:
	if not pooled or path!=source_path or bool(actor.get("story_character")) or actor.has_meta("incident_role"): return false
	if not is_instance_valid(rig) or pool_rest_rotations.size()!=rig.get_bone_count(): return false
	_bind_motion_proxy(actor,actor.get("limbs"),actor.get("knees"),actor.get("arms"))
	reparent(actor,false)
	transform = Transform3D.IDENTITY
	pooled = false
	process_mode = Node.PROCESS_MODE_INHERIT
	render_mode = _requested_render_mode(actor)
	_sample_pose()
	rig.force_update_all_bone_transforms()
	_set_detail(true)
	show()
	add_to_group("mycity_humanoid_visuals")
	set_process(true)
	return true

func begin_airport_load() -> void:
	airport_delay = 0
	_initialize_model.call_deferred()

func _normalized(value: String) -> String:
	return value.to_lower().replace("mixamorig","").replace("bip01","").replace(" ","").replace("_","").replace(".","").replace(":","").replace("-","")

func _bone(label: String) -> int:
	var exact := rig.find_bone(label)
	if exact>=0: return exact
	var standard := {"Hips":"hips","Head":"head","LeftUpLeg":"leftUpperLeg","RightUpLeg":"rightUpperLeg","LeftLeg":"leftLowerLeg","RightLeg":"rightLowerLeg","LeftArm":"leftUpperArm","RightArm":"rightUpperArm","LeftForeArm":"leftLowerArm","RightForeArm":"rightLowerArm","LeftHand":"leftHand","RightHand":"rightHand","LeftFoot":"leftFoot","RightFoot":"rightFoot","LeftToeBase":"leftToes"}
	var mapped := _normalized(String(human_names.get(standard.get(label,label),"")))
	var aliases := {"LeftUpLeg":["lthigh","leftthigh","upperlegl","leftupperleg","lupperleg"],"RightUpLeg":["rthigh","rightthigh","upperlegr","rightupperleg","rupperleg"],"LeftLeg":["lcalf","leftcalf","lowerlegl","leftlowerleg","llowerleg"],"RightLeg":["rcalf","rightcalf","lowerlegr","rightlowerleg","rlowerleg"],"LeftArm":["lupperarm","upperarml","leftupperarm"],"RightArm":["rupperarm","upperarmr","rightupperarm"],"LeftForeArm":["lforearm","leftlowerarm","llowerarm"],"RightForeArm":["rforearm","rightlowerarm","rlowerarm"],"LeftHand":["lhand","handl"],"RightHand":["rhand","handr"],"LeftFoot":["lfoot","footl"],"RightFoot":["rfoot","footr"],"LeftToeBase":["ltoe0","lefttoes","toel","ltoes"]}
	var keys: Array = [_normalized(label)]
	keys.append_array(aliases.get(label,[]))
	if not mapped.is_empty(): keys.push_front(mapped)
	# Prefer the explicit VRM humanoid mapping and exact aliases before suffix matches.
	for key in keys:
		for i in range(rig.get_bone_count()):
			if _normalized(String(rig.get_bone_name(i)))==String(key): return i
	for key in keys:
		for i in range(rig.get_bone_count()):
			if _normalized(String(rig.get_bone_name(i))).ends_with(String(key)): return i
	return -1

func _read_humanoid(data: Dictionary) -> void:
	var ext: Dictionary = data.get("extensions",{})
	var nodes: Array = data.get("nodes",[])
	var old: Dictionary = ext.get("VRM",{}).get("humanoid",{})
	for entry in old.get("humanBones",[]):
		var i := int(entry.get("node",-1))
		if i>=0 and i<nodes.size():
			human_names[String(entry.get("bone",""))] = String(nodes[i].get("name",""))
	var newer: Dictionary = ext.get("VRMC_vrm",{}).get("humanoid",{}).get("humanBones",{})
	for name in newer:
		var i := int(newer[name].get("node",-1))
		if i>=0 and i<nodes.size(): human_names[name] = String(nodes[i].get("name",""))

static func _own_children(scene_root: Node,node: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_own_children(scene_root,child)

func _optimize_airport_textures(scene_root: Node3D) -> void:
	# Each source model is packed only once. Share its materials and textures
	# among instances, and cap crowd texture resolution for integrated GPUs.
	var seen: Dictionary = {}
	var resized: Dictionary = {}
	for item in scene_root.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		if mesh.mesh==null: continue
		for i in range(mesh.mesh.get_surface_count()):
			var material := mesh.get_active_material(i) as StandardMaterial3D
			if material==null or seen.has(material.get_instance_id()): continue
			seen[material.get_instance_id()] = true
			for property in ["albedo_texture","normal_texture","roughness_texture","metallic_texture","ao_texture"]:
				var texture: Texture2D = material.get(property)
				if texture==null: continue
				var id := texture.get_instance_id()
				if resized.has(id):
					material.set(property,resized[id])
					continue
				if maxi(texture.get_width(),texture.get_height())<=AIRPORT_TEXTURE_CAP: continue
				var img := texture.get_image()
				if img==null or img.is_empty(): continue
				if img.is_compressed() and img.decompress()!=OK: continue
				var factor := float(AIRPORT_TEXTURE_CAP)/float(maxi(img.get_width(),img.get_height()))
				img.resize(maxi(1,roundi(img.get_width()*factor)),maxi(1,roundi(img.get_height()*factor)),Image.INTERPOLATE_LANCZOS)
				img.generate_mipmaps()
				var smaller := ImageTexture.create_from_image(img)
				resized[id] = smaller
				material.set(property,smaller)

func _initialize_model() -> void:
	if not is_inside_tree(): return
	if airport_role:
		for i in range(airport_delay):
			await get_tree().process_frame
			if not is_inside_tree(): return
	if airport_role and airport_scenes.has(source_path):
		var packed: PackedScene = airport_scenes[source_path]
		model = packed.instantiate() as Node3D
		human_names = airport_bone_maps[source_path]
	else:
		var preparation_started := Time.get_ticks_msec()
		var cache_key := HumanSceneCache.key_for(source_path,AIRPORT_TEXTURE_CAP) if airport_role and HumanSceneCache.enabled() else ""
		var cached := HumanSceneCache.read(cache_key) if not cache_key.is_empty() else {}
		if not cached.is_empty():
			var packed: PackedScene = cached.scene
			model = packed.instantiate() as Node3D
			if _prepared_model_usable(model):
				human_names = cached.human_names
				airport_scenes[source_path] = packed
				airport_bone_maps[source_path] = human_names.duplicate()
				print("MyCity humanos cache: HIT | ",source_path," | ms=",Time.get_ticks_msec()-preparation_started)
			elif model!=null:
				model.free()
				model = null
		if model==null:
			if not _prepare_source_model(cache_key,preparation_started): return
	if model==null:
		_abort("no se generó escena")
		return
	_finish_model_setup()

func _prepared_model_usable(candidate: Node3D) -> bool:
	if candidate==null: return false
	var rigs := candidate.find_children("*","Skeleton3D",true,false)
	if candidate is Skeleton3D: rigs.push_front(candidate)
	var has_rig := false
	for skeleton in rigs:
		if skeleton.get_bone_count()>0:
			has_rig = true
			break
	if not has_rig: return false
	for child in candidate.find_children("*","MeshInstance3D",true,false):
		if child.mesh!=null and child.mesh.get_surface_count()>0: return true
	return false

func _prepare_source_model(cache_key: String,preparation_started: int) -> bool:
	var doc := GLTFDocument.new()
	var gltf := GLTFState.new()
	var error := doc.append_from_file(ProjectSettings.globalize_path(source_path),gltf)
	if error!=OK:
		_abort("GLB error "+str(error))
		return false
	_read_humanoid(gltf.json)
	model = doc.generate_scene(gltf) as Node3D
	if model!=null and airport_role:
		_optimize_airport_textures(model)
		_own_children(model,model)
		var packed := PackedScene.new()
		if packed.pack(model)==OK:
			airport_scenes[source_path] = packed
			airport_bone_maps[source_path] = human_names.duplicate()
			var preparation_ms := Time.get_ticks_msec()-preparation_started
			var written := HumanSceneCache.write(cache_key,packed,human_names) if not cache_key.is_empty() else false
			print("MyCity humanos cache: MISS | ",source_path," | preparar ms=",preparation_ms," | disco=",written," | total ms=",Time.get_ticks_msec()-preparation_started)
	return true

func _finish_model_setup() -> void:
	model_mount = Node3D.new()
	add_child(model_mount)
	model_mount.add_child(model)
	if suppress_initial_proxy: model_mount.hide()
	var rigs := model.find_children("*","Skeleton3D",true,false)
	if model is Skeleton3D: rigs.push_front(model)
	for candidate in rigs:
		if rig==null or candidate.get_bone_count()>rig.get_bone_count(): rig = candidate as Skeleton3D
	if rig==null:
		_abort("sin esqueleto")
		return
	for item in model.find_children("*","AnimationPlayer",true,false):
		var anim := item as AnimationPlayer
		anim.stop()
		anim.active = false
	for item in model.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		if mesh.mesh==null: continue
		if mesh.skin!=null and not is_instance_valid(mesh.get_node_or_null(mesh.skeleton)):
			mesh.skeleton = mesh.get_path_to(rig)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sources.append(mesh)
		if mesh.mesh is ArrayMesh:
			var array_mesh := mesh.mesh as ArrayMesh
			var indices := Vector2i(-1,-1)
			for i in range(array_mesh.get_blend_shape_count()):
				var name := String(array_mesh.get_blend_shape_name(i)).to_lower()
				if name=="jawopen" or name.ends_with("jawopen") or name=="viseme_aa":
					if (airport_priority or ambient_activity=="talk") and not mouth_meshes.has(mesh):
						mouth_meshes.append(mesh)
						mouth_indices.append(i)
				if name=="eyeblinkleft": indices.x = i
				elif name=="eyeblinkright": indices.y = i
			if indices.x>=0 or indices.y>=0:
				blink_meshes.append(mesh)
				blink_indices.append(indices)
	# Wait for the skin registration, even if the player avatar is hidden
	# in first person. No city state is touched here.
	rig.force_update_all_bone_transforms()
	await get_tree().process_frame
	if not is_inside_tree(): return
	await get_tree().process_frame
	if not is_inside_tree(): return
	snapshot = Node3D.new()
	model_mount.add_child(snapshot)
	var bounds := AABB()
	var first := true
	var measure_airport := airport_role and not airport_pose_bounds.has(source_path)
	var measured_skin := false
	for mesh in sources:
		var baked: ArrayMesh
		if (not airport_role or measure_airport) and mesh.get_skin_reference()!=null:
			baked = mesh.bake_mesh_from_current_skeleton_pose()
			if baked!=null: measured_skin = true
		var geometry: Mesh = baked if baked!=null else mesh.mesh
		# Cull against the real skinned local bounds, not the bind pose.
		var posed_box := geometry.get_aabb()
		mesh.custom_aabb = posed_box.grow(maxf(.01,posed_box.size.length()*.65))
		var relative := model_mount.global_transform.affine_inverse()*mesh.global_transform
		var box: AABB = relative*geometry.get_aabb()
		if not box.size.is_finite() or box.size.y<=.000001:
			_abort("dimensiones de malla inválidas")
			return
		bounds = box if first else bounds.merge(box)
		first = false
		if not airport_role:
			var copy := MeshInstance3D.new()
			copy.mesh = geometry
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			snapshot.add_child(copy)
			copy.transform = relative
			for i in range(geometry.get_surface_count()):
				var material := mesh.get_active_material(i)
				if material!=null: copy.set_surface_override_material(i,material)
			copies.append(copy)
	if airport_role:
		if airport_pose_bounds.has(source_path):
			bounds = airport_pose_bounds[source_path]
			measured_skin = true
			first = false
		elif measured_skin and not first:
			airport_pose_bounds[source_path] = bounds
	if first or bounds.size.y<=.000001:
		_abort("sin geometría")
		return
	var foot := _bone("LeftFoot")
	var toe := _bone("LeftToeBase")
	var facing := 0.0
	if foot>=0 and toe>=0:
		var direction: Vector3 = global_basis.inverse()*rig.global_basis*(rig.get_bone_global_pose(toe).origin-rig.get_bone_global_pose(foot).origin)
		if direction.z<0.0: facing = PI
	var height := bounds.size.y
	var anchor := Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	if airport_role and not measured_skin:
		var head := _bone("Head")
		var hips := _bone("Hips")
		if head>=0 and hips>=0 and foot>=0:
			var head_pos := to_local(rig.to_global(rig.get_bone_global_pose(head).origin))
			var foot_pos := to_local(rig.to_global(rig.get_bone_global_pose(foot).origin))
			var hip_pos := to_local(rig.to_global(rig.get_bone_global_pose(hips).origin))
			var estimate := (head_pos.y-foot_pos.y)/.82
			if estimate>.00001 and (height<.35 or height>4.0 or absf(height-estimate)>estimate*.35):
				height = estimate
				anchor = Vector3(hip_pos.x,foot_pos.y-height*.045,hip_pos.z)
	var factor := 1.78/height
	if airport_role:
		if preload("res://runtime_log.gd").diagnostics(): print("MyCity aeropuerto suelo: ",source_path," | malla real=",measured_skin," | mínimo=",bounds.position.y," | altura=",height," | escala=",factor)
	var orientation := Basis(Vector3.UP,facing).scaled(Vector3.ONE*factor)
	model_mount.transform = Transform3D(orientation,Vector3.UP*base_offset-orientation*anchor)
	mount_rest = model_mount.position
	if airport_role:
		for mesh in sources:
			var relative := global_transform.affine_inverse()*mesh.global_transform
			mesh.custom_aabb = relative.affine_inverse()*AABB(Vector3(-1.1,-.6,-1.1),Vector3(2.2,3.0,2.2))
	var left := _bone("LeftUpLeg")
	var right := _bone("RightUpLeg")
	var sides: Array[String] = ["Left","Right"]
	if left>=0 and right>=0:
		if to_local(rig.to_global(rig.get_bone_global_pose(left).origin)).x>to_local(rig.to_global(rig.get_bone_global_pose(right).origin)).x:
			sides = ["Right","Left"]
	for i in range(2):
		for part in ["UpLeg","Leg","Arm","ForeArm","Hand"]:
			var index := _bone(sides[i]+part)
			if index<0: continue
			bone_ids[str(i)+part] = index
	# Imported VRM avatars often have a T-pose. Calibrate the actual
	# shoulder-to-elbow vector before recording the animation baseline.
	# Daniel is already relaxed, so do not alter his authored pose.
	if player_role or airport_role:
		for i in range(2): _relax_arm(i)
		rig.force_update_all_bone_transforms()
	for key in bone_ids:
		var index: int = bone_ids[key]
		baseline[index] = rig.get_bone_pose_rotation(index)
		var basis: Basis = (global_basis.inverse()*rig.global_basis*rig.get_bone_global_pose(index).basis).orthonormalized()
		bone_axes[index] = [basis.inverse()*Vector3.RIGHT,basis.inverse()*Vector3.BACK]
	face_head = _bone("Head")
	if face_head>=0: face_rest = rig.get_bone_pose_rotation(face_head)
	if player_role or airport_role:
		if preload("res://runtime_log.gd").diagnostics(): print("MyCity humano: mapa articulaciones=",bone_ids)
		# Let the render skeleton receive the calibrated rest pose before
		# baking. Keep the original proxy visible until then.
		await get_tree().process_frame
		if not is_inside_tree(): return
		await get_tree().process_frame
		if not is_inside_tree(): return
		if not airport_role: _update_baked()
	if officer_pose:
		officer_grip = Node3D.new()
		officer_grip.name = "RealPassportGrip"
		add_child(officer_grip)
	_capture_pool_rest()
	# Apply current seated/standing proxy pose before showing the human.
	_sample_pose()
	if officer_pose: _pose_officer_arms(1.0)
	if not ambient_activity.is_empty(): _pose_ambient_activity(0.0)
	initialized = true
	model_mount.show()
	_set_detail(true)
	if preload("res://runtime_log.gd").diagnostics(): print("MyCity humano: ",source_path," | huesos=",rig.get_bone_count()," | articulaciones=",bone_ids.size(),"/8 | mallas=",copies.size()," | altura=",bounds.size.y," | escala=",factor)

func _relax_arm(side: int) -> void:
	var upper: int = bone_ids.get(str(side)+"Arm",-1)
	var elbow: int = bone_ids.get(str(side)+"ForeArm",-1)
	if upper<0 or elbow<0:
		push_warning("MyCity humano: falta brazo o codo para relajar lado "+str(side))
		return
	rig.force_update_all_bone_transforms()
	var start := to_local(rig.to_global(rig.get_bone_global_pose(upper).origin))
	var end := to_local(rig.to_global(rig.get_bone_global_pose(elbow).origin))
	var direction := (end-start).normalized()
	# Already hanging naturally: leave the original shape intact.
	if direction.y<-.94: return
	var lateral := -1.0 if start.x<0.0 else 1.0
	var target := Vector3(lateral*.14,-1.0,.035).normalized()
	var basis: Basis = (global_basis.inverse()*rig.global_basis*rig.get_bone_global_pose(upper).basis).orthonormalized()
	var local_from := (basis.inverse()*direction).normalized()
	var local_to := (basis.inverse()*target).normalized()
	var correction := Quaternion(local_from,local_to)
	rig.set_bone_pose_rotation(upper,(rig.get_bone_pose_rotation(upper)*correction).normalized())
	rig.force_update_all_bone_transforms()
	var relaxed := (to_local(rig.to_global(rig.get_bone_global_pose(elbow).origin))-start).normalized()
	if preload("res://runtime_log.gd").diagnostics(): print("MyCity humano: brazo ",side," antes=",direction," después=",relaxed)

func _abort(reason: String) -> void:
	print("MyCity humano: respaldo procedural ",source_path," | ",reason)
	if is_instance_valid(model_mount): model_mount.hide()
	if suppress_initial_proxy:
		_set_proxy_suppressed(false)
		for i in range(old_meshes.size()):
			if is_instance_valid(old_meshes[i]): old_meshes[i].visible = old_visibility[i]
	queue_free()

func _set_proxy_suppressed(value: bool) -> void:
	# The procedural pivots still drive locomotion. Only their hidden facial
	# visibility work is disabled; classic/fallback modes restore it explicitly.
	if is_instance_valid(person) and person.has_method("set_motion_proxy_suppressed"):
		person.call("set_motion_proxy_suppressed",value)

func _set_detail(value: bool) -> void:
	detail_visible = value
	var use_human := value and render_mode!=2
	_set_proxy_suppressed(use_human)
	model.visible = use_human and (render_mode==0 or airport_role)
	snapshot.visible = use_human and render_mode==1 and not airport_role
	if is_instance_valid(activity_prop): activity_prop.visible = use_human
	for i in range(old_meshes.size()):
		if is_instance_valid(old_meshes[i]): old_meshes[i].visible = not use_human and old_visibility[i]

func set_render_mode(mode: int) -> void:
	render_mode = posmod(mode,3)
	if initialized: _set_detail(detail_visible)

func _rotate(key: String,pitch: float,roll: float = 0.0) -> void:
	if not bone_ids.has(key): return
	var index: int = bone_ids[key]
	var rest: Quaternion = baseline[index]
	var axes: Array = bone_axes[index]
	rig.set_bone_pose_rotation(index,rest*Quaternion(Vector3(axes[0]).normalized(),pitch)*Quaternion(Vector3(axes[1]).normalized(),roll))

func _sample_pose() -> bool:
	if legs.size()<2 or arms.size()<2: return false
	var angles: Array[float] = []
	for i in range(2):
		var knee := knees[i].rotation.x if knees.size()>i else maxf(0.0,-legs[i].rotation.x)*.65
		angles.append_array([legs[i].rotation.x,legs[i].rotation.z,knee,arms[i].rotation.x,arms[i].rotation.z])
	var changed := last_angles.size()!=angles.size()
	if not changed:
		for i in range(angles.size()):
			if absf(angles[i]-last_angles[i])>.025:
				changed = true
				break
	if not changed: return false
	last_angles = angles
	for i in range(2):
		var j := i*5
		_rotate(str(i)+"UpLeg",angles[j],angles[j+1])
		_rotate(str(i)+"Leg",angles[j+2])
		if not officer_pose:
			_rotate(str(i)+"Arm",angles[j+3],angles[j+4])
			_rotate(str(i)+"ForeArm",minf(0.0,angles[j+3])*.23)
	return true

func set_officer_document(has_document: bool,returning: bool) -> void:
	officer_document = has_document
	officer_returning = returning

func passport_grip() -> Node3D:
	if initialized and render_mode!=2 and is_instance_valid(officer_grip) and bone_ids.has("1Hand"):
		return officer_grip
	return null

func _joint_local(index: int) -> Vector3:
	return to_local(rig.to_global(rig.get_bone_global_pose(index).origin))

func _aim_joint(index: int,child: int,direction: Vector3) -> void:
	var current := _joint_local(child)-_joint_local(index)
	if current.length_squared()<.000001 or direction.length_squared()<.000001: return
	var basis: Basis = (global_basis.inverse()*rig.global_basis*rig.get_bone_global_pose(index).basis).orthonormalized()
	var from := (basis.inverse()*current.normalized()).normalized()
	var target := (basis.inverse()*direction.normalized()).normalized()
	rig.set_bone_pose_rotation(index,(rig.get_bone_pose_rotation(index)*Quaternion(from,target)).normalized())
	rig.force_update_all_bone_transforms()

# Ambient activity runs only for nearby, visible airport humans and uses
# the same fixed-length skeletal IK as the immigration officer.
func set_ambient_activity(role: String,offset: float,partner: Node3D=null) -> void:
	if has_meta("city_visual") and role!=ambient_activity:
		if is_instance_valid(activity_prop): activity_prop.queue_free()
		activity_prop = null
		last_angles.clear()
		face_yaw = 0.0
		face_pitch = 0.0
		speech_strength = 0.0
	ambient_activity = role
	activity_offset = offset
	activity_partner = partner

func _activity_box(at: Vector3,size: Vector3,color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var item := MeshInstance3D.new()
	item.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = .62
	item.material_override = mat
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	activity_prop.add_child(item)
	item.position = at

func _activity_cylinder(at: Vector3,height: float,radius: float,color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.height = height
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.radial_segments = 8
	var item := MeshInstance3D.new()
	item.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	item.material_override = mat
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	activity_prop.add_child(item)
	item.position = at

func _make_activity_prop() -> void:
	activity_prop = Node3D.new()
	activity_prop.name = "AmbientHandProp"
	add_child(activity_prop)
	if ambient_activity=="phone":
		_activity_box(Vector3.ZERO,Vector3(.068,.137,.011),Color("#25292d"))
		_activity_box(Vector3(0,.003,-.006),Vector3(.059,.116,.002),Color("#8ea7b6"))
		_activity_box(Vector3(0,.064,-.007),Vector3(.022,.003,.002),Color("#25292d"))
		_activity_box(Vector3(0,-.045,-.008),Vector3(.041,.017,.002),Color("#546d7e"))
	elif ambient_activity=="eat":
		_activity_box(Vector3(0,.025,0),Vector3(.075,.10,.046),Color("#b78148"))
		_activity_box(Vector3(0,.025,.023),Vector3(.065,.09,.008),Color("#e0c39a"))
	else:
		_activity_cylinder(Vector3(0,.014,0),.028,.0038,Color("#d6b383"))
		_activity_cylinder(Vector3(0,.047,0),.038,.0038,Color("#e7e2d7"))
		_activity_cylinder(Vector3(0,.069,0),.006,.0038,Color("#53514a"))

func _activity_arm(side: int,desired: Vector3) -> Vector3:
	var upper: int = bone_ids.get(str(side)+"Arm",-1)
	var elbow: int = bone_ids.get(str(side)+"ForeArm",-1)
	var hand: int = bone_ids.get(str(side)+"Hand",-1)
	if upper<0 or elbow<0 or hand<0: return Vector3.INF
	rig.set_bone_pose_rotation(upper,baseline[upper])
	rig.set_bone_pose_rotation(elbow,baseline[elbow])
	rig.set_bone_pose_rotation(hand,baseline[hand])
	rig.force_update_all_bone_transforms()
	var shoulder := _joint_local(upper)
	var a := shoulder.distance_to(_joint_local(elbow))
	var b := _joint_local(elbow).distance_to(_joint_local(hand))
	if minf(a,b)<.001: return Vector3.INF
	var offset := desired-shoulder
	if offset.length_squared()<.000001: return Vector3.INF
	var ray := offset.normalized()
	var reach := clampf(offset.length(),absf(a-b)+.001,a+b-.001)
	var along := (a*a+reach*reach-b*b)/(2.0*reach)
	var bend := sqrt(maxf(0.0,a*a-along*along))
	var lateral := -1.0 if side==0 else 1.0
	var pole := Vector3(lateral*.48,-1.0,-.15)
	var perpendicular := (pole-ray*pole.dot(ray)).normalized()
	if perpendicular.length_squared()<.001: perpendicular = Vector3(lateral,0,0)
	_aim_joint(upper,elbow,shoulder+ray*along+perpendicular*bend-shoulder)
	_aim_joint(elbow,hand,shoulder+ray*reach-_joint_local(elbow))
	var wrist := _joint_local(hand)
	return wrist+(wrist-_joint_local(elbow)).normalized()*.055

func _pose_ambient_activity(delta: float) -> void:
	activity_clock = fposmod(activity_clock+delta,120.0)
	var t := activity_clock+activity_offset
	if ambient_activity=="idle":
		face_yaw = sin(t*.42)*.16
		face_pitch = sin(t*.71)*.035
		speech_strength = 0.0
		_apply_airport_face()
		return
	var right: int = bone_ids.get("1Arm",-1)
	if right<0 or not bone_ids.has("1Hand"): return
	if ambient_activity=="trolley":
		# Use the real handle in world space. Both hands stay on it
		# whether the passenger is walking, turning, or waiting.
		if not is_instance_valid(activity_partner): return
		for side in range(2):
			var key := str(side)+"Arm"
			if not bone_ids.has(key): continue
			var lateral := -1.0 if side==0 else 1.0
			var grip := to_local(activity_partner.to_global(Vector3(-lateral*.23,1.02,.45)))
			var wrist := grip+Vector3(lateral*.018,.025,-.045)
			_activity_arm(side,wrist)
		face_yaw = sin(t*.6)*.055
		face_pitch = .09
		speech_strength = 0.0
		_apply_airport_face()
		return
	var shoulder := _joint_local(right)
	var head := _joint_local(face_head) if face_head>=0 else Vector3(0,1.58,0)
	var desired := shoulder+Vector3(.045,-.46,.16)
	var mouth := Vector3(head.x,head.y+.045,head.z+.115)
	var draw := 0.0
	if ambient_activity=="smoke":
		var cycle := fposmod(t,14.0)
		draw = smoothstep(3.0,4.2,cycle)*(1.0-smoothstep(5.8,7.0,cycle))
		var low := shoulder+Vector3(.09,-.46,.12)
		var raised := mouth+Vector3(.055,-.048,.095)
		desired = low.lerp(raised,draw)
		face_yaw = sin(t*.42)*.14
		face_pitch = -.03+draw*.05
	elif ambient_activity=="eat":
		var cycle := fposmod(t,11.0)
		draw = smoothstep(2.0,3.1,cycle)*(1.0-smoothstep(4.0,5.1,cycle))
		desired = (shoulder+Vector3(.08,-.42,.15)).lerp(mouth+Vector3(.03,-.035,.075),draw)
		face_pitch = .04+draw*.08
		speech_strength = draw*.12*absf(sin(t*7.0))
	elif ambient_activity=="phone":
		desired = shoulder+Vector3(-.12,-.21,.30+sin(t*.9)*.012)
		face_yaw = -.05
		face_pitch = .25+sin(t*.7)*.025
		if bone_ids.has("0Arm"):
			var left: int = bone_ids["0Arm"]
			var tap := .5+.5*sin(t*3.2)
			_activity_arm(0,_joint_local(left)+Vector3(.12,-.25,.28+tap*.045))
	elif ambient_activity=="talk":
		var speaking := maxf(0.0,sin(t*.85))
		desired = shoulder+Vector3(.08,-.49+.22*speaking,.09+.17*speaking)
		face_yaw = sin(t*.68)*.07
		face_pitch = sin(t*2.0)*.035
		speech_strength = speaking*(.28+.25*sin(t*17.0))
		if is_instance_valid(activity_partner):
			var local := to_local(activity_partner.global_position)
			face_yaw += clampf(atan2(local.x,local.z),-.22,.22)
	var palm := _activity_arm(1,desired)
	if palm.is_finite() and ambient_activity in ["smoke","phone","eat"]:
		if not is_instance_valid(activity_prop): _make_activity_prop()
		activity_prop.position = palm
		if ambient_activity=="smoke":
			var direction := Vector3(.55,.35,.65).normalized().lerp((mouth-palm).normalized(),draw).normalized()
			if direction.length_squared()>.001: activity_prop.quaternion = Quaternion(Vector3.UP,direction)
		else:
			activity_prop.rotation = Vector3(-.27,0,-.08)
	_apply_airport_face()

func _pose_officer_arms(blend: float) -> void:
	# Solve a two-segment arm in actor space. The elbow bends down and
	# slightly outward, never pointing up behind the shoulder.
	for side in range(2):
		var upper: int = bone_ids.get(str(side)+"Arm",-1)
		var elbow: int = bone_ids.get(str(side)+"ForeArm",-1)
		var hand: int = bone_ids.get(str(side)+"Hand",-1)
		if upper<0 or elbow<0 or hand<0: continue
		rig.set_bone_pose_rotation(upper,baseline[upper])
		rig.set_bone_pose_rotation(elbow,baseline[elbow])
		rig.set_bone_pose_rotation(hand,baseline[hand])
		rig.force_update_all_bone_transforms()
		var shoulder := _joint_local(upper)
		var a := shoulder.distance_to(_joint_local(elbow))
		var b := _joint_local(elbow).distance_to(_joint_local(hand))
		if minf(a,b)<.001: continue
		var lateral := -1.0 if side==0 else 1.0
		var desired := shoulder+Vector3(lateral*.035,-.22,.37)
		if officer_document:
			if side==1:
				# Rest the inspecting hand next to the actual passport on the counter.
				# The book stays supported even if the arm cannot reach fully.
				desired = to_local(Vector3(-2.80,1.13,-23.43))
			else:
				desired = shoulder+Vector3(-lateral*.025,-.24,.32)
		while officer_targets.size()<=side: officer_targets.append(desired)
		officer_targets[side] = officer_targets[side].lerp(desired,blend)
		var offset := officer_targets[side]-shoulder
		var ray := offset.normalized()
		var reach := clampf(offset.length(),absf(a-b)+.001,a+b-.001)
		var wrist_target := shoulder+ray*reach
		var along := (a*a+reach*reach-b*b)/(2.0*reach)
		var bend := sqrt(maxf(0.0,a*a-along*along))
		var pole := Vector3(lateral*.42,-1.0,-.12)
		var perpendicular := (pole-ray*pole.dot(ray)).normalized()
		var elbow_target := shoulder+ray*along+perpendicular*bend
		_aim_joint(upper,elbow,elbow_target-shoulder)
		_aim_joint(elbow,hand,wrist_target-_joint_local(elbow))
		# Keep the passport flat above the palm. The socket follows the
		# actual wrist, not the invisible procedural arm.
		if side==1 and is_instance_valid(officer_grip):
			var wrist := _joint_local(hand)
			var palm_direction := (wrist-_joint_local(elbow)).normalized()
			officer_grip.position = wrist+palm_direction*.065+Vector3.UP*.026
			officer_grip.rotation = Vector3(0,0,0)

func _update_baked() -> void:
	rig.force_update_all_bone_transforms()
	for i in range(sources.size()):
		var mesh := sources[i]
		if mesh.get_skin_reference()==null: continue
		var baked := mesh.bake_mesh_from_current_skeleton_pose()
		if baked==null: continue
		copies[i].mesh = baked
		for j in range(baked.get_surface_count()):
			var material := mesh.get_active_material(j)
			if material!=null: copies[i].set_surface_override_material(j,material)

func set_airport_face(yaw: float,pitch: float,strength: float) -> void:
	face_yaw = yaw
	face_pitch = pitch
	speech_strength = strength

func _apply_airport_face() -> void:
	if face_head>=0:
		var basis: Basis = (global_basis.inverse()*rig.global_basis*rig.get_bone_global_pose(face_head).basis).orthonormalized()
		# Apply small head movements relative to the original face pose.
		var x := (basis.inverse()*Vector3.RIGHT).normalized()
		var y := (basis.inverse()*Vector3.UP).normalized()
		rig.set_bone_pose_rotation(face_head,face_rest*Quaternion(y,face_yaw)*Quaternion(x,face_pitch))
	for i in range(mouth_meshes.size()):
		mouth_meshes[i].set_blend_shape_value(mouth_indices[i],speech_strength*.55)

# Additional poses only for Albertico; airport characters keep their existing behavior.
func _pose_albertico_motion(delta: float) -> void:
	motion_time += delta
	var seated := bool(person.get_meta("mycity_seated",false))
	if seated:
		var seated_spine := _bone("Spine")
		if seated_spine>=0 and baseline.has(seated_spine):
			rig.set_bone_pose_rotation(seated_spine,baseline[seated_spine])
		var hips := _bone("Hips")
		if hips>=0:
			rig.force_update_all_bone_transforms()
			var hip_height := _joint_local(hips).y
			var desired := (.79-person.position.y)/maxf(.01,person.scale.y)
			model_mount.position.y += clampf(desired-hip_height,-.25,.25)
		for side in range(2):
			var lateral := -1.0 if side==0 else 1.0
			_activity_arm(side,Vector3(lateral*.15,.88,.28))
		return
	var stride := float(person.get("stride_weight"))
	var walk_phase := float(person.get("phase"))
	model_mount.position = mount_rest+Vector3(sin(walk_phase)*.012*stride,absf(sin(walk_phase))*.021*stride,0)
	var grip: Node3D
	if person.has_meta("mycity_grip_prop"): grip = person.get_meta("mycity_grip_prop") as Node3D
	if not is_instance_valid(grip): grip = person.get("carried") as Node3D
	var table_mode := is_instance_valid(grip) and bool(person.get_meta("mycity_table_grip",false))
	var spine := _bone("Spine")
	if spine>=0:
		if not baseline.has(spine): baseline[spine] = rig.get_bone_pose_rotation(spine)
		var rest: Quaternion = baseline[spine]
		# Lean from the waist to reach the low tabletop with the real arm lengths.
		# Keep the feet and the original standing pose when carrying ends.
		var carry_bend := -.95 if table_mode else 0.0
		rig.set_bone_pose_rotation(spine,rest*Quaternion(Vector3.FORWARD,sin(walk_phase)*.035*stride+sin(motion_time*1.7)*.009)*Quaternion(Vector3.RIGHT,carry_bend+sin(motion_time*1.5)*.012))
	if is_instance_valid(grip):
		if table_mode:
			var near_edge := grip.to_local(person.global_position)
			var edge_side := 1.0 if near_edge.x>=0.0 else -1.0
			var first := to_local(grip.to_global(Vector3(edge_side*.63,-.055,-.22)))
			var second := to_local(grip.to_global(Vector3(edge_side*.63,-.055,.22)))
			# Arm 0 is on the actor's negative X side. Pair in actor space
			# so carrying from either end of a rotated table cannot cross arms.
			if first.x>second.x:
				var swap := first
				first = second
				second = swap
			_activity_arm(0,first)
			_activity_arm(1,second)
		else:
			for side in range(2):
				var lateral := -1.0 if side==0 else 1.0
				var target := grip.to_global(Vector3(lateral*.27,0,-.07))
				_activity_arm(side,to_local(target))
		last_angles.clear()
	elif stride<.12 and speech_strength<.05:
		face_yaw = sin(motion_time*.44)*.09
		face_pitch = sin(motion_time*.67)*.025

func _process(delta: float) -> void:
	if not is_instance_valid(person): return
	if not initialized: return
	if not person.is_visible_in_tree(): return
	var camera := get_viewport().get_camera_3d()
	var distance := 0.0
	if camera!=null and not player_role:
		distance = camera.global_position.distance_to(person.global_position)
		if not airport_role:
			var near := distance<FAR_DISTANCE if detail_visible else distance<NEAR_DISTANCE
			if near!=detail_visible: _set_detail(near)
	if not detail_visible or render_mode==2: return
	if render_mode==1: return
	sample_clock += delta
	var interval := SAMPLE_INTERVAL
	if airport_role and not airport_priority:
		var limit := 45.0 if has_meta("city_visual") else 24.0
		if distance>limit or (camera!=null and not camera.is_position_in_frustum(person.global_position+Vector3.UP)): return
		interval = 1.0/15.0 if distance<(15.0 if has_meta("city_visual") else 10.0) else 1.0/6.0
	if sample_clock<interval: return
	var step := sample_clock
	sample_clock = 0.0
	_sample_pose()
	if dedicated_albertico: _pose_albertico_motion(step)
	if officer_pose: _pose_officer_arms(minf(1.0,step*7.0))
	if not ambient_activity.is_empty(): _pose_ambient_activity(step)
	elif airport_priority: _apply_airport_face()
	var previous := blink_clock
	blink_clock = fposmod(blink_clock+step,4.4)
	if blink_clock<.16 or previous<.16:
		var blink := sin(PI*blink_clock/.16) if blink_clock<.16 else 0.0
		for i in range(blink_meshes.size()):
			var mesh := blink_meshes[i]
			var indices := blink_indices[i]
			if indices.x>=0: mesh.set_blend_shape_value(indices.x,blink)
			if indices.y>=0: mesh.set_blend_shape_value(indices.y,blink)
	# The native renderer handles skeletal deformation; no mesh readback or
	# allocation takes place during movement.
