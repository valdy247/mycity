extends Node3D
const StaticBatch = preload("res://airport_static_batch.gd")
# Airport arrivals inspired by the supplied exterior/interior/baggage references.
# Geometry is procedural, not a measured terminal survey; the city is not loaded.
const Progress = preload("res://airport_progress.gd")
const WarmMap = preload("res://pilar_map.gd")
const MapCache = preload("res://city_map_cache.gd")
const WarmStreets = preload("res://street_geometry.gd")
const WarmStreetSurfaces = preload("res://city_street_mesh_data.gd")
const WarmTextures = preload("res://havana_textures.gd")
var city_warm_started := false
var city_warm_thread: Thread
var city_warm_data: Dictionary = {}
var city_scene_requested := false
var city_glb_requested := false
var warmed_glb: Resource
var warm_start_ms := 0
const Person = preload("res://street_person.gd")
const MixamoVisual = preload("res://mixamo_player.gd")
var hero_visual: MixamoVisual
var hero_mount: Node3D
var hero_skeleton: Skeleton3D
var hero_hand := -1
var hero_upper_arm := -1
var hero_forearm := -1
var hero_middle := -1
var passport_arm_weight := 0.0
var hero_left_arm := -1
var hero_left_forearm := -1
var hero_left_hand := -1
var hero_left_middle := -1
var hero_finger_ids: Dictionary = {}
var left_grip_weight := 0.0
var bag_reach_only := false
const BAG_HANDLE := Vector3(0,.503,0)
const CART_HANDLE_Y := 1.05
const CART_HANDLE_Z := .49
var third_pivot: Node3D
var third_arm: SpringArm3D
var third_camera: Camera3D
var third_person := false
const HumanVisual = preload("res://daniel_humanoid.gd")
const AIRPORT_HUMANS := "res://characters/local/airport_"
var airport_human_count := 0
var airport_fps: Label
var airport_fps_clock := 0.0
var airport_human_mode := 0
var airport_human_queue: Array[Node3D] = []
var airport_human_loading: Node3D
var airport_next_load_ms := 0
var airport_preparing := false
const LoadingScreen = preload("res://loading_screen.gd")
var airport_loading_layer: LoadingScreen
var airport_initializing := false
var airport_load_started_ms := 0
var airport_load_finished := 0
var airport_load_failures := 0
const Lights = preload("res://vehicle_lights.gd")
const ClassicTaxi = preload("res://classic_taxi_visual.gd")
var airport_flight_board: Label3D
var airport_flight_clock := 0.0
var airport_flight_page := 0
var taxi_cabin_clock := 0.0
var airport_taxi_test := false
const DESK := Vector3(-2.7,0,-24.4)
const PASSPORT_INTERACTION := Vector3(-2.7,0,-24.15)
# Counter top from _make_terminal: y=1.04+.05, x=-2.7±1.105,
# z=-23.53±.215. Include the document corner radius (~.10 m).
const PASSPORT_COUNTER_TOP := 1.09
const PASSPORT_REST := Vector3(-2.80,1.098,-23.63)
const PASSPORT_GRIP := Vector3(.035,.025,.025)
const PASSPORT_CLEARANCE := .135
const PASSPORT_HELD := Vector3(.31,-.38,-.55)
const PASSPORT_ANGLE := Vector3(.55,0,-.18)
const GATE := Vector3(0,0,-20)
const CART_START := Vector3(-5,.03,-16)
const EXIT := Vector3(0,0,1)
const BELT := Vector3(4,.72,-11)
const BELT_LEFT := 1.0
const BELT_HIDDEN := 12.6
const BELT_RADIUS := 1.5
const BELT_WALL := 10.8
const BELT_LOOP := 2.0*(BELT_HIDDEN-BELT_LEFT)+TAU*BELT_RADIUS
var luggage_mesh: ArrayMesh
var baggage_slats: Array[MeshInstance3D] = []
const TASKS := ["Espera tu turno en migración.","Acércate a la agente y entrega el pasaporte.","Espera la revisión y recoge el pasaporte.","Cruza el pasador verde.","Recoge un carrito de equipaje.","Recoge tu primera maleta de la cinta.","Coloca la primera maleta en el carrito.","Recoge tu segunda maleta de la cinta.","Coloca la segunda maleta en el carrito.","Sal del aeropuerto con tus maletas.","Acércate al taxi con el carrito.","Recoge la primera maleta del carrito.","Coloca la primera maleta en el maletero.","Recoge la segunda maleta del carrito.","Coloca la segunda maleta en el maletero.","Espera a que el chofer cierre el maletero.","Sube al taxi por cualquiera de las puertas traseras.","Fase 1 completada. Viaje pendiente."]
var progress := Progress.new()
var mats: Dictionary = {}
var unit_box := BoxMesh.new()
var outdoor_palm_mesh: ArrayMesh
var outdoor_groundcover_mesh: ArrayMesh
var outdoor_plant_material: StandardMaterial3D
var contact_shadow_mesh: PlaneMesh
var contact_shadow_material: StandardMaterial3D
var player: CharacterBody3D
var camera: Camera3D
var taxi: Node3D
var lid: Node3D
var door: Node3D
var opposite_door: Node3D
var driver: Person
var driver_personal_space: StaticBody3D
const AIRPORT_PERSON_LAYER := 128
const AIRPORT_CART_LAYER := 256
var parked_cart_body: StaticBody3D
var airport_person_colliders: Array[AnimatableBody3D] = []
var driver_blocked_notice := 0.0
var driver_blocked_time := 0.0
var bags: Array[Node3D] = []
var walkers: Array = []
var objective: Label
var prompt: Label
var message: Label
var menu: PanelContainer
var hud: CanvasLayer
var yaw := PI
var pitch := -.08
# Limit the view before the procedural upper-arm ends enter the frame.
const CART_LOOK_DOWN := -.52 # about 30 degrees
const BAG_LOOK_DOWN := -.61 # about 35 degrees
const WALK_LOOK_DOWN := -.78 # about 45 degrees
var menu_open := false
var touch_keys: Dictionary = {}
var mobile := false
var note_time := 0.0
var marker: Node3D
var marker_arrow: Label3D
var lid_tween: Tween
var officer: Person
var previous: Person
var passport: Node3D
var passport_putting_away := false
var officer_grip: Node3D
var cart: Node3D
var gate_visual: MeshInstance3D
var gate_light: MeshInstance3D
var gate_body: StaticBody3D
var exit_visual: MeshInstance3D
var exit_body: StaticBody3D
var belt_time := 0.0
var stage_time := 0.0
var spoken_welcome := false
var migration_greeted := false
var migration_part := 0
var migration_remaining := 0.0
var migration_thanked := false
var migration_voice: AudioStreamPlayer
var migration_played: Dictionary = {}
var active_speaker := ""
var speech_clock := 0.0
var voice_meter: AudioEffectSpectrumAnalyzerInstance
var fp_rig: Node3D
var fp_body: Node3D
var fp_arms: Array[Dictionary] = []
var fp_clock := 0.0
var fp_action_time := 0.0
var fp_action_prop: Node3D
var fp_prop_tween: Tween
var actor_faces: Array[Dictionary] = []
var mission_panel: PanelContainer
var cinema_fade: ColorRect
var boarding_transition := false
var entering_adaptation := false
var departure_started := false
var replay_departure := false
var departure_clock := 0.0
var departure_distance := 0.0
var departure_speed := 0.0
var departure_line := 0
var departure_wait := 1.0
var departure_title_clock := -1.0
var chapter_title: Label
var chapter_loading: Label
const RIDE_LINES := [
	["Chofer","Cuéntame, ¿cómo fue el vuelo?",1.84],
	["Tú","Bastante bien, por suerte.",2.72],
	["Chofer","¿Y qué? ¿De visita?",1.76],
	["Tú","Ya quisiera. Después de doce años, deportado. Y ahora... a comenzar de cero.",6.96],
	["Chofer","Oh, qué mal, compadre. Al Cerro me dijiste, ¿verdad?",4.08],
	["Tú","Al Cerro mismo, compadre.",2.32],
	["Chofer","No te preocupes. Esto está duro, pero vas a estar bien.",3.52]
]
var protagonist_voice_id := ""
const MIGRATION_LINES := {"next":["Agente","¡Próximooo!",1.52],"greeting":["Agente","Buenas tardes, su pasaporte, por favor.",2.64],"handover":["Tú","Buenas tardes. Aquí tiene.",2.24],"question":["Agente","¿Hace mucho tiempo que no viene a Cuba?",2.24],"answer":["Tú","Sí, hace varios años.",3.52],"welcome":["Agente","Todo está en orden. Puede pasar a recoger su equipaje. Bienvenido a la patria.",4.64],"thanks":["Tú","Muchas gracias.",1.44]}
var voice_id := ""
var bag_arrows: Array[Label3D] = []
var other_bags: Array[Node3D] = []
var driver_opening := false
var driver_exchange := 0
const TAXI_GREETING_LINES := {"taxi_greeting":["Chofer","Buenas tardes, mi socio. Déjame abrirte el maletero.",3.5],"taxi_reply":["Tú","Gracias por esperarme, mi hermano.",2.0]}
var driver_route_index := 0
var driver_return_index := 0
var driver_ready := false
var cabin_look := Vector2.ZERO
var waiting_people: Array[Person] = []
var outside_people: Array[Person] = []
var terminal_people: Array[Dictionary] = []
var ambient_bag_slots: Dictionary = {}
var ambient_trolley: Node3D
var ambient_clock := 0.0
var dialogue: Label
var airport_audio: Dictionary = {}
var airport_samples: Dictionary = {}
var announcement_time := 11.0
var announcement_index := 0
var announcement_caption_time := 0.0
var footstep_time := 0.0
var footstep_variant := 0
const AIRPORT_SAMPLE_RATE := 16000
const AIRPORT_ANNOUNCEMENTS := ["Atención, pasajeros. Comprueben sus etiquetas antes de retirar el equipaje.","Bienvenidos al Aeropuerto Internacional José Martí. Mantengan despejadas las zonas de circulación.","Se recuerda a los pasajeros que deben mantener sus pertenencias consigo en todo momento."]

const NewGameReset = preload("res://new_game_reset.gd")
const ChapterStart = preload("res://chapter_start.gd")

func _ready() -> void:
	if OS.get_environment("MYCITY_TRAFFIC_LAB")=="1" or OS.get_cmdline_user_args().has("--test-traffic"):
		get_tree().change_scene_to_file.call_deferred("res://traffic_lab.tscn")
		return
	if OS.get_environment("MYCITY_PATROL_LAB")=="1" or OS.get_cmdline_user_args().has("--test-patrol"):
		get_tree().change_scene_to_file.call_deferred("res://patrol_lab.tscn")
		return
	# Workshop is an explicit local launch option; skip gameplay and saves.
	if OS.get_environment("MYCITY_CREATIVE_LAB")=="1" or OS.get_cmdline_user_args().has("--creative-calabozo"):
		get_tree().change_scene_to_file.call_deferred("res://creative_lab.tscn")
		return
	airport_initializing = true
	var tree := get_tree()
	var requested := ChapterStart.requested(OS.get_cmdline_user_args())
	if not requested.is_empty():
		if not ChapterStart.valid(requested) or OS.get_cmdline_user_args().has("--new-story"):
			push_error("MyCity: punto de prueba inválido o incompatible: "+requested+" | "+str(ChapterStart.STARTS))
			tree.quit(2)
			return
		tree.set_meta("mycity_preview_stage",requested)
		_enter_city_directly()
		return
	airport_taxi_test = OS.get_cmdline_user_args().has("--test-airport-taxi")
	var fresh := OS.get_cmdline_user_args().has("--new-story") and not airport_taxi_test
	if fresh and not bool(tree.get_meta("mycity_new_story_initialized",false)):
		var result := NewGameReset.reset()
		if not bool(result.ok):
			OS.alert(String(result.error),"MyCity: no se pudo reiniciar")
			tree.quit(1)
			return
		tree.set_meta("mycity_new_story_initialized",true)
		if tree.has_meta("mycity_adaptation"): tree.remove_meta("mycity_adaptation")
	mobile = OS.has_feature("android") or OS.has_feature("ios") or OS.get_cmdline_user_args().has("--touch-controls")
	if airport_taxi_test:
		progress.save_enabled = false
		progress.stage = 10
		progress.cart_attached = false
	else: progress.load_game()
	# Explicit QA entry point: replay only the taxi prologue, never delete saves.
	replay_departure = not airport_taxi_test and not fresh and OS.get_cmdline_user_args().has("--replay-airport-ride")
	if replay_departure:
		progress.stage = Progress.COMPLETE
		progress.ride_finished = false
		progress.cart_attached = false
		progress.checkpoint = Vector3(7.5,.91,11.5)
	if ChapterStart.resume_city(progress.stage,progress.ride_finished,Progress.COMPLETE,fresh,replay_departure,airport_taxi_test):
		_enter_city_directly()
		return
	airport_loading_layer = LoadingScreen.new()
	add_child(airport_loading_layer)
	airport_loading_layer.set_stage(5,"Preparando la llegada…","Aeropuerto de La Habana")
	await get_tree().process_frame
	airport_loading_layer.set_stage(15,"Construyendo la terminal…")
	await get_tree().process_frame
	_make_environment()
	_make_terminal()
	_batch_airport_architecture()
	_make_taxi()
	if airport_taxi_test:
		progress.checkpoint = taxi.to_global(Vector3(-1.65,.91,-3.5))
		progress.cart_position = taxi.to_global(Vector3(.1,.03,-3.6))
		var direction := taxi.global_position-progress.checkpoint
		yaw = atan2(-direction.x,-direction.z)
	airport_loading_layer.set_stage(35,"Preparando equipaje y personajes…")
	await get_tree().process_frame
	_make_people()
	_make_player()
	_make_arrivals_props()
	_make_bags()
	_make_terminal_people()
	_update_belt(0.0)
	airport_loading_layer.set_stage(60,"Preparando controles y audio…")
	await get_tree().process_frame
	_make_hud()
	if not OS.get_cmdline_user_args().has("--classic-people"):
		airport_fps = Label.new()
		hud.add_child(airport_fps)
		airport_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		airport_fps.offset_left = -350
		airport_fps.offset_right = -18
		airport_fps.offset_top = 10
		airport_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		airport_fps.add_theme_font_size_override("font_size",16)
		airport_fps.add_theme_color_override("font_outline_color",Color.BLACK)
		airport_fps.add_theme_constant_override("outline_size",4)
	_make_first_person()
	_set_airport_view(is_instance_valid(hero_visual))
	_prepare_dialogue_face(officer)
	_prepare_dialogue_face(driver)
	var voices := DisplayServer.tts_get_voices_for_language("es")
	if not voices.is_empty(): voice_id = voices[0]
	_make_airport_audio()
	migration_voice = AudioStreamPlayer.new()
	migration_voice.max_polyphony = 1
	add_child(migration_voice)
	_prepare_voice_meter()
	var male_voices := DisplayServer.tts_get_voices_for_language("es")
	if male_voices.size()>1: protagonist_voice_id = male_voices[1]
	_sync()
	# Keep the entire prologue stopped behind a loading cover until the
	# human models are ready. No visible classic-to-human replacement.
	airport_initializing = false
	if not airport_human_queue.is_empty():
		_begin_airport_loading()
	else:
		_finish_airport_loading()

# Continue directly before creating any airport geometry, NPCs or audio.
func _enter_city_directly() -> void:
	var tree := get_tree()
	entering_adaptation = true
	tree.set_meta("mycity_adaptation",true)
	tree.set_meta("mycity_city_load_started",Time.get_ticks_msec())
	if tree.has_meta("mycity_classic_explicit"): tree.remove_meta("mycity_classic_explicit")
	print("MyCity: entrada directa a la ciudad; aeropuerto omitido.")
	tree.change_scene_to_file.call_deferred("res://main.tscn")

func _begin_airport_loading() -> void:
	airport_preparing = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	airport_loading_layer.set_stage(70,"Preparando modelos de los personajes…")
	airport_next_load_ms = Time.get_ticks_msec()+350

func _finish_airport_loading() -> void:
	airport_preparing = false
	if is_instance_valid(airport_loading_layer):
		airport_loading_layer.set_stage(100,"Todo listo")
		airport_loading_layer.queue_free()
	if airport_load_failures>0 or (airport_human_count<18 and not OS.get_cmdline_user_args().has("--classic-people")):
		push_warning("MyCity aeropuerto: algunos modelos no pudieron cargarse; respaldo clásico sin cambios durante la partida.")
	print("MyCity aeropuerto listo: ",airport_load_finished-airport_load_failures,"/",airport_human_count," humanos preparados")
	if progress.stage>=16: _start_city_warmup()
	if progress.stage==2:
		_place_officer_passport()
		_migration_line("handover")
	elif progress.stage==3: _migration_line("thanks")
	if progress.stage==Progress.COMPLETE: _seat_player()
	else: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if mobile else Input.MOUSE_MODE_CAPTURED

