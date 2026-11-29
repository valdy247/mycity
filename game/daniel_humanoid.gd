extends Node3D
# Experimental visual adapter: keep the original Person pivots and all story
# logic. A skinned humanoid follows those pivots instead of replacing them.
const MODEL_PATH := "res://characters/local/daniel.glb"
const NEAR_DISTANCE := 16.0
const FAR_DISTANCE := 21.0
static var model_scene: PackedScene
static var attempted := false
static var last_error := ""

var person: Node3D
var model: Node3D
var model_mount: Node3D
var rig: Skeleton3D
var old_meshes: Array[GeometryInstance3D] = []
var baseline: Dictionary = {}
var bone_axes: Dictionary = {}
var leg_bones: Array[int] = []
var knee_bones: Array[int] = []
var arm_bones: Array[int] = []
var elbow_bones: Array[int] = []
var blink_meshes: Array[MeshInstance3D] = []
var blink_indices: Array[Vector2i] = []
var detail_visible := false
var blink_time := 0.0
var distance_clock := 0.0

static func available() -> bool:
	return not OS.get_cmdline_user_args().has("--classic-people") and (ResourceLoader.exists(MODEL_PATH) or FileAccess.file_exists(MODEL_PATH))

static func _own_children(root: Node, node: Node) -> void:
	for child in node.get_children():
		child.owner = root
		_own_children(root,child)

static func _load_model() -> Node3D:
	if model_scene!=null:
		return model_scene.instantiate() as Node3D
	var absolute := ProjectSettings.globalize_path(MODEL_PATH)
	print("MyCity Daniel HD: buscando ",absolute," | existe=",FileAccess.file_exists(absolute))
	if not available():
		last_error = "modelo ausente o modo clásico activado"
		return null
	# Read the verified local binary directly. Avoid stale editor imports and
	# do not require a .godot cache to have been generated first.
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(absolute,state)
	if error==OK:
		var root := document.generate_scene(state)
		if root is Node3D:
			_own_children(root,root)
			var packed := PackedScene.new()
			if packed.pack(root)==OK: model_scene = packed
			return root
		last_error = "GLTFDocument no generó un Node3D"
	else:
		last_error = "GLTFDocument error "+str(error)
	if ResourceLoader.exists(MODEL_PATH):
		var imported := ResourceLoader.load(MODEL_PATH) as PackedScene
		if imported!=null:
			model_scene = imported
			return model_scene.instantiate() as Node3D
	print("MyCity Daniel HD: FALLÓ carga: ",last_error)
	return null

func _normalized_bone(label: String) -> String:
	return label.to_lower().replace("mixamorig","").replace("bip01","").replace(" ","").replace("_","").replace(".","").replace(":","").replace("-","")

func _bone(label: String) -> int:
	if not is_instance_valid(rig): return -1
	var exact := rig.find_bone(label)
	if exact>=0: return exact
	var aliases: Dictionary = {
		"LeftUpLeg":["lthigh","thighl","leftthigh","upperlegl"],
		"RightUpLeg":["rthigh","thighr","rightthigh","upperlegr"],
		"LeftLeg":["lcalf","calfl","leftcalf","lowerlegl","shinl"],
		"RightLeg":["rcalf","calfr","rightcalf","lowerlegr","shinr"],
		"LeftArm":["lupperarm","upperarml","leftupperarm"],
		"RightArm":["rupperarm","upperarmr","rightupperarm"],
		"LeftForeArm":["lforearm","forearml","lowerarml","leftlowerarm"],
		"RightForeArm":["rforearm","forearmr","lowerarmr","rightlowerarm"],
		"LeftFoot":["lfoot","footl"],"LeftToeBase":["ltoe0","toel","balll"]
	}
	var keys: Array = [_normalized_bone(label)]
	keys.append_array(aliases.get(label,[]))
	for index in range(rig.get_bone_count()):
		var candidate := _normalized_bone(String(rig.get_bone_name(index)))
		for key in keys:
			if candidate==String(key) or candidate.ends_with(String(key)): return index
	return -1

