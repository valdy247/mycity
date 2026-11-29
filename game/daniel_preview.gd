extends SceneTree
# Isolated QA viewer. It deliberately does not load the city, missions,
# procedural people, inventory or any save file.
const MODEL := "res://characters/local/daniel.glb"
var stage: Node3D
var mount: Node3D
var imported: Node3D
var snapshot: Node3D
var rig: Skeleton3D
var camera: Camera3D
var label: Label
var bones: Dictionary = {}
var rest: Dictionary = {}
var axes: Dictionary = {}
var ready_model := false
var has_snapshot := false
var live := false
var walking := false
var zoomed := false
var elapsed := 0.0
var refresh := 0.0
var last_b := false
var last_space := false
var last_z := false

func _initialize() -> void:
	_build.call_deferred()

func _build() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#303740")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e9eef6")
	environment.environment.ambient_light_energy = .85
	stage.add_child(environment)
	var key := DirectionalLight3D.new()
	stage.add_child(key)
	key.rotation_degrees = Vector3(-35,-25,0)
	key.light_energy = 1.1
	var fill := DirectionalLight3D.new()
	stage.add_child(fill)
	fill.rotation_degrees = Vector3(-35,145,0)
	fill.light_energy = .55
	var floor_node := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(12,12)
	floor_node.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#4b5159")
	floor_node.material_override = floor_material
	stage.add_child(floor_node)
	camera = Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.35
	camera.position = Vector3(0,1.13,4)
	camera.look_at(Vector3(0,.96,0))
	camera.make_current()
	var layer := CanvasLayer.new()
	stage.add_child(layer)
	label = Label.new()
	layer.add_child(label)
	label.position = Vector2(24,20)
	label.add_theme_font_size_override("font_size",19)
	label.add_theme_color_override("font_outline_color",Color.BLACK)
	label.add_theme_constant_override("outline_size",5)
	label.text = "DANIEL · Cargando el GLB verificado..."
	print("MyCity preview Daniel: inicio aislado")
	mount = Node3D.new()
	stage.add_child(mount)
	var path := ProjectSettings.globalize_path(MODEL)
	if not FileAccess.file_exists(path):
		_fail("No se encontró "+path)
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(path,state)
	if error!=OK:
		_fail("Error de importación GLB: "+str(error))
		return
	imported = document.generate_scene(state) as Node3D
	if imported==null:
		_fail("Godot no generó una escena 3D.")
		return
	mount.add_child(imported)
	var rigs := imported.find_children("*","Skeleton3D",true,false)
	if imported is Skeleton3D: rigs.push_front(imported)
	if rigs.is_empty():
		_fail("No se encontró el esqueleto.")
		return
	rig = rigs[0] as Skeleton3D
	for candidate in rigs:
		if candidate.get_bone_count()>rig.get_bone_count(): rig = candidate as Skeleton3D
	for item in imported.find_children("*","AnimationPlayer",true,false):
		var player := item as AnimationPlayer
		player.stop()
		player.active = false
	var meshes: Array[MeshInstance3D] = []
	for item in imported.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		if mesh.mesh==null: continue
		meshes.append(mesh)
		if mesh.skin!=null:
			mesh.skeleton = mesh.get_path_to(rig)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if meshes.is_empty():
		_fail("No se encontró geometría visible.")
		return
	rig.force_update_all_bone_transforms()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	# Bake a static copy once using the real pose. It serves as an independent
	# visual reference even if GPU skinning or a custom culling box misbehaves.
	snapshot = Node3D.new()
	mount.add_child(snapshot)
	var bounds := AABB()
	var first := true
	for mesh in meshes:
		var transform_to_mount := mount.global_transform.affine_inverse()*mesh.global_transform
		var baked: ArrayMesh
		if mesh.get_skin_reference()!=null and mesh.has_method("bake_mesh_from_current_skeleton_pose"):
			baked = mesh.bake_mesh_from_current_skeleton_pose()
		var geometry: Mesh = baked if baked!=null else mesh.mesh
		var box: AABB = transform_to_mount*geometry.get_aabb()
		print("MyCity preview Daniel: bind=",mesh.get_aabb()," | pose=",geometry.get_aabb()," | mundo=",box)
		if box.size.y<=.000001 or not box.size.is_finite(): continue
		bounds = box if first else bounds.merge(box)
		first = false
		if baked!=null:
			var copy := MeshInstance3D.new()
			copy.mesh = baked
			snapshot.add_child(copy)
			copy.transform = transform_to_mount
			for i in range(baked.get_surface_count()):
				var material := mesh.get_active_material(i)
				if material!=null: copy.set_surface_override_material(i,material)
			mesh.custom_aabb = baked.get_aabb().grow(baked.get_aabb().size.length()*.25)
			has_snapshot = true
	if first:
		_fail("La geometría no tiene dimensiones utilizables.")
		return
	var factor := 1.78/bounds.size.y
	mount.scale = Vector3.ONE*factor
	mount.position = -Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*factor
	# Select front using the toe direction, without altering the imported rig.
	var foot := rig.find_bone("LeftFoot")
	var toe := rig.find_bone("LeftToeBase")
	if foot>=0 and toe>=0:
		var direction := rig.global_basis*(rig.get_bone_global_pose(toe).origin-rig.get_bone_global_pose(foot).origin)
		if direction.z<0.0:
			mount.rotate_y(PI)
			mount.position = mount.position.rotated(Vector3.UP,PI)
	for name in ["LeftUpLeg","RightUpLeg","LeftLeg","RightLeg","LeftArm","RightArm","LeftForeArm","RightForeArm"]:
		var index := rig.find_bone(name)
		if index<0: continue
		bones[name] = index
		rest[index] = rig.get_bone_pose_rotation(index)
		var basis: Basis = (rig.global_basis*rig.get_bone_global_pose(index).basis).orthonormalized()
		axes[index] = basis.inverse()*Vector3.RIGHT
	ready_model = true
	# Display the baked visual first, then let the user test the animated rig.
	_set_live(not has_snapshot)
	print("MyCity preview Daniel: OK | huesos=",rig.get_bone_count()," | mallas=",meshes.size()," | altura=",bounds.size.y," | escala=",factor," | copia=",has_snapshot)
	_update_label()