# Local first-person rig: geometry is independent of the player collision body.
func _fp_rounded(parent: Node3D,at: Vector3,dims: Vector3,color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = .5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	part.mesh = mesh
	part.material_override = _mat(color)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	part.position = at
	part.scale = dims
	return part

func _fp_limb(color: Color,taper: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.height = 1.0
	mesh.bottom_radius = .5
	mesh.top_radius = taper
	mesh.radial_segments = 12
	mesh.rings = 0
	part.mesh = mesh
	part.material_override = _mat(color)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fp_rig.add_child(part)
	return part

func _make_first_person() -> void:
	fp_rig = Node3D.new()
	camera.add_child(fp_rig)
	var skin := Color("#cfa58e")
	var sleeve := Color("#6889a4")
	# Body-space shirt joins both shoulders. Looking down must reveal a
	# continuous body, never the open end of a camera-mounted sleeve.
	fp_body = Node3D.new()
	fp_rig.add_child(fp_body)
	_fp_rounded(fp_body,Vector3(0,.12,.045),Vector3(.45,.72,.30),sleeve)
	_fp_rounded(fp_body,Vector3(0,.32,.018),Vector3(.49,.33,.32),sleeve)
	for side in [-1.0,1.0]:
		var hand := Node3D.new()
		fp_rig.add_child(hand)
		var upper := _fp_limb(skin,.40)
		var cuff := _fp_rounded(fp_rig,Vector3.ZERO,Vector3.ONE,sleeve)
		var fore := _fp_limb(skin,.34)
		var fore_sleeve := _fp_limb(sleeve,.43)
		var elbow := _fp_rounded(fp_rig,Vector3.ZERO,Vector3(.094,.105,.094),skin)
		# More anatomical hand proportions, tapered fingers with separate
		# phalanges, knuckles and nails. Still a lightweight procedural rig.
		_fp_rounded(hand,Vector3(0,-.012,0),Vector3(.078,.090,.035),skin)
		_fp_rounded(hand,Vector3(-float(side)*.023,-.021,-.008),Vector3(.043,.060,.030),skin)
		var lengths: Array[float] = [.063,.073,.070,.054]
		for finger in range(4):
			var x := (-.027+float(finger)*.018)*float(side)
			var length: float = lengths[finger]
			var a := Vector3(x,.026,0)
			var b := a+Vector3(0,length*.46,-.008)
			var c := b+Vector3(0,length*.26,-length*.20)
			var d := c+Vector3(0,length*.09,-length*.22)
			_fp_digit(hand,a,b,.018,skin)
			_fp_digit(hand,b,c,.016,skin)
			_fp_digit(hand,c,d,.014,skin)
			var nail := _fp_rounded(hand,c.lerp(d,.56)+Vector3(0,.006,.004),Vector3(.010,.012,.006),Color("#dcb4a5"))
			nail.rotation.x = -.60
		var thumb_base := Vector3(-float(side)*.028,-.013,-.007)
		var thumb_joint := Vector3(-float(side)*.047,.010,-.021)
		var thumb_tip := Vector3(-float(side)*.039,.035,-.036)
		_fp_digit(hand,thumb_base,thumb_joint,.023,skin)
		_fp_digit(hand,thumb_joint,thumb_tip,.019,skin)
		fp_arms.append({"upper":upper,"cuff":cuff,"fore":fore,"fore_sleeve":fore_sleeve,"elbow":elbow,"hand":hand,"target":Vector3(float(side)*.28,-.18,-.26)})
	_tick_first_person(0.0,false)

func _fp_segment(mesh: MeshInstance3D,a: Vector3,b: Vector3,width: float) -> void:
	var d := b-a
	mesh.position = (a+b)*.5
	mesh.quaternion = Quaternion(Vector3.UP,d.normalized()) if d.length()>.0001 else Quaternion.IDENTITY
	mesh.scale = Vector3(width,maxf(.01,d.length()+.014),width)

func _carried_bag_transform() -> Transform3D:
	# Carry beside the body, not directly in front of the camera. Pitching the
	# view does not rotate the suitcase or stretch the arm.
	return camera.global_transform.affine_inverse()*_bag_carry_pose()

func _bag_carry_pose() -> Transform3D:
	# Keep the suitcase vertical beside the thigh, independently of arm swing.
	return player.global_transform*Transform3D(Basis.IDENTITY,Vector3(.39,-.63,-.045))

func _fp_digit(parent: Node3D,a: Vector3,b: Vector3,width: float,skin: Color) -> void:
	var part := _fp_rounded(parent,Vector3.ZERO,Vector3.ONE,skin)
	_fp_segment(part,a,b,width)

func _look_down_limit() -> float:
	if progress.cart_attached: return CART_LOOK_DOWN
	if progress.stage in [6,8,12,14]: return BAG_LOOK_DOWN
	return WALK_LOOK_DOWN

func _limit_airport_pitch() -> void:
	if progress.stage==Progress.COMPLETE or not is_instance_valid(camera): return
	pitch = clampf(pitch,_look_down_limit(),1.25)
	camera.rotation.x = pitch

func _tick_first_person(delta: float,moving: bool) -> void:
	if not is_instance_valid(fp_rig): return
	var step := progress.stage
	fp_rig.visible = step!=Progress.COMPLETE and not third_person
	if step==Progress.COMPLETE: return
	_limit_airport_pitch()
	fp_clock += delta*(8.5 if moving else 2.0)
	fp_action_time = maxf(0.0,fp_action_time-delta)
	var carried_bag: Node3D
	for bag in bags:
		if bag.get_parent()==camera: carried_bag = bag
	if is_instance_valid(carried_bag) and not (fp_prop_tween!=null and fp_prop_tween.is_running()):
		carried_bag.transform = _carried_bag_transform()
	var body_to_view := camera.global_transform.affine_inverse()*player.global_transform
	if step<=1 and passport.visible and passport.get_parent()==camera and not (fp_prop_tween!=null and fp_prop_tween.is_running()):
		_update_held_passport()
	var passport_held := step<=3 and passport.visible and passport.get_parent()==camera
	var reaching := fp_action_time>0.0 and is_instance_valid(fp_action_prop)
	var using_hands := progress.cart_attached or is_instance_valid(carried_bag) or passport_held or reaching
	fp_body.transform = body_to_view
	fp_body.visible = using_hands and not is_instance_valid(carried_bag)
	for i in range(2):
		var arm: Dictionary = fp_arms[i]
		var side := -1.0 if i==0 else 1.0
		var hand: Node3D = arm["hand"]
		var upper: MeshInstance3D = arm["upper"]
		var cuff: MeshInstance3D = arm["cuff"]
		var fore: MeshInstance3D = arm["fore"]
		var fore_sleeve: MeshInstance3D = arm["fore_sleeve"]
		var joint: MeshInstance3D = arm["elbow"]
		# The free hand stays outside the first-person view; never display
		# a detached sleeve or idle fist beside the luggage.
		var engaged := progress.cart_attached or (i==1 and using_hands)
		hand.visible = engaged
		upper.visible = engaged
		cuff.visible = engaged
		fore.visible = engaged
		fore_sleeve.visible = engaged
		joint.visible = engaged
		if not engaged: continue
		# Anatomical shoulder position in body space, joined to the shirt.
		var shoulder := Vector3(side*.19,.36,-.04)
		var target := Vector3(side*.28,-.16+sin(fp_clock+float(i)*PI)*(.025 if moving else .006),-.23)
		var angle := Vector3(.18,0,side*.15)
		var gripping := false
		var holding_bag := false
		if progress.cart_attached:
			target = player.to_local(cart.to_global(Vector3(side*.29,CART_HANDLE_Y+.025,CART_HANDLE_Z)))
			angle = Vector3(-PI*.5,0,0)
			gripping = true
		elif i==1 and is_instance_valid(carried_bag):
			# Palm rests above the actual handle; fingers curve around its bar.
			target = player.to_local(carried_bag.to_global(BAG_HANDLE))
			angle = Vector3(-PI*.5,0,0)
			gripping = true
			holding_bag = true
		elif i==1 and passport_held:
			target = player.to_local(passport.to_global(PASSPORT_GRIP))
			angle = Vector3(-.72,0,-.18)
		if i==1 and fp_action_time>0.0 and is_instance_valid(fp_action_prop):
			if fp_action_prop==passport:
				target = player.to_local(passport.to_global(PASSPORT_GRIP))
			else:
				target = player.to_local(fp_action_prop.to_global(BAG_HANDLE))
				holding_bag = true
			angle = Vector3(-PI*.5,0,0)
			gripping = true
		var old: Vector3 = arm["target"]
		var hand_at := old.lerp(target,1.0 if gripping or delta==0.0 else minf(1.0,delta*14.0))
		var hand_basis := Basis.from_euler(angle)
		var wrist := hand_at+hand_basis*Vector3(0,-.038,0)
		# Two fixed-length arm segments: solve the elbow instead of stretching
		# long cylinders between the camera and distant interaction points.
		var span := wrist-shoulder
		var distance := clampf(span.length(),.08,.675)
		var axis := span.normalized() if span.length()>.001 else Vector3.FORWARD
		wrist = shoulder+axis*distance
		hand_at = wrist-hand_basis*Vector3(0,-.038,0)
		arm["target"] = hand_at
		var upper_length := .35
		var fore_length := .33
		var along := (upper_length*upper_length-fore_length*fore_length+distance*distance)/(2.0*distance)
		var bend := sqrt(maxf(0.0,upper_length*upper_length-along*along))
		var pole := Vector3(side*.65,-.85,.30 if holding_bag else .15)
		var bend_axis := (pole-axis*pole.dot(axis)).normalized()
		if bend_axis.length_squared()<.01: bend_axis = Vector3(side,0,0)
		var elbow := shoulder+axis*along+bend_axis*bend
		hand.transform = body_to_view*Transform3D(hand_basis,hand_at)
		# Rounded sleeves overlap the shirt and upper arm; the skin starts
		# inside the fabric instead of leaving a visible gap or flat cap.
		var sleeve_start := shoulder.lerp(Vector3(0,.32,.018),.23)
		var sleeve_end := elbow
		_fp_segment(cuff,body_to_view*sleeve_start,body_to_view*sleeve_end,.135)
		_fp_segment(upper,body_to_view*shoulder.lerp(elbow,.40),body_to_view*elbow,.105)
		_fp_segment(fore,body_to_view*elbow,body_to_view*wrist,.080)
		_fp_segment(fore_sleeve,body_to_view*elbow,body_to_view*elbow.lerp(wrist,.40),.096)
		joint.position = body_to_view*elbow

func _passport_clear_counter(pose: Transform3D) -> Transform3D:
	var at := pose.origin
	# Calculate actual rotated book clearance rather than levitating its
	# centre by a fixed 13.5 cm. A flat passport sits directly on the top.
	if absf(at.x+2.7)<=1.105+PASSPORT_CLEARANCE and absf(at.z+23.53)<=.215+PASSPORT_CLEARANCE:
		var low := INF
		for x in [-.0525,.0525]:
			for y in [-.006,.023]:
				for z in [-.075,.075]:
					low = minf(low,(pose.basis*Vector3(x,y,z)).y)
		at.y = maxf(at.y,PASSPORT_COUNTER_TOP-low+.002)
	pose.origin = at
	return pose

func _passport_hand_pose() -> Transform3D:
	# Body-space grip: looking around no longer changes the held document.
	var pose := player.global_transform*Transform3D(Basis.from_euler(Vector3(.12,0,-.12)),Vector3(.27,.09,-.27))
	# Do not lift a carried book through the counter. Keep it on the
	# player's side until the deliberate delivery motion begins.
	if player.global_position.z<-23.745 and absf(pose.origin.x+2.7)<1.24 and pose.origin.z>-23.745-PASSPORT_CLEARANCE:
		pose.origin.z = -23.745-PASSPORT_CLEARANCE
	return pose

func _update_held_passport() -> void:
	passport.global_transform = _passport_hand_pose()

func _passport_transfer_frame(t: float,from: Transform3D,finish: Transform3D) -> void:
	if not is_instance_valid(passport): return
	# Lift, cross the counter edge horizontally, then lower. The book
	# cannot cross the edge while its bottom is below the counter top.
	var start := from
	var top := maxf(maxf(start.origin.y,finish.origin.y),PASSPORT_COUNTER_TOP+.09)
	var lift := start
	lift.origin.y = top
	var across := finish
	across.origin.y = top
	var pose: Transform3D
	if t<.26:
		pose = start.interpolate_with(lift,smoothstep(0.0,.26,t))
	elif t<.76:
		pose = lift.interpolate_with(across,smoothstep(.26,.76,t))
	else:
		pose = across.interpolate_with(finish,smoothstep(.76,1.0,t))
	passport.global_transform = _passport_clear_counter(pose)

func _pocket_passport_frame(t: float) -> void:
	if not is_instance_valid(passport): return
	var held := _passport_hand_pose()
	var pocket := player.global_transform*Transform3D(Basis.from_euler(Vector3(PI*.5,0,-.15)),Vector3(.23,-.19,-.10))
	var pose := held.interpolate_with(pocket,smoothstep(0.0,1.0,t))
	passport.global_transform = pose

func _finish_passport_storage() -> void:
	passport.hide()
	passport_putting_away = false
	fp_action_time = 0.0
	fp_action_prop = null

func _bag_transfer_frame(t: float,prop: Node3D,from: Transform3D,destination: Transform3D) -> void:
	if not is_instance_valid(prop): return
	var parent := prop.get_parent() as Node3D
	if parent==null: return
	var finish := _bag_carry_pose() if parent==camera else parent.global_transform*destination
	var pose := from.interpolate_with(finish,smoothstep(0.0,1.0,t))
	# Small lift clears the rim when moving between the cart and the trunk.
	pose.origin.y += sin(t*PI)*.12
	prop.global_transform = pose

func _animate_prop_transfer(prop: Node3D,from: Transform3D) -> void:
	if not is_instance_valid(prop): return
	if fp_prop_tween!=null and fp_prop_tween.is_running(): fp_prop_tween.kill()
	var destination := prop.transform
	prop.global_transform = from
	fp_action_prop = prop
	fp_action_time = .48
	fp_prop_tween = create_tween()
	if prop==passport:
		var finish := _passport_hand_pose() if passport_putting_away else Transform3D(Basis.IDENTITY,PASSPORT_REST)
		fp_action_time = 1.20
		fp_prop_tween.tween_method(_passport_transfer_frame.bind(from,finish),0.0,1.0,1.05)
		if passport_putting_away:
			fp_action_time = 1.85
			fp_prop_tween.tween_interval(.12)
			fp_prop_tween.tween_method(_pocket_passport_frame,0.0,1.0,.56)
			fp_prop_tween.tween_callback(_finish_passport_storage)
		else:
			fp_prop_tween.tween_callback(func():
				passport.global_transform = Transform3D(Basis.IDENTITY,PASSPORT_REST)
				fp_action_time = 0.0
			)
	else:
		# Continuous view: transfer luggage without a blackout or camera cut.
		# Interpolate in world space and refresh the carried destination
		# if the camera rotates during pickup.
		var duration := .68
		var reach_time := .20 if prop.get_parent()==camera else 0.0
		fp_action_time = duration+reach_time+.08
		bag_reach_only = reach_time>0.0
		if bag_reach_only:
			fp_prop_tween.tween_interval(reach_time)
			fp_prop_tween.tween_callback(func(): bag_reach_only = false)
		fp_prop_tween.tween_method(_bag_transfer_frame.bind(prop,from,destination),0.0,1.0,duration)
		fp_prop_tween.tween_callback(func():
			fp_action_time = 0.0
			fp_action_prop = null
			bag_reach_only = false
			_tick_first_person(0.0,false)
		)
	fp_prop_tween.tween_callback(func(): fp_action_prop = null)

# Airport actors only: retain the shared city rig and its original body poses.
func _prepare_dialogue_face(person: Node3D) -> void:
	var head := Node3D.new()
	person.add_child(head)
	head.position = Vector3(0,1.52,0)
	var eyes: Array[MeshInstance3D] = []
	var mouth: MeshInstance3D
	for node in person.get_children():
		if node is MeshInstance3D:
			var part := node as MeshInstance3D
			var at := part.position
			if absf(at.y-1.59)<.001 and absf(at.z-.149)<.001: mouth = part
			if absf(at.y-1.69)<.001 and at.z>.14: eyes.append(part)
			if at.y>=1.52: part.reparent(head,true)
	actor_faces.append({"actor":person,"head":head,"mouth":mouth,"eyes":eyes,"blink":2.8 if person==officer else 3.9,"closed":0.0})

func _prepare_voice_meter() -> void:
	var bus_name := "AirportDialogue"
	var idx := AudioServer.get_bus_index(bus_name)
	if idx<0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,bus_name)
		var analyzer := AudioEffectSpectrumAnalyzer.new()
		analyzer.buffer_length = .15
		analyzer.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_512
		AudioServer.add_bus_effect(idx,analyzer)
	migration_voice.bus = bus_name
	voice_meter = AudioServer.get_bus_effect_instance(idx,0) as AudioEffectSpectrumAnalyzerInstance

func _tick_actor_faces(delta: float) -> void:
	speech_clock += delta
	var speaking := migration_remaining>.20 and not active_speaker.is_empty()
	var strength := 0.0
	if speaking:
		if migration_voice.playing and is_instance_valid(voice_meter):
			strength = clampf(voice_meter.get_magnitude_for_frequency_range(220.0,2800.0).length()*22.0,0.0,1.0)
		elif not migration_voice.playing:
			strength = maxf(0.0,sin(speech_clock*19.0))*.38
	for face in actor_faces:
		var actor: Node3D = face["actor"]
		var head: Node3D = face["head"]
		var mouth: MeshInstance3D = face["mouth"]
		var talking := speaking and ((actor==officer and active_speaker=="Agente") or (actor==driver and active_speaker=="Chofer"))
		var proxy_suppressed := actor.has_method("set_motion_proxy_suppressed") and bool(actor.get("motion_proxy_suppressed"))
		if not proxy_suppressed and is_instance_valid(mouth):
			mouth.scale.y = lerpf(mouth.scale.y,.012+(.034*strength if talking else 0.0),minf(delta*20.0,1.0))
		var focus := (actor==officer and progress.stage in [0,1,2,3]) or (actor==driver and progress.stage==10 and driver_exchange in [1,2])
		var target_yaw := 0.0
		var target_pitch := 0.0
		if focus:
			var local := actor.to_local(camera.global_position)-Vector3(0,1.65,0)
			target_yaw = clampf(atan2(local.x,local.z),-.48,.48)
			target_pitch = clampf(-atan2(local.y,maxf(.15,Vector2(local.x,local.z).length())),-.16,.16)
			if actor==officer and progress.stage==2 and not talking: target_pitch = .19
		head.rotation.y = lerpf(head.rotation.y,target_yaw,minf(delta*5.0,1.0))
		head.rotation.x = lerpf(head.rotation.x,target_pitch+(sin(speech_clock*4.5)*.028 if talking else 0.0),minf(delta*6.0,1.0))
		var adapter := actor.get_node_or_null("AirportHumanoid")
		if is_instance_valid(adapter):
			adapter.set_airport_face(head.rotation.y,head.rotation.x,strength if talking else 0.0)
			if actor==officer: adapter.set_officer_document(progress.stage==2,spoken_welcome)
		# Head pivots still drive the real avatar's gaze and speech. Its own
		# facial animation owns blinking while the original mesh is suppressed.
		if proxy_suppressed: continue
		face["blink"] = float(face["blink"])-delta
		if float(face["blink"])<=0.0:
			face["blink"] = 3.4+sin(speech_clock)*.7
			face["closed"] = .12
		face["closed"] = maxf(0.0,float(face["closed"])-delta)
		for eye in face["eyes"]: eye.visible = float(face["closed"])<=0.0

func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = .84
		mats[key] = mat
	return mats[key] as StandardMaterial3D

func _box(parent: Node3D,p: Vector3,size: Vector3,color: Color,solid: bool=false) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = unit_box
	visual.material_override = _mat(color)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visual)
	visual.position = p
	visual.scale = size
	if solid:
		var body := StaticBody3D.new()
		parent.add_child(body)
		body.position = p
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
	return visual

func _label3(parent: Node3D,words: String,p: Vector3,pixel: float,color: Color=Color.WHITE) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font_size = 48
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 0
	label.double_sided = false
	parent.add_child(label)
	label.position = p
	return label

# Tiny generated textures are shared; no external art dependencies or PBR maps.
func _finish_texture(kind: String) -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 1297
	noise.frequency = .085
	var img := Image.create(128,128,false,Image.FORMAT_RGB8)
	for y in range(128):
		for x in range(128):
			var n := noise.get_noise_2d(float(x),float(y))
			var fine := float(posmod(x*73+y*137+x*y*17,31))/30.0-.5
			var v := .94+n*.055+fine*.045
			if kind=="tile":
				var tx := x%32
				var ty := y%32
				var variation := float(posmod(floori(float(x)/32.0)*13+floori(float(y)/32.0)*7,9))*.006
				v = .91+n*.065+fine*.075+variation
				if tx==0 or ty==0: v = .56
				elif tx==1 or ty==1: v = .78
				elif tx==31 or ty==31: v = .85
			elif kind=="ceiling":
				v = .95+fine*.035
				if x%32==0 or y%32==0: v = .64
			elif kind=="asphalt":
				v = .82+n*.065+fine*.17
			img.set_pixel(x,y,Color(v,v,v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _architectural_material(kind: String,color: Color) -> StandardMaterial3D:
	var key := "architecture:"+kind+":"+color.to_html()
	if not mats.has(key):
		var texture_key := "texture:"+kind
		if not mats.has(texture_key): mats[texture_key] = _finish_texture(kind)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.albedo_texture = mats[texture_key] as Texture2D
		mat.roughness = .48 if kind=="tile" else .88
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE*.25 if kind in ["tile","ceiling"] else Vector3.ONE*.60
		mats[key] = mat
	return mats[key] as StandardMaterial3D

func _architectural_finish(node: MeshInstance3D,kind: String,color: Color) -> void:
	node.material_override = _architectural_material(kind,color)

func _floor_and_ceiling() -> void:
	# Replace dozens of individual grout strips with one repeating tile material.
	_architectural_finish(_box(self,Vector3(0,.016,-17),Vector3(29.4,.03,29.6),Color("#e6dfd0")),"tile",Color("#e6dfd0"))
	_architectural_finish(_box(self,Vector3(0,3.997,-17),Vector3(29.3,.012,29.7),Color("#e1e3df")),"ceiling",Color("#e1e3df"))
	var frame_color := Color("#b6babe")
	var diffuser := StandardMaterial3D.new()
	diffuser.albedo_color = Color("#f8f6e8")
	diffuser.emission_enabled = true
	diffuser.emission = Color("#fff7e0")
	diffuser.emission_energy_multiplier = .55
	for z in [-29.0,-24.0,-18.0,-12.0,-6.0]:
		_box(self,Vector3(0,3.94,float(z)),Vector3(29.3,.07,.40),Color("#a73034"))
		for x in [-10.0,-5.0,0.0,5.0,10.0]:
			var at := Vector3(float(x),3.935,float(z)+1.0)
			_box(self,at,Vector3(1.20,.065,.65),frame_color)
			var panel := _box(self,at+Vector3(0,-.042,0),Vector3(1.10,.024,.55),Color("#f8f6e8"))
			panel.material_override = diffuser
		# Ceiling vents and structural details are flat, never in the walking space.
		for x in [-12.0,12.0]:
			var at := Vector3(float(x),3.978,float(z)+2.0)
			_box(self,at,Vector3(.75,.025,.45),frame_color)
			for i in range(4):
				_box(self,at+Vector3(0,-.018,-.15+float(i)*.10),Vector3(.61,.010,.026),Color("#646c70"))
	# Five shadowless local lights, with small overlapping ranges, for Compatibility.
	for at in [Vector3(0,3.55,-27),Vector3(-5,3.55,-15),Vector3(5,3.55,-15),Vector3(-5,3.55,-6),Vector3(5,3.55,-6)]:
		var light := OmniLight3D.new()
		light.light_color = Color("#fff5e2")
		light.light_energy = .68
		light.omni_range = 8.2
		light.omni_attenuation = 1.5
		light.shadow_enabled = false
		add_child(light)
		light.position = at

func _make_contact_shadow(parent: Node3D,at: Vector3,dims: Vector2) -> void:
	# A shared soft ground-contact decal, independent of expensive dynamic shadows.
	if contact_shadow_mesh==null:
		contact_shadow_mesh = PlaneMesh.new()
		contact_shadow_mesh.size = Vector2.ONE
		var img := Image.create(64,64,false,Image.FORMAT_RGBA8)
		for y in range(64):
			for x in range(64):
				var p := Vector2(float(x)/63.0*2.0-1.0,float(y)/63.0*2.0-1.0)
				var alpha := pow(maxf(0.0,1.0-p.length_squared()),2.0)*.33
				img.set_pixel(x,y,Color(0.07,0.08,0.09,alpha))
		img.generate_mipmaps()
		contact_shadow_material = StandardMaterial3D.new()
		contact_shadow_material.albedo_texture = ImageTexture.create_from_image(img)
		contact_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		contact_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		contact_shadow_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var shadow := MeshInstance3D.new()
	shadow.mesh = contact_shadow_mesh
	shadow.material_override = contact_shadow_material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shadow)
	shadow.position = at
	shadow.scale = Vector3(dims.x,1.0,dims.y)

func _terminal_sign(words: String,at: Vector3,dims: Vector2,pixel: float,two_sided: bool=false,facing: float=0.0) -> void:
	var sign_root := Node3D.new()
	add_child(sign_root)
	sign_root.position = at
	sign_root.rotation.y = facing
	_box(sign_root,Vector3.ZERO,Vector3(dims.x,dims.y,.10),Color("#164974"))
	_box(sign_root,Vector3(0,-dims.y*.5+.025,0),Vector3(dims.x,.05,.12),Color("#a9afb1"))
	var front := _label3(sign_root,words,Vector3(0,0,.058),pixel)
	front.double_sided = false
	if two_sided:
		var back := _label3(sign_root,words,Vector3(0,0,-.058),pixel)
		back.rotation.y = PI
		back.double_sided = false

func _make_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color("#5087b4")
	material.sky_horizon_color = Color("#c1d2d9")
	material.ground_bottom_color = Color("#929485")
	sky.sky_material = material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#e5e8ec")
	env.ambient_light_energy = .57
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-30,0)
	sun.light_energy = .88
	sun.light_color = Color("#fff2dc")
	sun.shadow_enabled = false
	add_child(sun)
	# Small soft fill at the service window: readable skin/eyes below the
	# booth canopy without adding shadow maps or brightening the terminal.
	var migration_fill := OmniLight3D.new()
	migration_fill.name = "MigrationFaceFill"
	migration_fill.position = Vector3(-3.05,1.82,-24.10)
	migration_fill.light_color = Color("#fff1df")
	migration_fill.light_energy = .32
	migration_fill.light_specular = .18
	migration_fill.omni_range = 2.4
	migration_fill.shadow_enabled = false
	add_child(migration_fill)

