extends Camera3D
# Only used by the city review scene; gameplay and mission cameras are separate.
var speed := 8.0
var looking := false
const SENSITIVITY := .0028

func _ready() -> void:
	get_window().focus_exited.connect(release_look)

func release_look() -> void:
	if not looking: return
	looking = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	release_look()

func _input(event: InputEvent) -> void:
	if not current or not get_window().has_focus(): return
	if get_viewport().gui_get_focus_owner()!=null: return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			looking = event.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if looking else Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			speed = clampf(speed*(1.25 if event.button_index==MOUSE_BUTTON_WHEEL_UP else .8),2.0,120.0)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and looking:
		rotation.y -= event.relative.x*SENSITIVITY
		rotation.x = clampf(rotation.x-event.relative.y*SENSITIVITY,-1.52,1.52)
		rotation.z = 0.0
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE and looking:
		release_look()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not current or not get_window().has_focus(): return
	if get_viewport().gui_get_focus_owner()!=null: return
	var motion := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): motion -= global_basis.z
	if Input.is_physical_key_pressed(KEY_S): motion += global_basis.z
	if Input.is_physical_key_pressed(KEY_A): motion -= global_basis.x
	if Input.is_physical_key_pressed(KEY_D): motion += global_basis.x
	if Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_E): motion += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_Q): motion += Vector3.DOWN
	if motion.is_zero_approx(): return
	var multiplier := 4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	if Input.is_physical_key_pressed(KEY_ALT): multiplier *= .25
	global_position += motion.normalized()*speed*multiplier*minf(delta,.05)
	global_position.y = clampf(global_position.y,.35,500.0)
