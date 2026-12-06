extends Node3D
# Isolated asset/driving test: no city, mission or save-game loading.
const MODEL := "res://characters/local/fiesta/Patrulla_PNR_666.glb"
const WHEEL_RADIUS := .3075
var wheel_radius := WHEEL_RADIUS
var wheel_spin_direction := -1.0
var wheelbase := 2.4
var car: Node3D
var wheels: Array[Node3D] = []
var front_wheels: Array[Node3D] = []
var camera: Camera3D
var hud: Label
var speed := 0.0
var spin := 0.0
var steer := 0.0
var orbit := .85
var door_left: Node3D
var door_right: Node3D
var door_rear_left: Node3D
var door_rear_right: Node3D
var rear_left_open := false
var rear_right_open := false
var driver_anchor: Node3D
var steering_wheel: Node3D
var steering_rest := Quaternion.IDENTITY
var left_open := false
var right_open := false
var interior_view := false
var camera_drag := false
var cabin_yaw := 0.0
var cabin_pitch := -.052
var cabin_fov := 75.0
var cabin_position := Vector3.ZERO
var cabin_home := Vector3.ZERO
var orbit_distance := 6.5
var orbit_elevation := .44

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
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	if car.find_child("VAZ_Rig",true,false)!=null:
		wheel_radius = .298
		# VAZ_Rig is rotated 180 degrees around Y: local X is reversed.
		wheel_spin_direction = 1.0
		wheelbase = 2.5215
	door_left = car.find_child("Door_FL",true,false) as Node3D
	door_right = car.find_child("Door_FR",true,false) as Node3D
	door_rear_left = car.find_child("Door_RL",true,false) as Node3D
	door_rear_right = car.find_child("Door_RR",true,false) as Node3D
	driver_anchor = car.find_child("Camera_Driver",true,false) as Node3D
	if is_instance_valid(driver_anchor):
		cabin_home = car.to_local(driver_anchor.global_position)
		cabin_position = cabin_home
	steering_wheel = car.find_child("SteeringWheel",true,false) as Node3D
	if is_instance_valid(steering_wheel): steering_rest = steering_wheel.quaternion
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

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(car): return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			camera_drag = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := -1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0
			var precision := .35 if event.shift_pressed else 1.0
			if interior_view:
				cabin_fov = clampf(cabin_fov+direction*5.0*precision,30.0,100.0)
			else:
				orbit_distance = clampf(orbit_distance*exp(direction*.13*precision),2.6,16.0)
		return
	if event is InputEventMouseMotion and camera_drag:
		if interior_view:
			cabin_yaw = wrapf(cabin_yaw-event.relative.x*.005,-PI,PI)
			cabin_pitch = clampf(cabin_pitch-event.relative.y*.005,-1.48,1.48)
		else:
			orbit -= event.relative.x*.005
			orbit_elevation = clampf(orbit_elevation+event.relative.y*.005,.06,1.42)
		return
	if not (event is InputEventKey) or not event.pressed or event.echo: return
	if event.keycode==KEY_V and is_instance_valid(driver_anchor):
		interior_view = not interior_view
		camera_drag = false
		_update_camera(1.0)
	if event.keycode==KEY_R:
		_reset_camera()
		_update_camera(1.0)
	if absf(speed)>.15: return
	if event.keycode==KEY_F and is_instance_valid(door_left): left_open = not left_open
	if event.keycode==KEY_G and is_instance_valid(door_right): right_open = not right_open
	if event.keycode==KEY_H and is_instance_valid(door_rear_left): rear_left_open = not rear_left_open
	if event.keycode==KEY_J and is_instance_valid(door_rear_right): rear_right_open = not rear_right_open