func _make_terminal() -> void:
	var concrete := Color("#c8c5b8")
	var cream := Color("#eee6d3")
	var red := Color("#b92b2e")
	var blue := Color("#12548c")
	var ochre := Color("#c69a49")
	var glass := Color("#445b65")
	var metal := Color("#a9aaa5")
	_architectural_finish(_box(self,Vector3(0,-.18,-4),Vector3(84,.36,64),concrete,true),"concrete",concrete)
	_architectural_finish(_box(self,Vector3(0,.012,18),Vector3(84,.022,12),Color("#555956")),"asphalt",Color("#555956"))
	_architectural_finish(_box(self,Vector3(0,.015,5),Vector3(84,.03,13),concrete,true),"concrete",concrete)
	# The reference façade: ochre colonnade, deep blue fascia, long glass bays.
	for side in [-1.0,1.0]:
		var x := float(side)
		_architectural_finish(_box(self,Vector3(x*19,2.2,-2),Vector3(33,4.4,.30),cream,true),"plaster",cream)
		for i in range(7):
			var wx := x*(4.8+float(i)*4.3)
			var pane := _box(self,Vector3(wx,1.7,-1.80),Vector3(3.8,3.1,.12),glass)
			var tinted := _mat(Color("#516e7b")).duplicate() as StandardMaterial3D
			tinted.roughness = .23
			tinted.metallic = .12
			pane.material_override = tinted
			# Aluminium mullions and transoms give the exterior windows depth.
			for edge in [-1.84,0.0,1.84]:
				_box(self,Vector3(wx+float(edge),1.7,-1.70),Vector3(.045,3.1,.08),metal)
			_box(self,Vector3(wx,2.42,-1.69),Vector3(3.8,.055,.08),metal)
		_architectural_finish(_box(self,Vector3(x*14.8,2,-17),Vector3(.34,4,30),cream,true),"plaster",cream)
		_box(self,Vector3(x*14.58,.13,-17),Vector3(.07,.26,29.5),Color("#8d9290"))
	_architectural_finish(_box(self,Vector3(0,2,-32),Vector3(30,4,.35),cream,true),"plaster",cream)
	_box(self,Vector3(0,.13,-31.77),Vector3(29.1,.26,.07),Color("#8d9290"))
	_box(self,Vector3(0,4.12,-17),Vector3(30,.24,30),cream,true)
	_box(self,Vector3(0,3.95,1.1),Vector3(72,.52,6.6),ochre,true)
	_box(self,Vector3(0,4.35,1.1),Vector3(72,.32,6.6),blue)
	_box(self,Vector3(0,5.0,.8),Vector3(24,1.0,1.0),blue)
	_label3(self,"AEROPUERTO INTERNACIONAL\nJOSÉ MARTÍ – LA HABANA",Vector3(0,5.03,1.33),.010)
	for i in range(10):
		var x := -32.4+float(i)*7.2
		if absf(x)>2.8:
			_architectural_finish(_box(self,Vector3(x,1.85,3.7),Vector3(.43,3.7,.43),ochre,true),"plaster",ochre)
			_box(self,Vector3(x,.16,3.7),Vector3(.54,.32,.54),Color("#9e988a"))
			_make_contact_shadow(self,Vector3(x,.041,3.7),Vector2(1.1,1.1))
	_label3(self,"SALIDA  /  ARRIVALS",Vector3(0,3.82,4.45),.006)
	_floor_and_ceiling()
	# Migration room and physically gated passage. Only the centre opening leads onward.
	for side in [-1.0,1.0]:
		_architectural_finish(_box(self,Vector3(float(side)*8.3,2,-20),Vector3(12.8,4,.32),cream,true),"plaster",cream)
		_box(self,Vector3(float(side)*8.3,3.25,-20.19),Vector3(12.8,1.0,.08),red)
		_box(self,Vector3(float(side)*8.3,.13,-20.20),Vector3(12.8,.26,.05),Color("#8d9290"))
		_box(self,Vector3(float(side)*8.3,.13,-19.80),Vector3(12.8,.26,.05),Color("#8d9290"))
	# Enclosed immigration cubicle, with an open service window facing the queue.
	var booth := Vector3(-2.7,0,-22.5)
	var panel := Color("#d5d0c3")
	_box(self,booth+Vector3(0,.51,-.96),Vector3(2.15,1.02,.12),panel,true)
	_box(self,booth+Vector3(0,1.04,-1.03),Vector3(2.21,.10,.43),metal,true)
	_box(self,booth+Vector3(0,2.28,0),Vector3(2.25,.36,2.12),red)
	_box(self,booth+Vector3(0,1.08,.97),Vector3(2.15,2.16,.12),panel,true)
	for side in [-1.0,1.0]:
		var x := float(side)*1.02
		_box(self,booth+Vector3(x,.53,0),Vector3(.12,1.06,1.92),panel,true)
		for z in [-.94,.94]:
			_box(self,booth+Vector3(x,1.66,float(z)),Vector3(.10,1.23,.10),metal,true)
		var pane := _box(self,booth+Vector3(x,1.61,0),Vector3(.04,1.08,1.78),glass,true)
		var transparent := StandardMaterial3D.new()
		transparent.albedo_color = Color(.68,.80,.84,.16)
		transparent.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		transparent.roughness = .22
		transparent.cull_mode = BaseMaterial3D.CULL_DISABLED
		pane.material_override = transparent
	var migration_sign := _label3(self,"MIGRACIÓN  •  01",booth+Vector3(0,2.29,-1.07),.004)
	migration_sign.rotation.y = PI
	migration_sign.double_sided = false
	# A lower side desk leaves knee room and an unobstructed exchange
	# window. The laptop faces the seated officer, not the passenger.
	var desk_color := Color("#a2a6a4")
	_box(self,booth+Vector3(-.75,.74,-.49),Vector3(.52,.06,.72),desk_color,true)
	for z in [-.76,-.22]:
		_box(self,booth+Vector3(-.91,.36,float(z)),Vector3(.055,.72,.055),metal)
	_box(self,booth+Vector3(-.75,.789,-.51),Vector3(.37,.035,.27),Color("#363b3f"))
	_box(self,booth+Vector3(-.75,.94,-.65),Vector3(.37,.29,.035),Color("#333b40")).rotation.x = -.12
	_box(self,booth+Vector3(-.75,.94,-.628),Vector3(.33,.245,.012),Color("#596f7d")).rotation.x = -.12
	# Shift the chair and officer 45 cm toward the service counter.
	_box(self,booth+Vector3(0,.48,-.37),Vector3(.48,.10,.48),Color("#343a3e"))
	_box(self,booth+Vector3(0,.81,-.10),Vector3(.48,.65,.09),Color("#343a3e"))
	_box(self,booth+Vector3(0,.24,-.37),Vector3(.09,.45,.09),metal)
	_terminal_sign("CONTROL DE PASAPORTES",Vector3(0,3.40,-20.23),Vector2(5.4,.65),.0065,false,PI)
	for side in [-1.0,1.0]:
		_box(self,Vector3(float(side)*1.7,.55,-20),Vector3(.32,1.10,.55),metal,true)
	gate_body = StaticBody3D.new()
	add_child(gate_body)
	gate_body.position = GATE+Vector3.UP*.53
	var gate_shape := BoxShape3D.new()
	gate_shape.size = Vector3(3.4,1.06,.23)
	var gate_col := CollisionShape3D.new()
	gate_col.shape = gate_shape
	gate_body.add_child(gate_col)
	gate_visual = _box(gate_body,Vector3.ZERO,Vector3(3.35,.12,.20),metal)
	gate_light = _box(self,Vector3(1.7,1.16,-20.29),Vector3(.20,.12,.06),red)
	# Queue barriers flank the walking lane, never close the central aisle.
	for x in [-4.0,2.5]:
		for z in [-30.0,-27.8,-25.6]:
			_box(self,Vector3(float(x),.49,float(z)),Vector3(.07,.98,.07),Color("#323638"))
			_box(self,Vector3(float(x),.035,float(z)),Vector3(.28,.07,.28),metal)
			if z<-26.0: _box(self,Vector3(float(x),.88,float(z)+1.1),Vector3(.035,.07,2.2),blue)
	# Red counter fascia, flight information panels and modest seating.
	for i in range(3):
		var z := -30.0+float(i)*3.0
		_box(self,Vector3(12.9,1.0,z),Vector3(2.0,1.95,2.4),Color("#ddd9cc"),true)
		_box(self,Vector3(13.0,2.52,z),Vector3(2.3,.75,2.75),red)
		var display := _label3(self,"0"+str(i+2),Vector3(11.80,2.53,z),.006)
		display.rotation.y = -PI*.5
	_box(self,Vector3(8.5,2.65,-20.20),Vector3(4.5,1.35,.12),Color("#252d35"))
	var flight_sign := _label3(self,"LLEGADAS  /  ARRIVALS\nMIAMI      LANDED\nMADRID     LANDED\nPANAMÁ     EXPECTED",Vector3(8.5,2.66,-20.28),.0045,Color("#e4d381"))
	flight_sign.rotation.y = PI
	flight_sign.double_sided = false
	airport_flight_board = flight_sign
	for z in [-17.0,-14.0,-8.0]:
		_box(self,Vector3(-13.5,.46,float(z)),Vector3(1.0,.13,2.2),blue,true)
		_box(self,Vector3(-13.95,.85,float(z)),Vector3(.13,.75,2.2),blue)
	_make_baggage_carousel(metal,cream)
	_terminal_sign("RECOGIDA DE EQUIPAJE",Vector3(-5,3.40,-19.74),Vector2(5.2,.65),.0065)
	_box(self,Vector3(0,3.25,-2.25),Vector3(5,.5,.15),red)
	var exit_sign := _label3(self,"SALIDA",Vector3(0,3.25,-2.34),.007)
	exit_sign.rotation.y = PI
	exit_sign.double_sided = false
	exit_body = StaticBody3D.new()
	add_child(exit_body)
	exit_body.position = Vector3(0,1.4,-2)
	var exit_col := CollisionShape3D.new()
	var exit_shape := BoxShape3D.new()
	exit_shape.size = Vector3(5,2.8,.24)
	exit_col.shape = exit_shape
	exit_body.add_child(exit_col)
	exit_visual = _box(exit_body,Vector3.ZERO,Vector3(4.95,2.78,.12),glass)
	for x in range(-36,37,6):
		_box(self,Vector3(float(x),.025,18),Vector3(2.8,.012,.11),Color("#e1d7ab"))
	_box(self,Vector3(0,.028,11.9),Vector3(82,.012,.12),Color("#c9ac51"))
	for x in [-32.0,-22.0,20.0,31.0]:
		_box(self,Vector3(x,1.2,9.4),Vector3(.12,2.4,.12),metal)
		_terminal_sign("TAXIS",Vector3(x,2.2,9.48),Vector2(.95,.42),.0045,true)
	_box(self,Vector3(-42,1,8),Vector3(.3,2,36),concrete,true)
	# The right-hand gate is a real exit from the terminal forecourt.
	_box(self,Vector3(42,1,1),Vector3(.3,2,22),concrete,true)
	_box(self,Vector3(42,1,24.5),Vector3(.3,2,3),concrete,true)
	_make_departure_landscape()
	_make_outdoor_gardens(concrete)

func _batch_airport_architecture() -> void:
	if OS.get_cmdline_user_args().has("--no-airport-batching"): return
	var excluded: Array = [gate_light]
	excluded.append_array(baggage_slats)
	var scopes: Array[Node3D] = [self]
	for child in get_children():
		if child is Node3D and child.name in [&"AirportTropicalForecourt",&"AirportDepartureRoad"]: scopes.append(child)
	var boxes := 0
	var batches := 0
	for scope in scopes:
		var result := StaticBatch.pack_boxes(scope,unit_box,excluded)
		boxes += int(result.boxes)
		batches += int(result.batches)
	print("MyCity aeropuerto arquitectura: ",boxes," cajas estaticas en ",batches," lotes; colisiones y objetos interactivos conservados")

func _make_baggage_carousel(metal: Color,cream: Color) -> void:
	# The belt runs through two real openings into a screened service area.
	var rubber := Color("#25292c")
	var trim := Color("#777f82")
	# Straight runs and a rounded return. Collision remains on the low deck.
	_box(self,Vector3(5.9,.30,-11),Vector3(9.8,.60,3.9),metal,true)
	var cap := MeshInstance3D.new()
	var drum := CylinderMesh.new()
	drum.top_radius = 1.95
	drum.bottom_radius = 1.95
	drum.height = .58
	drum.radial_segments = 32
	drum.rings = 0
	cap.mesh = drum
	cap.material_override = _mat(metal)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cap)
	cap.position = Vector3(BELT_LEFT,.29,-11)
	var body := StaticBody3D.new()
	add_child(body)
	body.position = cap.position
	var shape := CylinderShape3D.new()
	shape.radius = 1.95
	shape.height = .58
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	# Moving slats trace the same path as luggage; the edge remains continuous.
	for z in [-12.5,-9.5]:
		_box(self,Vector3(6,.655,float(z)),Vector3(10.0,.07,.92),rubber)
		for edge in [-1.0,1.0]:
			_box(self,Vector3(6,.70,float(z)+float(edge)*.50),Vector3(10.0,.055,.075),trim)
	_box(self,Vector3(6,.69,-11),Vector3(10.0,.12,1.90),metal)
	for i in range(36):
		var a := -PI*.5-PI*(float(i)+.5)/36.0
		var p := Vector3(BELT_LEFT+cos(a)*BELT_RADIUS,.69,-11+sin(a)*BELT_RADIUS)
		var segment := _box(self,p,Vector3(.94,.065,.15),rubber)
		segment.rotation.y = -a
	# Slats provide visible belt motion without textures or per-frame mesh rebuilding.
	for i in range(84):
		var slat := _box(self,Vector3.ZERO,Vector3(.89,.012,.027),Color("#3c4244"))
		baggage_slats.append(slat)
	# Wall panels leave openings at z=-12.5 and -9.5, with black rubber curtains.
	_box(self,Vector3(BELT_WALL,2,-16.47),Vector3(.22,4,6.66),cream,true)
	_box(self,Vector3(BELT_WALL,2,-5.43),Vector3(.22,4,6.86),cream,true)
	_box(self,Vector3(BELT_WALL,2,-11),Vector3(.22,4,1.72),cream,true)
	for z in [-12.5,-9.5]:
		var zz := float(z)
		_box(self,Vector3(BELT_WALL,.32,zz),Vector3(.24,.64,1.28),metal,true)
		_box(self,Vector3(BELT_WALL,2.82,zz),Vector3(.24,2.36,1.28),cream,true)
		_box(self,Vector3(BELT_WALL+.24,1.12,zz),Vector3(.035,1.0,1.25),Color("#101415"))
		for i in range(9):
			_box(self,Vector3(BELT_WALL-.14,1.16,zz-.56+float(i)*.14),Vector3(.045,.94,.125),Color("#202427"))
		for side in [-1.0,1.0]:
			_box(self,Vector3(BELT_WALL-.15,1.15,zz+float(side)*.67),Vector3(.08,1.1,.08),trim)
		_box(self,Vector3(BELT_WALL-.15,1.65,zz),Vector3(.08,.10,1.40),trim)
	# The signs and approach aisles stay in their existing locations.
	_box(self,Vector3(4,1.4,-11),Vector3(.13,1.3,.13),metal)
	_box(self,Vector3(4,2.07,-11),Vector3(1.8,.65,.14),Color("#168bbb"))
	var belt_back := _label3(self,"2  EQUIPAJE",Vector3(4,2.08,-11.09),.0035)
	belt_back.rotation.y = PI
	belt_back.double_sided = false
	var belt_front := _label3(self,"2  EQUIPAJE",Vector3(4,2.08,-10.91),.0035)
	belt_front.double_sided = false

func _wheel(root: Node3D,p: Vector3) -> void:
	var wheel := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = .33
	cylinder.bottom_radius = .33
	cylinder.height = .19
	cylinder.radial_segments = 12
	cylinder.rings = 0
	wheel.mesh = cylinder
	wheel.material_override = _mat(Color("#272a2a"))
	wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wheel)
	wheel.position = p
	wheel.rotation.z = PI*.5

func _car_shell(root: Node3D,paint: Color,interactive: bool) -> void:
	# Background cars use exterior geometry only; do not allocate the old shell.
	if not interactive:
		ClassicTaxi.refine(root,paint,false)
		return
	var glass := Color("#536b73")
	var dark := Color("#333a3c")
	var chrome := Color("#b9beb8")
	_box(root,Vector3(0,.39,0),Vector3(1.72,.28,4.5),dark,interactive)
	_box(root,Vector3(0,.74,1.25),Vector3(1.76,.52,1.90),paint,interactive)
	if interactive:
		# Hollow passenger cabin: floor and sills instead of a solid body block.
		_box(root,Vector3(0,.55,-.03),Vector3(1.54,.12,1.84),paint)
		_box(root,Vector3(0,1.66,-.10),Vector3(1.59,.10,1.96),paint)
		_box(root,Vector3(0,.78,-1.04),Vector3(1.54,.42,.11),paint)
		for z in [-1.04,.89]:
			_cabin_glass(root,Vector3(0,1.35,float(z)),Vector3(1.45,.53,.028))
			_box(root,Vector3(0,1.08,float(z)),Vector3(1.54,.055,.055),chrome)
			_box(root,Vector3(0,1.62,float(z)),Vector3(1.56,.07,.065),paint)
	else:
		_box(root,Vector3(0,.78,-.03),Vector3(1.54,.45,1.84),paint)
		_box(root,Vector3(0,1.51,-.10),Vector3(1.57,.12,1.86),paint)
		_box(root,Vector3(0,1.20,.84),Vector3(1.45,.48,.055),glass)
		_box(root,Vector3(0,1.20,-1.03),Vector3(1.45,.48,.055),glass)
	_box(root,Vector3(0,.55,-1.66),Vector3(1.72,.14,1.26),dark)
	_box(root,Vector3(0,.75,-2.26),Vector3(1.74,.40,.10),paint,interactive)
	for side in [-1.0,1.0]:
		var x := float(side)
		_box(root,Vector3(x*.83,.77,-1.65),Vector3(.12,.44,1.16),paint,interactive)
		if interactive:
			for z in [-1.01,.02,.87]:
				_box(root,Vector3(x*.77,1.35,float(z)),Vector3(.065,.57,.065),paint)
			_box(root,Vector3(x*.78,.82,.45),Vector3(.10,.46,.84),paint,true)
			_cabin_glass(root,Vector3(x*.78,1.35,.45),Vector3(.028,.51,.80))
		else:
			_box(root,Vector3(x*.78,1.20,-.40),Vector3(.06,.48,1.2),glass)
			_box(root,Vector3(x*.78,1.21,-.93),Vector3(.08,.53,.09),paint)
		_box(root,Vector3(x*.70,.76,2.21),Vector3(.26,.19,.07),Color("#f2e7bb"))
		_box(root,Vector3(x*.70,.75,-2.32),Vector3(.22,.15,.05),Color("#aa3633"))
		for z in [-1.39,1.38]:
			_wheel(root,Vector3(x*.84,.33,float(z)))
	_box(root,Vector3(0,.50,2.25),Vector3(1.85,.13,.12),chrome)
	_box(root,Vector3(0,.50,-2.30),Vector3(1.85,.13,.12),chrome)
	if interactive:
		lid = Node3D.new()
		root.add_child(lid)
		lid.position = Vector3(0,1.00,-1.07)
		_box(lid,Vector3(0,0,-.60),Vector3(1.72,.09,1.20),paint)
		door = _make_rear_door(root,-1.0,paint,chrome)
		opposite_door = _make_rear_door(root,1.0,paint,chrome)
		_make_taxi_interior(root,door)
	else:
		_box(root,Vector3(0,1.0,-1.65),Vector3(1.72,.09,1.2),paint)
	if interactive: ClassicTaxi.refine(root,paint,true,lid,door,opposite_door)
	else: ClassicTaxi.refine(root,paint,false)

func _make_rear_door(root: Node3D,side: float,paint: Color,chrome: Color) -> Node3D:
	var panel := Node3D.new()
	root.add_child(panel)
	panel.position = Vector3(side*.78,.83,.02)
	_box(panel,Vector3(0,0,-.50),Vector3(.09,.46,.98),paint,true)
	_cabin_glass(panel,Vector3(0,.52,-.50),Vector3(.027,.51,.94))
	_box(panel,Vector3(0,.79,-.50),Vector3(.055,.055,1.0),paint)
	_box(panel,Vector3(0,.52,-.97),Vector3(.055,.56,.045),paint)
	_box(panel,Vector3(side*.06,.13,-.79),Vector3(.025,.04,.15),chrome)
	return panel

func _cabin_glass(root: Node3D,at: Vector3,dims: Vector3) -> void:
	var pane := _box(root,at,dims,Color("#92b9cb"))
	var key := "taxi_clear_glass"
	if not mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(.68,.84,.92,.09)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = .16
		mats[key] = mat
	pane.material_override = mats[key] as StandardMaterial3D

