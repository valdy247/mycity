extends SceneTree
# Standalone preview. Never loads airport, world, saves or traffic.
const Model = preload("res://party_mixamo.gd")
const Acting = preload("res://dialogue_acting.gd")
var asset_path: String = ""
const CHANNELS := ["neutral","jaw","smile","blink","brow","round","wide","aa","ee","oo"]
var acting := Acting.new()
var visual: Model
var camera: Camera3D
var label: Label
var actor: Node3D
var clock: float = 0.0
var active: bool = false
var report: Dictionary = {}

func _initialize() -> void:
	call_deferred("_setup")

func _setup() -> void:
	asset_path = Model.resolve_asset_path("monarca")
	if not FileAccess.file_exists(asset_path):
		push_error("MyCity FACE LAB: falta "+asset_path)
		quit(1)
		return
	actor = Node3D.new()
	actor.name = "MonarcaFaceLab"
	root.add_child(actor)
	visual = Model.new()
	if not visual.attach(actor,"monarca",false):
		visual.free()
		push_error("MyCity FACE LAB: no se pudo importar el GLB aprobado")
		quit(1)
		return
	visual.set_process(false)
	var rig: Skeleton3D = null
	for node in visual.model.find_children("*","Skeleton3D",true,false):
		rig = node as Skeleton3D
		break
	acting.configure(actor,rig,visual.model)
	report = acting.facial_report()
	report["asset"] = asset_path
	report["sha256"] = FileAccess.get_sha256(asset_path)
	report["animations"] = Array(visual.animator.get_animation_list())
	print("MyCity FACE AUDIT: ",JSON.stringify(report))
	if OS.get_cmdline_user_args().has("--audit-only"):
		quit()
		return
	if DisplayServer.get_name()=="headless":
		quit()
		return
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#333b46")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = .65
	env_node.environment = env
	root.add_child(env_node)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-24,-30,0)
	light.light_energy = 1.1
	root.add_child(light)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.fov = 36.0
	camera.near = .03
	camera.far = 15.0
	visual.animator.seek(0.0,true)
	visual.animator.advance(0.0)
	var head: Vector3 = Vector3(0,1.64,0)
	if is_instance_valid(rig):
		rig.force_update_all_bone_transforms()
		for index in range(rig.get_bone_count()):
			if String(rig.get_bone_name(index)).to_lower().ends_with("head"):
				head = rig.to_global(rig.get_bone_global_pose(index).origin)+Vector3.UP*.065
				break
	camera.position = head+Vector3(0,.025,.72)
	camera.look_at(head)
	camera.make_current()
	var hud := CanvasLayer.new()
	root.add_child(hud)
	label = Label.new()
	label.position = Vector2(18,18)
	label.add_theme_font_size_override("font_size",20)
	label.add_theme_color_override("font_shadow_color",Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x",2)
	label.add_theme_constant_override("shadow_offset_y",2)
	hud.add_child(label)
	active = true

func _process(delta: float) -> bool:
	if not active: return false
	clock += delta
	# Freeze the authored body pose so only the selected facial control moves.
	acting.restore()
	var segment: int = posmod(floori(clock/2.6),CHANNELS.size())
	var kind: String = CHANNELS[segment]
	var t: float = fposmod(clock,2.6)
	var weight: float = smoothstep(.15,.65,t)*(1.0-smoothstep(1.85,2.35,t))
	var channels: Dictionary = report.get("mapped_channels",{})
	var supported: bool = kind=="neutral" or channels.has(kind) or (kind=="jaw" and bool(report.get("mouth_supported",false)))
	if supported and kind!="neutral": acting.preview_expression(kind,weight)
	var status: String = "control disponible" if supported else "sin control facial"
	label.text = "MYCITY / MONARCA V5 · PRUEBA FACIAL\n"+kind.to_upper()+" · "+status+"\nCada expresión se aísla durante 2,6 s.\nESC: cerrar"
	if Input.is_key_pressed(KEY_ESCAPE):
		quit()
	return false
