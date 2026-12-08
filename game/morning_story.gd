extends Node3D
# First morning in the rental home. All tasks are checkpointed; the legacy
# Albertico trade/tutorial is deliberately not activated.
const Person = preload("res://street_person.gd")
const HygieneGrip = preload("res://carry_grip.gd")
const VisitCamera = preload("res://visit_camera.gd")
const ENTRY := Vector3(-.7,110.86,4.85)
const SINK := Vector3(5.65,110.86,-4.42)
const BAG_SPOT := Vector3(-1.88,110.86,4.35)
const LINES := [
	["Tú","Qué día más largo... Voy a descansar un rato.",3.6],
	["Tú","¿Quién será a esta hora?",2.3],
	["Albertico","Buen día, mi socio. Yo soy Albertico, el vecino de al frente. ¿Tú eres familia de Odalis?",5.6],
	["Tú","Ah, sí, ya Odalis me habló de usted. No somos familia. Ella me alquiló esto desde Miami. Es que me deportaron, brother.",8.0],
	["Albertico","Coño, qué mal, caballo.",2.2],
	["Tú","No, tranquilo, todo bien... Oye, ¿tú sabes de alguien que quiera comprar unas cosas que traje pa' vender?",6.2],
	["Albertico","Tranquilo, dame eso a mí. Yo vengo en la tarde con la plata.",4.5],
	["Tú","Dale, mi hermano. Ven, que tengo las cosas aquí en las maletas.",4.0],
	["Albertico","Bueno, mi socio, nos vemos por la tarde.",3.0],
	["Tú","Dale, gracias, brother.",2.2]
]
var story
var game
var state: Dictionary
var phase := "initial"
var clock := 0.0
var speech_left := 0.0
var line := -1
var actor: Person
var visitor_visual: Node3D
var visitor_using_custom_asset := false
var visit_camera: VisitCamera
var ambience: AudioStreamPlayer
var effects: AudioStreamPlayer
var knock: AudioStreamWAV
var water: AudioStreamWAV
var brush: AudioStreamWAV
var marker: Label3D
var props: Node3D
var teeth_prop: Node3D
var hand_l: Node3D
var hand_r: Node3D
var brush_hand: Node3D
var cupped_water: MeshInstance3D
var hygiene_oval: SphereMesh
var hygiene_grip := HygieneGrip.new()
var hygiene_manual := false
var hygiene_real := false
var hygiene_callback := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
var handoff_index := 0
var walk_index := 0
var handed_bags: Array[Node3D] = []
var luggage_start_positions: Array[Vector3] = []
var visitor_path: Array[Vector3] = []
var sleep_start := Vector3.ZERO
var sleep_view := 0.0
var ambience_clock := 0.0

func cinematic() -> bool:
	return phase not in ["return","bed","brush","wash","door","done"]

func setup(parent_story,resuming: bool) -> void:
	story = parent_story
	game = story.game
	state = story.state
	story.layer.show()
	story.fade.color = Color(0,0,0,0)
	story.title.hide()
	game.status.hide()
	game.reticle.hide()
	game.business.layer.hide()
	game.map_credit.hide()
	_make_marker()
	_make_sound()
	_make_props()
	visit_camera = VisitCamera.new()
	add_child(visit_camera)
	var saved := String(state.get("morning_stage","return"))
	if resuming:
		if saved=="return": saved = "bed"
		if saved in ["sleep","rest"]: saved = "bed"
		if saved in ["visit","handoff"]: saved = "door"
		if saved in ["brush","wash"]:
			game.player.global_position = SINK if get_tree().has_meta("mycity_preview_stage") else _bed_stand()
			_start_city()
		elif saved=="door":
			game.player.global_position = ENTRY if get_tree().has_meta("mycity_preview_stage") else SINK
			_start_city()
	phase = saved if resuming else "return"
	_checkpoint(phase)
	if phase=="return": _task("Regresa a la casa alquilada.")
	elif phase=="bed": _task("Acércate a la cama y descansa.")
	elif phase=="brush": _task("Ve al baño y cepíllate los dientes.")
	elif phase=="wash": _task("Lávate la cara en el lavabo.")
	elif phase=="door":
		_prepare_visitor()
		_task("Abre la puerta.")
	# Request Albertico before the knock. His model stays hidden until entry.
	if game.garage.inside and phase in ["bed","brush","wash"]: _prepare_visitor()