func _cabin_disc(root: Node3D,at: Vector3,radius: float,depth: float,color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = depth
	cylinder.radial_segments = 20
	cylinder.rings = 0
	node.mesh = cylinder
	node.material_override = _mat(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	node.position = at
	node.rotation.x = PI*.5
	return node

func _make_taxi_interior(root: Node3D,rear_door: Node3D) -> void:
	var red := Color("#ad282b")
	var vinyl := Color("#712728")
	var cream := Color("#d9c1ac")
	var metal := Color("#bfc3bd")
	var black := Color("#252627")
	# Classic red painted dashboard and cream roof liner, based on the reference.
	# The painted floor ends at y=.610; keep the carpet surface above it.
	# Coplanar surfaces caused visible z-fighting on Intel GL Compatibility.
	_box(root,Vector3(0,.622,-.04),Vector3(1.52,.024,1.84),black)
	_box(root,Vector3(0,1.595,-.09),Vector3(1.46,.028,1.88),cream)
	_box(root,Vector3(0,.97,.73),Vector3(1.45,.29,.32),red)
	_box(root,Vector3(0,1.125,.72),Vector3(1.44,.048,.35),red)
	_box(root,Vector3(0,1.015,.552),Vector3(1.38,.025,.018),metal)
	_box(root,Vector3(.37,1.065,.545),Vector3(.59,.145,.024),cream)
	for i in range(3):
		var x := .19+float(i)*.17
		_cabin_disc(root,Vector3(x,1.071,.522),.061,.018,metal)
		_cabin_disc(root,Vector3(x,1.071,.507),.049,.015,black)
		var needle := _box(root,Vector3(x,1.071,.494),Vector3(.004,.065,.006),cream)
		needle.rotation.z = -.65+float(i)*.4
	_box(root,Vector3(-.14,.977,.544),Vector3(.26,.085,.028),metal)
	_box(root,Vector3(-.14,.986,.521),Vector3(.17,.045,.012),black)
	for x in [-.25,-.035]: _cabin_disc(root,Vector3(float(x),.971,.503),.018,.016,black)
	_box(root,Vector3(-.49,1.043,.55),Vector3(.35,.11,.025),red)
	_box(root,Vector3(-.49,1.06,.53),Vector3(.11,.018,.02),metal)
	# Steering wheel with a thin rim, three spokes and horn hub.
	var steering := Node3D.new()
	root.add_child(steering)
	steering.position = Vector3(.40,1.16,.43)
	steering.rotation.x = -.30
	var rim := TorusMesh.new()
	rim.inner_radius = .151
	rim.outer_radius = .171
	rim.rings = 24
	rim.ring_segments = 8
	var wheel := MeshInstance3D.new()
	wheel.mesh = rim
	wheel.material_override = _mat(black)
	wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steering.add_child(wheel)
	wheel.rotation.x = PI*.5
	for i in range(3):
		var angle := TAU*float(i)/3.0
		var spoke := _box(steering,Vector3(sin(angle)*.085,cos(angle)*.085,0),Vector3(.019,.145,.018),metal)
		spoke.rotation.z = -angle
	_cabin_disc(steering,Vector3.ZERO,.045,.032,red)
	_box(root,Vector3(.40,1.10,.56),Vector3(.07,.07,.23),black)
	# Wide bench seats, stitched seams and trim.
	for z in [-.82,.16]:
		var seat_z := float(z)
		_box(root,Vector3(0,.70,seat_z),Vector3(1.39,.22,.45),vinyl)
		_box(root,Vector3(0,.94,seat_z-.24),Vector3(1.38,.42,.12),vinyl)
		_box(root,Vector3(0,1.155,seat_z-.24),Vector3(1.40,.047,.13),cream)
		for x in [-.46,0.0,.46]:
			_box(root,Vector3(float(x),.817,seat_z),Vector3(.008,.007,.39),cream)
			_box(root,Vector3(float(x),.95,seat_z-.305),Vector3(.008,.35,.006),cream)
	for x in [-.72,.72]:
		_box(root,Vector3(float(x),.84,.45),Vector3(.035,.40,.82),vinyl)
		_box(root,Vector3(float(x),1.055,.45),Vector3(.045,.045,.82),cream)
		_box(root,Vector3(float(x),.95,.38),Vector3(.065,.045,.27),cream)
	for panel in [rear_door,opposite_door]:
		var inward := 1.0 if panel==rear_door else -1.0
		_box(panel,Vector3(inward*.052,0,-.50),Vector3(.025,.37,.92),vinyl)
		_box(panel,Vector3(inward*.07,.21,-.50),Vector3(.05,.045,.92),cream)
		_box(panel,Vector3(inward*.075,.07,-.50),Vector3(.06,.045,.28),cream)
	# Rear-view mirror, sun strip, and small taxi sign on the dashboard.
	_box(root,Vector3(0,1.53,.77),Vector3(.035,.15,.035),black)
	_box(root,Vector3(0,1.46,.72),Vector3(.30,.10,.042),black)
	_box(root,Vector3(0,1.46,.693),Vector3(.27,.077,.008),Color("#738c95"))
	_box(root,Vector3(0,1.58,.895),Vector3(1.45,.09,.03),Color("#315b78"))
	_box(root,Vector3(-.04,1.185,.76),Vector3(.20,.075,.11),Color("#dfb43e"))
	_label3(root,"TAXI",Vector3(-.04,1.185,.70),.0017,black).rotation.y = PI

# A lightweight original road and countryside, only for the airport prologue.
# Original tropical vegetation: a palm is one cached, vertex-coloured
# mesh, including the segmented trunk, ribs and individually tapered leaflets.
# No transparency, textures, wind shader, or extra dynamic shadows.
func _plant_triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,color: Color,normal: Vector3=Vector3.ZERO) -> void:
	var n := normal
	if n.length_squared()<.000001:
		n = (c-a).cross(b-a).normalized()
		if n.y<0.0: n = -n
	for v in [a,b,c]:
		st.set_color(color)
		st.set_normal(n)
		st.add_vertex(v)

func _plant_quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color,normal: Vector3=Vector3.ZERO) -> void:
	_plant_triangle(st,a,b,c,color,normal)
	_plant_triangle(st,a,c,d,color,normal)

func _plant_material() -> StandardMaterial3D:
	if outdoor_plant_material==null:
		outdoor_plant_material = StandardMaterial3D.new()
		outdoor_plant_material.vertex_color_use_as_albedo = true
		outdoor_plant_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		outdoor_plant_material.roughness = .88
	return outdoor_plant_material

func _palm_center(t: float) -> Vector3:
	return Vector3(.18*t*t,3.35*t,.08*sin(t*PI))

func _palm_frond_point(t: float,angle: float,length: float,rise: float) -> Vector3:
	var forward := Vector3(cos(angle),0,sin(angle))
	return _palm_center(1.0)+forward*(length*t)+Vector3.UP*(rise*sin(t*PI)-.68*t*t)

func _build_outdoor_palm() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A tapered trunk with subtle growth scars rather than a square post.
	for ring in range(24):
		var t0 := float(ring)/24.0
		var t1 := float(ring+1)/24.0
		var r0 := lerpf(.145,.085,t0)+.028*pow(1.0-t0,9.0)
		var r1 := lerpf(.145,.085,t1)+.028*pow(1.0-t1,9.0)
		var color := Color("#9a917a").darkened(.13 if ring%3==0 else .02+float(ring%4)*.018)
		for j in range(10):
			var a := TAU*float(j)/10.0
			var b := TAU*float(j+1)/10.0
			var d0 := Vector3(cos(a),0,sin(a))
			var d1 := Vector3(cos(b),0,sin(b))
			_plant_quad(st,_palm_center(t0)+d0*r0,_palm_center(t1)+d0*r1,_palm_center(t1)+d1*r1,_palm_center(t0)+d1*r0,color,(d0+d1).normalized())
	# Two uneven layers of arching fronds. Split leaves give the distinctive
	# feathered silhouette of a tropical palm, even against a bright sky.
	for frond in range(10):
		var angle := float(frond)*2.399963
		var length := 1.75+float(frond%4)*.13
		var rise := .42+float(frond%3)*.17
		if frond>=7:
			length *= .68
			rise += .42
		var forward := Vector3(cos(angle),0,sin(angle))
		var lateral := Vector3(-forward.z,0,forward.x)
		var color := Color("#4d7737").lightened(float(frond%3)*.07)
		for k in range(10):
			var u := float(k)/10.0
			var v := float(k+1)/10.0
			var a := _palm_frond_point(u,angle,length,rise)
			var b := _palm_frond_point(v,angle,length,rise)
			var width := lerpf(.026,.004,u)
			_plant_quad(st,a-lateral*width,a+lateral*width,b+lateral*width*.86,b-lateral*width*.86,Color("#778c3c"),Vector3.UP)
			var span := (.13+.37*sin(PI*(u*.92+.06)))*(1.0-u*.27)
			for side in [-1.0,1.0]:
				var out := lateral*float(side)
				var base := a+out*.012
				var shoulder := base+out*span*.53+forward*.10-Vector3.UP*.065
				var tip := base+out*span+forward*(.18-.07*u)-Vector3.UP*(.14+.10*u)
				var edge := shoulder+forward*.077
				var back := shoulder-forward*.067
				_plant_triangle(st,base,edge,tip,color.lightened(.035))
				_plant_triangle(st,base,tip,back,color.darkened(.12))
	return st.commit()

func _build_outdoor_groundcover() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Small grass clumps and long ornamental leaves share one mesh.
	for i in range(36):
		var angle := float(i)*2.399963
		var origin := Vector3(cos(angle)*(.08+float(i%5)*.04),0,sin(angle)*(.08+float(i%5)*.04))
		var direction := Vector3(cos(angle),0,sin(angle))
		var cross := Vector3(-direction.z,0,direction.x)
		var middle := origin+direction*.10+Vector3.UP*(.12+float(i%4)*.032)
		var tip := origin+direction*(.23+float(i%4)*.035)+Vector3.UP*(.11+float(i%3)*.035)
		var color := Color("#517543").lightened(float(i%4)*.065)
		_plant_triangle(st,origin,middle-cross*.028,tip,color)
		_plant_triangle(st,origin,tip,middle+cross*.028,color.darkened(.08))
	return st.commit()

func _place_outdoor_palm(parent: Node3D,at: Vector3,height_scale: float,angle: float) -> void:
	if outdoor_palm_mesh==null: outdoor_palm_mesh = _build_outdoor_palm()
	var palm := MeshInstance3D.new()
	palm.mesh = outdoor_palm_mesh
	palm.material_override = _plant_material()
	palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(palm)
	palm.position = at
	palm.scale = Vector3(height_scale,height_scale,height_scale)
	palm.rotation.y = angle

func _place_outdoor_grass(parent: Node3D,at: Vector3,size: float,angle: float) -> void:
	if outdoor_groundcover_mesh==null: outdoor_groundcover_mesh = _build_outdoor_groundcover()
	var grass := MeshInstance3D.new()
	grass.mesh = outdoor_groundcover_mesh
	grass.material_override = _plant_material()
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(grass)
	grass.position = at
	grass.scale = Vector3.ONE*size
	grass.rotation.y = angle

func _make_outdoor_gardens(concrete: Color) -> void:
	var garden := Node3D.new()
	garden.name = "AirportTropicalForecourt"
	add_child(garden)
	var stone := Color("#b7b5a7")
	var coping := Color("#d2cdbb")
	var soil := Color("#67543a")
	# Preserve the old perimeter collider and road width.
	_architectural_finish(_box(garden,Vector3(0,1,26),Vector3(84,2,.3),concrete,true),"plaster",Color("#d0cbbb"))
	_box(garden,Vector3(0,2.025,26),Vector3(84,.10,.38),coping)
	_box(garden,Vector3(0,.13,25.79),Vector3(84,.20,.08),Color("#a4a296"))
	for x in range(-40,41,8):
		_architectural_finish(_box(garden,Vector3(float(x),1.03,25.81),Vector3(.25,2.06,.12),stone),"concrete",stone)
	# Distant greenery breaks up the blank skyline behind the wall.
	_box(garden,Vector3(0,-.15,31.8),Vector3(84,.25,11.3),Color("#75844d"))
	for i in range(9):
		var x := -39.0+float(i)*9.3
		_place_outdoor_palm(garden,Vector3(x,0,29.1+float(i%3)*1.5),1.05+float(i%4)*.13,float(i)*.83)
	for i in range(4):
		var x: float = [-28.0,-15.0,25.0,35.0][i]
		var at := Vector3(x,.025,23.4)
		# Solid planter base, recessed soil, and a narrow stone rim.
		_architectural_finish(_box(garden,at+Vector3(0,.19,0),Vector3(2.5,.38,1.5),stone,true),"concrete",stone)
		_box(garden,at+Vector3(0,.389,0),Vector3(2.24,.025,1.24),soil)
		for side in [-1.0,1.0]:
			var k := float(side)
			_box(garden,at+Vector3(0,.414,k*.68),Vector3(2.5,.09,.14),coping)
			_box(garden,at+Vector3(k*1.18,.414,0),Vector3(.14,.09,1.24),coping)
			for j in range(3):
				_place_outdoor_grass(garden,at+Vector3(k*(.43+float(j%2)*.44),.41,-.40+float(j)*.40),.78+float(j%2)*.18,float(i+j)*1.3)
		_place_outdoor_palm(garden,at+Vector3(0,.405,0),.93+float(i%3)*.09,float(i)*1.76)
		_make_contact_shadow(garden,at+Vector3(0,.008,0),Vector2(3.4,2.3))
		_make_contact_shadow(garden,at+Vector3(0,.413,0),Vector2(1.3,1.1))
	# Low curb and sidewalk joints along the far side only: no obstructions
	# in the taxi's exit lane or the player's luggage route.
	_box(garden,Vector3(0,.085,24.88),Vector3(82,.14,.16),coping)
	_architectural_finish(_box(garden,Vector3(0,.068,25.28),Vector3(82,.09,.65),stone),"concrete",stone)
	for x in range(-39,40,3):
		_box(garden,Vector3(float(x),.117,25.28),Vector3(.012,.006,.62),Color("#8e8c80"))
	# A few street lamps on the perimeter, without real-time light/shadow cost.
	for x in [-35.0,-8.0,17.0,39.0]:
		var at := Vector3(x,.13,25.0)
		_box(garden,at+Vector3(0,.09,0),Vector3(.32,.18,.32),stone)
		var pole := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = .035
		mesh.bottom_radius = .057
		mesh.height = 4.0
		mesh.radial_segments = 10
		pole.mesh = mesh
		pole.material_override = _mat(Color("#687474"))
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		garden.add_child(pole)
		pole.position = at+Vector3(0,2.0,0)
		_box(garden,at+Vector3(0,3.97,-.35),Vector3(.07,.07,.76),Color("#687474"))
		_box(garden,at+Vector3(0,3.96,-.76),Vector3(.29,.10,.40),Color("#687474"))
		_box(garden,at+Vector3(0,3.902,-.76),Vector3(.23,.025,.31),Color("#e2e1c9"))

func _make_departure_landscape() -> void:
	var land := Node3D.new()
	land.name = "AirportDepartureRoad"
	add_child(land)
	var grass := Color("#71904d")
	_box(land,Vector3(252,-.24,18.4),Vector3(420,.45,220),grass)
	_box(land,Vector3(250,.005,18.4),Vector3(416,.025,8.2),Color("#555b58"))
	for side in [-1.0,1.0]:
		_box(land,Vector3(250,.024,18.4+float(side)*3.65),Vector3(416,.018,.10),Color("#deded0"))
	for i in range(70):
		var x := 44.0+float(i)*6.0
		_box(land,Vector3(x,.025,18.4),Vector3(2.8,.012,.11),Color("#e4d2a0"))
	for i in range(15):
		var x := 58.0+float(i)*26.0
		for side in [-1.0,1.0]:
			var z := 18.4+float(side)*(28.0+float((i*7)%5)*8.0)
			var patch := _fp_rounded(land,Vector3(x,-1.3,z),Vector3(32,3.4,26),grass.darkened(.04+float(i%3)*.035))
			patch.rotation.y = float(i)*.4
			if i%3==0:
				var pos := Vector3(x+3,0,z*.82+18.4*.18)
				_place_outdoor_palm(land,pos,.92+float(i%4)*.10,float(i)*.64+float(side))

func _make_taxi() -> void:
	taxi = Node3D.new()
	add_child(taxi)
	taxi.position = Vector3(7.5,.025,13.4)
	taxi.rotation.y = PI*.5
	_car_shell(taxi,Color("#d6ad47"),true)
	_make_contact_shadow(taxi,Vector3(0,.012,0),Vector2(2.5,5.3))
	_box(taxi,Vector3(0,1.84,-.1),Vector3(.54,.15,.30),Color("#ead16e"))
	var sign_label := _label3(taxi,"TAXI",Vector3(0,1.84,.061),.003,Color("#222222"))
	sign_label = _label3(taxi,"TAXI",Vector3(0,1.84,-.261),.003,Color("#222222"))
	sign_label.rotation.y = PI
	Lights.attach(taxi,Vector3(.70,.76,2.25),Vector3(.70,.75,-2.35),Vector3(.23,.16,.025),Vector3(.18,.13,.025))
	for i in range(3):
		var other := Node3D.new()
		add_child(other)
		other.position = Vector3([-13.0,20.0,31.0][i],.025,13.4)
		other.rotation.y = PI*.5
		_car_shell(other,[Color("#aeb8b9"),Color("#e1dacb"),Color("#66838c")][i],false)
		_make_contact_shadow(other,Vector3(0,.012,0),Vector2(2.5,5.3))
		# Parked props are outside the mission's walkable interaction area.
		_box(other,Vector3(0,.75,0),Vector3(1.75,1.5,4.5),Color("#777777"),true).hide()

func _airport_human(person: Person,asset: String,priority: bool=false) -> void:
	# The seated officer is behind the solid booth; the driver already has
	# a dedicated collision body. All other people need a gameplay capsule.
	if asset not in ["officer","driver"]: _add_airport_person_collision(person)
	var path := AIRPORT_HUMANS+asset+".glb"
	if not HumanVisual.available(path):
		if not OS.get_cmdline_user_args().has("--classic-people"): push_warning("MyCity aeropuerto: falta "+path)
		return
	var adapter := HumanVisual.new()
	adapter.name = "AirportHumanoid"
	# Capture the original body before adding luggage, shadows and props.
	if adapter.attach_airport(person,path,priority,-1):
		airport_human_count += 1
		airport_human_queue.append(adapter)
	else: adapter.free()

func _tick_airport_human_queue() -> void:
	if not airport_preparing: return
	if airport_load_started_ms>0:
		if is_instance_valid(airport_human_loading) and not airport_human_loading.initialized:
			if Time.get_ticks_msec()-airport_load_started_ms<25000: return
			push_warning("MyCity aeropuerto: tiempo de carga agotado para "+str(airport_human_loading.source_path))
			airport_human_loading.queue_free()
			airport_load_failures += 1
		elif not is_instance_valid(airport_human_loading):
			airport_load_failures += 1
		airport_human_loading = null
		airport_load_started_ms = 0
		airport_load_finished += 1
		airport_loading_layer.set_stage(70.0+30.0*float(airport_load_finished)/float(maxi(1,airport_human_count)),"Preparando personajes · %d/%d" % [airport_load_finished,airport_human_count])
		airport_next_load_ms = Time.get_ticks_msec()+80
		return
	if Time.get_ticks_msec()<airport_next_load_ms: return
	if airport_human_queue.is_empty():
		_finish_airport_loading()
		return
	# Sequential preload, nearest/essential characters first. The cover
	# remains opaque and gameplay is paused even on slow hardware.
	var best := 0
	var score := INF
	for i in range(airport_human_queue.size()):
		var adapter: Node3D = airport_human_queue[i]
		if not is_instance_valid(adapter): continue
		var actor: Node3D = adapter.get_parent()
		if not is_instance_valid(actor): continue
		var weight := camera.global_position.distance_to(actor.global_position)
		if adapter.airport_priority: weight -= 60.0
		if actor==previous: weight -= 40.0
		if weight<score:
			score = weight
			best = i
	airport_human_loading = airport_human_queue[best]
	airport_human_queue.remove_at(best)
	airport_load_started_ms = Time.get_ticks_msec()
	if is_instance_valid(airport_human_loading):
		airport_human_loading.set_render_mode(airport_human_mode)
		airport_human_loading.begin_airport_load()

func _make_people() -> void:
	for i in range(8):
		var person := Person.new()
		add_child(person)
		person.setup(330+i*17,i==0 or i==5,true)
		var asset: String = ["worker","female_01","male_02","female_17","male_16","worker","female_01","male_02"][i]
		_airport_human(person,asset)
		person.position = Vector3(-28+float(i)*7.7,.03,6.4 if i%2==0 else 8.4)
		_make_contact_shadow(person,Vector3(0,.014,0),Vector2(.82,.68))
		person.rotation.y = PI*.5
		# No floating proxy bags on exterior passengers. Activities are
		# assigned after all eight people have been created.
		person.set_bag(false)
		person.phone_idle = false
		outside_people.append(person)
		if i in [2,6]:
			walkers.append({"node":person,"origin":person.position,"side":1.0,"pause":float(i)*.45})
		else:
			waiting_people.append(person)
	# Adult male passenger smoking outdoors; separate phone user and a
	# conversation pair near the taxi rank, clear of the walking lanes.
	_assign_outside_activity(outside_people[4],"smoke",3.4)
	_assign_outside_activity(outside_people[3],"phone",1.2)
	var speaker_a := outside_people[5]
	var speaker_b := outside_people[7]
	speaker_a.position = Vector3(12.7,.03,7.0)
	speaker_b.position = Vector3(13.9,.03,7.15)
	var facing := speaker_b.position-speaker_a.position
	speaker_a.rotation.y = atan2(facing.x,facing.z)
	speaker_b.rotation.y = atan2(-facing.x,-facing.z)
	_assign_outside_activity(speaker_a,"talk",.8,speaker_b)
	_assign_outside_activity(speaker_b,"talk",4.5,speaker_a)
	# The driver stays outside the car footprint and walks along the curb side.
	driver = Person.new()
	add_child(driver)
	driver.setup(414)
	_airport_human(driver,"driver",true)
	_make_driver_personal_space()
	driver.position = taxi.to_global(Vector3(1.65,0,2.15))
	driver.rotation.y = PI
	if progress.stage>=11 and progress.stage<16:
		driver.position = taxi.to_global(Vector3(.85,0,-2.90))
	elif progress.stage==16:
		driver.position = taxi.to_global(Vector3(1.65,0,.30))
		driver_ready = true

func _terminal_person(style: int,at: Vector3,worker: bool=false,asset: String="male_02") -> Person:
	var person := Person.new()
	add_child(person)
	person.setup(style,worker,true)
	_airport_human(person,asset)
	person.position = at
	_make_contact_shadow(person,Vector3(0,.014,0),Vector2(.82,.68))
	return person