func attach_to(actor: Node3D) -> bool:
	person = actor
	model = _load_model()
	if model==null:
		print("MyCity Daniel HD: respaldo procedural: ",last_error)
		return false
	# Capture only the original anatomy; future cuffs, props and labels
	# remain under the original mission controller.
	for item in actor.find_children("*","GeometryInstance3D",true,false):
		var visual := item as GeometryInstance3D
		if visual!=null and visual.visible: old_meshes.append(visual)
	# attach_to is called before this adapter is parented; model transforms
	# are relative to the existing actor once the adapter is in the tree.
	actor.add_child(self)
	model_mount = Node3D.new()
	add_child(model_mount)
	model_mount.add_child(model)
	var rigs := model.find_children("*","Skeleton3D",true,false)
	if model is Skeleton3D: rigs.push_front(model)
	if rigs.is_empty():
		_abort("el archivo no contiene Skeleton3D")
		return false
	for candidate in rigs:
		if rig==null or candidate.get_bone_count()>rig.get_bone_count(): rig = candidate as Skeleton3D
	var bone_names := PackedStringArray()
	for index in range(rig.get_bone_count()): bone_names.append(String(rig.get_bone_name(index)))
	print("MyCity Daniel HD: huesos=",rig.get_bone_count()," | nombres=",", ".join(bone_names))
	# The input is a 1.70 m adult; normalize the visible bounds and feet
	# to the original 1.83 m proxy. Preserve existing actor scale changes.
	var bounds := AABB()
	var first := true
	var meshes: Array[MeshInstance3D] = []
	for item in model.find_children("*","MeshInstance3D",true,false):
		var mesh_node := item as MeshInstance3D
		if mesh_node.mesh==null: continue
		meshes.append(mesh_node)
		# Explicitly link the imported skin to its actual skeleton. A missing
		# skeleton path leaves the GLB in its tiny unskinned bind geometry.
		if mesh_node.skin!=null and not is_instance_valid(mesh_node.get_node_or_null(mesh_node.skeleton)):
			mesh_node.skeleton = mesh_node.get_path_to(rig)
		var box: AABB = (global_transform.affine_inverse()*mesh_node.global_transform)*mesh_node.get_aabb()
		if box.size.length_squared()<.000001: continue
		bounds = box if first else bounds.merge(box)
		first = false
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh_node.mesh is ArrayMesh:
			var array_mesh := mesh_node.mesh as ArrayMesh
			var indices := Vector2i(-1,-1)
			for shape in range(array_mesh.get_blend_shape_count()):
				var label := String(array_mesh.get_blend_shape_name(shape)).to_lower()
				if label=="eyeblinkleft": indices.x = shape
				elif label=="eyeblinkright": indices.y = shape
			if indices.x>=0 or indices.y>=0:
				blink_meshes.append(mesh_node)
				blink_indices.append(indices)
	# The imported mesh AABB is in bind coordinates (the Rocketbox GLB
	# has a centimetre-scaled mesh), not its skinned standing height.
	# Use the skeleton in actor coordinates and a dedicated normalization
	# parent so we do not multiply the original GLB root translation.
	rig.force_update_all_bone_transforms()
	var head := _bone("Head")
	var hips := _bone("Hips")
	var foot := _bone("LeftFoot")
	var other_foot := _bone("RightFoot")
	if head<0 or hips<0 or foot<0 or other_foot<0:
		_abort("faltan referencias de escala del esqueleto")
		return false
	var head_at := _joint_at(head)
	var hips_at := _joint_at(hips)
	var feet_at := (_joint_at(foot)+_joint_at(other_foot))*.5
	var span := head_at.y-feet_at.y
	print("MyCity Daniel HD: malla bind=",bounds," | cabeza=",head_at," | cadera=",hips_at," | pies=",feet_at," | tramo=",span)
	if not is_finite(span) or span<=.00001:
		_abort("altura de esqueleto inválida")
		return false
	# Approximate crown and sole from anatomical landmarks. Typical head
	# joint to ankle spans 82% of total standing height.
	var height := span/.82
	var base_y := feet_at.y-height*.045
	var factor := 1.82/height
	# Facing is determined before scaling. Rotate the entire mount, then
	# translate the rotated feet/hips anchor rather than the imported root.
	var facing := 0.0
	var toe := _bone("LeftToeBase")
	if toe>=0:
		var forward := _joint_at(toe)-_joint_at(foot)
		if forward.z<-.00001: facing = PI
	var orientation := Basis(Vector3.UP,facing).scaled(Vector3.ONE*factor)
	var anchor := Vector3(hips_at.x,base_y,hips_at.z)
	model_mount.transform = Transform3D(orientation,-(orientation*anchor))
	# A tiny bind-space AABB can cull the animated body. Use a modest
	# actor-space box transformed into each mesh's local coordinates.
	for mesh_node in meshes:
		var relative := global_transform.affine_inverse()*mesh_node.global_transform
		mesh_node.custom_aabb = relative.affine_inverse()*AABB(Vector3(-.85,-.35,-.85),Vector3(1.7,2.65,1.7))
	print("MyCity Daniel HD: escala normalizada=",factor," | altura estimada=",height," | cabeza final=",_joint_at(head)," | pies finales=",_joint_at(foot))
	# Derive left/right from the actual rest positions, not exporter naming.
	var left_hip := _bone("LeftUpLeg")
	var right_hip := _bone("RightUpLeg")
	var sides: Array[String] = ["Left","Right"]
	if left_hip>=0 and right_hip>=0:
		var left_x := to_local(rig.to_global(rig.get_bone_global_pose(left_hip).origin)).x
		var right_x := to_local(rig.to_global(rig.get_bone_global_pose(right_hip).origin)).x
		if left_x>right_x: sides = ["Right","Left"]
	for side in sides:
		leg_bones.append(_bone(side+"UpLeg"))
		knee_bones.append(_bone(side+"Leg"))
		arm_bones.append(_bone(side+"Arm"))
		elbow_bones.append(_bone(side+"ForeArm"))
	for indices in [leg_bones,knee_bones,arm_bones,elbow_bones]:
		for index in indices:
			if index<0: continue
			baseline[index] = rig.get_bone_pose_rotation(index)
			var orientation: Basis = (global_basis.inverse()*rig.global_basis*rig.get_bone_global_pose(index).basis).orthonormalized()
			bone_axes[index] = [orientation.inverse()*Vector3.RIGHT,orientation.inverse()*Vector3.BACK]
	print("MyCity Daniel HD: articulaciones enlazadas=",baseline.size(),"/8")
	if baseline.size()<8: push_warning("MyCity Daniel HD: faltan articulaciones; se muestra el modelo con movimiento parcial.")
	# Never play imported clips over the mission's procedural choreography.
	for node in model.find_children("*","AnimationPlayer",true,false):
		var player := node as AnimationPlayer
		player.stop()
		player.active = false
	_set_detail(true)
	_update_pose()
	print("MyCity Daniel HD: humanoid activo, huesos=",rig.get_bone_count(),", mallas faciales=",blink_meshes.size())
	return true