func _fail(message: String) -> void:
	label.text = "DANIEL · "+message+"\nEsc: cerrar"
	push_error("MyCity preview Daniel: "+message)

func _set_live(value: bool) -> void:
	live = value or not has_snapshot
	imported.visible = live
	snapshot.visible = not live

func _pose(name: String,angle: float) -> void:
	if not bones.has(name): return
	var index: int = bones[name]
	var initial: Quaternion = rest[index]
	var axis: Vector3 = axes[index]
	rig.set_bone_pose_rotation(index,initial*Quaternion(axis.normalized(),angle))

func _update_label() -> void:
	label.text = "DANIEL · PRUEBA 3D INDEPENDIENTE\n%s · %d huesos · %d FPS\nFlechas: girar   Z: rostro   B: malla / rig   Espacio: caminar   Esc: cerrar" % ["Rig animado" if live else "Vista de la malla (pose fija)",rig.get_bone_count(),Engine.get_frames_per_second()]

func _process(delta: float) -> bool:
	if Input.is_key_pressed(KEY_ESCAPE): return true
	if not ready_model: return false
	if Input.is_key_pressed(KEY_LEFT): mount.rotate_y(delta*1.5)
	if Input.is_key_pressed(KEY_RIGHT): mount.rotate_y(-delta*1.5)
	var b := Input.is_key_pressed(KEY_B)
	if b and not last_b:
		walking = false
		_set_live(not live)
	last_b = b
	var space := Input.is_key_pressed(KEY_SPACE)
	if space and not last_space:
		walking = not walking
		_set_live(true)
	last_space = space
	var z := Input.is_key_pressed(KEY_Z)
	if z and not last_z:
		zoomed = not zoomed
		camera.size = .65 if zoomed else 2.35
		camera.position = Vector3(0,1.64 if zoomed else 1.13,4)
		camera.look_at(Vector3(0,1.56 if zoomed else .96,0))
	last_z = z
	if live:
		elapsed += delta
		var swing := sin(elapsed*6.5)*.40 if walking else 0.0
		_pose("LeftUpLeg",swing)
		_pose("RightUpLeg",-swing)
		_pose("LeftLeg",maxf(0.0,-swing)*.8)
		_pose("RightLeg",maxf(0.0,swing)*.8)
		_pose("LeftArm",-swing*.7)
		_pose("RightArm",swing*.7)
	refresh += delta
	if refresh>=.4:
		refresh = 0.0
		_update_label()
	return false