func _make_terminal_people() -> void:
	# Small groups deliberately stay off the migration lane and exit corridor.
	for i in range(2):
		var x := -10.5 if i==0 else 7.3
		var z := -26.8 if i==0 else -5.1
		var a := _terminal_person(561+i*39,Vector3(x,.03,z),false,"female_01" if i==0 else "male_16")
		var b := _terminal_person(582+i*41,Vector3(x+1.05,.03,z+.12),false,"male_02" if i==0 else "female_17")
		a.rotation.y = PI*.5
		b.rotation.y = -PI*.5
		terminal_people.append({"node":a,"role":"talk","partner":b,"offset":float(i)*3.0})
		terminal_people.append({"node":b,"role":"talk","partner":a,"offset":float(i)*3.0+2.8})
	# Workers patrol along the side wall rather than crossing the player's gate.
	var worker := _terminal_person(617,Vector3(-11.2,.03,-18.0),true,"worker")
	terminal_people.append({"node":worker,"role":"patrol","route":[Vector3(-11.2,.03,-18),Vector3(-11.2,.03,-10),Vector3(-11.2,.03,-4.6)],"index":1,"pause":1.7})
	# A passenger takes a non-player suitcase from the moving belt and carries it away.
	var collector := _terminal_person(643,Vector3(5,.03,-15.9),false,"male_16")
	collector.rotation.y = 0.0
	terminal_people.append({"node":collector,"role":"collect","state":0,"pause":2.0,"bag_slot":0,"index":0,"route":[Vector3(5,.03,-13.40),Vector3(5,.03,-16.0),Vector3(9.5,.03,-16.0)],"bag":null})
	# A separate ambient trolley, never used by the player's mission.
	var pusher := _terminal_person(672,Vector3(-8.5,.03,-14.6),false,"female_17")
	pusher.rotation.y = 0.0
	ambient_trolley = Node3D.new()
	add_child(ambient_trolley)
	var steel := Color("#a9afb1")
	_box(ambient_trolley,Vector3(0,.24,0),Vector3(.80,.06,1.04),steel)
	for x in [-.37,.37]:
		_box(ambient_trolley,Vector3(float(x),.63,.45),Vector3(.04,.78,.04),steel)
		for z in [-.43,.43]:
			_box(ambient_trolley,Vector3(float(x),.085,float(z)),Vector3(.09,.15,.14),Color("#303638"))
	_box(ambient_trolley,Vector3(0,1.02,.45),Vector3(.80,.045,.045),Color("#253c57"))
	var load := _suitcase(Color("#465e55"))
	load.reparent(ambient_trolley,false)
	load.position = Vector3(0,.28,-.08)
	terminal_people.append({"node":pusher,"role":"push","route":[Vector3(-8.5,.03,-14.6),Vector3(-8.5,.03,-6.5)],"index":1,"pause":2.3})
	_update_ambient_trolley(pusher)
	_assign_outside_activity(pusher,"trolley",0.0,ambient_trolley)

func _update_ambient_trolley(person: Person) -> void:
	var forward := person.global_transform.basis.z
	ambient_trolley.global_position = person.global_position+forward*.80
	ambient_trolley.global_position.y = .03
	ambient_trolley.rotation.y = person.rotation.y+PI
	for arm in person.arms:
		arm.rotation.x = -.73

func _ambient_player_near(person: Person) -> bool:
	if player==null: return false
	return Vector2(person.global_position.x,person.global_position.z).distance_to(Vector2(player.global_position.x,player.global_position.z))<1.0

func _tick_terminal_people(delta: float) -> void:
	for item in terminal_people:
		var person: Person = item.node
		var role: String = item.role
		if role=="talk":
			var partner: Person = item.partner
			var diff := partner.global_position-person.global_position
			person.rotation.y = lerp_angle(person.rotation.y,atan2(diff.x,diff.z),minf(1.0,delta*3.0))
			_idle_person(person,delta,float(item.offset))
			var rhythm := sin((ambient_clock+float(item.offset))*1.1)
			if rhythm>.1:
				person.arms[1].rotation.x = lerpf(person.arms[1].rotation.x,-.35-rhythm*.32,minf(1.0,delta*5.0))
			continue
		if role=="collect":
			_tick_bag_collector(item,delta)
			continue
		var route: Array = item.route
		if float(item.pause)>0.0 or _ambient_player_near(person):
			item.pause = maxf(0.0,float(item.pause)-delta)
			_idle_person(person,delta,float(person.style_id)*.31)
		else:
			var goal: Vector3 = route[int(item.index)]
			if person.walk_to(goal,delta,.82 if role=="push" else 1.05):
				item.index = (int(item.index)+1)%route.size()
				item.pause = 2.0+float(posmod(person.style_id,3))*.6
		if role=="push": _update_ambient_trolley(person)

func _tick_bag_collector(item: Dictionary,delta: float) -> void:
	var person: Person = item.node
	var state: int = item.state
	var slot: int = item.bag_slot
	var bag: Node3D = other_bags[slot]
	var route: Array = item.route
	if state==0:
		item.pause = maxf(0.0,float(item.pause)-delta)
		_idle_person(person,delta,2.0)
		if float(item.pause)<=0.0: item.state = 1
	elif state==1:
		if _ambient_player_near(person):
			_idle_person(person,delta,2.0)
			return
		if person.walk_to(route[0],delta,1.05):
			person.rotation.y = 0.0
			item.state = 2
	elif state==2:
		_idle_person(person,delta,2.0)
		if not bag.visible: return
		var at := bag.global_position
		if absf(at.x-(person.global_position.x+.20))>.35 or absf(at.z+12.5)>.2: return
		if _ambient_player_near(person): return
		# Reach only for the assigned ambient bag, never the player's luggage.
		ambient_bag_slots[slot] = true
		person.arms[1].rotation.x = -1.0
		bag.reparent(person.arms[1],true)
		var pickup := create_tween()
		pickup.set_parallel(true)
		pickup.tween_property(bag,"position",Vector3(0,-.98,.02),.42)
		pickup.tween_property(bag,"rotation",Vector3.ZERO,.42)
		item.state = 6
		item.pause = .45
		item.index = 1
	elif state==6:
		item.pause = float(item.pause)-delta
		person.arms[1].rotation.x = lerpf(person.arms[1].rotation.x,-.08,minf(1.0,delta*4.0))
		if float(item.pause)<=0.0: item.state = 3
	elif state==3:
		if _ambient_player_near(person):
			_idle_person(person,delta,2.0)
		else:
			if person.walk_to(route[int(item.index)],delta,1.0):
				item.index = int(item.index)+1
				if int(item.index)>=route.size():
					item.state = 4
					item.pause = 8.0
		person.arms[1].rotation.x = -.08
	elif state==4:
		_idle_person(person,delta,2.0)
		person.arms[1].rotation.x = -.08
		item.pause = maxf(0.0,float(item.pause)-delta)
		# Recycle the ambient prop only when the player is away from this area.
		if float(item.pause)<=0.0 and player.global_position.distance_to(person.global_position)>8.0:
			bag.reparent(self,false)
			ambient_bag_slots.erase(slot)
			item.state = 5
	elif state==5:
		if _ambient_player_near(person):
			_idle_person(person,delta,2.0)
			return
		if person.walk_to(Vector3(5,.03,-15.9),delta,1.0):
			item.state = 0
			item.pause = 4.0

func _assign_outside_activity(person: Person,role: String,offset: float,partner: Node3D=null) -> void:
	var adapter := person.get_node_or_null("AirportHumanoid")
	if is_instance_valid(adapter): adapter.set_ambient_activity(role,offset,partner)

func _idle_person(person: Person,delta: float,offset: float) -> void:
	person.animate(delta,false)
	var t := ambient_clock+offset
	person.rotation.z = lerpf(person.rotation.z,sin(t*.83)*.021,minf(delta*3.0,1.0))
	for i in range(person.arms.size()):
		var arm: Node3D = person.arms[i]
		arm.rotation.x = lerpf(arm.rotation.x,sin(t*.72+float(i)*1.7)*.065,minf(delta*3.0,1.0))
		arm.rotation.z = sin(t*.57+float(i)*2.0)*.025
	for i in range(person.knees.size()):
		person.knees[i].rotation.x = maxf(0.0,sin(t*.83+float(i)*PI)*.045)

func _tick_ambient_people(delta: float) -> void:
	airport_flight_clock += delta
	if airport_flight_clock>=18.0 and is_instance_valid(airport_flight_board):
		airport_flight_clock = 0.0
		airport_flight_page = (airport_flight_page+1)%3
		var pages: Array[String] = ["LLEGADAS / ARRIVALS\nMIAMI       ATERRIZADO\nMADRID      ATERRIZADO\nPANAMÁ      EN HORARIO","LLEGADAS / ARRIVALS\nMIAMI       EQUIPAJE 2\nMADRID      EQUIPAJE 1\nPANAMÁ      EN APROX.","LLEGADAS / ARRIVALS\nPANAMÁ      ATERRIZADO\nCANCÚN      EN HORARIO\nBOGOTÁ      EN HORARIO"]
		airport_flight_board.text = pages[airport_flight_page]
	ambient_clock = fposmod(ambient_clock+delta,600.0)
	_tick_terminal_people(delta)
	for person in waiting_people:
		_idle_person(person,delta,float(person.style_id)*.31)
	for item in walkers:
		var person: Person = item.node
		var origin: Vector3 = item.origin
		if float(item.pause)>0.0 or _ambient_player_near(person):
			item.pause = maxf(0.0,float(item.pause)-delta)
			_idle_person(person,delta,float(person.style_id)*.31)
			continue
		var goal := origin+Vector3(float(item.side)*2.2,0,0)
		person.rotation.z = lerpf(person.rotation.z,0.0,minf(delta*5.0,1.0))
		for arm in person.arms: arm.rotation.z = lerpf(arm.rotation.z,0.0,minf(delta*5.0,1.0))
		if person.walk_to(goal,delta,1.05):
			item.side = -float(item.side)
			item.pause = 2.2+float(posmod(person.style_id,4))*.7

func _add_airport_person_collision(person: Person) -> void:
	var body := AnimatableBody3D.new()
	body.name = "AirportPersonalSpace"
	body.sync_to_physics = false
	body.collision_layer = AIRPORT_PERSON_LAYER
	body.collision_mask = 0
	person.add_child(body)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .28
	capsule.height = 1.76
	shape.shape = capsule
	shape.position.y = .88
	body.add_child(shape)
	airport_person_colliders.append(body)

func _sync_airport_person_collisions() -> void:
	for body in airport_person_colliders:
		if is_instance_valid(body):
			body.collision_layer = AIRPORT_PERSON_LAYER if body.is_visible_in_tree() else 0

func _make_driver_personal_space() -> void:
	if not is_instance_valid(driver) or is_instance_valid(driver_personal_space): return
	# Gameplay collision belongs to the actor, never the imported visual rig.
	driver_personal_space = StaticBody3D.new()
	driver_personal_space.name = "DriverPersonalSpace"
	driver_personal_space.collision_layer = 1
	driver_personal_space.collision_mask = 0
	driver.add_child(driver_personal_space)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .28
	capsule.height = 1.80
	collision.shape = capsule
	collision.position.y = .90
	driver_personal_space.add_child(collision)

func _disable_driver_personal_space() -> void:
	# The driver is reparented inside the taxi when seated; his outdoor body
	# must not collide with either the car or the passenger there.
	if is_instance_valid(driver_personal_space): driver_personal_space.collision_layer = 0

func _driver_walk_route(points: Array[Vector3],index: int,delta: float,speed: float=1.55) -> int:
	if index>=points.size(): return index
	var at := taxi.to_global(points[index])
	driver_blocked_notice = maxf(0.0,driver_blocked_notice-delta)
	if is_instance_valid(player) and absf(player.global_position.y-driver.global_position.y)<2.0:
		var from := driver.global_position
		var next := at if from.distance_to(at)<.12 else from.move_toward(at,speed*delta)
		var start := Vector2(from.x,from.z)
		var finish := Vector2(next.x,next.z)
		var person := Vector2(player.global_position.x,player.global_position.z)
		var closest := Geometry2D.get_closest_point_to_segment(person,start,finish)
		# Permit an already-overlapping old checkpoint to separate, but never
		# walk through the player to reach a trunk/door waypoint.
		var separating := start.distance_to(person)<.63 and finish.distance_to(person)>start.distance_to(person)
		if closest.distance_to(person)<.63 and not separating:
			driver.animate(delta,false)
			driver_blocked_time += delta
			if driver_blocked_time>=.65 and driver_blocked_notice<=0.0:
				if is_instance_valid(message): _notice("Deja espacio al chofer para que pueda pasar.")
				driver_blocked_notice = 3.0
			return index
	driver_blocked_time = 0.0
	driver.rotation.z = lerpf(driver.rotation.z,0.0,minf(delta*5.0,1.0))
	if driver.walk_to(at,delta,speed): return index+1
	return index

func _make_player() -> void:
	player = CharacterBody3D.new()
	player.collision_mask |= AIRPORT_PERSON_LAYER | AIRPORT_CART_LAYER
	add_child(player)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .29
	capsule.height = 1.74
	collision.shape = capsule
	player.add_child(collision)
	player.position = progress.checkpoint
	# Recover old checkpoints saved inside the previously non-solid lip.
	if progress.stage in [1,2] and absf(player.position.x+2.7)<1.40 and player.position.z>-24.05 and player.position.z<-21.20:
		player.position.z = -24.07
	camera = Camera3D.new()
	player.add_child(camera)
	camera.position = Vector3(0,.67,0)
	camera.current = true
	camera.fov = 75.0
	player.rotation.y = yaw
	camera.rotation.x = pitch
	_make_airport_protagonist()

func _make_airport_protagonist() -> void:
	if not FileAccess.file_exists(MixamoVisual.NEW_MODEL_PATH): return
	hero_mount = Node3D.new()
	hero_mount.name = "AirportProtagonist"
	player.add_child(hero_mount)
	# The Mixamo adapter faces +Z; airport movement faces local -Z.
	hero_mount.rotation.y = PI
	var candidate := MixamoVisual.new()
	if not candidate.attach(hero_mount,MixamoVisual.NEW_MODEL_PATH):
		candidate.free()
		hero_mount.queue_free()
		return
	hero_visual = candidate
	hero_visual.model.position.y = -.87
	for item in hero_visual.model.find_children("*","Skeleton3D",true,false):
		hero_skeleton = item as Skeleton3D
		for i in range(hero_skeleton.get_bone_count()):
			var bone_name := String(hero_skeleton.get_bone_name(i)).to_lower().replace("_","")
			if bone_name.ends_with("righthand"): hero_hand = i
			elif bone_name.ends_with("rightforearm"): hero_forearm = i
			elif bone_name.ends_with("rightarm"): hero_upper_arm = i
			elif bone_name.ends_with("righthandmiddle1"): hero_middle = i
			elif bone_name.ends_with("lefthand"): hero_left_hand = i
			elif bone_name.ends_with("leftforearm"): hero_left_forearm = i
			elif bone_name.ends_with("leftarm"): hero_left_arm = i
			elif bone_name.ends_with("lefthandmiddle1"): hero_left_middle = i
			for side: String in ["right","left"]:
				for finger: String in ["index","middle","ring","pinky","thumb"]:
					for segment in range(1,5):
						var suffix: String = side+"hand"+finger+str(segment)
						if bone_name.ends_with(suffix): hero_finger_ids[suffix] = i
		if hero_hand>=0: break
	# Sample the animated base before applying the arm reach, every frame.
	hero_visual.animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	third_pivot = Node3D.new()
	player.add_child(third_pivot)
	third_pivot.position = Vector3(0,.44,0)
	third_arm = SpringArm3D.new()
	third_arm.spring_length = 2.9
	third_arm.margin = .16
	third_arm.collision_mask = player.collision_mask & ~(AIRPORT_PERSON_LAYER | AIRPORT_CART_LAYER)
	third_pivot.add_child(third_arm)
	third_arm.add_excluded_object(player.get_rid())
	third_camera = Camera3D.new()
	third_camera.fov = 68.0
	third_camera.near = .06
	third_arm.add_child(third_camera)
	hero_mount.hide()

func _update_airport_orbit() -> void:
	if not is_instance_valid(third_pivot): return
	# Camera yaw is world-relative; compensate for the moving body's yaw.
	third_pivot.rotation = Vector3(clampf(pitch,-.72,.32),angle_difference(player.rotation.y,yaw),0.0)

func _set_airport_view(enable: bool) -> void:
	third_person = enable and is_instance_valid(hero_visual) and progress.stage!=Progress.COMPLETE
	if is_instance_valid(hero_mount): hero_mount.visible = third_person
	if is_instance_valid(fp_rig): fp_rig.visible = not third_person and progress.stage!=Progress.COMPLETE
	if third_person:
		_update_airport_orbit()
		third_camera.make_current()
	else:
		if progress.stage!=Progress.COMPLETE:
			# Restore the original first-person controls and interaction rig.
			yaw = player.rotation.y
			camera.rotation.x = pitch
		camera.make_current()

func _airport_hero_props() -> void:
	if fp_prop_tween!=null and fp_prop_tween.is_running(): return
	if not third_person or not is_instance_valid(hero_skeleton) or hero_hand<0: return
	# Use the actual solved palm, not the requested IK target. This also
	# removes visible separation when the arm reaches its anatomical limit.
	hero_skeleton.force_update_all_bone_transforms()
	var wrist := _hero_joint(hero_hand)
	var knuckle := _hero_joint(hero_middle) if hero_middle>=0 else wrist+Vector3.DOWN*.055
	var palm := wrist.lerp(knuckle,.86)
	var grip_world := player.to_global(palm)
	for bag in bags:
		if bag.get_parent()!=camera: continue
		var pose := _bag_carry_pose()
		pose.origin = grip_world-pose.basis*BAG_HANDLE
		bag.global_transform = pose
	if passport.visible and passport.get_parent()==camera and not passport_putting_away:
		var pose := _passport_hand_pose()
		pose.origin = grip_world-pose.basis*PASSPORT_GRIP
		# Do not drive the book into the solid counter.
		if pose.origin.z<-23.745-PASSPORT_CLEARANCE or absf(pose.origin.x+2.7)>1.24:
			passport.global_transform = pose
		else:
			passport.global_transform = _passport_clear_counter(pose)

func _hero_joint(index: int) -> Vector3:
	return player.to_local(hero_skeleton.to_global(hero_skeleton.get_bone_global_pose(index).origin))

func _hero_aim_joint(index: int,child: int,direction: Vector3,weight: float = 1.0) -> void:
	var current_dir := _hero_joint(child)-_hero_joint(index)
	if current_dir.length_squared()<.000001 or direction.length_squared()<.000001: return
	var basis := (player.global_basis.inverse()*hero_skeleton.global_basis*hero_skeleton.get_bone_global_pose(index).basis).orthonormalized()
	var from := (basis.inverse()*current_dir.normalized()).normalized()
	var target := (basis.inverse()*direction.normalized()).normalized()
	var correction := Quaternion.IDENTITY.slerp(Quaternion(from,target),weight)
	hero_skeleton.set_bone_pose_rotation(index,(hero_skeleton.get_bone_pose_rotation(index)*correction).normalized())
	hero_skeleton.force_update_all_bone_transforms()

func _hero_grip_arm(upper: int,fore: int,hand: int,middle: int,grip: Vector3,palm_direction: Vector3,side: float,weight: float) -> void:
	if upper<0 or fore<0 or hand<0 or weight<=.001: return
	hero_skeleton.force_update_all_bone_transforms()
	var shoulder := _hero_joint(upper)
	var upper_length := shoulder.distance_to(_hero_joint(fore))
	var fore_length := _hero_joint(fore).distance_to(_hero_joint(hand))
	if minf(upper_length,fore_length)<.001: return
	var palm := palm_direction.normalized()
	if palm.length_squared()<.001: palm = Vector3.DOWN
	# Measure the actual wrist-to-knuckle distance on this rig instead of
	# assuming an arbitrary palm size. The bar sits inside the palm.
	var palm_length := .055
	if middle>=0: palm_length = clampf(_hero_joint(hand).distance_to(_hero_joint(middle))*.86,.025,.10)
	var desired := grip-palm*palm_length
	var offset := desired-shoulder
	if offset.length_squared()<.000001: return
	var ray := offset.normalized()
	var reach := clampf(offset.length(),absf(upper_length-fore_length)+.001,upper_length+fore_length-.002)
	var wrist := shoulder+ray*reach
	var along := (upper_length*upper_length+reach*reach-fore_length*fore_length)/(2.0*reach)
	var bend := sqrt(maxf(0.0,upper_length*upper_length-along*along))
	var pole := Vector3(side*.65,-1.0,.20)
	var perpendicular := (pole-ray*pole.dot(ray)).normalized()
	if perpendicular.length_squared()<.001: perpendicular = ray.cross(Vector3.FORWARD).normalized()
	var elbow := shoulder+ray*along+perpendicular*bend
	_hero_aim_joint(upper,fore,elbow-shoulder,weight)
	_hero_aim_joint(fore,hand,wrist-_hero_joint(fore),weight)
	if middle>=0: _hero_aim_joint(hand,middle,palm,weight)

func _hero_align_grip(side: String,hand: int,palm_direction: Vector3,bar_direction: Vector3,weight: float) -> void:
	if hand<0: return
	var index: int = int(hero_finger_ids.get(side+"handindex1",-1))
	var pinky: int = int(hero_finger_ids.get(side+"handpinky1",-1))
	if index<0 or pinky<0: return
	var axis := palm_direction.normalized()
	var across := _hero_joint(pinky)-_hero_joint(index)
	across = (across-axis*across.dot(axis)).normalized()
	var target := (bar_direction-axis*bar_direction.dot(axis)).normalized()
	if across.length_squared()<.001 or target.length_squared()<.001: return
	if across.dot(target)<0.0: target = -target
	var twist := atan2(axis.dot(across.cross(target)),across.dot(target))
	var basis := (player.global_basis.inverse()*hero_skeleton.global_basis*hero_skeleton.get_bone_global_pose(hand).basis).orthonormalized()
	var local_axis := (basis.inverse()*axis).normalized()
	hero_skeleton.set_bone_pose_rotation(hand,(hero_skeleton.get_bone_pose_rotation(hand)*Quaternion(local_axis,twist*weight)).normalized())
	hero_skeleton.force_update_all_bone_transforms()