func _joint_at(index: int) -> Vector3:
	return to_local(rig.to_global(rig.get_bone_global_pose(index).origin))

func _abort(reason: String) -> void:
	print("MyCity Daniel HD: respaldo procedural: ",reason)
	if is_instance_valid(model): model.hide()
	queue_free()

func _set_detail(value: bool) -> void:
	detail_visible = value
	model.visible = value
	for mesh in old_meshes:
		if is_instance_valid(mesh): mesh.visible = not value

func _rotate(index: int, pitch: float, roll: float = 0.0) -> void:
	if index<0 or not baseline.has(index): return
	var rest: Quaternion = baseline[index]
	var axes: Array = bone_axes[index]
	rig.set_bone_pose_rotation(index,rest*Quaternion(Vector3(axes[0]).normalized(),pitch)*Quaternion(Vector3(axes[1]).normalized(),roll))

func _update_pose() -> void:
	var limbs: Array = person.get("limbs")
	var knees: Array = person.get("knees")
	var arms: Array = person.get("arms")
	if limbs.size()<2 or knees.size()<2 or arms.size()<2: return
	for i in range(2):
		var leg: Node3D = limbs[i]
		var knee: Node3D = knees[i]
		var arm: Node3D = arms[i]
		_rotate(leg_bones[i],leg.rotation.x,leg.rotation.z)
		_rotate(knee_bones[i],knee.rotation.x)
		_rotate(arm_bones[i],arm.rotation.x,arm.rotation.z)
		# A slight elbow bend gives the hands a natural shape during walking
		# and follows the existing handcuff/gesturing poses approximately.
		_rotate(elbow_bones[i],minf(0.0,arm.rotation.x)*.23)

func _process(delta: float) -> void:
	if not is_instance_valid(model) or not is_instance_valid(rig) or not is_instance_valid(person): return
	if not person.is_visible_in_tree(): return
	distance_clock += delta
	if distance_clock>=.15:
		distance_clock = 0.0
		var camera := get_viewport().get_camera_3d()
		if camera!=null:
			var distance := camera.global_position.distance_to(person.global_position)
			var show_detail := distance<FAR_DISTANCE if detail_visible else distance<NEAR_DISTANCE
			if show_detail!=detail_visible: _set_detail(show_detail)
	if not detail_visible: return
	_update_pose()
	blink_time = fposmod(blink_time+delta,4.4)
	var blink := sin(PI*blink_time/.16) if blink_time<.16 else 0.0
	for i in range(blink_meshes.size()):
		var mesh := blink_meshes[i]
		if not is_instance_valid(mesh): continue
		var indices := blink_indices[i]
		if indices.x>=0: mesh.set_blend_shape_value(indices.x,blink)
		if indices.y>=0: mesh.set_blend_shape_value(indices.y,blink)
