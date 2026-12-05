extends "res://daniel_mission.gd"
# Independent interior workshop. Reuse the tested materials, mesh bounds,
# collisions and editor without creating a city, party or mission save.
var player: CharacterBody3D
var play_camera: Camera3D
var status: Label
var party_hud_hidden := false
var lab_yaw := 0.0
var lab_pitch := -.08
var lab_looking := false
var shared_box := BoxMesh.new()
var material_cache: Dictionary = {}

func _ready() -> void:
	var started := Time.get_ticks_msec()
	game = self
	business = self
	room = Node3D.new()
	room.name = "Calabozo"
	add_child(room)
	room.position = ROOM
	_build_lab()
	_add_reception_poster()
	_make_lab_player()
	var hud := CanvasLayer.new()
	add_child(hud)
	status = Label.new()
	status.position = Vector2(16,16)
	hud.add_child(status)
	_update_hud()
	creative = InteriorCreative.new()
	room.add_child(creative)
	creative.setup(self,creative_wall,"calabozo")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	creative.open()
	print("MyCity creativo calabozo: ",Time.get_ticks_msec()-started," ms | sin ciudad ni NPC")

func _mat(color: Color) -> StandardMaterial3D:
	if material_cache.has(color): return material_cache[color]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = .84
	material_cache[color] = m
	return m

func _box(parent: Node3D,p: Vector3,size: Vector3,color: Color) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = shared_box
	obj.material_override = _mat(color)
	parent.add_child(obj)
	obj.position = p
	obj.scale = size
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return obj

func _build_lab() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#252930")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#e7e8e9")
	env.environment.ambient_light_energy = .45
	add_child(env)
	var plaster := Color("#bcb9ac")
	var floor_color := Color("#a59a88")
	creative_wall = _qa_house_finish(plaster,false)
	_load_wall_texture()
	var floor_mat := _qa_house_finish(floor_color,true)
	# Two equal 6.8 x 4.9 m compartments separated by a central open doorway.
	# Dimensions include the same wall thickness as Daniel's QA house.
	_solid(Vector3(0,-.10,-1.1),Vector3(6.8,.20,9.8),floor_color,floor_mat)
	for x in [-3.40,3.40]:
		_solid(Vector3(x,1.43,-1.1),Vector3(.16,2.86,9.8),plaster,creative_wall)
	for z in [-5.92,3.72]:
		_solid(Vector3(0,1.43,z),Vector3(6.8,2.86,.16),plaster,creative_wall)
	_solid(Vector3(0,2.88,-1.1),Vector3(6.8,.14,9.8),Color("#dedbd2"))
	for x in [-2.0,2.0]:
		_solid(Vector3(x,1.43,-1.1),Vector3(2.8,2.86,.14),plaster,creative_wall)
	_solid(Vector3(0,2.50,-1.1),Vector3(1.20,.72,.14),plaster,creative_wall)
	# Plain, open frame. No furniture, props, characters or prior layouts.
	for x in [-.60,.60]:
		_box(room,Vector3(x,1.07,-1.1),Vector3(.045,2.14,.19),Color("#77786f"))
	_box(room,Vector3(0,2.14,-1.1),Vector3(1.24,.045,.19),Color("#77786f"))
	_qa_ceiling_lamp(Vector3(0,2.76,1.32),"Luz recibidor",1.3,5.0)
	_qa_ceiling_lamp(Vector3(0,2.76,-3.52),"Luz compartimento",1.3,5.0)

func _load_wall_texture() -> void:
	var path := "res://characters/local/fiesta/pared_4ta.png"
	if not FileAccess.file_exists(path): return
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image==null or image.is_empty():
		push_warning("MyCity: textura de paredes no válida.")
		return
	var aspect := float(image.get_width())/float(image.get_height())
	var factor := minf(1.0,1024.0/float(maxi(image.get_width(),image.get_height())))
	image.resize(maxi(1,roundi(image.get_width()*factor)),maxi(1,roundi(image.get_height()*factor)),Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	creative_wall.set_shader_parameter("wall_image",ImageTexture.create_from_image(image))
	creative_wall.set_shader_parameter("wall_image_width",maxf(.1,2.86*aspect))
	creative_wall.set_shader_parameter("wall_style",4)

func _add_reception_poster() -> void:
	# Local texture, no GLB, no additional light or physics body.
	var path := "res://characters/local/fiesta/cartel_4ta.png"
	if not FileAccess.file_exists(path): return
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image==null or image.is_empty():
		push_warning("MyCity: no se pudo leer el cartel de la 4ta.")
		return
	image.resize(1024,576,Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = .95
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var quad := QuadMesh.new()
	quad.size = Vector2(2.10,1.18125)
	var poster := MeshInstance3D.new()
	poster.mesh = quad
	poster.material_override = material
	poster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(poster)
	# East wall interior surface is x=3.32; desk faces the -X aisle.
	poster.position = Vector3(3.308,1.98,1.10)
	poster.rotation.y = -PI*.5
	poster.set_meta("creative_asset","Cartel 4ta")
	poster.set_meta("creative_texture","cartel_4ta.png")

func _make_lab_player() -> void:
	player = CharacterBody3D.new()
	player.collision_mask = 1
	add_child(player)
	var shape := CapsuleShape3D.new()
	shape.radius = .28
	shape.height = 1.60
	var collider := CollisionShape3D.new()
	collider.shape = shape
	player.add_child(collider)
	player.global_position = ROOM+Vector3(0,.86,2.55)
	play_camera = Camera3D.new()
	play_camera.near = .035
	play_camera.far = 35.0
	play_camera.position.y = .65
	player.add_child(play_camera)
	play_camera.rotation.x = lab_pitch
	play_camera.make_current()

func set_party_hud_hidden(hidden: bool) -> void:
	party_hud_hidden = hidden
	if is_instance_valid(status): status.visible = not hidden

func _update_hud() -> void:
	if is_instance_valid(status):
		status.text = "CALABOZO · VISTA DE PRUEBA | F2 editar | WASD caminar | clic derecho mirar"

func _input(event: InputEvent) -> void:
	if not is_instance_valid(creative): return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F2:
		if creative.active: creative.close()
		else: creative.open()
		get_viewport().set_input_as_handled()
		return
	if creative.active and creative.handle_scene_pointer(event):
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(creative): return
	if creative.active:
		creative.handle(event)
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:
		lab_looking = event.pressed
	if event is InputEventMouseMotion and lab_looking:
		lab_yaw -= event.relative.x*.004
		lab_pitch = clampf(lab_pitch-event.relative.y*.004,-1.48,1.48)
		player.rotation.y = lab_yaw
		play_camera.rotation.x = lab_pitch

func _physics_process(delta: float) -> void:
	if not is_instance_valid(creative): return
	if creative.active:
		creative.tick(delta)
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): lab_looking = false
	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): move.z -= 1
	if Input.is_physical_key_pressed(KEY_S): move.z += 1
	if Input.is_physical_key_pressed(KEY_A): move.x -= 1
	if Input.is_physical_key_pressed(KEY_D): move.x += 1
	move = move.normalized().rotated(Vector3.UP,lab_yaw)*2.0
	player.velocity.x = move.x
	player.velocity.z = move.z
	if not player.is_on_floor(): player.velocity.y -= delta*18.0
	else: player.velocity.y = 0.0
	player.move_and_slide()