func _hero_close_fingers(side: String,palm_direction: Vector3,curl_direction: Vector3,weight: float) -> void:
	# Curl individual phalanges around the grip without scaling bones.
	var down := curl_direction.normalized()
	var forward := palm_direction.normalized()
	for finger: String in ["index","middle","ring","pinky"]:
		for segment in range(1,4):
			var bone: int = int(hero_finger_ids.get(side+"hand"+finger+str(segment),-1))
			var child: int = int(hero_finger_ids.get(side+"hand"+finger+str(segment+1),-1))
			if child<0 and bone>=0:
				var children := hero_skeleton.get_bone_children(bone)
				if not children.is_empty(): child = children[0]
			if bone<0 or child<0: continue
			var desired := forward*.75+down*.66
			if segment==2: desired = down
			elif segment==3: desired = down*.48-forward*.87
			_hero_aim_joint(bone,child,desired,weight)
	# Bring the thumb toward the opposite side of the bar, not straight out.
	var thumb: int = int(hero_finger_ids.get(side+"handthumb1",-1))
	var thumb_next: int = int(hero_finger_ids.get(side+"handthumb2",-1))
	if thumb>=0 and thumb_next>=0:
		_hero_aim_joint(thumb,thumb_next,(forward*.65-down*.60).normalized(),weight*.65)

func _hero_passport_arm(delta: float) -> void:
	if not is_instance_valid(hero_skeleton): return
	var right_grip := Vector3.ZERO
	var left_grip := Vector3.ZERO
	var right_palm := Vector3.DOWN
	var left_palm := Vector3.FORWARD
	var right_active := false
	var left_active := false
	var close_right := false
	var close_left := false
	var right_curl := Vector3.BACK
	var right_bar := Vector3.RIGHT
	if progress.cart_attached:
		right_grip = player.to_local(cart.to_global(Vector3(.25,CART_HANDLE_Y+.014,CART_HANDLE_Z)))
		left_grip = player.to_local(cart.to_global(Vector3(-.25,CART_HANDLE_Y+.014,CART_HANDLE_Z)))
		right_palm = Vector3(0,-.10,-1).normalized()
		left_palm = right_palm
		right_curl = Vector3.DOWN
		right_active = true
		left_active = true
		close_right = true
		close_left = true
	elif passport.visible and (passport.get_parent()==camera or fp_action_prop==passport):
		right_grip = player.to_local(passport.to_global(PASSPORT_GRIP))
		if hero_upper_arm>=0: right_palm = (right_grip-_hero_joint(hero_upper_arm)).normalized()
		right_active = true
	else:
		var carried: Node3D
		if is_instance_valid(fp_action_prop) and fp_action_prop!=passport:
			carried = fp_action_prop
		else:
			for bag in bags:
				if bag.get_parent()==camera:
					carried = bag
					break
		if is_instance_valid(carried):
			right_grip = player.to_local(carried.to_global(BAG_HANDLE))
			right_bar = (player.global_basis.inverse()*carried.global_basis.x).normalized()
			right_palm = Vector3.DOWN
			right_curl = Vector3.BACK
			right_active = true
			close_right = not bag_reach_only
	passport_arm_weight = move_toward(passport_arm_weight,1.0 if right_active else 0.0,delta*10.0)
	left_grip_weight = move_toward(left_grip_weight,1.0 if left_active else 0.0,delta*10.0)
	if right_active:
		_hero_grip_arm(hero_upper_arm,hero_forearm,hero_hand,hero_middle,right_grip,right_palm,1.0,passport_arm_weight)
		if close_right:
			_hero_align_grip("right",hero_hand,right_palm,right_bar,passport_arm_weight)
			_hero_close_fingers("right",right_palm,right_curl,passport_arm_weight)
	if left_active:
		_hero_grip_arm(hero_left_arm,hero_left_forearm,hero_left_hand,hero_left_middle,left_grip,left_palm,-1.0,left_grip_weight)
		if close_left:
			_hero_align_grip("left",hero_left_hand,left_palm,Vector3.RIGHT,left_grip_weight)
			_hero_close_fingers("left",left_palm,Vector3.DOWN,left_grip_weight)

func _tick_airport_hero(delta: float,actual_distance: float) -> void:
	if not is_instance_valid(hero_visual): return
	var speed := actual_distance/maxf(delta,.0001)
	hero_visual.tick(delta,speed,player.is_on_floor())
	hero_visual.animator.advance(delta)
	_hero_passport_arm(delta)
	if third_person:
		_update_airport_orbit()
		# When the camera retracts into the body, keep it out of the face.
		hero_mount.visible = third_arm.get_hit_length()>.48
		_airport_hero_props()

func _rounded_luggage_mesh() -> ArrayMesh:
	# Rounded rectangle extruded through depth; all seven bags share one mesh.
	var points: Array[Vector2] = []
	var radius := .048
	for i in range(4):
		var corner := Vector2(.152,.162)
		if i==1: corner.x = -corner.x
		elif i==2: corner = -corner
		elif i==3: corner.y = -corner.y
		for j in range(5):
			var angle := (float(i)+float(j)/4.0)*PI*.5
			points.append(corner+Vector2(cos(angle),sin(angle))*radius)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(points.size()):
		var a := points[i]
		var b := points[(i+1)%points.size()]
		for z in [-.115,.115]:
			var depth := float(z)
			var vertices: Array[Vector3] = [Vector3(0,0,depth),Vector3(b.x,b.y,depth),Vector3(a.x,a.y,depth)]
			if depth<0.0:
				vertices.reverse()
			for v in vertices:
				surface.set_normal(Vector3(0,0,signf(depth)))
				surface.add_vertex(v)
		var edge := b-a
		var normal := Vector3(edge.y,-edge.x,0).normalized()
		var sides: Array[Vector3] = [Vector3(a.x,a.y,-.115),Vector3(b.x,b.y,.115),Vector3(b.x,b.y,-.115),Vector3(a.x,a.y,-.115),Vector3(a.x,a.y,.115),Vector3(b.x,b.y,.115)]
		for v in sides:
			surface.set_normal(normal)
			surface.add_vertex(v)
	return surface.commit()

func _suitcase(color: Color) -> Node3D:
	var bag := Node3D.new()
	add_child(bag)
	if luggage_mesh==null: luggage_mesh = _rounded_luggage_mesh()
	var shell := MeshInstance3D.new()
	shell.mesh = luggage_mesh
	shell.material_override = _mat(color)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bag.add_child(shell)
	shell.position.y = .255
	# Zipper seam, molded ribs, wheel housings, grip and retracted telescopic handle.
	var dark := Color("#303638")
	for x in [-.14,.14]:
		_box(bag,Vector3(float(x),.26,.118),Vector3(.014,.30,.009),color.darkened(.18))
		_box(bag,Vector3(float(x),.055,0),Vector3(.08,.075,.10),dark)
		var wheel := MeshInstance3D.new()
		var tire := CylinderMesh.new()
		tire.top_radius = .034
		tire.bottom_radius = .034
		tire.height = .032
		tire.radial_segments = 10
		tire.rings = 0
		wheel.mesh = tire
		wheel.material_override = _mat(dark)
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bag.add_child(wheel)
		wheel.position = Vector3(float(x),.035,.015)
		wheel.rotation.z = PI*.5
	for x in [-.073,.073]:
		_box(bag,Vector3(float(x),.476,0),Vector3(.028,.048,.045),dark)
		_box(bag,Vector3(float(x),.29,-.119),Vector3(.018,.29,.010),Color("#a3a9ab"))
	_box(bag,Vector3(0,.503,0),Vector3(.17,.025,.047),dark)
	_box(bag,Vector3(0,.254,.120),Vector3(.36,.012,.010),color.darkened(.42))
	_box(bag,Vector3(.13,.27,.13),Vector3(.025,.036,.009),Color("#c2c3bd"))
	return bag

func _make_arrivals_props() -> void:
	officer = Person.new()
	add_child(officer)
	officer.setup(331)
	_airport_human(officer,"officer",true)
	officer.position = Vector3(-2.7,-.33,-22.87)
	officer.rotation.y = PI
	officer.scale = Vector3(.94,.94,.94)
	for leg in officer.limbs: leg.rotation.x = -PI*.5
	for knee in officer.knees: knee.rotation.x = PI*.5
	for arm in officer.arms: arm.rotation.x = -1.05
	# The hand mesh is centred at local (0,-.49,0) in StreetPerson's arm.
	# Place the grip at the palm, so the document follows every arm movement.
	officer_grip = Node3D.new()
	officer.arms[1].add_child(officer_grip)
	officer_grip.position = Vector3(0,-.51,.045)
	officer_grip.rotation.x = 1.85
	previous = Person.new()
	add_child(previous)
	previous.setup(343)
	_airport_human(previous,"male_02")
	previous.position = DESK+Vector3(0,.03,.0)
	# Passport is a real prop that changes parent between hand and officer.
	passport = Node3D.new()
	add_child(passport)
	_box(passport,Vector3.ZERO,Vector3(.105,.012,.15),Color("#213d66"))
	_box(passport,Vector3(0,.008,0),Vector3(.094,.008,.135),Color("#d9d1b7"))
	_box(passport,Vector3(0,.015,0),Vector3(.105,.008,.15),Color("#213d66"))
	# Fit the gold lettering within the 10.5 cm wide passport cover.
	var cover_title := _label3(passport,"PASAPORTE",Vector3(0,.0205,-.037),.00040,Color("#d4bd70"))
	cover_title.font_size = 24
	cover_title.rotation.x = -PI*.5
	cover_title.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	cover_title.fixed_size = false
	cart = Node3D.new()
	add_child(cart)
	cart.position = progress.cart_position
	cart.rotation.y = progress.cart_angle
	var steel := Color("#a9afb1")
	# Wide luggage platform, thin rails, actual round caster wheels.
	_box(cart,Vector3(0,.24,0),Vector3(.92,.055,1.12),steel)
	for x in [-.43,.43]:
		_box(cart,Vector3(float(x),.645,.49),Vector3(.035,.81,.035),steel)
		_box(cart,Vector3(float(x),.31,0),Vector3(.035,.095,1.10),steel)
		for z in [-.45,.45]:
			var wheel := MeshInstance3D.new()
			var tire := CylinderMesh.new()
			tire.top_radius = .085
			tire.bottom_radius = .085
			tire.height = .06
			tire.radial_segments = 12
			tire.rings = 0
			wheel.mesh = tire
			wheel.material_override = _mat(Color("#343a3c"))
			wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cart.add_child(wheel)
			wheel.position = Vector3(float(x),.09,float(z))
			wheel.rotation.z = PI*.5
			_box(cart,Vector3(float(x),.18,float(z)),Vector3(.05,.10,.05),steel)
	_box(cart,Vector3(0,CART_HANDLE_Y,CART_HANDLE_Z),Vector3(.91,.045,.045),Color("#253c57"))
	_make_parked_cart_collision()
	_box(cart,Vector3(0,.34,-.52),Vector3(.87,.035,.035),steel)
	_box(cart,Vector3(0,.66,.49),Vector3(.85,.03,.035),steel)
	_terminal_sign("CARROS DE EQUIPAJE",Vector3(-5,3.25,-17),Vector2(3.8,.55),.0055,true)
	for x in [-6.55,-3.45]:
		_box(self,Vector3(float(x),3.76,-17),Vector3(.035,.48,.035),Color("#a9afb1"))

func _make_bags() -> void:
	for i in range(2):
		var bag := _suitcase(Color("#506a8b") if i==0 else Color("#76584a"))
		bags.append(bag)
		var arrow := _label3(bag,"▼",Vector3(0,.85,0),.010,Color("#ffd976"))
		arrow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bag_arrows.append(arrow)
	for i in range(5):
		other_bags.append(_suitcase([Color("#a73b39"),Color("#c6a247"),Color("#506f59"),Color("#4e5052"),Color("#8b7770")][i]))
	marker = Node3D.new()
	add_child(marker)
	marker_arrow = _label3(marker,"▼",Vector3(0,1.7,0),.010,Color("#ffd976"))
	marker_arrow.billboard = BaseMaterial3D.BILLBOARD_ENABLED

func _belt_pose(distance: float) -> Vector3:
	var d := fposmod(distance,BELT_LOOP)
	var length := BELT_HIDDEN-BELT_LEFT
	var arc := PI*BELT_RADIUS
	if d<length:
		return Vector3(BELT_HIDDEN-d,.72,-11-BELT_RADIUS)
	d -= length
	if d<arc:
		var a := -PI*.5-d/BELT_RADIUS
		return Vector3(BELT_LEFT+cos(a)*BELT_RADIUS,.72,-11+sin(a)*BELT_RADIUS)
	d -= arc
	if d<length:
		return Vector3(BELT_LEFT+d,.72,-11+BELT_RADIUS)
	d -= length
	var a := PI*.5-d/BELT_RADIUS
	return Vector3(BELT_HIDDEN+cos(a)*BELT_RADIUS,.72,-11+sin(a)*BELT_RADIUS)

func _belt_distance(slot: int) -> float:
	return belt_time+7.8+float(slot)*BELT_LOOP/7.0

func _belt_point(slot: int) -> Vector3:
	return _belt_pose(_belt_distance(slot))

func _move_belt_bag(bag: Node3D,slot: int) -> void:
	var distance := _belt_distance(slot)
	var p := _belt_pose(distance)
	var tangent := _belt_pose(distance+.04)-p
	bag.position = p
	bag.rotation.y = atan2(tangent.x,tangent.z)
	bag.visible = p.x<BELT_WALL-.12

func _update_belt(delta: float) -> void:
	belt_time = fposmod(belt_time+delta*.85,BELT_LOOP)
	for i in range(baggage_slats.size()):
		var distance := belt_time+float(i)*BELT_LOOP/float(baggage_slats.size())
		var p := _belt_pose(distance)
		var tangent := _belt_pose(distance+.04)-p
		var slat := baggage_slats[i]
		slat.position = Vector3(p.x,.736,p.z)
		slat.rotation.y = atan2(tangent.x,tangent.z)
		slat.visible = p.x<BELT_WALL-.13
	for i in range(other_bags.size()):
		if not ambient_bag_slots.has(i): _move_belt_bag(other_bags[i],i+2)
	for i in range(bags.size()):
		if Progress.bag_location(progress.stage,i,progress.first_bag)=="belt":
			_move_belt_bag(bags[i],i)

