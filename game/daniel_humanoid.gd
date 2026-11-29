extends Node3D
# Shared two-character pilot. The original gameplay pivots/colliders remain
# authoritative. Bake only during initialization to measure and capture the
# fallback pose. During play the renderer deforms the original skinned mesh.
const MODEL_PATH := "res://characters/local/daniel.glb"
const PLAYER_PATH := "res://characters/local/human_realistic.glb"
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
var sample_clock := 0.0
var blink_clock := 0.0
var last_angles: Array[float] = []
var blink_meshes: Array[MeshInstance3D] = []
var blink_indices: Array[Vector2i] = []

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
	person = actor
	source_path = path
	player_role = is_player
	base_offset = -.80 if player_role else 0.0
	legs.assign(leg_pivots)
	knees.assign(knee_pivots)
	arms.assign(arm_pivots)
	for item in actor.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		old_meshes.append(mesh)
		old_visibility.append(mesh.visible)
	actor.add_child(self)
	add_to_group("mycity_humanoid_visuals")
	if OS.get_cmdline_user_args().has("--static-humans"): render_mode = 1
	if not airport_role or airport_delay>=0: _initialize_model.call_deferred()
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
				if maxi(texture.get_width(),texture.get_height())<=1024: continue
				var img := texture.get_image()
				if img==null or img.is_empty(): continue
				if img.is_compressed() and img.decompress()!=OK: continue
				var factor := 1024.0/float(maxi(img.get_width(),img.get_height()))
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
		var doc := GLTFDocument.new()
		var gltf := GLTFState.new()
		var error := doc.append_from_file(ProjectSettings.globalize_path(source_path),gltf)
		if error!=OK:
			_abort("GLB error "+str(error))
			return
		_read_humanoid(gltf.json)
		model = doc.generate_scene(gltf) as Node3D
		if model!=null and airport_role:
			_optimize_airport_textures(model)
			_own_children(model,model)
			var packed := PackedScene.new()
			if packed.pack(model)==OK:
				airport_scenes[source_path] = packed
				airport_bone_maps[source_path] = human_names.duplicate()
	if model==null:
		_abort("no se generó escena")
		return
	model_mount = Node3D.new()
	add_child(model_mount)
	model_mount.add_child(model)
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
					if airport_priority and not mouth_meshes.has(mesh):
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
		print("MyCity aeropuerto suelo: ",source_path," | malla real=",measured_skin," | mínimo=",bounds.position.y," | altura=",height," | escala=",factor)
	var orientation := Basis(Vector3.UP,facing).scaled(Vector3.ONE*factor)
	model_mount.transform = Transform3D(orientation,Vector3.UP*base_offset-orientation*anchor)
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
		print("MyCity humano: mapa articulaciones=",bone_ids)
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
	# Apply current seated/standing proxy pose before showing the human.
	_sample_pose()
	if officer_pose: _pose_officer_arms(1.0)
	initialized = true
	_set_detail(true)
	print("MyCity humano: ",source_path," | huesos=",rig.get_bone_count()," | articulaciones=",bone_ids.size(),"/8 | mallas=",copies.size()," | altura=",bounds.size.y," | escala=",factor)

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
	print("MyCity humano: brazo ",side," antes=",direction," después=",relaxed)

func _abort(reason: String) -> void:
	print("MyCity humano: respaldo procedural ",source_path," | ",reason)
	if is_instance_valid(model_mount): model_mount.hide()
	queue_free()

func _set_detail(value: bool) -> void:
	detail_visible = value
	var use_human := value and render_mode!=2
	model.visible = use_human and (render_mode==0 or airport_role)
	snapshot.visible = use_human and render_mode==1 and not airport_role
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

func _process(delta: float) -> void:
	if not initialized or not is_instance_valid(person) or not person.is_visible_in_tree(): return
	var camera := get_viewport().get_camera_3d()
	var distance := 0.0
	if camera!=null and not player_role:
		distance = camera.global_position.distance_to(person.global_position)
		if not airport_role:
			var near := distance<FAR_DISTANCE if detail_visible else distance<NEAR_DISTANCE
			if near!=detail_visible: _set_detail(near)
	if not detail_visible or render_mode==2: return
	# Original facial blink code can re-enable a proxy eye. Keep proxy hidden.
	for mesh in old_meshes:
		if is_instance_valid(mesh) and mesh.visible: mesh.hide()
	if render_mode==1: return
	sample_clock += delta
	var interval := SAMPLE_INTERVAL
	if airport_role and not airport_priority:
		if distance>24.0 or (camera!=null and not camera.is_position_in_frustum(person.global_position+Vector3.UP)): return
		interval = 1.0/15.0 if distance<10.0 else 1.0/6.0
	if sample_clock<interval: return
	var step := sample_clock
	sample_clock = 0.0
	_sample_pose()
	if officer_pose: _pose_officer_arms(minf(1.0,step*7.0))
	if airport_priority: _apply_airport_face()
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
