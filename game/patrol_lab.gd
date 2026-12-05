extends Node3D
# Isolated asset/driving test: no city, mission or save-game loading.
const MODEL := "res://characters/local/fiesta/Patrulla_PNR_666.glb"
const WHEEL_RADIUS := .3075
var car: Node3D
var wheels: Array[Node3D] = []
var front_wheels: Array[Node3D] = []
var camera: Camera3D
var hud: Label
var speed := 0.0
var spin := 0.0
var steer := 0.0
var orbit := .85

func _ready() -> void:
	var environment_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#aab4bf")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d6dce4")
	env.ambient_light_energy = .65
	environment_node.environment = env
	add_child(environment_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	add_child(sun)
	_ground()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(18,16)
	hud.add_theme_font_size_override("font_size",20)
	layer.add_child(hud)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image = 3
	if not FileAccess.file_exists(MODEL) or doc.append_from_file(ProjectSettings.globalize_path(MODEL),state)!=OK:
		hud.text = "No se pudo cargar Patrulla_PNR_666.glb"
		return
	car = doc.generate_scene(state) as Node3D
	if car==null:
		hud.text = "Modelo no válido"
		return
	add_child(car)
	for name_value in ["Wheel_FL","Wheel_FR","Wheel_RL","Wheel_RR"]:
		var wheel := car.find_child(name_value,true,false) as Node3D
		if wheel==null:
			push_error("Patrulla: rueda no encontrada: "+name_value)
			continue
		wheels.append(wheel)
		if name_value.begins_with("Wheel_F"): front_wheels.append(wheel)
	for item in car.find_children("*","AnimationPlayer",true,false):
		(item as AnimationPlayer).stop()
	camera = Camera3D.new()
	camera.near = .05
	camera.far = 150.0
	add_child(camera)
	camera.make_current()
	_update_camera(1.0)
	print("MyCity patrulla 666: ",wheels.size()," ruedas independientes")

func _ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160,160)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#55595d")
	mat.roughness = 1.0
	ground.material_override = mat
	add_child(ground)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#d8d4bd")
	paint.roughness = .85
	var mesh := BoxMesh.new()
	mesh.size = Vector3(.12,.008,2.0)
	for z in range(-70,71,5):
		var line := MeshInstance3D.new()
		line.mesh = mesh
		line.material_override = paint
		line.position = Vector3(0,.006,float(z))
		add_child(line)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(car): return
	var forward := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var reverse := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var target := 8.0 if forward else (-3.0 if reverse else 0.0)
	if Input.is_physical_key_pressed(KEY_SPACE): target = 0.0
	speed = move_toward(speed,target,delta*(14.0 if Input.is_physical_key_pressed(KEY_SPACE) else 4.0))
	var steer_target := (1.0 if left else 0.0)-(1.0 if right else 0.0)
	steer = move_toward(steer,steer_target*.48,delta*2.5)
	if absf(speed)>.01:
		car.rotate_y(speed*tan(steer)/2.4*delta)
		var before := car.position
		car.position += -car.transform.basis.z*speed*delta
		car.position.x = clampf(car.position.x,-70.0,70.0)
		car.position.z = clampf(car.position.z,-70.0,70.0)
		var distance := car.position.distance_to(before)
		spin = fposmod(spin-distance*signf(speed)/WHEEL_RADIUS,TAU)
	for wheel in wheels:
		wheel.rotation = Vector3(spin,steer if wheel in front_wheels else 0.0,0)
	if Input.is_physical_key_pressed(KEY_Q): orbit += delta*1.2
	if Input.is_physical_key_pressed(KEY_E): orbit -= delta*1.2
	_update_camera(delta)
	hud.text = "PATRULLA PNR 666  |  %d km/h  |  Ruedas %d/4\nWASD / flechas: conducir · Espacio: frenar · Q/E: girar cámara" % [roundi(absf(speed)*3.6),wheels.size()]

func _update_camera(delta: float) -> void:
	if not is_instance_valid(camera): return
	var offset := Vector3(sin(orbit)*6.5,3.1,cos(orbit)*6.5).rotated(Vector3.UP,car.rotation.y)
	var target := car.global_position+offset
	camera.global_position = camera.global_position.lerp(target,minf(1.0,delta*7.0))
	camera.look_at(car.global_position+Vector3.UP*.80)