# Generate small PCM samples once per scene; no external assets are needed.
func _airport_sample(kind: String,duration: float,looped: bool=false) -> AudioStreamWAV:
	var count := roundi(duration*AIRPORT_SAMPLE_RATE)
	# Generate an overlap for seamless loops, instead of dipping to silence at each repeat.
	var overlap := roundi(.12*AIRPORT_SAMPLE_RATE) if looped else 0
	var data := PackedByteArray()
	data.resize((count+overlap)*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1979+kind.hash()
	var low := 0.0
	var mid := 0.0
	for i in range(count+overlap):
		var t := float(i)/float(AIRPORT_SAMPLE_RATE)
		var white := rng.randf_range(-1.0,1.0)
		low = lerpf(low,white,.035)
		mid = lerpf(mid,white,.23)
		var value := 0.0
		match kind:
			"hall":
				value = low*.45+mid*.12
			"outside":
				value = low*.55+mid*.10
			"belt":
				# Steady mechanical hum: no repetitive impacts or rhythmic clicks.
				value = low*.24+mid*.10+sin(TAU*74.0*t)*.025
			"engine":
				value = sin(TAU*48.0*t)*.035+sin(TAU*96.0*t)*.012+low*.24
			"wheels":
				value = mid*.15+white*.025+low*.15
			"step_a","step_b":
				# A quiet shoe scuff rather than a bass-heavy thump.
				var decay := 24.0 if kind=="step_a" else 29.0
				value = (low*.22+mid*.35)*exp(-t*decay)
			"bag":
				value = (low*.75+mid*.22+sin(TAU*83.0*t)*.20)*exp(-t*13.0)
			"latch":
				value = (mid*.70+sin(TAU*190.0*t)*.22)*exp(-t*24.0)
			"door_shut":
				value = (low*.72+mid*.27+sin(TAU*58.0*t)*.16)*exp(-t*21.0)
			"chime":
				var hz := 660.0 if t<.20 else 880.0
				var local_t := fposmod(t,.20)
				value = sin(TAU*hz*local_t)*.28*sin(PI*clampf(local_t/.20,0.0,1.0))
		var envelope := 1.0 if looped else minf(1.0,minf(t/.008,(duration-t)/.025))
		data.encode_s16(i*2,roundi(clampf(value*envelope,-1.0,1.0)*32767.0))
	if looped:
		for i in range(overlap):
			var blend := smoothstep(0.0,1.0,float(i)/float(overlap))
			var tail := float(data.decode_s16((count+i)*2))
			var head := float(data.decode_s16(i*2))
			data.encode_s16(i*2,roundi(lerpf(tail,head,blend)))
		data.resize(count*2)
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = AIRPORT_SAMPLE_RATE
	sample.stereo = false
	sample.data = data
	if looped:
		sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sample.loop_begin = 0
		sample.loop_end = count
	return sample

func _airport_loop(key: String,duration: float,at: Vector3,spatial: bool=false) -> void:
	var stream: AudioStream = _ambient_recording(key,true)
	if stream==null: stream = _airport_sample(key,duration,true)
	if spatial:
		var sound := AudioStreamPlayer3D.new()
		add_child(sound)
		sound.position = at
		sound.stream = stream
		sound.unit_size = 3.0
		sound.max_distance = 22.0
		sound.volume_db = -65.0
		airport_audio[key] = sound
		sound.play()
	else:
		var sound := AudioStreamPlayer.new()
		add_child(sound)
		sound.stream = stream
		sound.volume_db = -65.0
		airport_audio[key] = sound
		sound.play()

# Real recordings can be installed locally as MP3s without changing the scene.
# Keep synthetic fallbacks so the airport remains playable offline.
func _ambient_recording(key: String,looped: bool=false) -> AudioStreamMP3:
	var path := "res://audio/airport_ambience/"+key+".mp3"
	if not FileAccess.file_exists(path): return null
	var stream := AudioStreamMP3.load_from_file(path)
	if stream!=null: stream.loop = looped
	return stream

func _make_airport_audio() -> void:
	_airport_loop("hall",4.0,Vector3.ZERO)
	_airport_loop("outside",4.0,Vector3.ZERO)
	_airport_loop("belt",2.0,Vector3(4,.75,-11),true)
	_airport_loop("engine",2.0,taxi.global_position,true)
	_airport_loop("wheels",2.0,Vector3.ZERO)
	for key in ["step_a","step_b","bag","latch","chime","door_shut"]:
		var recording := _ambient_recording(key)
		if recording!=null: airport_samples[key] = recording
		else: airport_samples[key] = _airport_sample(key,.4 if key=="chime" else .30)
	for key in ["steps","effects"]:
		var sound := AudioStreamPlayer.new()
		add_child(sound)
		airport_audio[key] = sound

func _airport_effect(key: String,db: float=-12.0,channel: String="effects") -> void:
	if not airport_audio.has(channel) or not airport_samples.has(key): return
	var sound: AudioStreamPlayer = airport_audio[channel]
	sound.stream = airport_samples[key]
	sound.volume_db = db
	sound.play()

func _airport_volume(key: String,target: float,delta: float) -> void:
	var sound: Node = airport_audio[key]
	sound.set("volume_db",lerpf(float(sound.get("volume_db")),target,minf(1.0,delta*3.0)))

func _tick_airport_audio(delta: float,moving: bool=false) -> void:
	if airport_audio.is_empty(): return
	var seated := progress.stage==Progress.COMPLETE
	var inside := not seated and player.global_position.z<-2.0
	_airport_volume("hall",-28.0 if inside else -65.0,delta)
	_airport_volume("outside",-31.0 if not inside and not seated else -48.0 if seated else -65.0,delta)
	_airport_volume("belt",-28.0 if inside and progress.stage>=4 else -65.0,delta)
	_airport_volume("engine",-26.0 if seated else (-30.0 if not inside else -65.0),delta)
	_airport_volume("wheels",-32.0 if moving and progress.cart_attached else -65.0,delta)
	if moving and not seated:
		footstep_time -= delta
		if footstep_time<=0.0:
			footstep_variant = 1-footstep_variant
			_airport_effect("step_a" if footstep_variant==0 else "step_b",-25.0 if inside else -28.0,"steps")
			var pace := Vector2(player.velocity.x,player.velocity.z).length()
			footstep_time = clampf(1.8/maxf(pace,1.0),.31,.67)
	else:
		footstep_time = 0.0
	if announcement_caption_time>0.0:
		announcement_caption_time -= delta
		if announcement_caption_time<=0.0 or not inside:
			announcement_caption_time = 0.0
			if dialogue.text.begins_with("Altavoz:"): dialogue.text = ""
	if not inside or progress.stage<4 or progress.stage>=10: return
	announcement_time -= delta
	if announcement_time>0.0: return
	announcement_time = 43.0
	var words: String = AIRPORT_ANNOUNCEMENTS[announcement_index]
	announcement_index = (announcement_index+1)%AIRPORT_ANNOUNCEMENTS.size()
	_airport_effect("chime",-18.0)
	dialogue.text = "Altavoz: "+words
	announcement_caption_time = 7.0
	if not voice_id.is_empty():
		DisplayServer.tts_speak(words,voice_id,35,1.0,.95,0,false)

func _migration_line(key: String) -> void:
	# A dialogue line is triggered only once per airport scene.
	if migration_played.has(key): return
	migration_played[key] = true
	migration_voice.stop()
	if not voice_id.is_empty() or not protagonist_voice_id.is_empty(): DisplayServer.tts_stop()
	var is_ride_line := key.begins_with("ride_")
	var is_taxi_line := TAXI_GREETING_LINES.has(key) or is_ride_line
	var line: Array
	if is_ride_line: line = RIDE_LINES[int(key.trim_prefix("ride_"))-1]
	elif is_taxi_line: line = TAXI_GREETING_LINES[key]
	else: line = MIGRATION_LINES[key]
	active_speaker = String(line[0])
	speech_clock = 0.0
	dialogue.text = String(line[0])+": "+String(line[1])
	var path := "res://audio/taxi/"+key+".mp3" if is_taxi_line else "res://audio/migration/"+key+".mp3"
	migration_remaining = float(line[2])+.20
	# Prefer the actual local MP3 so replacement clips work without editor import
	# and never accidentally play a stale imported version.
	var stream: AudioStream
	if FileAccess.file_exists(path):
		stream = AudioStreamMP3.load_from_file(path)
	elif ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream!=null and stream.get_length()>0.0:
		if stream is AudioStreamMP3: (stream as AudioStreamMP3).loop = false
		migration_voice.stream = stream
		migration_voice.volume_db = 0.0 if key=="next" else -3.0
		migration_voice.play()
		migration_remaining = stream.get_length()+.20
		return
	push_warning("Dialogue audio unavailable: "+path)
	# Until the approved taxi recordings are installed, show subtitles only.
	if is_taxi_line: return
	# A missing clip must not block progression. Local speech is only a fallback.
	var fallback := protagonist_voice_id if String(line[0])=="Tú" else voice_id
	if fallback.is_empty(): fallback = voice_id
	if not fallback.is_empty():
		DisplayServer.tts_speak(String(line[1]),fallback,100 if key=="next" else 90,1.0,.96,0,true)

func _tick_migration_dialogue(delta: float) -> void:
	var was_speaking := migration_remaining>0.0
	migration_remaining = maxf(0.0,migration_remaining-delta)
	if migration_remaining>0.0: return
	if was_speaking:
		if migration_voice.playing: migration_voice.stop()
		active_speaker = ""
	if progress.stage==1 and not migration_greeted and (_near_passport_window() or _near(PASSPORT_INTERACTION,1.35)):
		migration_greeted = true
		_migration_line("greeting")
	elif progress.stage==2 and not spoken_welcome:
		match migration_part:
			0:
				migration_part = 1
				migration_remaining = 1.5
				dialogue.text = ""
			1:
				migration_part = 2
				_migration_line("question")
			2:
				migration_part = 3
				_migration_line("answer")
			3:
				migration_part = 4
				migration_remaining = .8
				dialogue.text = ""
			4:
				migration_part = 5
				_migration_line("welcome")
			5:
				spoken_welcome = true
				dialogue.text = ""
	elif progress.stage==3 and not migration_thanked:
		if passport_putting_away: return
		migration_thanked = true
		dialogue.text = ""
		_sync()
		gate_visual.show()
		var opening := create_tween()
		opening.tween_property(gate_visual,"position:y",1.6,.55)
		opening.tween_callback(gate_visual.hide)
		_notice("Pasaporte guardado. Continúa por el paso verde.")
	elif progress.stage==1 and migration_greeted:
		dialogue.text = ""

func _trunk_point() -> Vector3:
	return taxi.to_global(Vector3(0,0,-2.9))

func _boarding_side() -> float:
	return -1.0 if taxi.to_local(player.global_position).x<0.0 else 1.0

func _door_point() -> Vector3:
	return taxi.to_global(Vector3(_boarding_side()*1.35,0,-.50))

func _can_board() -> bool:
	# Either rear door; use the car's local coordinates instead of a single point.
	var local := taxi.to_local(player.global_position)
	return absf(local.x)>=.65 and absf(local.x)<=2.65 and local.z>=-1.45 and local.z<=.50

func _nearest_belt_bag() -> int:
	var best := progress.first_bag if progress.stage<=5 else 1-progress.first_bag
	var distance := INF
	for i in range(bags.size()):
		if Progress.bag_location(progress.stage,i,progress.first_bag)!="belt": continue
		if not bags[i].visible: continue
		var at := bags[i].global_position
		var d := Vector2(at.x,at.z).distance_to(Vector2(player.global_position.x,player.global_position.z))
		if d<distance:
			distance = d
			best = i
	return best

func _target() -> Vector3:
	match progress.stage:
		0: return Progress.SPAWN
		1,2: return PASSPORT_INTERACTION
		3: return GATE+Vector3.FORWARD*-2.0
		4: return bags[_nearest_belt_bag()].global_position
		5: return cart.global_position if progress.cart_attached else bags[_nearest_belt_bag()].global_position
		6,8: return cart.global_position
		11,13: return cart.global_position
		7: return cart.global_position if progress.cart_attached else bags[1-progress.first_bag].global_position
		9: return EXIT if progress.cart_attached else cart.global_position
		10,12,14,15: return _trunk_point()
		16: return _door_point()
	return taxi.global_position

# The taxi's visual marker is centered above its roof. Interaction
# distances still use the trunk or passenger door, not the marker.
func _position_marker() -> void:
	if progress.stage in [10,12,14,16]:
		marker.global_position = taxi.global_position
		marker_arrow.position = Vector3(0,2.45,0)
		marker_arrow.pixel_size = .020
	else:
		marker.global_position = _target()
		marker_arrow.position = Vector3(0,1.7,0)
		marker_arrow.pixel_size = .010

func _near_passport_window() -> bool:
	# Front face of the solid booth panel is z=-23.52; the capsule
	# (radius .29) can stop at about -23.81, not necessarily -23.85.
	# Measure from the actual service window, including its whole width.
	var at := player.global_position
	return absf(at.x+2.7)<=1.10 and at.z<=-23.55 and at.z>=-25.35

func _near(at: Vector3,radius: float=1.45) -> bool:
	return Vector2(player.global_position.x,player.global_position.z).distance_to(Vector2(at.x,at.z))<=radius

func _place_officer_passport() -> void:
	# The document is physically supported by the counter throughout
	# inspection. The agent reaches toward it; it is never a floating prop.
	var adapter := officer.get_node_or_null("AirportHumanoid")
	if is_instance_valid(adapter):
		adapter.set_officer_document(true,spoken_welcome)
	if passport.get_parent()!=self: passport.reparent(self,false)
	passport.global_transform = Transform3D(Basis.IDENTITY,PASSPORT_REST)

func _sync() -> void:
	var step := progress.stage
	if previous!=null: previous.visible = step==0
	_sync_airport_person_collisions()
	_sync_cart_collision()
	var cleared := step>=4 or (step==3 and migration_thanked)
	gate_body.get_child(0).set_deferred("disabled",cleared)
	gate_visual.visible = not cleared
	gate_light.material_override = _mat(Color("#38b86a") if cleared else Color("#b92b2e"))
	var exit_open := step>=9
	exit_body.get_child(0).set_deferred("disabled",exit_open)
	exit_visual.visible = not exit_open
	if step==2:
		passport.show()
		_place_officer_passport()
	elif step<=1 or (step==3 and passport_putting_away):
		passport.show()
		if passport.get_parent()!=camera: passport.reparent(camera,false)
		if not (fp_prop_tween!=null and fp_prop_tween.is_running()): _update_held_passport()
	else: passport.hide()
	for i in range(bags.size()):
		var bag := bags[i]
		var place := Progress.bag_location(step,i,progress.first_bag)
		var parent: Node3D = self
		if place=="hand": parent = camera
		elif place=="cart": parent = cart
		elif place=="trunk": parent = taxi
		if bag.get_parent()!=parent: bag.reparent(parent,false)
		bag.rotation = Vector3.ZERO
		bag.show()
		match place:
			"hand": bag.transform = _carried_bag_transform()
			"cart": bag.position = Vector3(-.225 if i==0 else .225,.27,-.13)
			"trunk":
				bag.position = Vector3(-.28 if i==0 else .28,.61,-1.65)
				bag.rotation.x = PI*.5
			"belt": _move_belt_bag(bag,i)
		bag_arrows[i].visible = place=="belt" and step>=4
	lid.rotation.x = 1.15 if step>=11 and step<=15 else 0.0
	_refresh_objective()
	if marker.visible: _position_marker()
	if step==Progress.COMPLETE: prompt.text = "Fase 1 completada · Esc para abrir el menú"

func _refresh_objective() -> void:
	var step := progress.stage
	var task: String = TASKS[step]
	if step==4:
		task = "Recoge cualquiera de tus maletas. Puedes acercar el carrito o dejarlo donde está."
	elif step in [5,7] and progress.cart_attached:
		task = "Estaciona el carrito en un espacio libre y pulsa E."
	elif step in [5,7]:
		task = "Recoge una de las maletas marcadas."
	elif step in [6,8]:
		task = "Lleva la maleta al carrito y pulsa E para cargarla."
	elif step==9 and not progress.cart_attached:
		task = "Vuelve al carrito y pulsa E para llevar tus maletas a la salida."
	elif step==10:
		task = "Estaciona el carrito junto al taxi y pulsa E." if progress.cart_attached else "Espera a que el chofer abra el maletero."
	marker.visible = step not in [0,4,15,Progress.COMPLETE] and (step not in [5,7] or progress.cart_attached)
	objective.text = "CAPÍTULO 1 · DE REGRESO A CUBA\n"+task+"   (%d/%d)" % [step,Progress.COMPLETE]

func _cart_can_park() -> bool:
	var at := cart.global_position
	# Exterior parking must be clear and within reach of the assigned taxi's trunk.
	if progress.stage==10:
		if not _cart_at_taxi(): return false
	else:
		# The trolley can stay anywhere in the baggage hall, including its rack.
		if at.z>=-2.5 or at.z<=-19.5: return false
	return _cart_space_clear(at,cart.global_transform.basis)

func _cart_at_taxi() -> bool:
	var at := cart.global_position
	var trunk := _trunk_point()
	return Vector2(at.x,at.z).distance_to(Vector2(trunk.x,trunk.z))<=3.5

func _cart_space_clear(at: Vector3,orientation: Basis) -> bool:
	# Test the whole loaded platform, not only a ray through its centre.
	var shape := BoxShape3D.new()
	shape.size = Vector3(.98,.90,1.18)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(orientation,at+Vector3.UP*.52)
	query.collision_mask = 1 | AIRPORT_PERSON_LAYER
	query.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _make_parked_cart_collision() -> void:
	parked_cart_body = StaticBody3D.new()
	parked_cart_body.name = "LuggageCartCollision"
	parked_cart_body.collision_mask = 0
	cart.add_child(parked_cart_body)
	var shape := CollisionShape3D.new()
	var platform := BoxShape3D.new()
	platform.size = Vector3(.92,.58,1.12)
	shape.shape = platform
	shape.position = Vector3(0,.34,0)
	parked_cart_body.add_child(shape)
	var handle_shape := CollisionShape3D.new()
	var handle_box := BoxShape3D.new()
	handle_box.size = Vector3(.91,.76,.075)
	handle_shape.shape = handle_box
	handle_shape.position = Vector3(0,.68,CART_HANDLE_Z)
	parked_cart_body.add_child(handle_shape)
	_sync_cart_collision()

func _sync_cart_collision() -> void:
	if is_instance_valid(parked_cart_body):
		# While pushing, the swept placement check controls the platform.
		# Once released, the player must collide with it as ordinary scenery.
		parked_cart_body.collision_layer = 0 if progress.cart_attached else AIRPORT_CART_LAYER

func _cart_push_pose() -> Dictionary:
	# Query before taking ownership: a parked cart may be beside the belt
	# while the position in front of the player is obstructed.
	var forward := -player.global_transform.basis.z
	var orientation := Basis(Vector3.UP,player.rotation.y)
	for distance: float in [.91,.89,.95]:
		var desired := player.global_position+forward*float(distance)
		desired.y = .03
		if _cart_space_clear(desired,orientation):
			return {"position":desired,"angle":player.rotation.y}
	return {}

func _apply_cart_push_pose(pose: Dictionary) -> void:
	cart.global_position = pose.position
	cart.rotation.y = float(pose.angle)

func _push_cart() -> bool:
	var pose := _cart_push_pose()
	if not pose.is_empty():
		_apply_cart_push_pose(pose)
		return true
	return false

func _toggle_cart(value: bool) -> void:
	var pose := _cart_push_pose() if value else {}
	if value and pose.is_empty():
		_notice("Gírate hacia un espacio libre antes de recoger el carrito.")
		return
	var old := progress.cart_attached
	var old_pos := progress.checkpoint
	var old_cart := progress.cart_position
	var old_angle := progress.cart_angle
	var old_transform := cart.global_transform
	if not progress.set_cart_attached(value): return
	if value: _apply_cart_push_pose(pose)
	progress.checkpoint = player.global_position
	progress.cart_position = cart.global_position
	progress.cart_angle = cart.rotation.y
	if not progress.save_game():
		progress.cart_attached = old
		progress.checkpoint = old_pos
		progress.cart_position = old_cart
		progress.cart_angle = old_angle
		cart.global_transform = old_transform
		_notice("No se pudo guardar. Intenta de nuevo.")
		return
	_sync_cart_collision()
	_limit_airport_pitch()
	_refresh_objective()
	_airport_effect("latch",-19.0)
	if value: _notice("Carrito recogido.")
	elif progress.stage==10: _notice("Carrito estacionado. El chofer abrirá el maletero.")
	else: _notice("Carrito estacionado. Recoge las maletas.")

func _advance(action: String,bag_id: int=-1) -> bool:
	var cart_pose := _cart_push_pose() if action=="cart" else {}
	if action=="cart" and cart_pose.is_empty():
		_notice("Gírate hacia un espacio libre antes de recoger el carrito.")
		return false
	var old := progress.stage
	var old_pos := progress.checkpoint
	var old_cart := progress.cart_position
	var old_attached := progress.cart_attached
	var old_angle := progress.cart_angle
	var old_first := progress.first_bag
	var old_cart_transform := cart.global_transform
	var moving_prop: Node3D
	if action in ["passport","return_passport"]: moving_prop = passport
	elif action in ["pickup_first","pickup_second","cart_first","cart_second","take_first","take_second","load_first","load_second"]:
		if bag_id>=0 and bag_id<bags.size(): moving_prop = bags[bag_id]
		elif action=="take_first": moving_prop = bags[old_first]
		elif action=="take_second": moving_prop = bags[1-old_first]
		else:
			for i in range(bags.size()):
				if Progress.bag_location(old,i,old_first)=="hand":
					moving_prop = bags[i]
					break
	var before_prop: Transform3D = moving_prop.global_transform if is_instance_valid(moving_prop) else Transform3D.IDENTITY
	if not progress.advance(action,player.global_position,bag_id): return false
	if action=="cart": _apply_cart_push_pose(cart_pose)
	if action=="board": progress.ride_finished = false
	progress.cart_position = cart.global_position
	progress.cart_angle = cart.rotation.y
	if not progress.save_game():
		progress.stage = old
		progress.checkpoint = old_pos
		progress.cart_position = old_cart
		progress.cart_attached = old_attached
		progress.cart_angle = old_angle
		progress.first_bag = old_first
		cart.global_transform = old_cart_transform
		_notice("No se pudo guardar. Intenta de nuevo.")
		return false
	stage_time = 0.0
	if action=="return_passport": passport_putting_away = true
	_sync()
	if is_instance_valid(moving_prop): _animate_prop_transfer(moving_prop,before_prop)
	if action in ["passport","return_passport","cart_first","cart_second","load_first","load_second","pickup_first","pickup_second","take_first","take_second"]:
		_airport_effect("bag",-16.0)
	elif action in ["driver_open","driver_close"]: _airport_effect("latch",-12.0)
	if progress.stage==Progress.COMPLETE: _seat_player(true)
	return true

func _interact() -> void:
	if airport_preparing: return
	var step := progress.stage
	if menu_open or step in [0,3,15,Progress.COMPLETE]: return
	# Avoid interrupting a transfer while the visible prop is moving into place.
	if fp_prop_tween!=null and fp_prop_tween.is_running(): return
	if step==10:
		if progress.cart_attached:
			if _cart_can_park(): _toggle_cart(false)
			else: _notice("Busca un espacio libre junto a la parte trasera del taxi.")
		else: _notice("Escucha al chofer." if driver_exchange in [1,2] else "Espera a que el chofer abra el maletero.")
		return
	if step==4:
		var bag_id := _nearest_belt_bag()
		if bags[bag_id].visible and _near(bags[bag_id].global_position,1.60):
			_advance("pickup_first",bag_id)
		elif _near(cart.global_position,1.60):
			_advance("cart")
		else: _notice("Acércate a una maleta marcada o al carrito.")
		return
	if step in [5,7] and progress.cart_attached:
		if _cart_can_park(): _toggle_cart(false)
		else: _notice("Busca espacio libre para soltar el carrito.")
		return
	if step in [5,7] and not progress.cart_attached:
		var candidate := _nearest_belt_bag()
		if bags[candidate].visible and _near(bags[candidate].global_position,1.60):
			_advance(Progress.expected_action(step),candidate)
		elif _near(cart.global_position,1.60):
			_toggle_cart(true)
		else: _notice("Acércate a una maleta marcada o al carrito.")
		return
	if step==9:
		if not progress.cart_attached:
			if _near(cart.global_position,1.60): _toggle_cart(true)
			else: _notice("Acércate al carrito.")
		return
	if step in [1,2] and not _near_passport_window():
		_notice("Acércate de frente a la ventanilla de migración.")
		return
	if (step==16 and not _can_board()) or (step not in [1,2,16] and not _near(_target(),1.60)):
		_notice("Acércate a una de las puertas traseras." if step==16 else "Acércate al objetivo marcado.")
		return
	if step==16 and not driver_ready:
		_notice("Espera a que el chofer llegue a su puerta.")
		return
	if step==1 and (not migration_greeted or migration_remaining>0.0):
		_notice("Espera a que la agente termine de hablar.")
		return
	if step==2 and not spoken_welcome:
		_notice("La agente está revisando tu pasaporte.")
		return
	if step in [1,2]:
		# The interaction must be within arm's reach of the resting book.
		var at := player.global_position
		if absf(at.x+2.70)>.32 or at.z<-24.10 or at.z>-23.75:
			_notice("Acércate al centro del mostrador para entregar el pasaporte.")
			return
		player.rotation.y = PI
		if not third_person: yaw = PI
		_update_airport_orbit()
		if step==1: _update_held_passport()
	if _advance(Progress.expected_action(step)):
		if step==1:
			spoken_welcome = false
			migration_part = 0
			_migration_line("handover")
		if step==2:
			migration_thanked = false
			_migration_line("thanks")
		if step==8:
			exit_visual.show()
			var sliding := create_tween()
			sliding.tween_property(exit_visual,"position:x",5.0,.65)
			sliding.tween_callback(exit_visual.hide)

# Prepare the immutable-to-the-scene map data on a worker. No Node,
# texture, rendering-server or physics-space access occurs on this thread.
static func _warm_city_map() -> Dictionary:
	var started := Time.get_ticks_msec()
	var prepared := MapCache.prepare()
	if prepared.is_empty(): return {}
	var texture_started := Time.get_ticks_msec()
	var textures := WarmTextures.new()
	var args := OS.get_cmdline_user_args()
	textures.prepare_images(args.has("--medium-graphics") or args.has("--high-graphics"))
	prepared["textures"] = textures
	prepared["texture_ms"] = Time.get_ticks_msec()-texture_started
	prepared["ms"] = Time.get_ticks_msec()-started
	return prepared

func _start_city_warmup() -> void:
	if airport_taxi_test or city_warm_started or OS.has_feature("web"): return
	city_warm_started = true
	warm_start_ms = Time.get_ticks_msec()
	city_warm_thread = Thread.new()
	if city_warm_thread.start(_warm_city_map)!=OK: city_warm_thread = null
	city_scene_requested = ResourceLoader.load_threaded_request("res://main.tscn","PackedScene",false)==OK
	# Original vehicles load only after city gameplay starts.

func _poll_city_warmup() -> bool:
	if is_instance_valid(city_warm_thread):
		if city_warm_thread.is_alive(): return false
		city_warm_data = city_warm_thread.wait_to_finish()
		city_warm_thread = null
		print("MyCity carga anticipada (ms): mapa y calles=",city_warm_data.get("topology_ms",0),", recorte vial=",city_warm_data.get("surface_ms",0),", texturas=",city_warm_data.get("texture_ms",0),", total=",city_warm_data.get("ms",0))
	if city_scene_requested and ResourceLoader.load_threaded_get_status("res://main.tscn")==ResourceLoader.THREAD_LOAD_IN_PROGRESS: return false
	return true

func _tick_departure(delta: float) -> void:
	_start_city_warmup()
	if not departure_started:
		departure_started = true
		# Only a completed dialogue from this revision can skip the prologue.
		# An older city save must not suppress a newly boarded taxi sequence.
		if progress.ride_finished and not replay_departure:
			departure_title_clock = 2.1
			cinema_fade.color = Color.BLACK
		else:
			migration_voice.stop()
			active_speaker = ""
			migration_remaining = 0.0
			print("MyCity: airport departure started; seven mandatory dialogue lines.")
		if not voice_id.is_empty(): DisplayServer.tts_stop()
	if departure_title_clock>=0.0:
		departure_title_clock += delta
		if not progress.ride_finished and cinema_fade.color.a<.99: _move_departure_taxi(delta)
		cinema_fade.color.a = move_toward(cinema_fade.color.a,1.0,delta*1.6)
		if cinema_fade.color.a>=.99: chapter_title.show()
		if airport_taxi_test:
			if departure_title_clock>=2.0:
				chapter_loading.text = "Prueba finalizada · Esc para reiniciar"
				chapter_loading.show()
			return
		if departure_title_clock>=2.0: chapter_loading.show()
		if departure_title_clock>=2.2 and _poll_city_warmup():
			entering_adaptation = true
			if not replay_departure:
				progress.ride_finished = true
				progress.save_game()
			var tree := get_tree()
			if tree.has_meta("mycity_classic_explicit"): tree.remove_meta("mycity_classic_explicit")
			tree.set_meta("mycity_adaptation",true)
			print("MyCity HISTORIA: aeropuerto terminado; iniciando llegada a la casa.")
			tree.set_meta("mycity_city_load_started",Time.get_ticks_msec())
			if not city_warm_data.is_empty(): tree.set_meta("mycity_warmed_map",city_warm_data)
			if city_scene_requested and ResourceLoader.load_threaded_get_status("res://main.tscn")==ResourceLoader.THREAD_LOAD_LOADED:
				var scene := ResourceLoader.load_threaded_get("res://main.tscn") as PackedScene
				tree.change_scene_to_packed.call_deferred(scene)
			else:
				tree.change_scene_to_file.call_deferred("res://main.tscn")
		return
	_move_departure_taxi(delta)
	departure_clock += delta
	migration_remaining = maxf(0.0,migration_remaining-delta)
	if migration_remaining>0.0: return
	if not active_speaker.is_empty():
		migration_voice.stop()
		active_speaker = ""
		dialogue.text = ""
		departure_wait = .48
		return
	departure_wait -= delta
	if departure_wait>0.0 or departure_clock<2.2: return
	if departure_line<RIDE_LINES.size():
		departure_line += 1
		_migration_line("ride_%02d" % departure_line)
		print("MyCity: airport ride dialogue ",departure_line,"/",RIDE_LINES.size())
		return
	# The whole conversation must end while moving through the fields.
	if departure_distance<70.0: return
	departure_title_clock = 0.0
	dialogue.text = ""
	print("MyCity: airport ride complete; chapter title.")

func _move_departure_taxi(delta: float) -> void:
	departure_speed = move_toward(departure_speed,9.0,delta*2.0)
	departure_distance += departure_speed*delta
	# Pull out from the taxi rank into the open exit lane, then drive straight.
	var x := 7.5+departure_distance
	var t := clampf(departure_distance/13.0,0.0,1.0)
	var z := 13.4+5.0*smoothstep(0.0,1.0,t)
	var slope := (5.0/13.0)*6.0*t*(1.0-t)
	taxi.position = Vector3(x,.025,z)
	taxi.rotation.y = atan2(1.0,slope)
	ClassicTaxi.spin(taxi,departure_speed*delta)
	# Small cabin vibration, independent of the view direction.
	taxi_cabin_clock += delta*7.0
	camera.rotation.z = lerpf(camera.rotation.z,sin(taxi_cabin_clock)*.006+slope*.015,minf(delta*5.0,1.0))
	for arm in driver.arms: arm.rotation.x = -1.15

func _seat_player(animate_entry: bool=false) -> void:
	_disable_driver_personal_space()
	var side := _boarding_side()
	var boarding_door := door if side<0.0 else opposite_door
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	_set_airport_view(false)
	player.hide()
	if is_instance_valid(driver):
		driver.reparent(taxi,false)
		driver.position = Vector3(.39,.17,.19)
		driver.rotation = Vector3.ZERO
		driver.scale = Vector3(.74,.74,.74)
		for leg in driver.limbs: leg.rotation.x = -1.45
		for knee in driver.knees: knee.rotation.x = 1.35
		for arm in driver.arms: arm.rotation.x = -1.15
	camera.reparent(taxi,false)
	# Rear passenger seat on the side used for boarding.
	camera.position = Vector3(side*.24,1.42,-.77)
	camera.rotation = Vector3(-.06,PI,0)
	cabin_look = Vector2.ZERO
	camera.fov = 82.0
	camera.make_current()
	if is_instance_valid(fp_rig): fp_rig.hide()
	mission_panel.hide()
	prompt.hide()
	message.hide()
	dialogue.text = ""
	marker.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if mobile else Input.MOUSE_MODE_CAPTURED
	if animate_entry:
		boarding_transition = true
		cinema_fade.color = Color(0,0,0,1)
		var final_seat := camera.position
		camera.position += Vector3(side*.18,.10,-.06)
		boarding_door.rotation.y = -side*.90
		var boarding := create_tween().set_parallel(true)
		boarding.tween_property(camera,"position",final_seat,.75).set_trans(Tween.TRANS_SINE)
		boarding.tween_property(cinema_fade,"color:a",0.0,.65)
		boarding.tween_property(boarding_door,"rotation:y",0.0,.62).set_delay(.18)
		boarding.chain().tween_callback(func():
			_airport_effect("door_shut",-13.0)
			boarding_transition = false
		)
	else:
		boarding_door.rotation.y = 0.0
		cinema_fade.color = Color(0,0,0,0)

func _notice(words: String) -> void:
	message.text = words
	note_time = 3.0

func _make_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	hud.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	mission_panel = panel
	root.add_child(panel)
	panel.position = Vector2(18,18)
	panel.custom_minimum_size.x = 340
	var hud_style := StyleBoxFlat.new()
	hud_style.bg_color = Color(0.035,.045,.05,.68)
	hud_style.set_corner_radius_all(7)
	hud_style.set_content_margin_all(12.0)
	panel.add_theme_stylebox_override("panel",hud_style)
	var col := VBoxContainer.new()
	panel.add_child(col)
	objective = Label.new()
	objective.add_theme_font_size_override("font_size",16)
	objective.modulate = Color(1,1,1,.88)
	col.add_child(objective)
	var cash := Label.new()
	cash.text = "0 CUP  ·  Aeropuerto José Martí"
	col.add_child(cash)
	prompt = Label.new()
	root.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -320
	prompt.offset_right = 320
	prompt.offset_top = -68
	prompt.offset_bottom = -30
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_size_override("font_size",17)
	prompt.add_theme_color_override("font_shadow_color",Color.BLACK)
	prompt.add_theme_constant_override("shadow_offset_y",2)
	message = Label.new()
	root.add_child(message)
	message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	message.offset_left = -320
	message.offset_right = 320
	message.offset_top = 120
	message.offset_bottom = 150
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_color_override("font_shadow_color",Color.BLACK)
	message.add_theme_constant_override("shadow_offset_y",2)
	dialogue = Label.new()
	root.add_child(dialogue)
	dialogue.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	dialogue.offset_left = -410
	dialogue.offset_right = 410
	dialogue.offset_top = -132
	dialogue.offset_bottom = -78
	dialogue.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dialogue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue.add_theme_font_size_override("font_size",20)
	dialogue.add_theme_color_override("font_outline_color",Color(0,0,0,.88))
	dialogue.add_theme_constant_override("outline_size",5)
	dialogue.add_theme_color_override("font_shadow_color",Color.BLACK)
	dialogue.add_theme_constant_override("shadow_offset_y",2)
	cinema_fade = ColorRect.new()
	cinema_fade.color = Color(0,0,0,0)
	cinema_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cinema_fade)
	cinema_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chapter_title = Label.new()
	root.add_child(chapter_title)
	chapter_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chapter_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chapter_title.text = "MYCITY\nCAPÍTULO 1 · LA ADAPTACIÓN"
	chapter_title.add_theme_font_size_override("font_size",44)
	chapter_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chapter_title.hide()
	chapter_loading = Label.new()
	root.add_child(chapter_loading)
	chapter_loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	chapter_loading.offset_left = -220
	chapter_loading.offset_right = 220
	chapter_loading.offset_top = -105
	chapter_loading.offset_bottom = -55
	chapter_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter_loading.text = "Cargando partida…"
	chapter_loading.add_theme_font_size_override("font_size",17)
	chapter_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chapter_loading.hide()
	menu = PanelContainer.new()
	root.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.offset_left = -180
	menu.offset_right = 180
	menu.offset_top = -120
	menu.offset_bottom = 120
	var actions := VBoxContainer.new()
	menu.add_child(actions)
	var title := Label.new()
	title.text = "MYCITY · VOLVER A EMPEZAR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	actions.add_child(title)
	_button(actions,"Continuar",_toggle_menu)
	_button(actions,"Reiniciar misión del aeropuerto",_restart)
	if not OS.get_cmdline_user_args().has("--new-story"):
		_button(actions,"Ciudad anterior (modo clásico)",_legacy)
	menu.hide()
	if mobile:
		var controls := HBoxContainer.new()
		root.add_child(controls)
		controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		controls.offset_top = -65
		for item in [["←","left"],["↑","forward"],["↓","back"],["→","right"],["Correr","run"]]:
			var button := Button.new()
			button.text = item[0]
			button.custom_minimum_size = Vector2(52,52)
			var key := String(item[1])
			button.button_down.connect(func(): touch_keys[key]=true)
			button.button_up.connect(func(): touch_keys[key]=false)
			controls.add_child(button)
		_button(controls,"Acción",_interact)
		_button(controls,"Menú",_toggle_menu)