func _checkpoint(value: String) -> void:
	state.morning_stage = value
	story._save()

func _task(value: String) -> void:
	story.objective.text = "CAPÍTULO 1 · LA ADAPTACIÓN\n"+value
	story.subtitle.text = ""

func _make_marker() -> void:
	marker = Label3D.new()
	add_child(marker)
	marker.text = "▼"
	marker.font_size = 84
	marker.pixel_size = .008
	marker.modulate = Color("#ffd34d")
	marker.outline_modulate = Color("#33260d")
	marker.outline_size = 10
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.hide()

func _mark(at: Vector3,delta: float,interaction_radius: float=0.0) -> void:
	# The prompt takes over once the player can use the target. A world-space
	# billboard becomes very large at this distance and can cover the object.
	if interaction_radius>0.0 and _near(at,interaction_radius):
		marker.hide()
		return
	ambience_clock += delta
	marker.global_position = at+Vector3.UP*(1.08+sin(ambience_clock*3.0)*.12)
	marker.show()

func _bed_stand() -> Vector3:
	var p: Vector3 = game.garage.furniture_nodes.get("cama",null).global_position if game.garage.furniture_nodes.has("cama") else Vector3(-4.5,110.25,-4.1)
	return Vector3(p.x+1.24,110.86,p.z)

func _face(at: Vector3,pitch: float=-.12) -> void:
	var d: Vector3 = at-game.player.global_position
	game.yaw = atan2(d.x,d.z)+PI
	game.pitch = pitch
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)

func _near(at: Vector3,radius: float=1.3) -> bool:
	return game.player.global_position.distance_to(at)<radius

func _say(i: int) -> void:
	line = i
	if i>=2 and is_instance_valid(visit_camera) and is_instance_valid(actor) and actor.visible:
		# Establish geography first, then cut to the active speaker.
		var shot := "wide" if i in [2,7,8] else ("visitor" if String(LINES[i][0])=="Albertico" else "hero")
		visit_camera.cut(shot,game.player,actor,game.play_camera)
	var item: Array = LINES[i]
	story.subtitle.text = String(item[0])+": "+String(item[1])
	var path := "res://audio/chapter1/morning_%02d.mp3" % (i+1)
	var stream: AudioStreamMP3
	if FileAccess.file_exists(path): stream = AudioStreamMP3.load_from_file(path)
	elif ResourceLoader.exists(path): stream = load(path) as AudioStreamMP3
	story.voice.stop()
	speech_left = float(item[2])+.38
	if stream!=null and stream.get_length()>0.0:
		stream.loop = false
		story.voice.stream = stream
		story.voice.play()
		speech_left = stream.get_length()+.38
	else:
		# The final Cuban voices are a separate audio pack. Never silently
		# substitute an unrelated protagonist voice or charge for new takes.
		print("MyCity: morning subtitle; recording not installed: ",path)

func _make_sound() -> void:
	ambience = AudioStreamPlayer.new()
	add_child(ambience)
	ambience.volume_db = -24.0
	ambience.stream = _sound("city",8.0,true)
	effects = AudioStreamPlayer.new()
	add_child(effects)
	effects.volume_db = -13.0
	knock = _sound("knock",1.05,false)
	water = _sound("water",3.6,false)
	brush = _sound("brush",3.6,false)