func _physics_process(delta: float) -> void:
	if not is_instance_valid(car): return
	var forward := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var reverse := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	# Shift reserves movement keys for the inspection camera, not the car.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): camera_drag = false
	var inspect := interior_view and Input.is_physical_key_pressed(KEY_SHIFT)
	if inspect:
		_move_cabin_camera(delta,forward,reverse,left,right)
		forward = false
		reverse = false
		left = false
		right = false
	var target := 8.0 if forward else (-3.0 if reverse else 0.0)
	if Input.is_physical_key_pressed(KEY_SPACE): target = 0.0
	if left_open or right_open or rear_left_open or rear_right_open: target = 0.0
	if is_instance_valid(door_left):
		door_left.rotation.y = move_toward(door_left.rotation.y,-deg_to_rad(72.0) if left_open else 0.0,delta*1.7)
		if absf(door_left.rotation.y)>.02: target = 0.0
	if is_instance_valid(door_right):
		door_right.rotation.y = move_toward(door_right.rotation.y,deg_to_rad(72.0) if right_open else 0.0,delta*1.7)
		if absf(door_right.rotation.y)>.02: target = 0.0
	if is_instance_valid(door_rear_left):
		door_rear_left.rotation.y = move_toward(door_rear_left.rotation.y,-deg_to_rad(68.0) if rear_left_open else 0.0,delta*1.7)
		if absf(door_rear_left.rotation.y)>.02: target = 0.0
	if is_instance_valid(door_rear_right):
		door_rear_right.rotation.y = move_toward(door_rear_right.rotation.y,deg_to_rad(68.0) if rear_right_open else 0.0,delta*1.7)
		if absf(door_rear_right.rotation.y)>.02: target = 0.0
	speed = move_toward(speed,target,delta*(14.0 if Input.is_physical_key_pressed(KEY_SPACE) else 4.0))
	var steer_target := (1.0 if left else 0.0)-(1.0 if right else 0.0)
	steer = move_toward(steer,steer_target*.48,delta*2.5)
	if is_instance_valid(steering_wheel):
		steering_wheel.quaternion = steering_rest*Quaternion(Vector3.BACK,steer*5.0)
	if absf(speed)>.01:
		car.rotate_y(speed*tan(steer)/wheelbase*delta)
		var before := car.position
		car.position += -car.transform.basis.z*speed*delta
		car.position.x = clampf(car.position.x,-70.0,70.0)
		car.position.z = clampf(car.position.z,-70.0,70.0)
		var distance := car.position.distance_to(before)
		spin = fposmod(spin+wheel_spin_direction*distance*signf(speed)/wheel_radius,TAU)
	for wheel in wheels:
		wheel.rotation = Vector3(spin,steer if wheel in front_wheels else 0.0,0)
	if not interior_view:
		if Input.is_physical_key_pressed(KEY_Q): orbit += delta*1.2
		if Input.is_physical_key_pressed(KEY_E): orbit -= delta*1.2
	_update_camera(delta)
	hud.text = "PATRULLA PNR 666  |  %d km/h  |  Ruedas %d/4\nWASD / flechas: conducir · Espacio: frenar\nF/G: puertas delanteras · H/J: traseras · V: interior/exterior\nRueda: zoom · Clic derecho + ratón: mirar · R: restablecer cámara" % [roundi(absf(speed)*3.6),wheels.size()]

	if interior_view:
		hud.text += "\nShift + WASD/flechas: mover cámara · Shift + Q/E: bajar/subir"
	else:
		hud.text += "\nQ/E: girar cámara exterior"

func _reset_camera() -> void:
	cabin_position = cabin_home
	cabin_yaw = 0.0
	cabin_pitch = -.052
	cabin_fov = 75.0
	orbit = .85
	orbit_distance = 6.5
	orbit_elevation = .44

func _move_cabin_camera(delta: float,forward: bool,reverse: bool,left: bool,right: bool) -> void:
	var direction := Vector3(
		(1.0 if right else 0.0)-(1.0 if left else 0.0),
		(1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0)-(1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0),
		(1.0 if reverse else 0.0)-(1.0 if forward else 0.0))
	if direction.length_squared()>.001:
		var movement := direction.normalized().rotated(Vector3.UP,cabin_yaw)*delta*.72
		# Bounds cover both rows of seats in the current VAZ cabin, with
		# a little clearance from the door glass and roof.
		cabin_position += movement
		cabin_position.x = clampf(cabin_position.x,-.61,.61)
		cabin_position.y = clampf(cabin_position.y,cabin_home.y-.48,cabin_home.y+.14)
		cabin_position.z = clampf(cabin_position.z,cabin_home.z-.48,cabin_home.z+1.16)

func _update_camera(delta: float) -> void:
	if not is_instance_valid(camera): return
	if interior_view and is_instance_valid(driver_anchor):
		camera.near = .015
		camera.fov = cabin_fov
		camera.global_position = car.to_global(cabin_position)
		var local_direction := Vector3(-sin(cabin_yaw)*cos(cabin_pitch),sin(cabin_pitch),-cos(cabin_yaw)*cos(cabin_pitch))
		var world_direction := car.global_transform.basis*local_direction
		camera.look_at(camera.global_position+world_direction,Vector3.UP)
		return
	camera.near = .05
	camera.fov = 75.0
	var horizontal := cos(orbit_elevation)*orbit_distance
	var offset := Vector3(sin(orbit)*horizontal,sin(orbit_elevation)*orbit_distance+.8,cos(orbit)*horizontal).rotated(Vector3.UP,car.rotation.y)
	var target := car.global_position+offset
	camera.global_position = camera.global_position.lerp(target,minf(1.0,delta*7.0))
	camera.look_at(car.global_position+Vector3.UP*.80)