func _button(parent: Control,words: String,action: Callable) -> void:
	var b := Button.new()
	b.text = words
	b.custom_minimum_size.y = 44
	parent.add_child(b)
	b.pressed.connect(action)

func _toggle_menu() -> void:
	# Boarding completes the airport actions, but the taxi cinematic still
	# belongs to this scene. Keep pause/cursor release available throughout it.
	menu_open = not menu_open
	menu.visible = menu_open
	if progress.stage==Progress.COMPLETE: prompt.visible = false
	for sound in airport_audio.values(): sound.stream_paused = menu_open
	if migration_voice!=null: migration_voice.stream_paused = menu_open
	if menu_open and not voice_id.is_empty(): DisplayServer.tts_stop()
	touch_keys.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if menu_open or mobile else Input.MOUSE_MODE_CAPTURED

func _restart() -> void:
	if airport_taxi_test:
		get_tree().reload_current_scene()
		return
	# Only the new airport checkpoint is reset. Legacy saves remain untouched.
	var fresh := Progress.new()
	if fresh.save_game(): get_tree().reload_current_scene()
	else: _notice("No se pudo reiniciar la misión.")

func _legacy() -> void:
	if airport_taxi_test or OS.get_cmdline_user_args().has("--new-story"): return
	get_tree().set_meta("mycity_classic_explicit",true)
	if get_tree().has_meta("mycity_adaptation"): get_tree().remove_meta("mycity_adaptation")
	get_tree().change_scene_to_file("res://main.tscn")

func _exit_tree() -> void:
	# A Thread must always be joined before releasing its owning scene.
	if is_instance_valid(city_warm_thread):
		city_warm_thread.wait_to_finish()
		city_warm_thread = null
	if not voice_id.is_empty(): DisplayServer.tts_stop()

func _unhandled_input(event: InputEvent) -> void:
	if airport_initializing: return
	if airport_preparing: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F7:
		airport_human_mode = (airport_human_mode+1)%3
		get_tree().call_group("mycity_humanoid_visuals","set_render_mode",airport_human_mode)
		if progress.stage==2 and fp_action_prop!=passport:
			if fp_prop_tween!=null and fp_prop_tween.is_running(): fp_prop_tween.kill()
			fp_action_prop = null
			_place_officer_passport()
		_notice(["Humanos animados","Humanos estáticos","Personajes clásicos"][airport_human_mode])
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE:
			_toggle_menu()
			get_viewport().set_input_as_handled()
		elif event.keycode==KEY_V and not menu_open and progress.stage!=Progress.COMPLETE and is_instance_valid(hero_visual) and not (fp_prop_tween!=null and fp_prop_tween.is_running()):
			_set_airport_view(not third_person)
			_tick_first_person(0.0,false)
			_airport_hero_props()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode==KEY_E:
			_interact()
			get_viewport().set_input_as_handled()
	if menu_open: return
	var look := Vector2.ZERO
	if event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: look = event.relative
	elif event is InputEventScreenDrag and mobile: look = event.relative
	if look!=Vector2.ZERO:
		if progress.stage==Progress.COMPLETE:
			if boarding_transition or departure_title_clock>=0.0: return
			cabin_look.x = clampf(cabin_look.x-look.x*.003,-1.15,1.15)
			cabin_look.y = clampf(cabin_look.y-look.y*.003,-.50,.38)
			camera.rotation = Vector3(cabin_look.y-.06,PI+cabin_look.x,0)
			return
		yaw -= look.x*.003
		pitch = clampf(pitch-look.y*.003,_look_down_limit(),1.25)
		if third_person:
			_update_airport_orbit()
		elif fp_action_prop!=passport:
			player.rotation.y = yaw
		camera.rotation.x = pitch
		_tick_first_person(0.0,false)
		_airport_hero_props()

func _pressed(key: Key,touch: String) -> bool:
	return Input.is_physical_key_pressed(key) or bool(touch_keys.get(touch,false))

func _physics_process(delta: float) -> void:
	if airport_initializing: return
	if player==null or objective==null: return
	if airport_preparing:
		_tick_airport_human_queue()
		return
	if is_instance_valid(airport_fps):
		airport_fps_clock += delta
		if airport_fps_clock>=.4:
			airport_fps_clock = 0.0
			var loaded := 0
			for adapter in get_tree().get_nodes_in_group("mycity_humanoid_visuals"):
				if adapter.initialized: loaded += 1
			airport_fps.text = "%d FPS | %d/18 humanos | F7: %s" % [Engine.get_frames_per_second(),loaded,["animados","pose fija","clásicos"][airport_human_mode]]
			if is_instance_valid(hero_visual) and progress.stage!=Progress.COMPLETE: airport_fps.text += "\nV: "+("primera persona" if third_person else "tercera persona")
	if note_time>0:
		note_time -= delta
		if note_time<=0: message.text = ""
	if menu_open: return
	_tick_ambient_people(delta)
	_sync_airport_person_collisions()
	_tick_actor_faces(delta)
	if progress.stage>=16: _start_city_warmup()
	if progress.stage==Progress.COMPLETE:
		_tick_airport_audio(delta)
		if not boarding_transition and not entering_adaptation: _tick_departure(delta)
		return
	_update_belt(delta)
	stage_time += delta
	var axis := Vector2(float(_pressed(KEY_D,"right"))-float(_pressed(KEY_A,"left")),float(_pressed(KEY_S,"back"))-float(_pressed(KEY_W,"forward"))).limit_length(1.0)
	if fp_prop_tween!=null and fp_prop_tween.is_running(): axis = Vector2.ZERO
	# WASD follows the view, but only movement turns the third-person actor.
	var direction := Basis(Vector3.UP,yaw)*Vector3(axis.x,0,axis.y)
	var previous_body_yaw := player.rotation.y
	if third_person and direction.length_squared()>.0001:
		var desired_yaw := atan2(-direction.x,-direction.z)
		player.rotation.y = rotate_toward(player.rotation.y,desired_yaw,delta*18.0)
	var running := _pressed(KEY_SHIFT,"run")
	var carrying := progress.stage in [6,8,12,14]
	var speed: float = MixamoVisual.RUN_SPEED if running else MixamoVisual.WALK_SPEED
	if carrying: speed = 2.2 if running else 1.4
	if progress.cart_attached: speed = 2.1 if running else 1.3
	# During a turn, keep motion aligned with the body instead of playing a
	# forward walk while sliding backwards or sideways.
	if third_person and direction.length_squared()>.0001:
		var forward := -player.global_transform.basis.z
		var alignment := maxf(0.0,forward.dot(direction.normalized()))
		direction = forward*axis.length()*alignment
	player.velocity.x = direction.x*speed
	player.velocity.z = direction.z*speed
	player.velocity.y -= 9.8*delta
	var before_move := player.global_position
	player.move_and_slide()
	if player.position.y<-.8:
		player.position = progress.checkpoint
		player.velocity = Vector3.ZERO
	if progress.cart_attached and not _push_cart():
		# Prevent the trolley from sliding into the carousel or other solids.
		player.global_position.x = before_move.x
		player.global_position.z = before_move.z
		if third_person: player.rotation.y = previous_body_yaw
		player.velocity.x = 0.0
		player.velocity.z = 0.0
	var actual_distance := Vector2(player.global_position.x-before_move.x,player.global_position.z-before_move.z).length()
	_tick_airport_audio(delta,actual_distance>.002 and player.is_on_floor())
	_tick_migration_dialogue(delta)
	if progress.stage==2 and not (fp_prop_tween!=null and fp_prop_tween.is_running()):
		# Refresh from the moving wrist every frame, keeping the book out of the counter.
		_place_officer_passport()
	_tick_first_person(delta,actual_distance>.002)
	_tick_airport_hero(delta,actual_distance)
	mission_panel.modulate.a = lerpf(mission_panel.modulate.a,.22 if not active_speaker.is_empty() else 1.0,minf(delta*5.0,1.0))
	# Keep the seated pose. Raise the document above the counter to inspect it,
	# then hold it forward until the player collects it. The prop follows the palm.
	var reach := -1.05
	if progress.stage==2:
		reach = -1.95 if spoken_welcome else -2.16+sin(stage_time*2.2)*.035
	officer.arms[1].rotation.x = lerpf(officer.arms[1].rotation.x,reach,minf(1.0,delta*7.0))
	var officer_talking := active_speaker=="Agente" and migration_remaining>.2
	officer.arms[0].rotation.x = lerpf(officer.arms[0].rotation.x,-1.05-(.20+.11*sin(speech_clock*4.2) if officer_talking else 0.0),minf(delta*5.0,1.0))
	match progress.stage:
		0:
			if stage_time>1.5 and previous.visible:
				if previous.walk_to(Vector3(5.2,.03,-24),delta,1.8) or stage_time>7.0:
					if _advance("next"): _migration_line("next")
		3:
			if migration_thanked and player.global_position.z>-19.25 and absf(player.global_position.x)<2.3: _advance("pass_gate")
		9:
			if progress.cart_attached and player.global_position.z>.25 and absf(player.global_position.x)<4.0: _advance("exit")
		10:
			if not progress.cart_attached and _cart_at_taxi() and not driver_opening:
				driver_opening = true
				driver_exchange = 1
				driver_route_index = 0
				# Conversation and walking run concurrently. Keep the original
				# recordings, and allow the head to glance at the player.
				_migration_line("taxi_greeting")
			if driver_opening:
				var route: Array[Vector3] = [Vector3(1.65,0,-2.90),Vector3(.85,0,-2.90)]
				if driver_route_index<route.size():
					driver_route_index = _driver_walk_route(route,driver_route_index,delta,1.25)
				else:
					driver.animate(delta,false)
					var trunk_direction := taxi.to_global(Vector3(0,.0,-1.95))-driver.global_position
					if Vector2(trunk_direction.x,trunk_direction.z).length()>.1:
						driver.rotation.y = lerp_angle(driver.rotation.y,atan2(trunk_direction.x,trunk_direction.z),minf(delta*6.0,1.0))
				if driver_exchange in [1,2] and migration_remaining<=0.0:
					if driver_exchange==1:
						driver_exchange = 2
						_migration_line("taxi_reply")
					else:
						driver_exchange = 3
						dialogue.text = ""
				# Never open the lid before reaching it or interrupt the reply.
				if driver_exchange==3 and driver_route_index>=route.size() and not progress.cart_attached and _cart_at_taxi():
					var old := lid.rotation.x
					if _advance("driver_open"):
						lid.rotation.x = old
						lid_tween = create_tween()
						lid_tween.tween_property(lid,"rotation:x",1.15,.55)
						driver.arms[1].rotation.x = -1.0
						_notice("El chofer abrió el maletero.")
		15:
			driver.arms[1].rotation.x = -1.1
			if stage_time>=.65:
				var old := lid.rotation.x
				if _advance("driver_close"):
					lid.rotation.x = old
					lid_tween = create_tween()
					lid_tween.tween_property(lid,"rotation:x",0.0,.55)
					_notice("El chofer cerró el maletero.")
					driver.arms[1].rotation.x = 0.0
		16:
			if not driver_ready:
				var return_route: Array[Vector3] = [Vector3(1.65,0,-2.90),Vector3(1.65,0,.30)]
				driver_return_index = _driver_walk_route(return_route,driver_return_index,delta)
				driver_ready = driver_return_index>=return_route.size()
	if progress.stage<10 or (progress.stage==10 and not driver_opening) or progress.stage in [11,12,13,14] or (progress.stage==16 and driver_ready):
		_idle_person(driver,delta,4.0)
	if progress.stage==Progress.COMPLETE: return
	if marker.visible:
		_position_marker()
		marker_arrow.visible = not (_near_passport_window() if progress.stage in [1,2] else _near(_target(),1.60))
	var near := _can_board() if progress.stage==16 else _near(_target(),1.60)
	if progress.stage in [1,2]: near = _near_passport_window()
	var actions := ["","Entregar pasaporte","Recoger pasaporte","","Recoger maleta","Recoger primera maleta","Cargar maleta en carrito","Recoger segunda maleta","Cargar maleta en carrito","","","Tomar primera maleta","Guardar en maletero","Tomar segunda maleta","Guardar en maletero","","Subir al taxi"]
	var action: String = actions[progress.stage]
	if progress.stage==4:
		if near and bags[_nearest_belt_bag()].visible: prompt.text = "[E] Recoger maleta"
		elif _near(cart.global_position,1.60): prompt.text = "[E] Acercar carrito (opcional)"
		else: prompt.text = "Recoge una maleta y llévala al carrito."
		return
	if progress.stage in [5,7] and not progress.cart_attached:
		if near and bags[_nearest_belt_bag()].visible: prompt.text = "[E] Recoger maleta"
		elif _near(cart.global_position,1.60): prompt.text = "[E] Mover carrito"
		else: prompt.text = "Recoge una de tus maletas marcadas."
		return
	if progress.stage in [5,7] and progress.cart_attached:
		prompt.text = "[E] Soltar carrito" if _cart_can_park() else "Lleva el carrito a un espacio libre."
		return
	if progress.stage==9:
		if not progress.cart_attached: action = "Tomar carrito"
		else:
			prompt.text = "Empuja el carrito hacia la SALIDA · Sigue la flecha"
			return
	if progress.stage==10:
		if progress.cart_attached:
			prompt.text = "[E] Soltar carrito junto al taxi" if _cart_can_park() else "Lleva el carrito a un espacio libre junto al maletero."
		else:
			prompt.text = "El chofer va hacia el maletero…" if driver_exchange in [1,2] else "Espera a que el chofer abra el maletero."
		return
	if progress.stage==16 and not driver_ready:
		prompt.text = "Espera al chofer."
		return
	if progress.stage==1 and (not migration_greeted or migration_remaining>0.0):
		prompt.text = "Acércate a la agente." if not near else "Escucha a la agente."
		return
	if progress.stage==2 and not spoken_welcome:
		prompt.text = "Espera a que termine la revisión."
		return
	prompt.text = ("[E] "+action) if near and not action.is_empty() else ""