func _sound(kind: String,duration: float,looping: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 12000
	var samples := roundi(duration*12000.0)
	var bytes := PackedByteArray()
	bytes.resize(samples*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13371
	var filtered := 0.0
	for i in range(samples):
		var t := float(i)/12000.0
		var n := rng.randf_range(-1.0,1.0)
		filtered = lerpf(filtered,n,.07)
		var v := 0.0
		match kind:
			"city":
				# Distant engine hum, passing traffic and a brief muted horn.
				# No birds or nature effects.
				var pass_env := .30+.70*pow(sin(PI*t/duration),2.0)
				v = (.10*sin(TAU*48.0*t)+.055*sin(TAU*96.0*t)+.23*filtered)*pass_env
				var horn := maxf(0.0,1.0-absf(t-5.65)*3.3)
				v += .075*horn*(sin(TAU*390.0*t)+.4*sin(TAU*510.0*t))
			"knock":
				for offset in [.03,.32,.62]:
					var d := t-float(offset)
					if d>=0.0 and d<.20: v += exp(-d*32.0)*(.40*sin(TAU*125.0*d)+.17*n)
			"water":
				v = (.17*n+.24*filtered)*smoothstep(0.0,.17,t)*(1.0-smoothstep(duration-.28,duration,t))
			"brush":
				v = n*.105*(.35+.65*pow(sin(TAU*2.8*t),2.0))
		bytes.encode_s16(i*2,roundi(clampf(v,-1,1)*32767.0))
	stream.data = bytes
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples
	return stream

func _start_city() -> void:
	if not ambience.playing: ambience.play()

func _play_effect(sound: AudioStreamWAV) -> void:
	effects.stream = sound
	effects.play()

func _make_props() -> void:
	props = Node3D.new()
	game.play_camera.add_child(props)
	hygiene_oval = SphereMesh.new()
	hygiene_oval.radius = .5
	hygiene_oval.height = 1.0
	hygiene_oval.radial_segments = 12
	hygiene_oval.rings = 6
	hand_l = _make_hygiene_hand(-1.0,false)
	hand_r = _make_hygiene_hand(1.0,false)
	brush_hand = _make_hygiene_hand(1.0,true)
	teeth_prop = Node3D.new()
	brush_hand.add_child(teeth_prop)
	teeth_prop.position = Vector3(0,.012,.027)
	var handle := SurfaceTool.new()
	handle.begin(Mesh.PRIMITIVE_TRIANGLES)
	_hygiene_ellipsoid(handle,Vector3(0,.073,0),Vector3(.012,.164,.010))
	_hygiene_ellipsoid(handle,Vector3(0,.133,-.002),Vector3(.008,.056,.008))
	handle.set_material(story._mat(Color("#4d9aa5")))
	var head := SurfaceTool.new()
	head.begin(Mesh.PRIMITIVE_TRIANGLES)
	_hygiene_ellipsoid(head,Vector3(0,.167,-.001),Vector3(.014,.032,.009))
	for i in range(4):
		_hygiene_ellipsoid(head,Vector3(0,.155+float(i)*.007,.007),Vector3(.013,.005,.012))
	head.set_material(story._mat(Color("#e7e1ce")))
	var brush_mesh := ArrayMesh.new()
	handle.commit(brush_mesh)
	head.commit(brush_mesh)
	_hygiene_mesh(teeth_prop,brush_mesh)
	# A tiny pooled water shape follows the cupped hands; no particle system.
	cupped_water = MeshInstance3D.new()
	cupped_water.mesh = hygiene_oval
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(.65,.83,.88,.55)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.roughness = .25
	cupped_water.material_override = water_mat
	cupped_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(cupped_water)
	cupped_water.hide()
	props.hide()

func _hygiene_ellipsoid(batch: SurfaceTool,at: Vector3,dimensions: Vector3,tilt: float = 0.0) -> void:
	var basis := Basis(Vector3.RIGHT,tilt).scaled_local(dimensions)
	batch.append_from(hygiene_oval,0,Transform3D(basis,at))

func _hygiene_mesh(root: Node3D,mesh: ArrayMesh) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(visual)

func _make_hygiene_hand(side: float,grip: bool) -> Node3D:
	var hand := Node3D.new()
	props.add_child(hand)
	var skin := SurfaceTool.new()
	var nail := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	nail.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Smooth palm, tapered wrist and forearm, all baked into one skin surface.
	_hygiene_ellipsoid(skin,Vector3(0,-.10,.022),Vector3(.063,.24,.065),-.12)
	_hygiene_ellipsoid(skin,Vector3(0,-.035,.012),Vector3(.055,.085,.050))
	_hygiene_ellipsoid(skin,Vector3(0,.012,0),Vector3(.083,.085,.044))
	var lengths: Array[float] = [.057,.072,.076,.061]
	for i in range(4):
		var x := side*(-.030+float(i)*.019)
		var length := lengths[i]
		var curl := .025 if grip else .012
		_hygiene_ellipsoid(skin,Vector3(x,.046+length*.14,.004),Vector3(.019,length*.65,.020),.18)
		_hygiene_ellipsoid(skin,Vector3(x,.046+length*(.42 if grip else .58),curl*.55),Vector3(.017,length*.56,.018),.65 if grip else .28)
		_hygiene_ellipsoid(skin,Vector3(x,.046+length*(.50 if grip else .83),curl),Vector3(.015,length*.32,.017),1.2 if grip else .38)
		_hygiene_ellipsoid(nail,Vector3(x,.046+length*(.50 if grip else .83),curl-.008),Vector3(.011,.013,.003),.5)
	_hygiene_ellipsoid(skin,Vector3(side*.038,.012,.014),Vector3(.033,.047,.030))
	_hygiene_ellipsoid(skin,Vector3(side*.052,.035,.025),Vector3(.022,.037,.024),.45)
	_hygiene_ellipsoid(skin,Vector3(side*(.042 if grip else .056),.053,.035),Vector3(.020,.028,.021),.70)
	skin.set_material(story._mat(Color("#c28b66")))
	nail.set_material(story._mat(Color("#d6ad97")))
	var mesh := ArrayMesh.new()
	skin.commit(mesh)
	nail.commit(mesh)
	_hygiene_mesh(hand,mesh)
	return hand

func _pose_brushing() -> void:
	# Lift into view, then leave the camera frustum at mouth level. Only
	# the brushing sound is heard during contact, as in real first person.
	var lift := smoothstep(0.0,.62,clock)*(1.0-smoothstep(3.08,3.65,clock))
	brush_hand.visible = clock<.62 or clock>=3.08
	brush_hand.position = Vector3(.24,-.39,-.37).lerp(Vector3(.11,-.16,.04),lift)
	brush_hand.rotation = Vector3(-.32,-.14,-.26).lerp(Vector3(-.85,0,-.80),lift)

func _pose_face_wash() -> void:
	# Two scoops: hands cup at the basin, approach the face, eyes close
	# before contact, then reopen only when the hands are withdrawing.
	var t := fmod(clock,1.85)
	var raise := smoothstep(.40,.94,t)*(1.0-smoothstep(1.25,1.74,t))
	var closed := smoothstep(.79,.94,t)*(1.0-smoothstep(1.32,1.60,t))
	var near_face := Vector3(0,-.13,-.12)
	var basin := Vector3(0,-.35,-.39)
	var center := basin.lerp(near_face,raise)
	var spread := lerpf(.045,.057,raise)
	hand_l.position = center+Vector3(-spread,0,0)
	hand_r.position = center+Vector3(spread,0,0)
	hand_l.rotation = Vector3(lerpf(-1.05,-.38,raise),.12,-.17)
	hand_r.rotation = Vector3(lerpf(-1.05,-.38,raise),-.12,.17)
	cupped_water.visible = t>.22 and t<.90
	cupped_water.position = center+Vector3(0,.035,-.043)
	cupped_water.scale = Vector3(.095,.018,.055)*smoothstep(.22,.40,t)
	story.fade.color.a = closed

func _walk(delta: float) -> void:
	var direction: Vector2 = game._read_controls()
	var move := Vector3(direction.x,0,direction.y).normalized().rotated(Vector3.UP,game.yaw)
	var speed := float(game.HOME_WALK_SPEED) if game.garage.inside else (3.6 if game.control_pressed(KEY_SHIFT) else 1.65)
	game.player.velocity.x = move.x*speed
	game.player.velocity.z = move.z*speed
	if not game.player.is_on_floor(): game.player.velocity.y -= 18.0*delta
	else: game.player.velocity.y = 0.0
	game.player.move_and_slide()
	if game.player.global_position.y< -12.0: game.garage._enter()

func handle_look(relative: Vector2) -> void:
	if cinematic(): return
	game.yaw -= relative.x*.003
	game.pitch = clampf(game.pitch-relative.y*.003,-1.05,.35)
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)

func interact() -> void:
	match phase:
		"return":
			if story._house_near():
				game.garage._enter()
				_prepare_visitor()
				phase = "rest"
				_checkpoint("bed")
				_say(0)
		"bed":
			if _near(_bed_stand(),1.5):
				phase = "sleep"
				clock = 0.0
				sleep_start = game.player.global_position
				sleep_view = game.pitch
				story.subtitle.text = ""
				story.objective.text = ""
		"brush":
			if _near(SINK,1.1): _begin_hygiene("brushing")
		"wash":
			if _near(SINK,1.1): _begin_hygiene("washing")
		"door":
			if _near(ENTRY,1.45): _open_visitor()

func _begin_hygiene(value: String) -> void:
	phase = value
	clock = 0.0
	game.player.global_position = SINK
	_face(Vector3(6.36,111.04,-4.42),-.32)
	game.avatar.rotation.y = PI*.5
	hygiene_real = not game.first_person and is_instance_valid(game.mixamo_visual) and hygiene_grip.can_reach(game.avatar)
	props.show()
	hand_l.visible = value=="washing"
	hand_r.visible = value=="washing"
	brush_hand.visible = value=="brushing"
	cupped_water.hide()
	story.fade.color.a = 0.0
	story.objective.text = ""
	story.subtitle.text = ""
	if hygiene_real:
		props.hide()
		game.avatar.show()
		if value=="brushing":
			teeth_prop.reparent(game.avatar,true)
			teeth_prop.hide()
	elif value=="brushing": _pose_brushing()
	else: _pose_face_wash()
	_play_effect(brush if value=="brushing" else water)

func _spawn_visitor() -> void:
	actor = Person.new()
	add_child(actor)
	actor.setup(810)
	_attach_visitor_visual()
	actor.remove_from_group("social_people")
	actor.remove_from_group("pedestrian_spacing")
	actor.global_position = Vector3(-.7,110.0,5.55)
	actor.rotation.y = PI

func _attach_visitor_visual() -> void:
	# Same skeletal and facial animation adapter used by the airport.
	# Albertico has his own athletic model, not an unrelated airport outfit.
	var adapter_path := "res://daniel_humanoid.gd"
	if not ResourceLoader.exists(adapter_path): return
	var adapter_script: Variant = load(adapter_path)
	if adapter_script==null: return
	var model_path := "res://characters/local/albertico.glb"
	visitor_using_custom_asset = adapter_script.available(model_path)
	if not visitor_using_custom_asset:
		push_warning("MyCity: falta el modelo deportivo local albertico.glb.")
		return
	visitor_visual = adapter_script.new()
	if not visitor_visual.call("attach_airport",actor,model_path,true,0):
		visitor_visual.free()
		visitor_visual = null
		return
	actor.scale = Vector3(.89,1.07,.89)
	# The adapter captures procedural meshes but not the fallback jersey labels.
	for child in actor.get_children():
		if child is Label3D and child.text=="23":
			child.hide()
	print("MyCity Albertico: modelo deportivo dedicado solicitado.")

# Prepare the real model while the door is still closed.
func _prepare_visitor() -> void:
	if is_instance_valid(actor): return
	_spawn_visitor()
	actor.hide()

func _open_visitor() -> void:
	phase = "visitor_enter"
	_checkpoint("visit")
	clock = 0.0
	story.objective.text = ""
	story.subtitle.text = ""
	_prepare_visitor()
	# Block the performers diagonally rather than directly behind each other.
	var original := Vector3(-.72,110.86,3.35)
	var proposed := Vector3(-1.95,110.86,3.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = game.player_shape.shape
	query.transform = Transform3D(Basis.IDENTITY,proposed)
	query.collision_mask = 1|4|8|16|32
	query.exclude = [game.player.get_rid()]
	game.player.global_position = proposed if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty() else original
	_face(actor.global_position+Vector3.UP*1.69)
	_face_protagonist(0.0,true)
	visitor_path = [Vector3(-.70,110.0,4.7),Vector3(-.70,110.0,4.15)]
	walk_index = 0

func _walk_visitor(delta: float,speed: float=1.35) -> bool:
	if walk_index>=visitor_path.size():
		actor.animate(delta,false)
		return true
	if actor.walk_to(visitor_path[walk_index],delta,speed):
		walk_index += 1
	if walk_index>=visitor_path.size():
		actor.animate(delta,false)
		return true
	return false

func _face_protagonist(delta: float,immediate: bool=false) -> void:
	var d: Vector3 = actor.global_position-game.player.global_position
	if d.x*d.x+d.z*d.z>.01:
		game.avatar.rotation.y = lerp_angle(game.avatar.rotation.y,atan2(d.x,d.z),1.0 if immediate else minf(delta*7.0,1.0))
	game.avatar.show()
	game.settle_protagonist(delta)

func _visitor_talk(delta: float) -> void:
	_face_protagonist(delta)
	actor.animate(delta,false)
	var d: Vector3 = game.player.global_position-actor.global_position
	actor.rotation.y = lerp_angle(actor.rotation.y,atan2(d.x,d.z),minf(delta*5.0,1.0))
	_face(actor.global_position+Vector3.UP*1.69)
	var talking := line>=2 and line<LINES.size() and String(LINES[line][0])=="Albertico"
	if is_instance_valid(visitor_visual) and visitor_visual.has_method("set_airport_face"):
		visitor_visual.call("set_airport_face",sin(clock*1.4)*.045,sin(clock*2.0)*.035,absf(sin(clock*8.5))*.75 if talking else 0.0)
	actor.arms[1].rotation.x = lerpf(actor.arms[1].rotation.x,-.35+.12*sin(clock*6.0) if talking else 0.0,minf(delta*5.0,1.0))

func _prepare_luggage_grips() -> void:
	var grips: Array[Node3D] = []
	for bag in story.bags:
		if is_instance_valid(bag): grips.append(bag)
	grips.sort_custom(func(a,b): return actor.to_local(a.global_position).x<actor.to_local(b.global_position).x)
	actor.set_meta("mycity_luggage_grips",grips)
	actor.set_meta("mycity_luggage_bend",0.0)
	actor.set_meta("mycity_luggage_reach",0.0)

func _take_luggage_handles() -> void:
	# Attach only at the bottom of the crouch, preserving the world pose.
	luggage_start_positions.clear()
	for bag in actor.get_meta("mycity_luggage_grips",[]):
		if not is_instance_valid(bag): continue
		bag.reparent(actor,true)
		luggage_start_positions.append(bag.position)
		handed_bags.append(bag)

func _animate_luggage_pickup(delta: float) -> void:
	# Approach and reach, hold at the handles, then stand with both cases.
	var rise := smoothstep(1.28,2.75,clock)
	var bend := smoothstep(0.0,1.08,clock)*(1.0-rise)
	var reach := smoothstep(.12,1.08,clock)
	actor.animate(delta,false)
	actor.rotation.x = 0.0
	for leg in actor.limbs: leg.rotation.x = -.86*bend
	for knee in actor.knees: knee.rotation.x = 1.58*bend
	actor.set_meta("mycity_luggage_bend",bend)
	actor.set_meta("mycity_luggage_reach",reach)
	if clock>=1.20 and handoff_index==0:
		_take_luggage_handles()
		handoff_index = 1
	for i in range(handed_bags.size()):
		var bag := handed_bags[i]
		if not is_instance_valid(bag): continue
		var side := -1.0 if i==0 else 1.0
		# The case first rises vertically, then settles beside the thigh.
		var start := luggage_start_positions[i]
		var clear_floor := smoothstep(1.28,1.82,clock)
		var settle := smoothstep(1.82,2.75,clock)
		var lifted := start+Vector3(0,.15,0)*clear_floor
		bag.position = lifted.lerp(Vector3(side*.48,.25,.10),settle)
		bag.rotation = Vector3.ZERO

func _finish_visit() -> void:
	if is_instance_valid(visit_camera): visit_camera.finish()
	game._apply_camera_mode()
	for bag in handed_bags:
		if is_instance_valid(bag): bag.queue_free()
	if is_instance_valid(actor): actor.queue_free()
	visitor_visual = null
	game.garage.set_guest_door(false)
	state.bags_given_to_albertico = true
	state.albertico_sale_pending = true
	state.morning_complete = true
	_checkpoint("done")
	phase = "done"
	marker.hide()
	props.hide()
	ambience.stop()
	story.morning_finished()

func tick(delta: float) -> void:
	clock += delta
	speech_left = maxf(0.0,speech_left-delta)
	marker.hide()
	if not cinematic(): _walk(delta)
	else: game.player.velocity = Vector3.ZERO
	match phase:
		"return":
			var house_near: bool = story._house_near()
			if not house_near: _mark(Vector3(story.home.door)+Vector3.UP*1.5,delta)
			story.subtitle.text = "[E] Entrar en casa" if house_near else "Regresa a la casa."
		"rest":
			if speech_left<=0.0:
				phase = "bed"
				_checkpoint("bed")
				_task("Acércate a la cama y descansa.")
		"bed":
			_mark(_bed_stand(),delta,1.5)
			story.subtitle.text = "[E] Acostarte" if _near(_bed_stand(),1.5) else "Ve al dormitorio."
		"sleep":
			if clock<1.0:
				game.pitch = lerpf(sleep_view,-.55,clampf(clock,0,1))
				game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
				story.fade.color.a = clampf(clock,0,1)
			elif clock<3.6:
				story.title.text = "AL DÍA SIGUIENTE..."
				story.title.show()
				if clock>2.4: _start_city()
			else:
				story.title.hide()
				game.business.life.state.minutes = 420.0
				game.business.life.state.day = int(game.business.life.state.get("day",1))+1
				game.business.life.state.fatigue = 0.0
				game.business.life.state.bed_unmade = true
				game.garage._refresh_furniture("cama")
				game.player.global_position = _bed_stand()
				_face(Vector3(-4.5,111.25,-4.1),-.10)
				story.fade.color.a = 0.0
				phase = "brush"
				_checkpoint("brush")
				_task("Ve al baño y cepíllate los dientes.")
		"brush","wash":
			_mark(SINK,delta,1.1)
			story.subtitle.text = ("[E] Cepillarte los dientes" if phase=="brush" else "[E] Lavarte la cara") if _near(SINK,1.1) else "Acércate al lavabo del baño."
		"brushing","washing":
			if not hygiene_real:
				if phase=="brushing": _pose_brushing()
				else: _pose_face_wash()
			if clock>=3.7:
				_finish_real_hygiene()
				props.hide()
				cupped_water.hide()
				story.fade.color.a = 0.0
				if phase=="brushing":
					phase = "wash"
					_checkpoint("wash")
					_task("Lávate la cara en el lavabo.")
				else:
					phase = "knock"
					clock = 0.0
					_checkpoint("door")
					_prepare_visitor()
					_play_effect(knock)
		"knock":
			if clock>1.2:
				phase = "wonder"
				_say(1)
		"wonder":
			if speech_left<=0.0:
				phase = "door"
				_task("Abre la puerta.")
		"door":
			_mark(ENTRY,delta,1.45)
			story.subtitle.text = "[E] Abrir la puerta" if _near(ENTRY,1.45) else "Alguien está tocando la puerta."
		"visitor_enter":
			if is_instance_valid(visitor_visual) and not bool(visitor_visual.get("initialized")): return
			if not actor.visible:
				game.garage.set_guest_door(true)
				actor.show()
				visit_camera.cut("wide",game.player,actor,game.play_camera)
			_face_protagonist(delta)
			_face(actor.global_position+Vector3.UP*1.69)
			if _walk_visitor(delta):
				phase = "visit"
				_say(2)
		"visit":
			_visitor_talk(delta)
			if speech_left<=0.0:
				if line<7: _say(line+1)
				else:
					phase = "handoff_walk"
					visit_camera.cut("wide",game.player,actor,game.play_camera)
					story.subtitle.text = ""
					visitor_path = [Vector3(-1.875,110.0,3.90)]
					walk_index = 0
		"handoff_walk":
			_face_protagonist(delta)
			_face(actor.global_position+Vector3.UP*1.1,-.30)
			if _walk_visitor(delta):
				phase = "handoff"
				clock = 0.0
				handoff_index = 0
				actor.rotation.y = 0.0
				_prepare_luggage_grips()
				visit_camera.cut("bags",game.player,actor,game.play_camera)
		"handoff":
			_face_protagonist(delta)
			_face(Vector3(-1.875,110.72,4.1),-.34)
			_animate_luggage_pickup(delta)
			if clock>=2.85:
				actor.set_meta("mycity_luggage_bend",0.0)
				actor.set_meta("mycity_luggage_reach",1.0)
				phase = "goodbye"
				_say(8)
		"goodbye":
			_visitor_talk(delta)
			if speech_left<=0.0:
				if line==8: _say(9)
				else:
					phase = "visitor_leave"
					visit_camera.cut("wide",game.player,actor,game.play_camera)
					visitor_path = [Vector3(-.7,110.0,4.15),Vector3(-.7,110.0,5.65)]
					walk_index = 0
		"visitor_leave":
			_face_protagonist(delta)
			_face(actor.global_position+Vector3.UP*1.35)
			var left := _walk_visitor(delta)
			for arm in actor.arms: arm.rotation.x = -.10
			if left:
				# Doorway is a logical transition between interior and city.
				_finish_visit()

# Sample the same locomotion rig used in third person. The camera-space
# proxy hands remain only as the first-person/legacy-model fallback.
func update_hygiene_animation(delta: float) -> void:
	if not hygiene_real or phase not in ["brushing","washing"]: return
	var visual: Node = game.mixamo_visual
	if not is_instance_valid(visual) or not is_instance_valid(visual.animator): return
	var animator: AnimationPlayer = visual.animator
	if not hygiene_manual:
		hygiene_callback = animator.callback_mode_process
		animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		hygiene_manual = true
	hygiene_grip.restore_pose()
	visual.tick(delta,0.0,true)
	animator.advance(delta)
	var avatar: Node3D = game.avatar
	var forward := avatar.global_basis.z.normalized()
	var right := -avatar.global_basis.x.normalized()
	var mouth: Vector3 = hygiene_grip.mouth_point(avatar)
	var rest := avatar.to_global(Vector3(-.25,-.19,.08))
	if phase=="brushing":
		# Move the actual hand and brush laterally across the teeth.
		var lift := smoothstep(0.0,.62,clock)*(1.0-smoothstep(3.08,3.65,clock))
		var brush_axis := -right
		var bristles := -forward
		var basis := Basis(brush_axis.cross(bristles).normalized(),brush_axis,bristles)
		var target := mouth-brush_axis*.142+forward*.035+right*sin(clock*19.0)*.018
		var palm: Vector3 = hygiene_grip.reach_palm(avatar,rest.lerp(target,lift),(Vector3.UP+forward*.35).normalized(),lift)
		teeth_prop.global_transform = Transform3D(basis,palm-basis*Vector3(0,.025,0))
		teeth_prop.show()
	else:
		# Scoop at the real basin, raise the right palm to the mouth twice,
		# then withdraw to the basin. Do not black out the third-person view.
		var t := fmod(clock,1.85)
		var lift := smoothstep(.40,.94,t)*(1.0-smoothstep(1.25,1.74,t))
		var basin := avatar.to_global(Vector3(-.10,.13,.40))
		var contact := mouth+forward*.035+right*sin(t*13.0)*.016
		var target := basin.lerp(contact,lift)
		hygiene_grip.reach_palm(avatar,target,forward.lerp(Vector3.UP,lift).normalized(),smoothstep(0.0,.25,clock)*(1.0-smoothstep(3.4,3.7,clock)))
	story.fade.color.a = 0.0

func _finish_real_hygiene() -> void:
	hygiene_grip.restore_pose()
	if hygiene_manual and is_instance_valid(game.mixamo_visual) and is_instance_valid(game.mixamo_visual.animator):
		game.mixamo_visual.animator.callback_mode_process = hygiene_callback
	hygiene_manual = false
	hygiene_real = false
	if is_instance_valid(teeth_prop) and teeth_prop.get_parent()!=brush_hand:
		teeth_prop.hide()
		teeth_prop.reparent(brush_hand,false)
		teeth_prop.transform = Transform3D(Basis.IDENTITY,Vector3(0,.012,.027))
		teeth_prop.show()
