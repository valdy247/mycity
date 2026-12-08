extends SceneTree
# Standalone preview. Never loads airport, world, saves or traffic.
const Model = preload("res://mixamo_player.gd")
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
var voice: AudioStreamPlayer
var performance_mode: bool = false
const SAMPLE_PATH := "res://audio/chapter1/investment_03.mp3"
const SAMPLE_TEXT := "Coño, asere, tremenda ayuda."

func _initialize() -> void:
	call_deferred("_setup")

func _setup() -> void:
	asset_path = Model.preferred_model_path()
	if not FileAccess.file_exists(asset_path):
		push_error("MyCity FACE LAB: falta "+asset_path)
		quit(1)
		return
	actor = Node3D.new()
	actor.name = "ProtagonistFaceLab"
	root.add_child(actor)
	visual = Model.new()
	if not visual.attach(actor,asset_path):
		visual.free()
		push_error("MyCity FACE LAB: no se pudo importar el FBX aprobado")
		quit(1)
		return
	visual.set_process(false)
	visual.animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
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
	if asset_path in [Model.FACIAL_MODEL_PATH,Model.FACIAL_MODEL_V3_PATH,Model.FACIAL_MODEL_V2_PATH,Model.FACIAL_MODEL_V1_PATH]:
		for channel: String in ["jaw","smile","blink","brow","aa","ee","oo"]:
			if not acting.supports_expression(channel):
				push_error("MyCity FACE LAB: el importador no expone "+channel)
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
	var head: Vector3 = Vector3(0,.84,0)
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
	performance_mode = OS.get_cmdline_user_args().has("--natural-speech")
	if performance_mode:
		voice = AudioStreamPlayer.new()
		root.add_child(voice)
		preload("res://dialogue_voice_meter.gd").attach(voice)
		if FileAccess.file_exists(SAMPLE_PATH): voice.stream = AudioStreamMP3.load_from_file(SAMPLE_PATH)
		elif ResourceLoader.exists(SAMPLE_PATH): voice.stream = load(SAMPLE_PATH) as AudioStream
		_start_sample()
	active = true

func _start_sample() -> void:
	clock = 0.0
	if voice.stream!=null:
		voice.play()
	acting.begin_line(SAMPLE_TEXT,voice.stream.get_length() if voice.stream!=null else 4.8,3,true,voice)

func _process(delta: float) -> bool:
	if not active: return false
	clock += delta
	acting.restore()
	if performance_mode:
		visual.animator.advance(delta)
		var duration: float = voice.stream.get_length() if voice.stream!=null else 4.8
		if clock>duration+1.6: _start_sample()
		acting.set_speaking(clock<duration)
		acting.tick(delta,true)
		var status: String = "voz grabada" if voice.stream!=null else "aproximación sin grabación"
		label.text = "MYCITY / "+asset_path.get_file()+" · ACTUACIÓN NATURAL\n"+status+"\n"+SAMPLE_TEXT+"\nESC: cerrar"
		if Input.is_key_pressed(KEY_ESCAPE): quit()
		return false
	# Freeze the authored body pose so only the selected facial control moves.
	var segment: int = posmod(floori(clock/2.6),CHANNELS.size())
	var kind: String = CHANNELS[segment]
	var t: float = fposmod(clock,2.6)
	var weight: float = smoothstep(.15,.65,t)*(1.0-smoothstep(1.85,2.35,t))
	var supported: bool = acting.supports_expression(kind)
	if supported and kind!="neutral": acting.preview_expression(kind,weight)
	var status: String = "control disponible" if supported else "sin control facial"
	if supported and kind in ["aa","ee","oo"] and acting.has_jaw_shape: status = "expresión compuesta"
	label.text = "MYCITY / "+asset_path.get_file()+" · PRUEBA FACIAL\n"+kind.to_upper()+" · "+status+"\nCada expresión se aísla durante 2,6 s.\nESC: cerrar"
	if Input.is_key_pressed(KEY_ESCAPE):
		quit()
	return false
