extends Node3D
# A social chapter, independent of money rewards and external services.
const Person = preload("res://street_person.gd")
const Domino = preload("res://daniel_domino.gd")
const Leisure = preload("res://leisure_rules.gd")
const PartyPlay = preload("res://party_play.gd")
const Night = preload("res://daniel_night.gd")
const PartyMixamo = preload("res://party_mixamo.gd")
const InteriorCreative = preload("res://interior_creative.gd")
const LoadingScreen = preload("res://loading_screen.gd")
const GUEST_COLLISION_LAYER := 128
var entry_loading := false
var guest_colliders: Array[Dictionary] = []
var creative: InteriorCreative
var creative_wall: ShaderMaterial
var party_v5 := false
var party_v5_loaded := 0
const PARTY_ASSETS := {915:"daniel",920:"invitado_01",921:"invitado_02",922:"invitada_03",919:"invitada_01",925:"invitada_04",931:"monarca",937:"invitada_02"}
const QA_ROUTES := [
	[Vector3(-2.85,0,-2.12),Vector3(-2.85,0,-1.50)],
	[Vector3(-2.85,0,-.78),Vector3(-2.85,0,-.18)],
	[Vector3(2.85,0,-1.30),Vector3(2.85,0,-.65)],
	[Vector3(2.85,0,.55),Vector3(2.85,0,1.15)]
]
const QA_ENTRY := Vector3(0,.86,2.55)
const QA_DOOR := Vector3(0,1.05,3.70)
const QA_HOST := Vector3(-1.65,0,2.55)
const QA_DRINKS := Vector3(2.35,0,2.85)
const QA_SPEAKER := Vector3(2.65,0,-2.37)
const QA_SEATS := [Vector3(-1.20,0,-.7),Vector3(0,0,-1.90),Vector3(0,0,.50),Vector3(1.20,0,-.7)]
const QA_SEAT_HEIGHTS := [.374,.419,.395,.42]
const QA_FURNITURE_DIR := "res://characters/local/fiesta/"
# Raw local GLBs are decoded once per session, then instantiated from a
# detached template. Meshes and textures remain shared; node transforms do not.
var qa_prop_templates: Dictionary = {}
var qa_prop_cache_hits := 0
var qa_prop_imports := 0
var qa_prop_import_ms := 0

func _exit_tree() -> void:
	for template in qa_prop_templates.values():
		if is_instance_valid(template): template.free()
	qa_prop_templates.clear()
var night: Night
var food_prop: Node3D
var food_time := 0.0
var rum_model: Node3D
var food_models: Array[Node3D] = []
var music_paused := false
var music_volume := -7.0
var fallback_music: AudioStreamWAV
var social_elapsed := 0.0
var daniel_actor: Person
# QA host social routine. Sofa and open floor coordinates are room-local.
const QA_SOFA_FRONT := Vector3(-2.05,0,1.42)
const QA_SOFA_HOST := Vector3(-2.83,0,1.04)
const QA_SOFA_GUEST := Vector3(-2.83,0,1.80)
const QA_SOCIAL_HOST := Vector3(-1.83,0,1.40)
const QA_SOCIAL_GUEST := Vector3(-1.05,0,1.40)
var qa_host_phase := "approach_sofa"
var qa_host_time := 0.0
var qa_host_partner: Person
var qa_host_route: Array[Vector3] = []
var qa_partner_route: Array[Vector3] = []
var qa_last_partner := ""
var qa_host_rng := RandomNumberGenerator.new()
# Dedicated interior layer: the old position overlapped Albertico's room at (60,110,0).
# Exterior GPS, music and entrance remain tied to the saved WGS84 doorway.
const ROOM := Vector3(65,140,0)
const DANIEL_LAT := 23.1217265
const DANIEL_LON := -82.3672583
const HOUSE_LOCATION_VERSION := 1
const TRACKS := ["01_fuego","02_my_oxygen","03_reggaeton_fiesta","04_music_box","05_tumbao","06_old_school_salsa","07_rumba","08_afro_cuban","09_bailando","10_bajo_la_luna","11_latin_games","12_urban_latin_reggaeton"]
# Initial rhythm-game tempos, adjustable after listening to the real audio.
const TEMPOS := [95,95,100,92,108,100,110,105,125,125,95,95]
const TRACK_TITLES := ["Fuego","My Oxygen","Reggaeton Fiesta","Music Box","Cuban Tumbao","Old School Salsa","Tumbao Rumba","Afro-Cuban Latin Salsa","Bailando en tu Piel","Bajo la Luna Bailando","Latin Games","Urban Latin Reggaeton"]
var game
var world
var business
var state: Dictionary
var inside := false
var interaction_after := 0
const ENTRY_GRACE_MS := 650
var preview_pending := false
var preview_inside := false
var preview_humans := false
var human_fps: Label
var preview_enabled := false
var entry_requested := false
var entry_settle_frames := 0
var previous_first := false
var room: Node3D
var marker: Node3D
var speaker: AudioStreamPlayer3D
var exterior: AudioStreamPlayer3D
var dancers: Array[Dictionary] = []
var track := 0
var call_wait := 0.0
var elapsed := 0.0
var dance_time := 0.0
var dance_hits := 0
var dance_attempts := 0
var dance_active := false
var rhythm_singing := false
var exterior_retry := 0.0
var beat_label: Label
var next_tap := 0.0
var smoking := 0.0
var cigarette: Node3D
var drink_prop: Node3D
var drink_time := 0.0
var play: PartyPlay
var guests: Array[Dictionary] = []
var party_lights: Array[Light3D] = []
var event_clock := 0.0
var power_cut := false
var quiet_music := false
var party_event := ""
var guest_clock := 0.0
var last_phase := -1
var event_cursor := 0
var event_order: Array[String] = []
var escort: Person
var guest_nav := AStarGrid2D.new()
var party_photo: Node3D
var gathering := "Reunión entre amigos"

func setup(controller) -> void:
	game = controller
	world = game.cuba_world
	business = game.business
	var life: Dictionary = business.ledger.life_data
	if not life.has("daniel_party"): life.daniel_party = {"stage":0,"activities":{},"drinks":0,"domino":{},"contacts":{},"track":0}
	state = life.daniel_party
	var args := OS.get_cmdline_user_args()
	party_v5 = args.has("--test-fiesta-v5")
	preview_humans = args.has("--test-humans") or party_v5
	if party_v5:
		# Launcher isolates user://. Reset only the QA mission state.
		state.clear()
		state.merge({"stage":2,"activities":{},"drinks":0,"domino":{},"contacts":{},"track":0,"night_phase":"party","gathering":"Reunión entre amigos"})
		var point: Vector3 = world.geography.project(DANIEL_LAT,DANIEL_LON)
		state.house = {"x":point.x,"y":point.y,"z":point.z}
		state.house_location_version = HOUSE_LOCATION_VERSION
		business.life.state.minutes = 1320.0
	preview_inside = args.has("--test-daniel-inside") or preview_humans
	preview_enabled = (preview_inside or args.has("--test-daniel-house")) and game.adaptation_mode
	preview_pending = preview_enabled
	night = Night.new()
	add_child(night)
	night.setup(self)
	if not state.has("rum_servings"): state.rum_servings = 6
	if not state.has("food_servings"): state.food_servings = 8
	if not state.has("gathering"): state.gathering = "Reunión entre amigos"
	if not state.has("domino_match"): state.domino_match = {"ours":0,"theirs":0,"hands":0}
	play = PartyPlay.new()
	add_child(play)
	play.setup(self)
	track = posmod(int(state.get("track",0)),TRACKS.size())
	marker = Node3D.new()
	add_child(marker)
	business._arrow(marker,Vector3.UP*2.2,Color("#d5a6ff"))
	marker.hide()
	exterior = AudioStreamPlayer3D.new()
	add_child(exterior)
	exterior.max_distance = 26.0
	exterior.unit_size = 4.0
	exterior.volume_db = -16.0
	exterior.attenuation_filter_cutoff_hz = 1300.0
	exterior.finished.connect(_next_track)
	# Reenter the house after restart; never restore the player into an unloaded room.
	if party_v5:
		preview_pending = false
		entry_requested = true
		return
	if int(state.stage)>=2 and not night.active() and _find_house():
		if int(state.stage)==2: _target(false)
		else: exterior.global_position = _house()+Vector3.UP

func _save() -> void:
	if not party_v5: business.ledger.save_game()

func completed() -> bool:
	return int(state.stage)>=3

func _ready_for_call() -> bool:
	return game.carlos_mission._stage()==5 and bool(game.garage.state.get("wheel_tutorial",false))

func _busy() -> bool:
	return game.driving or game.taxi_riding or game.bus_riding or game.garage.riding or game.building_mode or game.carlos_mission.inside or (game.arrival_story!=null and game.arrival_story.active())

func _house() -> Vector3:
	var row: Dictionary = state.get("house",{})
	return Vector3(float(row.get("x",INF)),float(row.get("y",0)),float(row.get("z",INF)))

func _find_house() -> bool:
	if _house().is_finite() and int(state.get("house_location_version",0))==HOUSE_LOCATION_VERSION: return true
	# Fixed WGS84 cursor location chosen by the player in the map editor.
	var preferred: Vector3 = world.geography.project(DANIEL_LAT,DANIEL_LON)
	var q := Vector2(preferred.x,preferred.z)
	var footprints: Array = []
	for item in world.geography.footprints_near(preferred,18.0):
		if Geometry2D.is_point_in_polygon(q,item.poly): footprints.append(item.poly)
	var best := INF
	var selected := Vector3.INF
	for entry in world.npc_doorways:
		if String(entry.get("kind",""))!="home": continue
		var door: Vector3 = entry.threshold
		var distance := Vector2(door.x-preferred.x,door.z-preferred.z).length()
		if distance>18.0: continue
		var normal: Vector3 = entry.normal
		var inner := door-normal*.65
		var belongs := false
		for poly in footprints:
			if Geometry2D.is_point_in_polygon(Vector2(inner.x,inner.z),poly):
				belongs = true
				break
		if not footprints.is_empty() and not belongs: continue
		if footprints.is_empty() and distance>10.0: continue
		var site: Dictionary = game.carlos_mission._door_data(entry)
		if site.is_empty(): continue
		var point: Vector3 = site.p
		var score := point.distance_to(preferred)
		if score<best:
			best = score
			selected = point
	if not selected.is_finite():
		state.erase("house")
		state.erase("house_location_version")
		_save()
		print("MyCity Daniel: no se encontró una entrada residencial válida para ",DANIEL_LAT,", ",DANIEL_LON)
		return false
	state.house = {"x":selected.x,"y":selected.y,"z":selected.z}
	state.house_location_version = HOUSE_LOCATION_VERSION
	_save()
	return true

func _target(gps: bool = true) -> void:
	var p := _house()
	if not p.is_finite(): return
	marker.global_position = p
	marker.show()
	exterior.global_position = p+Vector3.UP
	if gps: game.garage._set_waypoint(p,"Casa de Daniel")

func objective() -> String:
	if night.active(): return night.objective()
	match int(state.stage):
		1: return "Responde la llamada de Daniel."
		2:
			if inside: return "Disfruta la fiesta · "+str(state.activities.size())+" actividades"
			return "Visita la casa de Daniel."
	return ""

func open_call() -> void:
	if night.active():
		business._notify(night.objective())
		return
	if int(state.stage)==0 and not _ready_for_call(): return
	business._open("Daniel", "Asere, ¿qué bolá? Hace rato que no nos vemos. Llégate a mi casa." if not completed() else "¡Mano! Cuando quieras, ven a jugar dominó o pasar el rato.")
	if int(state.stage)<2: business._button("Dale, mándame la ubicación",_accept)
	else:
		business._button("Marcar casa de Daniel",_mark_home)
		if completed(): business._button("Organizar otra reunión",_gathering_menu)
	business._button("Ahora no",business.close)

func _accept() -> void:
	if not _find_house():
		business._notify("No encontramos una entrada libre. Puedes llamar a Daniel de nuevo.")
		business.close()
		return
	state.stage = 2
	business.ledger.add_message("Daniel","Te espero en casa, mano. Ven cuando puedas.")
	_target()
	_save()
	business.close()

func _gathering_menu() -> void:
	business._open("Volver a compartir","Puedes organizar otras reuniones en casa de Daniel, sin repetir la recompensa de la misión.")
	for kind in ["Reunión entre amigos","Cumpleaños","Reunión familiar","Torneo de dominó"]:
		business._button(kind,_schedule_gathering.bind(kind))
	business._button("Volver",open_call)

func _schedule_gathering(kind: String) -> void:
	if not completed(): return
	state.gathering = kind
	state.gathering_pending = true
	business.ledger.add_message("Daniel","¡Dale! Organizamos "+kind.to_lower()+" en casa. Ven cuando puedas.")
	_mark_home()

func _mark_home() -> void:
	if _find_house(): _target()
	_save()
	business.close()

func _test_start() -> void:
	preview_pending = false
	if night.active() or int(state.stage)<2:
		business._notify("Prueba Daniel: necesitas una partida con su visita desbloqueada y sin arresto activo.")
		print("MyCity prueba Daniel: visita no desbloqueada o arresto activo.")
		return
	if not _find_house():
		business._notify("No se encontró el portal de Daniel.")
		return
	var at := _house()
	# Find a safe standing position near the saved residential doorway.
	var destination := Vector3.INF
	var offsets: Array[Vector3] = [Vector3.ZERO,Vector3(.45,0,0),Vector3(-.45,0,0),Vector3(0,0,.45),Vector3(0,0,-.45),Vector3(.8,0,.8),Vector3(-.8,0,-.8)]
	for offset in offsets:
		var ground: Dictionary = game.carlos_mission._ground(at+offset)
		if ground.is_empty(): continue
		var candidate: Vector3 = Vector3(ground.p)+Vector3.UP*.86
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = game.player_shape.shape
		query.transform = Transform3D(Basis.IDENTITY,candidate)
		query.collision_mask = 1|4|8|32
		query.exclude = [game.player.get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
			destination = candidate
			break
	if not destination.is_finite() and not preview_inside:
		business._notify("Portal ocupado. Usa --test-daniel-inside para probar directamente.")
		print("MyCity prueba Daniel: sin posición exterior libre.")
		return
	business.close()
	# This opt-in QA launch changes position only. It does not reset or grant
	# missions, money or inventory. Existing hand items are retained.
	if game.garage.inside:
		game.garage.inside = false
		game.garage._stop_home_paint()
	game.player.velocity = Vector3.ZERO
	game.interact_requested = false
	game.context_requested = false
	game.cargo_requested = false
	game.reset_requested = false
	game.first_person = true
	if preview_inside:
		entry_requested = true
		print("MyCity prueba Daniel: entrada directa al interior solicitada.")
		return
	game.player.global_position = destination
	var closest := INF
	var toward := Vector3.FORWARD
	for entry in world.npc_doorways:
		if String(entry.get("kind",""))!="home": continue
		var door: Vector3 = entry.threshold
		var distance := door.distance_to(at)
		if distance<closest:
			closest = distance
			toward = door-destination
	if toward.length_squared()>.01: game.yaw = atan2(-toward.x,-toward.z)
	game.pitch = 0.0
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game._apply_camera_mode()
	_target(false)
	game.begin_home_exit_loading()
	business._notify("Prueba Daniel: estás frente a su casa. Pulsa E para entrar.")
	print("MyCity prueba Daniel: posición exterior=",destination," | portal=",at)

func _looking_towards(target: Vector3) -> bool:
	var camera: Camera3D = game.play_camera
	var direction: Vector3 = target-camera.global_position
	direction.y = 0.0
	var forward: Vector3 = -camera.global_basis.z
	forward.y = 0.0
	return direction.length_squared()>.01 and forward.length_squared()>.01 and direction.normalized().dot(forward.normalized())>.45

func action_text() -> String:
	if night.active(): return night.action()
	if inside:
		if play.active(): return play.hint()
		var p: Vector3 = game.player.global_position-ROOM
		if party_v5:
			if p.z < -2.9: return ""
			if p.distance_to(QA_ENTRY)<1.35 and _looking_towards(ROOM+QA_DOOR): return "[E] Salir de casa de Daniel"
			# In the compact room select the closest object, not the first broad radius.
			var targets: Array[Vector3] = [Vector3(0,.86,-.7),QA_SPEAKER+Vector3.UP*.86,QA_DRINKS+Vector3.UP*.86,QA_HOST+Vector3.UP*.86]
			var distances: Array[float] = [2.05,1.30,1.45,1.35]
			var actions := ["[E] Jugar dominó","[E] Equipo de música","[E] Bebidas y comida","[E] Conversar con Daniel"]
			var nearest := -1
			var best := INF
			for i in range(targets.size()):
				var distance := p.distance_to(targets[i])
				if distance<distances[i] and distance<best:
					best = distance
					nearest = i
			if nearest==1 and power_cut: return "[E] Conectar batería de respaldo"
			if nearest==1 and party_event=="Vecino pide bajar el volumen": return "[E] Bajar volumen por el vecino"
			if nearest>=0: return actions[nearest]
			return "[F] Conversar con invitados"
		if p.distance_to(Vector3(0,.86,5.1))<1.65 and _looking_towards(ROOM+Vector3(0,1.1,5.72)):
			if is_instance_valid(escort): return "[E] Acompañar al invitado hasta la puerta"
			return "[E] Salir de casa de Daniel"
		if p.distance_to(Vector3(0,.86,-.7))<2.2: return "[E] Jugar dominó"
		if p.distance_to(Vector3(3,.86,-3.2))<2.4:
			if power_cut: return "[E] Conectar batería de respaldo"
			if party_event=="Vecino pide bajar el volumen": return "[E] Bajar volumen por el vecino"
			return "[E] Equipo de música"
		if p.distance_to(Vector3(3,.86,2.5))<2.2: return "[E] Bebidas y comida"
		if p.distance_to(Vector3(-3,.86,2.8))<2.2: return "[E] Conversar con Daniel"
		if p.distance_to(Vector3(-3,.86,-3.0))<2.0: return "[E] Bailar · [F] Invitar / conversar"
		return "[F] Invitar / conversar"
	if int(state.stage)>=2 and _house().is_finite() and not _busy() and not game.garage.inside and game.player.global_position.distance_to(_house()+Vector3.UP*.86)<2.8:
		return "[E] Entrar a casa de Daniel"
	return ""

func interact() -> bool:
	if night.active(): return night.interact()
	if inside and Time.get_ticks_msec()<interaction_after: return true
	var action := action_text()
	if action.is_empty(): return false
	if play.active(): return true
	if not inside:
		if game.garage._free_hands() or preview_enabled:
			entry_requested = true
			game.player.velocity = Vector3.ZERO
		else:
			business._notify("Deja o guarda el objeto que llevas antes de entrar a casa de Daniel.")
			print("MyCity Daniel: entrada bloqueada por manos ocupadas.")
	elif action.contains("Acompañar"): _finish_escort()
	elif action.contains("batería") or action.contains("Bajar volumen por"): _resolve_event()
	elif action.contains("Salir"): _leave()
	elif action.contains("dominó"): play.begin_domino()
	elif action.contains("música"): _music_menu()
	elif action.contains("Bebidas"): _drink_menu()
	elif action.contains("Daniel"): _daniel_menu()
	elif action.begins_with("[E] Bailar"): play.begin_dance(false)
	elif party_v5: _social_menu()
	return true

func _solid(p: Vector3,size: Vector3,color: Color,finish: Material = null) -> void:
	var body := StaticBody3D.new()
	room.add_child(body)
	body.position = p
	var surface: MeshInstance3D = business._box(body,Vector3.ZERO,size,color)
	if finish!=null: surface.material_override = finish
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

func _label(value: String,p: Vector3) -> void:
	business._label(room,value,p)

func _qa_prop_instance(name_value: String) -> Node3D:
	var path := QA_FURNITURE_DIR+name_value+".glb"
	if not FileAccess.file_exists(path): return null
	if qa_prop_templates.has(path):
		var cached := qa_prop_templates[path] as Node3D
		if is_instance_valid(cached):
			qa_prop_cache_hits += 1
			return cached.duplicate() as Node3D
	var started := Time.get_ticks_msec()
	var doc := GLTFDocument.new()
	var data := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path),data)!=OK: return null
	var obj := doc.generate_scene(data) as Node3D
	if obj==null: return null
	_qa_disable_import_collisions(obj)
	qa_prop_templates[path] = obj
	qa_prop_imports += 1
	qa_prop_import_ms += Time.get_ticks_msec()-started
	return obj.duplicate() as Node3D

func _qa_asset(name_value: String,p: Vector3,angle: float = 0.0,y_scale: float = 1.0) -> bool:
	var obj := _qa_prop_instance(name_value)
	if obj==null: return false
	room.add_child(obj)
	obj.position = p
	obj.rotation.y = angle
	obj.scale.y = y_scale
	# QA furniture uses only the explicit collision shapes below.
	_qa_disable_import_collisions(obj)
	if name_value=="silla_domino": _qa_chair_materials(obj)
	return true

func _qa_chair_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var item := node as MeshInstance3D
		if item.mesh!=null:
			for i in range(item.mesh.get_surface_count()):
				var original := item.get_active_material(i) as StandardMaterial3D
				if original==null:
					var wood := StandardMaterial3D.new()
					wood.albedo_color = Color("#806249")
					wood.roughness = .85
					item.set_surface_override_material(i,wood)
				else:
					var c := original.albedo_color
					if minf(c.r,minf(c.g,c.b))>.60:
						var wood := original.duplicate() as StandardMaterial3D
						wood.albedo_color = Color("#927155")
						wood.roughness = .85
						item.set_surface_override_material(i,wood)
	for child in node.get_children(): _qa_chair_materials(child)

# Imported furniture is fitted to a real-world footprint, even if the GLB
# has a non-metric scale or its origin is not on the floor.
func _qa_mesh_bounds(node: Node3D,transform_from_root: Transform3D) -> AABB:
	var bounds := AABB()
	var found := false
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null:
			bounds = transform_from_root * mesh_node.get_aabb()
			found = true
	for child in node.get_children():
		if not child is Node3D: continue
		var item := child as Node3D
		var part := _qa_mesh_bounds(item,transform_from_root*item.transform)
		if not part.has_volume(): continue
		bounds = bounds.merge(part) if found else part
		found = true
	return bounds

func _qa_disable_import_collisions(node: Node) -> void:
	if node is CollisionObject3D:
		var body := node as CollisionObject3D
		body.collision_layer = 0
		body.collision_mask = 0
	for child in node.get_children(): _qa_disable_import_collisions(child)

# Retain the original GLB textures; softly lift dark materials and existing LEDs.
func _qa_speaker_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var item := node as MeshInstance3D
		if item.mesh!=null:
			for i in range(item.mesh.get_surface_count()):
				var original := item.get_active_material(i) as StandardMaterial3D
				if original==null: continue
				var lit := original.duplicate() as StandardMaterial3D
				lit.metallic = minf(lit.metallic,.35)
				lit.roughness = maxf(lit.roughness,.38)
				if lit.emission_enabled:
					lit.emission_energy_multiplier = maxf(lit.emission_energy_multiplier,.65)
				else:
					lit.emission_enabled = true
					lit.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
					lit.emission = lit.albedo_color
					lit.emission_texture = lit.albedo_texture
					lit.emission_energy_multiplier = .30
				item.set_surface_override_material(i,lit)
	for child in node.get_children(): _qa_speaker_materials(child)

func _qa_fitted_asset(name_value: String,p: Vector3,limit: Vector3,align_long: bool = false,rotation_y: float = 0.0,solid: bool = true,exact_size: bool = false) -> bool:
	var obj := _qa_prop_instance(name_value)
	if obj==null: return false
	var bounds := _qa_mesh_bounds(obj,obj.transform)
	if not bounds.has_volume():
		obj.free()
		return false
	var fit := Node3D.new()
	fit.name = name_value
	room.add_child(fit)
	fit.add_child(obj)
	_qa_disable_import_collisions(obj)
	if name_value=="equipo_musica_daniel": _qa_speaker_materials(obj)
	if align_long and (bounds.size.x>bounds.size.z)!=(limit.x>limit.z):
		var turn := Basis(Vector3.UP,PI*.5)
		obj.transform = Transform3D(turn,Vector3.ZERO)*obj.transform
		bounds = _qa_mesh_bounds(obj,obj.transform)
	var factor := minf(limit.x/bounds.size.x,minf(limit.y/bounds.size.y,limit.z/bounds.size.z))
	# The domino tabletop must match its existing rack and chain coordinates.
	var fitted_scale := limit/bounds.size if exact_size else Vector3.ONE*factor
	fit.scale = fitted_scale
	fit.rotation.y = rotation_y
	var bottom_center := Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	var extent := bounds.size*fitted_scale
	# Bathroom partition ends at x=.61. At a quarter turn, model depth
	# becomes world X; anchor its back to the wall instead of guessing a center.
	if name_value=="lavamanos_daniel":
		p.x = .61+extent.z*.5+.004
	fit.position = p-(bottom_center*fitted_scale).rotated(Vector3.UP,rotation_y)
	# One predictable inset collider instead of imported invisible hitboxes.
	var collision_size := Vector3(maxf(.05,extent.x-.04),minf(extent.y,.95),maxf(.05,extent.z-.04))
	var body: StaticBody3D
	if solid: body = _qa_collision(p+Vector3.UP*collision_size.y*.5,collision_size,rotation_y)
	# Keep gameplay-critical seating, domino racks and music anchors fixed in V1.
	if name_value in ["cama_daniel","lavamanos_daniel","espejo_daniel","inodoro_daniel"]:
		fit.set_meta("creative_asset",name_value)
		if body!=null: fit.set_meta("creative_body",body)
	print("MyCity furniture: ",name_value," | fitted ",extent)
	return true

func _qa_collision(p: Vector3,size: Vector3,angle: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	room.add_child(body)
	body.position = p
	body.rotation.y = angle
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body

# Compact neighborhood home: real partitions, walkable doorways and furnished rooms.
# Shared procedural finishes: subtle plaster variation and worn ceramic tiles.
func _qa_house_finish(tint: Color,tiles: bool) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform vec4 base_tint : source_color;
uniform bool tiled = false;
uniform int wall_style = 0;
uniform sampler2D wall_image : source_color, filter_linear_mipmap, repeat_enable;
uniform float wall_image_width = 1.6;
varying vec3 world_pos;
float hash2(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash2(i),hash2(i+vec2(1,0)),f.x),mix(hash2(i+vec2(0,1)),hash2(i+vec2(1,1)),f.x),f.y);
}
void vertex() { world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
	vec2 uv=vec2(world_pos.x+world_pos.z,world_pos.y);
	if (tiled) { uv=world_pos.xz; }
	float cloud=noise2(uv*3.8);
	float grain=noise2(uv*48.0);
	vec3 paint=base_tint.rgb*(0.84+0.22*cloud+0.12*grain);
	if (tiled) {
		vec2 cell=uv/.42;
		vec2 edge=min(fract(cell),1.0-fract(cell));
		float joint=smoothstep(.003,.018,min(edge.x,edge.y));
		paint*=0.87+0.23*hash2(floor(cell));
		paint=mix(vec3(.23,.19,.15),paint,joint);
		paint+=vec3(.045)*smoothstep(.78,.96,noise2(uv*95.0));
		ROUGHNESS=.53+grain*.16;
	} else {
		float wear=smoothstep(.83,.96,noise2(uv*5.0)*.72+noise2(uv*13.0)*.28);
		float near_floor=1.0-smoothstep(.10,.95,world_pos.y-140.0);
		paint=mix(paint,vec3(.40,.35,.28),wear*(.35+near_floor*.45));
		paint*=1.0-near_floor*.10;
		if (wall_style==4) {
			// Mirror neighboring panels to avoid abrupt horizontal seams.
			float u=1.0-abs(mod(uv.x/wall_image_width,2.0)-1.0);
			float v=1.0-clamp((world_pos.y-140.0)/2.86,0.0,1.0);
			paint=texture(wall_image,vec2(u,v)).rgb;
		} else if (wall_style==1) {
			paint=base_tint.rgb*(.97+.04*grain);
		} else if (wall_style>=2) {
			vec2 unit=wall_style==2 ? vec2(.40,.20) : vec2(.23,.075);
			vec2 cell=uv/unit;
			cell.x+=.5*mod(floor(cell.y),2.0);
			vec2 edge=min(fract(cell),1.0-fract(cell));
			float seam=smoothstep(.025,.065,min(edge.x,edge.y));
			paint=base_tint.rgb*(.77+.25*hash2(floor(cell))+.12*grain);
			paint=mix(base_tint.rgb*.56,paint,seam);
		}
		ROUGHNESS=.88;
	}
	ALBEDO=paint;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("base_tint",tint)
	mat.set_shader_parameter("tiled",tiles)
	return mat

# Recessed timber shutters; a dark backing represents the exterior at night.
func _qa_wood_window() -> void:
	var wood := Color("#91643f")
	var dark_wood := Color("#62432e")
	var metal := Color("#343638")
	var x := 3.40
	var y := 1.82
	var z := .55
	# Recessed opening with a neutral night backing behind the iron grille.
	business._box(room,Vector3(x+.11,y,z),Vector3(.025,1.34,1.50),Color("#263541"))
	for side in [-1.0,1.0]:
		business._box(room,Vector3(x-.025,y,z+side*.715),Vector3(.17,1.34,.07),wood)
		business._box(room,Vector3(x-.025,y+side*.635,z),Vector3(.17,.07,1.50),wood)
	business._box(room,Vector3(x-.09,y-.67,z),Vector3(.22,.045,1.52),dark_wood)
	for bar in [-.48,-.24,0.0,.24,.48]:
		business._box(room,Vector3(x+.015,y,z+bar),Vector3(.014,1.20,.014),metal)
	for row in [-.32,.32]:
		business._box(room,Vector3(x+.015,y+row,z),Vector3(.014,.016,1.36),metal)
	# Thin timber shutters folded outward from the opening against the wall.
	for side in [-1.0,1.0]:
		var shutter := Node3D.new()
		room.add_child(shutter)
		shutter.position = Vector3(x-.105,y,z+side*.74)
		shutter.rotation.y = side*.10
		business._box(shutter,Vector3(0,0,side*.33),Vector3(.035,1.23,.66),dark_wood)
		for edge in [.035,.625]:
			business._box(shutter,Vector3(-.021,0,side*edge),Vector3(.022,1.23,.055),wood)
		for row in [-.58,0.0,.58]:
			business._box(shutter,Vector3(-.025,row,side*.33),Vector3(.026,.065,.62),wood)
		for i in range(12):
			var slat: MeshInstance3D = business._box(shutter,Vector3(-.028,-.52+float(i)*.095,side*.33),Vector3(.045,.062,.55),wood.lightened(float(i%3)*.025))
			slat.rotation.z = -.32
		for row in [-.43,.43]:
			business._box(room,Vector3(x-.115,y+row,z+side*.745),Vector3(.035,.065,.075),metal)

func _qa_house_shell() -> void:
	var plaster := Color("#83a9b6")
	var trim := Color("#674329")
	var floor_color := Color("#a57d58")
	var wall_finish := _qa_house_finish(plaster,false)
	creative_wall = wall_finish
	var floor_finish := _qa_house_finish(floor_color,true)
	_solid(Vector3(0,-.10,-1.1),Vector3(6.8,.20,9.8),floor_color,floor_finish)
	# Door from the kitchen into Daniel's separate bedroom.
	for section in [Vector2(-6.0,-4.65),Vector2(-3.45,3.8)]:
		_solid(Vector3(-3.4,1.43,(section.x+section.y)*.5),Vector3(.16,2.86,section.y-section.x),plaster,wall_finish)
	_solid(Vector3(-3.4,2.50,-4.05),Vector3(.16,.72,1.20),plaster,wall_finish)
	for edge in [-4.65,-3.45]:
		business._box(room,Vector3(-3.4,1.05,edge),Vector3(.21,2.10,.045),trim)
	business._box(room,Vector3(-3.4,2.10,-4.05),Vector3(.21,.06,1.20),trim)
	_solid(Vector3(-5.0,-.10,-4.45),Vector3(3.2,.20,3.10),floor_color,floor_finish)
	_solid(Vector3(-6.60,1.43,-4.45),Vector3(.16,2.86,3.10),plaster,wall_finish)
	for z in [-5.92,-2.98]:
		_solid(Vector3(-5.0,1.43,z),Vector3(3.2,2.86,.16),plaster,wall_finish)
	_solid(Vector3(-5.0,2.88,-4.45),Vector3(3.2,.14,3.10),Color("#c5bba9"))
	for section in [Vector2(-6.0,-.20),Vector2(1.30,3.8)]:
		_solid(Vector3(3.4,1.43,(section.x+section.y)*.5),Vector3(.16,2.86,section.y-section.x),plaster,wall_finish)
	_solid(Vector3(3.4,.575,.55),Vector3(.16,1.15,1.50),plaster,wall_finish)
	_solid(Vector3(3.4,2.675,.55),Vector3(.16,.37,1.50),plaster,wall_finish)
	_qa_collision(Vector3(3.4,1.82,.55),Vector3(.16,1.34,1.50))
	_qa_wood_window()
	_solid(Vector3(0,1.43,-5.92),Vector3(6.8,2.86,.16),plaster,wall_finish)
	_solid(Vector3(0,1.43,3.72),Vector3(6.8,2.86,.16),plaster,wall_finish)
	_solid(Vector3(0,2.88,-1.1),Vector3(6.8,.14,9.8),Color("#c5bba9"))
	business._box(room,QA_DOOR+Vector3(0,0,-.11),Vector3(1.05,2.10,.08),Color("#77584c"))
	for x in [-.26,.26]:
		for y in [-.55,.48]:
			business._box(room,QA_DOOR+Vector3(x,y,-.157),Vector3(.43,.88,.018),Color("#68452e"))
			business._box(room,QA_DOOR+Vector3(x,y,-.171),Vector3(.36,.80,.015),Color("#8c603b"))
	for x in [-.56,.56]:
		business._box(room,QA_DOOR+Vector3(x,0,-.16),Vector3(.075,2.17,.12),trim)
	business._box(room,QA_DOOR+Vector3(0,1.10,-.16),Vector3(1.18,.075,.12),trim)
	business._box(room,QA_DOOR+Vector3(.37,-.05,-.17),Vector3(.06,.05,.07),Color("#c7a16d"))
	# The decorative door projects inward from the structural wall; its
	# actual front surface must also stop the third-person camera.
	_qa_collision(Vector3(0,1.10,3.56),Vector3(1.20,2.20,.15))
	# Back partition: kitchen opening x=-1.85..-.65; bathroom opening x=1.1..2.1.
	for section in [Vector2(-3.32,-1.85),Vector2(-.65,1.10),Vector2(2.10,3.32)]:
		_solid(Vector3((section.x+section.y)*.5,1.43,-2.90),Vector3(section.y-section.x,2.86,.12),plaster,wall_finish)
	for doorway in [Vector2(-1.25,1.20),Vector2(1.60,1.0)]:
		_solid(Vector3(doorway.x,2.50,-2.90),Vector3(doorway.y,.72,.12),plaster,wall_finish)
		for edge in [-1.0,1.0]:
			business._box(room,Vector3(doorway.x+edge*doorway.y*.5,1.05,-2.90),Vector3(.045,2.10,.17),trim)
		business._box(room,Vector3(doorway.x,2.10,-2.90),Vector3(doorway.y,.06,.17),trim)
	_solid(Vector3(.55,1.43,-4.45),Vector3(.12,2.86,3.0),plaster,wall_finish)
	# Open bathroom door leaf sits against the interior side, outside the walking opening.
	business._box(room,Vector3(2.10,1.04,-3.36),Vector3(.055,2.08,.86),trim)
	_qa_collision(Vector3(2.10,1.04,-3.36),Vector3(.055,2.08,.86))
	# Modest tiled floors, with no raised collision lip.
	for x in range(13):
		for z in range(6):
			var shade := Color("#c4c0af") if (x+z)%2==0 else Color("#b9b4a2")
			business._box(room,Vector3(-3.12+float(x)*.50,.005,-3.16-float(z)*.46),Vector3(.492,.010,.452),shade)
	for x in [-3.30,3.30]:
		business._box(room,Vector3(x,.055,.39),Vector3(.025,.11,6.54),trim)
	for z in [-2.82,3.62]:
		if z>0: business._box(room,Vector3(0,.055,z),Vector3(6.60,.11,.025),trim)

func _qa_wet_floor() -> void:
	# Wet-room floor, no raised tray, shower head or curtain rail.
	var stain := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.55,.85)
	stain.mesh = plane
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
void fragment() {
	vec2 p=UV*2.0-1.0;
	float edge=1.0-smoothstep(.22,.97,length(p));
	float n=sin(UV.x*48.0+sin(UV.y*29.0))*sin(UV.y*53.0+sin(UV.x*21.0));
	float mottled=smoothstep(-.35,.7,n);
	ALBEDO=mix(vec3(.21,.23,.15),vec3(.12,.17,.09),mottled);
	ROUGHNESS=.52;
	ALPHA=edge*(.12+.33*mottled);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	stain.material_override = mat
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(stain)
	stain.position = Vector3(2.42,.012,-5.42)
	business._box(room,Vector3(2.42,.015,-5.42),Vector3(.13,.008,.13),Color("#595852"))
	for i in range(5):
		business._box(room,Vector3(2.38+float(i)*.02,.020,-5.42),Vector3(.008,.002,.09),Color("#272b28"))

func _qa_ceiling_lamp(p: Vector3,label: String,energy: float = .85,reach: float = 4.5) -> void:
	# One selectable fixture owns its light; no detached ceiling hotspot.
	var root := Node3D.new()
	room.add_child(root)
	root.position = p
	root.set_meta("creative_asset",label)
	var base := MeshInstance3D.new()
	var mount := CylinderMesh.new()
	mount.top_radius = .105
	mount.bottom_radius = .105
	mount.height = .035
	base.mesh = mount
	base.material_override = business._mat(Color("#d9d4c9"))
	root.add_child(base)
	base.position.y = .035
	var fixture := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = .105
	mesh.height = .10
	fixture.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#eee5d1")
	mat.emission_enabled = true
	mat.emission = Color("#fff0d8")
	mat.emission_energy_multiplier = energy*.45
	fixture.material_override = mat
	fixture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fixture)
	var lamp := SpotLight3D.new()
	root.add_child(lamp)
	lamp.position.y = -.06
	lamp.rotation.x = -PI*.5
	lamp.light_color = Color("#fff0d8")
	lamp.light_energy = energy
	lamp.spot_range = reach
	lamp.spot_angle = 76.0
	lamp.spot_attenuation = .8
	lamp.spot_angle_attenuation = .6
	lamp.shadow_enabled = false
	root.set_meta("creative_light",lamp)
	root.set_meta("creative_light_material",mat)
	party_lights.append(lamp)

func _qa_home_details() -> void:
	var wood := Color("#756049")
	var cream := Color("#d8d3c1")
	var metal := Color("#8c9290")
	var dark := Color("#414547")
	# Living-room sofa along the side wall, leaving a walking strip beside the table.
	if not _qa_fitted_asset("mueble_daniel",Vector3(-2.93,0,1.42),Vector3(.75,1.10,1.75),true):
		_solid(Vector3(-2.98,.22,1.42),Vector3(.68,.44,1.60),wood)
		business._box(room,Vector3(-3.20,.59,1.42),Vector3(.21,.70,1.60),Color("#777c65"))
		for z in [1.04,1.80]:
			business._box(room,Vector3(-2.92,.47,z),Vector3(.55,.17,.74),Color("#98967e"))
		for z in [.64,2.20]:
			business._box(room,Vector3(-2.98,.55,z),Vector3(.68,.24,.12),Color("#777c65"))
	# Private bedroom; a full-size bed and small bedside table.
	if not _qa_fitted_asset("cama_daniel",Vector3(-5.57,0,-4.67),Vector3(1.45,1.00,2.00),true):
		_solid(Vector3(-5.57,.22,-4.67),Vector3(1.40,.44,1.98),wood)
		business._box(room,Vector3(-5.57,.51,-4.67),Vector3(1.36,.16,1.94),cream)
		business._box(room,Vector3(-5.57,.65,-5.50),Vector3(1.38,.90,.075),wood)
		business._box(room,Vector3(-5.57,.64,-5.28),Vector3(.70,.10,.34),Color("#ebe3d4"))
	_solid(Vector3(-4.45,.27,-5.55),Vector3(.44,.54,.43),wood)
	business._box(room,Vector3(-4.45,.57,-5.55),Vector3(.44,.06,.43),cream)
	# TV and simple sideboard, mounted against the front wall away from the entrance.
	_solid(Vector3(-2.55,.33,3.36),Vector3(1.20,.66,.38),wood)
	business._box(room,Vector3(-2.55,.94,3.48),Vector3(.88,.52,.09),dark)
	business._box(room,Vector3(-2.55,.94,3.42),Vector3(.79,.43,.025),Color("#262b2c"))
	business._box(room,Vector3(-2.55,.67,3.48),Vector3(.40,.04,.20),dark)
	# Kitchen: worktop, sink, stove, fridge, cabinet doors and handles.
	_solid(Vector3(-2.04,.43,-5.46),Vector3(2.40,.86,.60),Color("#8b8068"))
	business._box(room,Vector3(-2.04,.88,-5.46),Vector3(2.44,.07,.64),cream)
	for x in [-2.80,-2.25,-1.70,-1.15]:
		business._box(room,Vector3(x,.45,-5.145),Vector3(.49,.65,.025),Color("#a49a81"))
		business._box(room,Vector3(x,.68,-5.12),Vector3(.16,.025,.035),metal)
	business._box(room,Vector3(-2.58,.928,-5.46),Vector3(.49,.018,.42),metal)
	business._box(room,Vector3(-2.58,.94,-5.46),Vector3(.37,.012,.29),dark)
	business._box(room,Vector3(-2.58,1.04,-5.68),Vector3(.035,.26,.035),metal)
	business._box(room,Vector3(-2.58,1.16,-5.57),Vector3(.035,.035,.22),metal)
	business._box(room,Vector3(-1.26,.93,-5.46),Vector3(.56,.035,.54),dark)
	for x in [-1.40,-1.12]:
		for z in [-5.60,-5.32]:
			business._box(room,Vector3(x,.956,z),Vector3(.19,.018,.19),metal)
	_solid(Vector3(-.02,.87,-5.44),Vector3(.65,1.74,.67),cream)
	business._box(room,Vector3(-.02,1.24,-5.09),Vector3(.62,.025,.022),metal)
	business._box(room,Vector3(-.26,.99,-5.07),Vector3(.035,.26,.04),metal)
	business._box(room,Vector3(-.26,1.42,-5.07),Vector3(.035,.17,.04),metal)
	for x in [-2.66,-1.84]:
		business._box(room,Vector3(x,1.89,-5.68),Vector3(.79,.67,.38),Color("#a49a81"))
		business._box(room,Vector3(x,1.74,-5.47),Vector3(.13,.025,.03),metal)
	# Bathroom fixtures use the original downloaded materials and face into the room.
	if not _qa_fitted_asset("lavamanos_daniel",Vector3(.94,0,-4.05),Vector3(.65,1.05,.60),false,PI*.5,true):
		_solid(Vector3(1.02,.43,-4.05),Vector3(.44,.86,.46),cream)
		business._box(room,Vector3(1.04,.89,-4.05),Vector3(.62,.13,.52),cream)
		business._box(room,Vector3(1.04,.96,-4.05),Vector3(.37,.018,.29),metal)
		business._box(room,Vector3(.83,1.04,-4.05),Vector3(.07,.17,.035),metal)
	# Wall-mounted mirror has no blocking collider; its lower edge clears the basin.
	if not _qa_fitted_asset("espejo_daniel",Vector3(.71,1.19,-4.05),Vector3(.62,.80,.17),false,PI*.5,false):
		business._box(room,Vector3(.64,1.54,-4.05),Vector3(.045,.58,.60),wood)
		business._box(room,Vector3(.67,1.54,-4.05),Vector3(.012,.51,.53),Color("#99aab0"))
	if not _qa_fitted_asset("inodoro_daniel",Vector3(2.77,0,-4.06),Vector3(.48,.85,.78),true,0.0,true):
		_solid(Vector3(2.77,.40,-4.24),Vector3(.45,.80,.30),cream)
		_solid(Vector3(2.77,.22,-3.87),Vector3(.42,.44,.52),cream)
		business._box(room,Vector3(2.77,.46,-3.87),Vector3(.45,.055,.52),Color("#efeadb"))
		business._box(room,Vector3(2.77,.493,-3.87),Vector3(.27,.008,.34),Color("#b9b9ae"))
	_qa_wet_floor()
	# Warm domestic lighting in the two rear rooms.
	_qa_ceiling_lamp(Vector3(-1.40,2.76,-4.46),"Luz cocina",.95,3.5)
	_qa_ceiling_lamp(Vector3(1.94,2.76,-4.46),"Luz baño",.85,3.5)
	_qa_ceiling_lamp(Vector3(-5.0,2.76,-4.45),"Luz dormitorio",.85,3.5)

func _qa_furniture() -> void:
	if not _qa_fitted_asset("mesa_daniel",Vector3(0,0,-.7),Vector3(1.60,.805,1.55),false,0.0,false,true):
		if not _qa_asset("mesa_domino",Vector3(0,0,-.7)):
			business._box(room,Vector3(0,.76,-.7),Vector3(1.60,.08,1.55),Color("#725b42"))
	# Inset the solid tabletop footprint slightly; the table remains impassable.
	_qa_collision(Vector3(0,.40,-.7),Vector3(1.48,.80,1.43))
	for i in range(QA_SEATS.size()):
		var p: Vector3 = QA_SEATS[i]
		var angle := atan2(-p.x,-.7-p.z)
		var h: float = QA_SEAT_HEIGHTS[i]
		# Fit the new chair to the original seat footprint without altering its materials.
		if not _qa_fitted_asset("silla_daniel",p,Vector3(.49,.85*h/.40,.52),false,angle,false):
			if not _qa_asset("silla_domino",p,angle,h/.40):
				business._box(room,p+Vector3(0,h-.025,0),Vector3(.49,.05,.48),Color("#725b42"))
		# Chairs are visual seating props in QA. A second solid box this close
		# to the table traps the player's 0.66 m capsule in narrow gaps.
		# Sitting and standing are handled by PartyPlay, not chair physics.
	if not _qa_asset("mesa_bebidas",QA_DRINKS):
		business._box(room,QA_DRINKS+Vector3.UP*.815,Vector3(1.6,.055,.9),Color("#725b42"))
	_qa_collision(QA_DRINKS+Vector3.UP*.425,Vector3(1.6,.85,.9))
	if not _qa_fitted_asset("equipo_musica_daniel",QA_SPEAKER,Vector3(.85,1.45,.50),false,PI):
		if not _qa_asset("altavoz",QA_SPEAKER):
			business._box(room,QA_SPEAKER+Vector3.UP*.725,Vector3(.85,1.45,.5),Color("#30343c"))
		_qa_collision(QA_SPEAKER+Vector3.UP*.725,Vector3(.85,1.45,.5))
	# The speaker's existing emissive material provides its own visible LEDs.
	# Do not illuminate the room with an invisible auxiliary point light.
	_qa_ceiling_lamp(Vector3(-2.15,2.76,.15),"Luz sala izquierda",1.10,4.8)
	_qa_ceiling_lamp(Vector3(0,2.76,-.70),"Luz dominó",1.25,4.8)
	_qa_ceiling_lamp(Vector3(2.15,2.76,.15),"Luz sala derecha",1.10,4.8)
	_qa_home_details()

func _guest(style: int,p: Vector3,name_value: String,dancing: bool) -> Person:
	var person := Person.new()
	room.add_child(person)
	if party_v5: person.set_meta("party_mixamo_preview",true)
	person.setup(style)
	person.position = p
	person.remove_from_group("social_people")
	person.remove_from_group("pedestrian_spacing")
	person.set_meta("citizen_name",name_value)
	if party_v5:
		# QA V2 uses one distinct model per named guest.
		var asset := String(PARTY_ASSETS.get(style,"invitado_01"))
		var visual := PartyMixamo.new()
		visual.name = "PartyMixamo"
		if visual.attach(person,asset,not dancing and style!=915):
			party_v5_loaded += 1
			_qa_disable_import_collisions(person)
		else: visual.free()
	_add_guest_collider(person,not dancing and style!=915)
	if dancing:
		var entry := {"node":person,"p":p,"phase":float(dancers.size())*.9,"name":name_value,"personality":["sociable","tranquila","alegre","reservado"][dancers.size()%4],"role":"dance","timer":8.0+float(dancers.size())*3.0,"slot":dancers.size()}
		dancers.append(entry)
		guests.append(entry)
		if party_v5:
			entry.route_index = 0
			entry.wait = 3.5+float(dancers.size())*1.3
			entry.block_wait = 0.0
			entry.role = "chat"
	return person

# Cheap gameplay collision, independent of imported render geometry.
func _add_guest_collider(person: Person,seated: bool) -> void:
	var body := AnimatableBody3D.new()
	body.name = "GuestCollision"
	body.sync_to_physics = false
	body.collision_layer = GUEST_COLLISION_LAYER
	body.collision_mask = 0
	person.add_child(body)
	var stand := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .23
	capsule.height = 1.72
	stand.shape = capsule
	stand.position = Vector3(0,.86,0)
	body.add_child(stand)
	var sit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.46,1.32,.66)
	sit.shape = box
	sit.position = Vector3(0,.66,.13)
	body.add_child(sit)
	stand.disabled = seated
	sit.disabled = not seated
	guest_colliders.append({"person":person,"body":body,"stand":stand,"sit":sit,"fixed_seat":seated,"seated":seated})

func _sync_guest_colliders() -> void:
	for entry in guest_colliders:
		var person: Person = entry.person
		if not is_instance_valid(person): continue
		var body: AnimatableBody3D = entry.body
		var visual := person.get_node_or_null("PartyMixamo") as PartyMixamo
		var seated: bool = visual.seated if visual!=null else bool(entry.fixed_seat)
		var stand: CollisionShape3D = entry.stand
		var sit: CollisionShape3D = entry.sit
		if seated!=bool(entry.seated):
			entry.seated = seated
			stand.set_deferred("disabled",seated)
			sit.set_deferred("disabled",not seated)
		# The original cartoon seated fallback uses a lowered hip origin.
		body.position.y = maxf(0.0,-person.position.y)
		body.collision_layer = GUEST_COLLISION_LAYER if person.is_visible_in_tree() else 0

func _enter() -> void:
	if inside or entry_loading: return
	entry_loading = true
	var cover: LoadingScreen = game.startup_cover
	var inherited_cover := is_instance_valid(cover)
	if not inherited_cover:
		cover = LoadingScreen.new()
		add_child(cover)
	cover.set_stage(90 if inherited_cover else 5,"Preparando el interior…","Casa de Daniel")
	await get_tree().process_frame
	await get_tree().process_frame
	var enter_started := Time.get_ticks_msec()
	var prop_started := 0
	var npc_started := 0
	qa_prop_cache_hits = 0
	qa_prop_imports = 0
	qa_prop_import_ms = 0
	entry_requested = false
	print("MyCity Daniel entrada: iniciando desde ",game.player.global_position)
	inside = true
	guest_colliders.clear()
	party_v5_loaded = 0
	qa_host_phase = "approach_sofa"
	qa_host_time = 0.0
	qa_host_partner = null
	qa_host_route.clear()
	qa_partner_route.clear()
	qa_host_rng.randomize()
	if party_v5:
		business.close()
		if game.garage.inside:
			game.garage.inside = false
			game.garage._stop_home_paint()
		game.first_person = false
	interaction_after = Time.get_ticks_msec()+ENTRY_GRACE_MS
	game.interact_requested = false
	if play.active(): play.end_session(false)
	previous_first = game.first_person
	marker.hide()
	exterior.stop()
	room = Node3D.new()
	add_child(room)
	room.position = ROOM
	gathering = String(state.get("gathering","Reunión entre amigos"))
	last_phase = -1
	event_clock = 0.0
	party_event = ""
	event_order = ["Apagón","Vecino pide bajar el volumen","Competencia de baile","Acompañar a un invitado","Recuerdos de infancia"]
	event_order.shuffle()
	event_cursor = 0
	escort = null
	power_cut = false
	quiet_music = false
	guest_clock = 0.0
	social_elapsed = 0.0
	music_paused = false
	if completed():
		state.rum_servings = 6
		state.food_servings = 8
	var wall := Color("#9b897e") if party_v5 else Color("#d2b8a0")
	if party_v5:
		_qa_house_shell()
	else:
		_solid(Vector3(0,-.10,0),Vector3(12,.20,12),Color("#a99b88"))
		_solid(Vector3(-5.9,1.6,0),Vector3(.2,3.2,12),wall)
		_solid(Vector3(5.9,1.6,0),Vector3(.2,3.2,12),wall)
		_solid(Vector3(0,1.6,-5.9),Vector3(12,3.2,.2),wall)
		_solid(Vector3(0,1.6,5.9),Vector3(12,3.2,.2),wall)
		_solid(Vector3(0,3.2,0),Vector3(12,.18,12),wall)
		_solid(Vector3(0,1.05,5.72),Vector3(1.25,2.1,.12),Color("#77584c"))
	# Move as soon as the safe shell exists, before optional props or NPCs.
	# A visual asset failure must never strand the player outside.
	_place_entry_player()
	print("MyCity Daniel entrada: interior base y jugador colocados")
	cover.set_stage(92 if inherited_cover else 25,"Cargando mobiliario y materiales…")
	await get_tree().process_frame
	# Create the two-character test before optional party decoration.
	daniel_actor = _guest(915,QA_HOST if party_v5 else Vector3(-3,0,2.8),"Daniel",false)
	if is_instance_valid(daniel_actor): daniel_actor.rotation.y = 1.4
	print("MyCity Daniel entrada: Daniel creado")
	if preview_humans:
		var overlay := CanvasLayer.new()
		room.add_child(overlay)
		overlay.layer = 19
		human_fps = Label.new()
		overlay.add_child(human_fps)
		human_fps.position = Vector2(22,128)
		human_fps.add_theme_font_size_override("font_size",18)
		human_fps.add_theme_color_override("font_outline_color",Color.BLACK)
		human_fps.add_theme_constant_override("outline_size",4)
		human_fps.text = "Prueba de dos personajes · V: cambiar cámara"
	if party_v5:
		prop_started = Time.get_ticks_msec()
		_qa_furniture()
		_build_refreshments()
		print("MyCity carga (ms): muebles=",Time.get_ticks_msec()-prop_started," | GLB nuevos=",qa_prop_imports," | reutilizados=",qa_prop_cache_hits," | decode ms=",qa_prop_import_ms)
	else:
		_solid(Vector3(0,.74,-.7),Vector3(1.60,.12,1.55),Color("#725b42"))
		for x in [-.65,.65]:
			for z in [-1.32,-.08]: business._box(room,Vector3(x,.35,z),Vector3(.09,.70,.09),Color("#5c4735"))
		for p in [Vector3(1.07,0,-.7),Vector3(-1.08,0,-.7),Vector3(0,0,-1.82),Vector3(0,0,.42)]:
			business._box(room,p+Vector3.UP*.43,Vector3(.45,.09,.45),Color("#856649"))
			for dx in [-.17,.17]:
				for dz in [-.17,.17]: business._box(room,p+Vector3(dx,.20,dz),Vector3(.045,.40,.045),Color("#594634"))
		_solid(Vector3(3,.8,2.7),Vector3(1.6,.14,.9),Color("#725b42"))
		_build_refreshments()
		# The playable domino controller builds the actual hand and chain.
		_solid(Vector3(3,.75,-3.2),Vector3(.85,1.5,.5),Color("#30343c"))
		business._box(room,Vector3(3,.9,-2.93),Vector3(.62,.60,.06),Color("#12151b"))
	# A small backup battery is physically beside the speaker.
	var battery_base := QA_SPEAKER+Vector3(.51,0,0) if party_v5 else Vector3(3.64,0,-3.2)
	business._box(room,battery_base+Vector3.UP*.24,Vector3(.34,.44,.30),Color("#485258"))
	business._box(room,battery_base+Vector3.UP*.48,Vector3(.20,.05,.10),Color("#202527"))
	party_photo = Node3D.new()
	room.add_child(party_photo)
	party_photo.position = Vector3(-3.29,1.70,1.35) if party_v5 else Vector3(-5.74,1.70,2.65)
	party_photo.rotation.y = PI*.5
	business._box(party_photo,Vector3.ZERO,Vector3(.54,.38,.06),Color("#74573d"))
	business._box(party_photo,Vector3(0,0,.04),Vector3(.46,.30,.015),Color("#c5aa80"))
	# Placeholder illustration, not a fabricated photograph of real people.
	for x in [-.12,.12]:
		business._box(party_photo,Vector3(x,.045,.052),Vector3(.065,.065,.008),Color("#806047"))
		business._box(party_photo,Vector3(x,-.055,.052),Vector3(.09,.13,.008),Color("#546d83"))
	print("MyCity Daniel entrada: mobiliario listo")
	cover.set_stage(95 if inherited_cover else 60,"Cargando invitados y animaciones…")
	await get_tree().process_frame
	if gathering=="Cumpleaños":
		var cake_base := QA_DRINKS if party_v5 else Vector3(3,0,2.7)
		business._box(room,cake_base+Vector3.UP*.96,Vector3(.36,.16,.36),Color("#ead3b0"))
		for i in range(4): business._box(room,cake_base+Vector3(-.12+float(i)*.08,1.10,0),Vector3(.015,.12,.015),Color("#d67584"))
	npc_started = Time.get_ticks_msec()
	for i in range(3):
		var p: Vector3 = QA_SEATS[i] if party_v5 else [Vector3(-1.1,0,-.7),Vector3(0,0,-1.9),Vector3(0,0,.5)][i]
		var guest := _guest(920+i,p,(["Mario","Luis","Sofía"] if party_v5 else ["Mario","Luis","Rafa"])[i],false)
		guest.rotation.y = atan2(-p.x,-.7-p.z)
		guest.position.y = 0.0 if party_v5 and guest.has_node("PartyMixamo") else -.34
		for leg in guest.limbs: leg.rotation.x = -1.35
		for knee in guest.knees: knee.rotation.x = 1.40
		for arm in guest.arms: arm.rotation.x = -1.0
		play.register_opponent(guest)
	if party_v5:
		for i in range(QA_ROUTES.size()):
			var p: Vector3 = QA_ROUTES[i][0]
			_guest([919,937,925,931][i],p,["Laura","María","Ana","Monarca"][i],true)
	else:
		for i in range(4):
			var p := Vector3(-3.6+float(i%2)*1.15,0,-3.5+floorf(float(i)/2.0)*2.0)
			_guest([919,922,925,923][i],p,["Laura","María","Ana","Javier"][i],true)
		for i in range(3):
			_guest([931,934,937][i],Vector3(-1.8+float(i)*1.0,0,3.1),["Lili","Elena","Nora"][i],true)
	_sync_guest_colliders()
	if party_v5: print("MyCity carga (ms): invitados=",Time.get_ticks_msec()-npc_started)
	cover.set_stage(98 if inherited_cover else 85,"Preparando música y actividades…")
	await get_tree().process_frame
	if not party_v5:
		for i in range(3):
			var light := OmniLight3D.new()
			room.add_child(light)
			light.position = Vector3(-3+float(i)*3,2.8,-.5)
			light.light_color = [Color("#ffe6c5"),Color("#fff1dc"),Color("#e6edff")][i]
			light.omni_range = 7.5
			light.light_energy = 1.1
			light.shadow_enabled = false
			party_lights.append(light)
	speaker = AudioStreamPlayer3D.new()
	room.add_child(speaker)
	speaker.position = QA_SPEAKER+Vector3.UP*1.25 if party_v5 else Vector3(3,1.25,-3.2)
	speaker.unit_size = 5.0
	speaker.max_distance = 25.0
	speaker.volume_db = -7.0
	speaker.finished.connect(_next_track)
	if party_v5:
		creative = InteriorCreative.new()
		room.add_child(creative)
		creative.setup(self,creative_wall)
	_place_entry_player()
	_build_guest_nav()
	play.rebuild_table()
	_refresh_party_phase()
	_play_track()
	print("MyCity Daniel entrada: terminada | jugador=",game.player.global_position)
	if party_v5: print("MyCity carga (ms): fiesta total=",Time.get_ticks_msec()-enter_started)
	if not bool(state.get("welcomed",false)):
		state.welcomed = true
		_save()
		business._open("¡Sorpresa!","Daniel: ¡Asere! Hoy no se habla de trabajo. Ven, que estamos entre amigos. Hay dominó, baile, comida y música.")
		business._button("¡Vamos a pasarla bien!",business.close)
	cover.set_stage(100,"Todo listo")
	await get_tree().process_frame
	cover.queue_free()
	if inherited_cover: game.startup_cover = null
	entry_loading = false

func _place_entry_player() -> void:
	game.player.global_position = ROOM+(QA_ENTRY if party_v5 else (Vector3(-1.0,.86,2.3) if preview_humans else Vector3(0,.86,3.8)))
	game.player.velocity = Vector3.ZERO
	game.first_person = not preview_humans
	game.yaw = 0.0 if party_v5 else (.55 if preview_humans else 0.0)
	game.pitch = -.12 if preview_humans else -.08
	if party_v5: game.avatar.rotation.y = PI
	elif preview_humans: game.avatar.rotation.y = -1.32
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game.play_camera.make_current()
	game._apply_camera_mode()
	game.player.reset_physics_interpolation()
	game._update_visual_lighting(true)
	entry_settle_frames = 2

func _activity(key: String) -> void:
	state.activities[key] = true
	if key in ["amistad","social","domino","baile","canto","musica","evento","descanso"]:
		Leisure.reward(business.life.state,"daniel_"+key,8.0 if key!="descanso" else 4.0,6.0,90.0)
	business.life._update_hud()
	_save()

func _daniel_menu() -> void:
	business._open("Daniel","¡Cuántos recuerdos, mano! Desde chiquitos juntos. Hoy deja los problemas a un lado.")
	if not party_event.is_empty(): business._button("Situación: "+party_event,_event_menu)
	business._button("Recordar la infancia",_remember)
	business._button("¿Cómo te va por aquí?",_conversation.bind(0))
	business._button("Contarle cómo ha sido el regreso",_conversation.bind(1))
	if night.ready(): business._button("Ir por otra botella",night.propose)
	business._button("Descansar aquí un rato",_rest_here)
	business._button("Despedirme de la fiesta",_finish_party)
	business._button("Seguir disfrutando",business.close)

func _rest_here() -> void:
	var life = business.life
	var duration := 180.0
	# Home cooking and paid orders still advance even while visiting a friend.
	game.garage._advance_home_sleep(duration)
	life.advance_sleep_economy(duration)
	life.advance_game_minutes(duration)
	life.state.fatigue = maxf(0.0,float(life.state.fatigue)-35.0)
	life.state.fullness = maxf(0.0,float(life.state.fullness)-duration*.025)
	life.state.party_alcohol = maxf(0.0,float(life.state.get("party_alcohol",0.0))-duration*.45)
	if is_instance_valid(world.pedestrian_router): world.pedestrian_router.advance_residents()
	life._update_hud()
	_activity("descanso")
	business._open("Descansaste en casa de Daniel","Daniel: Tómate tu tiempo, mano. No hay apuro.")
	business._button("Volver",business.close)

func _remember() -> void:
	_activity("amistad")
	business._open("Un rato entre amigos","Daniel: La vida cambia, asere, pero los amigos de verdad siguen ahí. Me alegro de que hayas vuelto.\nTú: Yo también, mano. Hacía falta un día así.")
	business._button("Volver a la fiesta",business.close)

func _social_menu() -> void:
	var nearest: Dictionary = {}
	var best := 2.2
	for entry in guests:
		var person: Person = entry.node
		if not is_instance_valid(person) or not person.visible: continue
		var distance: float = person.global_position.distance_to(game.player.global_position-Vector3.UP*.86)
		if distance<best:
			best = distance
			nearest = entry
	if not nearest.is_empty():
		var person: Person = nearest.node
		var facing: Vector3 = game.player.global_position-person.global_position
		person.rotation.y = atan2(facing.x,facing.z)
		_guest_conversation(String(nearest.name))
		return
	if party_v5:
		business._open("Invitados","Acércate a alguien para conversar.")
		business._button("Volver",business.close)
		return
	business._open("Pista de baile","Comparte con los invitados o practica el ritmo.")
	business._button("Bailar",play.begin_dance.bind(false))
	business._button("Cantar siguiendo el ritmo",play.begin_dance.bind(true))
	for entry in guests:
		if entry.node.visible: business._button("Invitar a bailar a "+String(entry.name),_invite.bind(String(entry.name)))
	for name_value in ["Laura","María","Ana","Javier"]:
		business._button("Conversar con "+name_value,_meet.bind(name_value))
	business._button("Volver",business.close)

func _meet(name_value: String) -> void:
	if not bool(state.contacts.get(name_value,false)):
		state.contacts[name_value] = true
		business.ledger.add_message(name_value,"¡Qué bueno conocerte en casa de Daniel! Nos vemos por el barrio.")
		business.ledger.change_reputation(name_value,2)
	_activity("social")
	_guest_conversation(name_value)

func _drink_menu() -> void:
	business._open("Compartir","Puedes disfrutar sin beber alcohol ni fumar. Bebidas tomadas: %d" % int(state.drinks))
	business._button("Servir ron · %d tragos" % int(state.rum_servings),_drink.bind(true),drink_time>0.0 or int(state.rum_servings)<=0)
	business._button("Refresco o agua",_drink.bind(false),drink_time>0.0)
	business._button("Comer croquetas · %d porciones" % int(state.food_servings),_eat,food_time>0.0 or int(state.food_servings)<=0)
	business._button("Fumar un cigarro (opcional)",_smoke,smoking>0.0)
	business._button("Volver",business.close)

func _drink(alcohol: bool) -> void:
	if drink_time>0.0 or (alcohol and int(state.rum_servings)<=0): return
	drink_time = 2.0
	if alcohol:
		state.rum_servings = maxi(0,int(state.rum_servings)-1)
		state.drinks = int(state.drinks)+1
		_refresh_refreshments()
		business.life.state.party_alcohol = minf(100.0,float(business.life.state.get("party_alcohol",0.0))+16.0)
	_activity("brindis")
	drink_prop = Node3D.new()
	game.play_camera.add_child(drink_prop)
	drink_prop.position = Vector3(.25,-.26,-.48)
	if not party_v5 or not _qa_glass(drink_prop,Vector3(0,-.06,0)):
		var cup := CylinderMesh.new()
		cup.top_radius = .045
		cup.bottom_radius = .034
		cup.height = .12
		var glass := MeshInstance3D.new()
		glass.mesh = cup
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#d7b56e") if alcohol else Color("#8dd2dd")
		glass.material_override = mat
		drink_prop.add_child(glass)
	var sip := create_tween().bind_node(drink_prop)
	sip.tween_property(drink_prop,"position",Vector3(.12,-.15,-.27),.65)
	sip.tween_property(drink_prop,"rotation:x",-.55,.35)
	sip.tween_property(drink_prop,"position",Vector3(.25,-.26,-.48),.65)
	business.close()

func _eat() -> void:
	if food_time>0.0 or int(state.food_servings)<=0: return
	state.food_servings = maxi(0,int(state.food_servings)-1)
	food_time = 2.0
	food_prop = Node3D.new()
	game.play_camera.add_child(food_prop)
	food_prop.position = Vector3(.26,-.25,-.48)
	business._box(food_prop,Vector3.ZERO,Vector3(.11,.06,.07),Color("#b98244"))
	var bite := create_tween().bind_node(food_prop)
	bite.tween_property(food_prop,"position",Vector3(.08,-.10,-.24),.7)
	bite.tween_property(food_prop,"scale",Vector3.ONE*.45,.35)
	bite.tween_property(food_prop,"position",Vector3(.26,-.25,-.48),.5)
	business.life.state.fullness = minf(100.0,float(business.life.state.fullness)+15.0)
	_refresh_refreshments()
	_activity("comida")
	business.close()

func _smoke() -> void:
	if smoking>0.0: return
	smoking = 8.0
	cigarette = Node3D.new()
	game.play_camera.add_child(cigarette)
	cigarette.position = Vector3(.26,-.25,-.52)
	business._box(cigarette,Vector3.ZERO,Vector3(.017,.09,.017),Color("#e5dec7"))
	business._box(cigarette,Vector3(0,.05,0),Vector3(.019,.014,.019),Color("#bb6944"))
	_activity("cigarro")
	business.close()

func _domino_menu() -> void:
	var g: Dictionary = state.domino
	if g.is_empty(): 
		state.domino = Domino.start()
		g = state.domino
		_save()
	if bool(g.done):
		business._open("Dominó",String(g.log))
		business._button("Otra partida",_new_domino)
		business._button("Volver",business.close)
		return
	business._open("Dominó · doble nueve","Tú y Luis contra Mario y Rafa. Extremos: %d | %d\nFichas rivales: %d / %d / %d\n%s" % [int(g.left),int(g.right),g.hands[1].size(),g.hands[2].size(),g.hands[3].size(),String(g.log)])
	var chain: Array = g.get("chain",[])
	if not chain.is_empty():
		var table := Label.new()
		var tiles: Array[String] = []
		for tile in chain: tiles.append("%d:%d" % tile)
		table.text = "Mesa: "+ " | ".join(tiles)
		table.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		business.content.add_child(table)
	var hand: Array = g.hands[0]
	var grid := GridContainer.new()
	grid.columns = 3
	business.content.add_child(grid)
	var playable := false
	for i in range(hand.size()):
		var tile: Array = hand[i]
		var left := Domino.legal(g,tile,true)
		var right := Domino.legal(g,tile,false)
		if left:
			playable = true
			_tile_button(grid,"%d-%d · I" % tile,_domino_play.bind(i,true))
		if right and int(g.left)!=int(g.right):
			playable = true
			_tile_button(grid,"%d-%d · D" % tile,_domino_play.bind(i,false))
		if not left and not right: _tile_button(grid,"%d-%d" % tile,_domino_menu,true)
	business._button("Paso",_domino_pass,playable)
	business._button("Pausar partida",business.close)

func _tile_button(grid: GridContainer,label_value: String,callback: Callable,disabled_value: bool = false) -> void:
	var button := Button.new()
	button.text = label_value
	button.disabled = disabled_value
	button.pressed.connect(callback)
	grid.add_child(button)

func _new_domino() -> void:
	state.domino = Domino.start()
	_save()
	_domino_menu()

func _domino_play(index: int,left: bool) -> void:
	if Domino.play(state.domino,index,left):
		Domino.opponents(state.domino)
		_activity("domino")
	_domino_menu()

func _domino_pass() -> void:
	if Domino.pass_turn(state.domino):
		Domino.opponents(state.domino)
		_save()
	_domino_menu()

func _start_rhythm(singing: bool) -> void:
	dance_active = true
	rhythm_singing = singing
	dance_time = 0.0
	dance_hits = 0
	dance_attempts = 0
	next_tap = 0.0
	business._open("Canta" if singing else "Baila","Pulsa al ritmo del indicador. Doce intentos. El juego no depende de beber.")
	beat_label = Label.new()
	beat_label.text = "Preparado..."
	business.content.add_child(beat_label)
	business._button("¡Al ritmo!",_tap)
	business._button("Terminar",_end_rhythm)

func _period() -> float:
	return 60.0/float(TEMPOS[track])

func _rhythm_clock() -> float:
	if is_instance_valid(speaker) and speaker.playing: return speaker.get_playback_position()
	return dance_time if dance_active else elapsed

func _tap() -> void:
	if not dance_active or dance_time<next_tap: return
	var phase := fposmod(_rhythm_clock(),_period())
	if minf(phase,_period()-phase)<.16: dance_hits += 1
	dance_attempts += 1
	next_tap = dance_time+_period()*.7
	if dance_attempts>=12: _end_rhythm()

func _end_rhythm() -> void:
	dance_active = false
	if dance_attempts>0: _activity("canto" if rhythm_singing else "baile")
	business._open("¡Qué ritmo!","Aciertos: %d de %d. Sigue practicando cuando quieras." % [dance_hits,dance_attempts])
	business._button("Volver",business.close)

func _stream(index: int) -> AudioStream:
	for directory in ["user://daniel_music/","res://audio/daniel/"]:
		for ext in [".ogg",".mp3"]:
			var path: String = directory+TRACKS[index]+ext
			if directory.begins_with("res") and ResourceLoader.exists(path): return load(path) as AudioStream
			if FileAccess.file_exists(path):
				if ext==".mp3": return AudioStreamMP3.load_from_file(path)
				else: return AudioStreamOggVorbis.load_from_file(path)
	return null

func _play_track() -> void:
	var output: AudioStreamPlayer3D = speaker if inside else exterior
	if not is_instance_valid(output): return
	for i in range(TRACKS.size()):
		var index := (track+i)%TRACKS.size()
		var audio := _stream(index)
		if audio==null: continue
		track = index
		output.stream = audio
		output.play()
		if inside:
			output.stream_paused = power_cut or music_paused
			output.volume_db = minf(-15.0,music_volume) if quiet_music else music_volume
		return
	# Original built-in instrumental loop if no local music is installed.
	if fallback_music==null: fallback_music = _make_music_loop()
	output.stream = fallback_music
	output.play()
	if inside:
		output.stream_paused = power_cut or music_paused
		output.volume_db = music_volume

func _next_track() -> void:
	track = (track+1)%TRACKS.size()
	state.track = track
	_play_track()
	_save()

func _music_menu() -> void:
	business._open("Equipo de música","Volumen: %d dB · %s" % [roundi(music_volume),"Pausado" if music_paused else "Reproduciendo"])
	business._button("Reproducir" if music_paused else "Pausar",_toggle_music)
	business._button("Subir volumen",_change_volume.bind(3.0))
	business._button("Bajar volumen",_change_volume.bind(-3.0))
	for i in range(TRACKS.size()):
		if _stream(i)!=null: business._button(TRACK_TITLES[i],_select_track.bind(i))
	business._button("Instrumental original",_select_instrumental)
	business._button("Siguiente canción",_next_and_menu)
	business._button("Volver",business.close)

func _select_track(index: int) -> void:
	track = index
	state.track = index
	music_paused = false
	_play_track()
	_activity("musica")
	business.close()

func _next_and_menu() -> void:
	_next_track()
	_music_menu()

func _finish_party() -> void:
	if party_v5:
		business.close()
		get_tree().quit()
		return
	if not completed():
		if night.ready():
			night.propose()
			return
		if state.activities.size()<3:
			business._open("Daniel","¡Pero si acabas de llegar! Comparte tres actividades antes de despedirte. También puedes salir y regresar más tarde.")
			business._button("Seguir disfrutando",business.close)
			business._button("Salir por ahora",_exit)
			return
		night.propose()
	else:
		business.close()
		_exit()

func _leave() -> void:
	business._open("Salir de la fiesta","Puedes volver cuando quieras. ¿Quieres despedirte de Daniel o continuar más tarde?")
	business._button("Despedirme y terminar misión",_finish_party)
	business._button("Salir por ahora",_exit)
	business._button("Quedarme",business.close)

func _exit() -> void:
	if party_v5:
		get_tree().quit()
		return
	business.close()
	play.end_session(false)
	inside = false
	entry_requested = false
	entry_settle_frames = 0
	dance_active = false
	smoking = 0.0
	drink_time = 0.0
	if is_instance_valid(cigarette): cigarette.queue_free()
	if is_instance_valid(drink_prop): drink_prop.queue_free()
	if DisplayServer.tts_is_speaking(): DisplayServer.tts_stop()
	if is_instance_valid(food_prop): food_prop.queue_free()
	food_time = 0.0
	food_models.clear()
	daniel_actor = null
	dancers.clear()
	guest_colliders.clear()
	escort = null
	guests.clear()
	party_lights.clear()
	play.clear_room()
	if is_instance_valid(room): room.queue_free()
	room = null
	speaker = null
	exterior.stream = null
	game.player.global_position = _house()+Vector3.UP*.86
	game.player.velocity = Vector3.ZERO
	game.first_person = previous_first
	game._apply_camera_mode()
	game._update_visual_lighting(true)
	if completed(): state.gathering_pending = false
	_save()

func reset() -> bool:
	if night.active(): return true
	if not inside: return false
	_exit()
	return true

func tick(delta: float) -> void:
	if entry_loading: return
	if entry_requested:
		_enter()
		return
	if inside and entry_settle_frames>0:
		entry_settle_frames -= 1
		if game.player.global_position.distance_to(ROOM)>12.0:
			game.player.global_position = ROOM+(QA_ENTRY if party_v5 else Vector3(0,.86,3.8))
			game.player.velocity = Vector3.ZERO
			game.player.reset_physics_interpolation()
		return
	if preview_pending and not game.home_exit_loading and (game.arrival_story==null or not game.arrival_story.active()):
		_test_start()
		return
	if night.active():
		night.tick(delta)
		return
	if int(state.stage)==0 and _ready_for_call() and not _busy() and not business.modal_open() and not game.home_exit_loading:
		call_wait += delta
		if call_wait>=8.0:
			state.stage = 1
			business.ledger.add_message("Daniel","Asere, llégate pa' mi casa. Hace rato que no nos vemos.")
			_save()
			business.phone_ring.play()
			open_call()
	if int(state.stage)>=2 and not inside and _house().is_finite():
		if game.player.global_position.distance_to(_house())<26.0 and (int(state.stage)==2 or bool(state.get("gathering_pending",false)) or Leisure.phase(float(business.life.state.minutes))!=4):
			if exterior.stream==null:
				exterior_retry -= delta
				if exterior_retry<=0.0:
					exterior_retry = 2.0
					_play_track()
			elif not exterior.playing: exterior.play()
		elif exterior.playing: exterior.stop()
	if not inside: return
	if is_instance_valid(human_fps):
		human_fps.visible = not (party_v5 and play.active())
		human_fps.text = ("Fiesta QA V2 · %d NPC animados · %d FPS · R: recuperar · F: conversar" % [party_v5_loaded,Engine.get_frames_per_second()]) if party_v5 else ("Protagonista + Daniel · %d FPS · V: cambiar cámara" % Engine.get_frames_per_second())
	elapsed += delta
	play.tick(delta)
	if food_time>0.0:
		food_time = maxf(0.0,food_time-delta)
		if food_time<=0.0 and is_instance_valid(food_prop): food_prop.queue_free()
	if not party_v5 and is_instance_valid(daniel_actor):
		daniel_actor.animate(delta,false)
		var direction: Vector3 = game.player.global_position-daniel_actor.global_position
		if direction.length()<4.0: daniel_actor.rotation.y = lerp_angle(daniel_actor.rotation.y,atan2(direction.x,direction.z),delta*2.0)
	if not party_v5 and not completed() and not play.active() and not business.modal_open():
		social_elapsed += delta
		if night.ready() and social_elapsed>=18.0:
			social_elapsed = 0.0
			night.propose()
			return
	guest_clock += delta
	if guest_clock>=1.0:
		guest_clock = 0.0
		_refresh_party_phase()
	if not party_v5: _tick_party_events(delta)
	for entry in dancers:
		if party_v5:
			if entry.node!=qa_host_partner: _qa_tick_guest(entry,delta)
		else: _tick_guest(entry,delta)
	if party_v5 and is_instance_valid(daniel_actor): _qa_tick_host(delta)
	_sync_guest_colliders()
	if dance_active:
		if not business.modal_open() or not is_instance_valid(beat_label): dance_active = false
		else:
			dance_time += delta
			var period := _period()
			var phase := fposmod(_rhythm_clock(),period)
			beat_label.text = ("¡AHORA!" if minf(phase,period-phase)<.16 else "Espera el pulso…")+"   %d/%d" % [dance_hits,dance_attempts]
	if smoking>0.0:
		smoking = maxf(0.0,smoking-delta)
		if smoking<=0.0 and is_instance_valid(cigarette): cigarette.queue_free()
	if drink_time>0.0:
		drink_time = maxf(0.0,drink_time-delta)
		if drink_time<=0.0 and is_instance_valid(drink_prop): drink_prop.queue_free()

# Move on the open aisle, with player and guest clearance. A reserved
# partner is controlled here instead of by the normal wandering routine.
func _qa_social_move(person: Person,route: Array[Vector3],delta: float) -> bool:
	if route.is_empty(): return true
	var target: Vector3 = route.front()
	var offset: Vector3 = target-person.position
	offset.y = 0.0
	if offset.length()<.075:
		route.pop_front()
		return route.is_empty()
	var next := person.position.move_toward(target,delta*.92)
	var player_at: Vector3 = game.player.global_position-ROOM
	player_at.y = next.y
	var blocked := next.distance_to(player_at)<.66 and next.distance_to(player_at)<person.position.distance_to(player_at)
	for entry in guests:
		var peer: Person = entry.node
		if peer==person or not is_instance_valid(peer): continue
		if next.distance_to(peer.position)<.48 and next.distance_to(peer.position)<person.position.distance_to(peer.position): blocked = true
	if person!=daniel_actor and is_instance_valid(daniel_actor):
		if next.distance_to(daniel_actor.position)<.48 and next.distance_to(daniel_actor.position)<person.position.distance_to(daniel_actor.position): blocked = true
	person.rotation.y = lerp_angle(person.rotation.y,atan2(offset.x,offset.z),minf(1.0,delta*7.0))
	var visual := person.get_node_or_null("PartyMixamo") as PartyMixamo
	if not blocked: person.position = next
	if visual!=null: visual.update_motion(not blocked,false,delta,.92)
	else: person.animate(delta,not blocked,.92)
	return false

func _qa_social_pose(person: Person,clip: String,delta: float,face: float,seated_now: bool = false,lean: float = 0.0,sway: float = 0.0) -> void:
	if not is_instance_valid(person): return
	person.rotation.y = lerp_angle(person.rotation.y,face,minf(1.0,delta*6.0))
	var visual := person.get_node_or_null("PartyMixamo") as PartyMixamo
	if visual!=null:
		visual.seated = seated_now
		visual.position.y = lerpf(visual.position.y,.025 if seated_now else 0.0,minf(1.0,delta*7.0))
		visual.rotation.x = lerpf(visual.rotation.x,lean,minf(1.0,delta*5.0))
		visual.rotation.z = lerpf(visual.rotation.z,sway,minf(1.0,delta*8.0))
		var key := clip
		if not visual.clips.has(key): key = "sitting" if seated_now else ("walk" if clip=="dance" else "talk")
		visual.play_motion(key,.55 if clip=="dance" and key=="walk" else .85)
	else: person.animate(delta,false)

func _qa_social_stand(person: Person) -> void:
	if not is_instance_valid(person): return
	var visual := person.get_node_or_null("PartyMixamo") as PartyMixamo
	if visual!=null:
		visual.seated = false
		visual.rotation = Vector3.ZERO
		visual.position.y = 0.0
		visual.play_motion("idle")

func _qa_host_next(phase: String) -> void:
	qa_host_phase = phase
	qa_host_time = 0.0

func _qa_host_release() -> void:
	if is_instance_valid(qa_host_partner): _qa_social_stand(qa_host_partner)
	qa_host_partner = null
	qa_partner_route.clear()
	qa_host_route.clear()
	_qa_social_stand(daniel_actor)
	_qa_host_next("approach_sofa")

func _qa_host_invite() -> bool:
	var candidates: Array[Person] = []
	for entry in dancers:
		var person: Person = entry.node
		if String(entry.name) not in ["Laura","María","Ana"] or not is_instance_valid(person): continue
		if not person.visible or not person.has_node("PartyMixamo"): continue
		candidates.append(person)
	if candidates.is_empty(): return false
	var choice := qa_host_rng.randi_range(0,candidates.size()-1)
	if candidates.size()>1 and String(candidates[choice].get_meta("citizen_name",""))==qa_last_partner: choice = (choice+1)%candidates.size()
	qa_host_partner = candidates[choice]
	qa_last_partner = String(qa_host_partner.get_meta("citizen_name",""))
	# The sides of the domino table are connected by the open strip at z=1.4.
	var side := -2.12 if qa_host_partner.position.x<0.0 else 2.08
	qa_partner_route.assign([Vector3(side,0,qa_host_partner.position.z),Vector3(side,0,1.40),QA_SOCIAL_GUEST])
	qa_host_route.assign([QA_SOCIAL_HOST])
	return true

func _qa_tick_host(delta: float) -> void:
	var host := daniel_actor
	if business.modal_open(): return
	qa_host_time += delta
	var peer := qa_host_partner
	if not is_instance_valid(peer) and qa_host_phase in ["meet","chat","dance","sofa_pair","sit_pair","kiss","sofa_chat","return_guest"]:
		_qa_host_release()
		return
	match qa_host_phase:
		"approach_sofa":
			if qa_host_route.is_empty(): qa_host_route.assign([QA_SOFA_FRONT])
			if _qa_social_move(host,qa_host_route,delta):
				_qa_host_next("sit_alone")
			elif qa_host_time>16.0:
				qa_host_route.clear()
				_qa_host_next("idle")
		"sit_alone":
			host.position = host.position.move_toward(QA_SOFA_HOST,delta*1.8)
			_qa_social_pose(host,"sitting",delta,PI*.5,true)
			if qa_host_time>7.0: _qa_host_next("stand")
		"stand":
			_qa_social_stand(host)
			host.position = host.position.move_toward(QA_SOFA_FRONT,delta*1.3)
			if host.position.distance_to(QA_SOFA_FRONT)<.07:
				if _qa_host_invite(): _qa_host_next("meet")
				else: _qa_host_next("idle")
		"meet":
			var host_ready := _qa_social_move(host,qa_host_route,delta)
			var guest_ready := _qa_social_move(peer,qa_partner_route,delta)
			if host_ready: _qa_social_pose(host,"talk",delta,PI*.5)
			if guest_ready: _qa_social_pose(peer,"idle",delta,-PI*.5)
			if host_ready and guest_ready: _qa_host_next("chat")
			elif qa_host_time>24.0: _qa_host_release()
		"chat":
			_qa_social_pose(host,"talk" if fposmod(qa_host_time,5.0)<2.5 else "idle",delta,PI*.5)
			_qa_social_pose(peer,"idle" if fposmod(qa_host_time,5.0)<2.5 else "talk",delta,-PI*.5)
			if qa_host_time>7.0: _qa_host_next("dance")
		"dance":
			var beat := _rhythm_clock()*TAU/_period()
			var sway := sin(beat)*.085
			var step := sin(beat*.5)*.12
			var moving := not music_paused and not power_cut
			host.position = QA_SOCIAL_HOST+Vector3(0,0,step if moving else 0.0)
			peer.position = QA_SOCIAL_GUEST+Vector3(0,0,-step if moving else 0.0)
			_qa_social_pose(host,"dance" if moving else "talk",delta,PI*.5,false,0.0,sway if moving else 0.0)
			_qa_social_pose(peer,"dance" if moving else "talk",delta,-PI*.5,false,0.0,-sway if moving else 0.0)
			if qa_host_time>12.0:
				_qa_social_stand(host)
				_qa_social_stand(peer)
				qa_host_route.assign([Vector3(-2.04,0,1.04)])
				qa_partner_route.assign([Vector3(-2.04,0,1.80)])
				_qa_host_next("sofa_pair")
		"sofa_pair":
			var host_ready := _qa_social_move(host,qa_host_route,delta)
			var guest_ready := _qa_social_move(peer,qa_partner_route,delta)
			if host_ready and guest_ready: _qa_host_next("sit_pair")
			elif qa_host_time>15.0: _qa_host_release()
		"sit_pair":
			host.position = host.position.move_toward(QA_SOFA_HOST,delta*1.4)
			peer.position = peer.position.move_toward(QA_SOFA_GUEST,delta*1.4)
			_qa_social_pose(host,"sitting_talking",delta,PI*.5,true)
			_qa_social_pose(peer,"sitting",delta,PI*.5,true)
			if qa_host_time>6.0: _qa_host_next("kiss" if qa_host_rng.randf()<.7 else "sofa_chat")
		"kiss":
			# Brief mutual lean; use a dedicated kiss clip if one is added later.
			var weight := sin(clampf(qa_host_time/2.8,0.0,1.0)*PI)
			_qa_social_pose(host,"kiss",delta,PI*.5-1.05*weight,true,-.20*weight,-.09*weight)
			_qa_social_pose(peer,"sitting",delta,PI*.5+1.05*weight,true,-.20*weight,.09*weight)
			if qa_host_time>2.8: _qa_host_next("sofa_chat")
		"sofa_chat":
			_qa_social_pose(host,"sitting",delta,PI*.5,true)
			_qa_social_pose(peer,"sitting_talking",delta,PI*.5,true)
			if qa_host_time>6.0:
				_qa_social_stand(peer)
				qa_partner_route.assign([Vector3(-2.04,0,1.80),Vector3(-2.04,0,1.42)])
				for entry in dancers:
					if entry.node!=peer: continue
					var home: Vector3 = QA_ROUTES[int(entry.slot)][0]
					var side := -2.12 if home.x<0.0 else 2.08
					qa_partner_route.append(Vector3(side,0,1.42))
					qa_partner_route.append(Vector3(side,0,home.z))
					qa_partner_route.append(home)
					break
				_qa_host_next("return_guest")
		"return_guest":
			_qa_social_pose(host,"sitting",delta,PI*.5,true)
			if _qa_social_move(peer,qa_partner_route,delta) or qa_host_time>24.0:
				qa_host_partner = null
				qa_partner_route.clear()
				_qa_host_next("sit_alone")
		_:
			_qa_social_pose(host,"idle",delta,PI*.5)
			if qa_host_time>4.0: _qa_host_next("approach_sofa")

func _qa_tick_guest(entry: Dictionary,delta: float) -> void:
	var person: Person = entry.node
	if not is_instance_valid(person): return
	var slot := int(entry.slot)
	var route: Array = QA_ROUTES[slot]
	var visual := person.get_node_or_null("PartyMixamo") as PartyMixamo
	var moving := false
	var talking := false
	if business.modal_open() or play.active():
		talking = business.modal_open() and person.position.distance_to(game.player.global_position-ROOM)<2.5
	else:
		entry.wait = maxf(0.0,float(entry.wait)-delta)
		entry.block_wait = maxf(0.0,float(entry.block_wait)-delta)
		var player_at: Vector3 = game.player.global_position-ROOM
		player_at.y = person.position.y
		# Yield even during a conversation. Retreat only to the guest's own
		# wall-side route, never across the table, doorways or another guest.
		if person.position.distance_to(player_at)<.90:
			var retreat := person.position
			var clearance := person.position.distance_to(player_at)
			for point in route:
				var target: Vector3 = point
				var distance := target.distance_to(player_at)
				if distance<=clearance+.05: continue
				var occupied := false
				for other in guests:
					var peer: Person = other.node
					if peer!=person and is_instance_valid(peer) and target.distance_to(peer.position)<.60:
						occupied = true
						break
				if occupied: continue
				retreat = target
				clearance = distance
			var step := person.position.move_toward(retreat,delta*1.12)
			var clear_step := step.distance_to(player_at)>person.position.distance_to(player_at)+.0001
			for other in guests:
				var peer: Person = other.node
				if peer!=person and is_instance_valid(peer) and step.distance_to(peer.position)<.58 and step.distance_to(peer.position)<person.position.distance_to(peer.position):
					clear_step = false
			if clear_step:
				var offset := retreat-person.position
				person.rotation.y = lerp_angle(person.rotation.y,atan2(offset.x,offset.z),minf(delta*8.0,1.0))
				person.position = step
				moving = true
			entry.wait = maxf(float(entry.wait),.45)
		elif float(entry.wait)>0.0:
			var buddy: Person = dancers[slot ^ 1].node
			var facing := buddy.position-person.position
			if facing.length() < 3.7:
				person.rotation.y = lerp_angle(person.rotation.y,atan2(facing.x,facing.z),minf(delta*2.3,1.0))
				talking = fposmod(elapsed+float(slot)*2.4,8.0)<4.1
		else:
			var index := int(entry.route_index)
			var goal: Vector3 = route[index]
			var diff := goal-person.position
			if diff.length()<.08:
				entry.route_index = (index+1)%route.size()
				entry.wait = 3.0+float(slot%3)*1.6
			elif float(entry.block_wait)<=0.0:
				var angle := atan2(diff.x,diff.z)
				person.rotation.y = lerp_angle(person.rotation.y,angle,minf(delta*6.0,1.0))
				var step := person.position.move_toward(goal,delta*1.12)
				var blocked := step.distance_to(player_at)<.90 and step.distance_to(player_at)<person.position.distance_to(player_at)
				for other in guests:
					var peer: Person = other.node
					if peer==person: continue
					if step.distance_to(peer.position)<.58 and step.distance_to(peer.position)<person.position.distance_to(peer.position): blocked = true
				if blocked:
					entry.block_wait = .45
				elif absf(angle_difference(person.rotation.y,angle))<.50:
					person.position = step
					moving = true
	if visual!=null: visual.update_motion(moving,talking,delta,1.12)
	else: person.animate(delta,moving,1.12)

func _refresh_party_phase() -> void:
	var minute := float(business.life.state.minutes)
	var phase := Leisure.phase(minute)
	if phase==last_phase: return
	last_phase = phase
	var count := Leisure.guest_count(minute)
	# First mission always has a celebration, even if the player arrives early.
	if not completed() or bool(state.get("gathering_pending",false)): count = maxi(4,count)
	for entry in guests:
		entry.desired = party_v5 or (int(entry.slot)<count and not bool(entry.get("left_early",false)))
	if not play.active(): business._notify(Leisure.phase_name(minute))

func _invite(name_value: String) -> void:
	for entry in guests:
		if String(entry.name)!=name_value or not entry.node.visible: continue
		if String(entry.personality)=="reservado" and not bool(state.contacts.get(name_value,false)):
			business._open(name_value,"Prefiero conversar un rato primero.")
			business._button("Conversar",_meet.bind(name_value))
			business._button("Volver",business.close)
			return
		play.partner = entry.node
		entry.role = "dance"
		play.begin_dance(false)
		return

# The small room uses its own cheap navigation grid, not the whole city graph.
func _build_guest_nav() -> void:
	guest_nav.region = Rect2i(-13,-13,27,27)
	guest_nav.cell_size = Vector2(.4,.4)
	guest_nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	guest_nav.update()
	for x in range(-13,14):
		for z in range(-13,14):
			var p := Vector3(float(x)*.4,0,float(z)*.4)
			var blocked := (absf(p.x)<1.45 and absf(p.z+.7)<1.50) or (absf(p.x-3.0)<1.15 and absf(p.z-2.7)<.80) or (absf(p.x-3.0)<.8 and absf(p.z+3.2)<.70) or p.distance_to(Vector3(-3,0,2.8))<.7
			guest_nav.set_point_solid(Vector2i(x,z),blocked)

func _guest_cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi(p.x/.4),-13,13),clampi(roundi(p.z/.4),-13,13))

func _guest_walk(entry: Dictionary,goal: Vector3,delta: float) -> bool:
	var person: Person = entry.node
	if person.position.distance_to(goal)<.23: return true
	var start_cell := _guest_cell(person.position)
	var target_cell := _guest_cell(goal)
	if guest_nav.is_point_solid(start_cell) or guest_nav.is_point_solid(target_cell): return false
	if entry.get("nav_goal",Vector2i(999,999))!=target_cell or not entry.has("nav_path"):
		entry.nav_goal = target_cell
		entry.nav_path = guest_nav.get_id_path(start_cell,target_cell)
		entry.nav_index = 1
	var path: Array = entry.nav_path
	var index := int(entry.nav_index)
	var waypoint := goal
	if index<path.size():
		var cell: Vector2i = path[index]
		waypoint = Vector3(float(cell.x)*.4,0,float(cell.y)*.4)
		if person.position.distance_to(waypoint)<.15:
			entry.nav_index = index+1
			return false
	elif path.is_empty():
		entry.erase("nav_path")
		return false
	var target := ROOM+waypoint
	var step := person.global_position.move_toward(target,delta*1.10)
	var player_at: Vector3 = game.player.global_position-Vector3.UP*.86
	if step.distance_to(player_at)<.52 and step.distance_to(player_at)<person.global_position.distance_to(player_at):
		person.animate(delta,false)
		return false
	for other in guests:
		var node: Person = other.node
		if node==person or not node.visible: continue
		if step.distance_to(node.global_position)<.48 and step.distance_to(node.global_position)<person.global_position.distance_to(node.global_position):
			person.animate(delta,false)
			entry.timer = minf(float(entry.timer),1.0)
			return false
	person.walk_to(target,delta,1.10)
	return false

func _tick_guest(entry: Dictionary,delta: float) -> void:
	var person: Person = entry.node
	if not is_instance_valid(person): return
	if play.partner==person and play.active(): return
	if person==escort:
		_guest_walk(entry,Vector3(.8,0,5.1),delta)
		return
	if not bool(entry.get("desired",true)):
		if person.visible and _guest_walk(entry,Vector3(0,0,5.15),delta): person.hide()
		return
	if not person.visible:
		# Enter only at the doorway, when no other guest occupies it.
		for other in guests:
			if other.node.visible and other.node.position.distance_to(Vector3(0,0,5.15))<.7: return
		person.position = Vector3(0,0,5.15)
		person.show()
		entry.role = "arrive"
		entry.erase("nav_path")
	entry.timer = float(entry.timer)-delta
	if float(entry.timer)<=0.0 and String(entry.role)!="arrive":
		entry.timer = 12.0+float(posmod(int(entry.slot)*7+floori(elapsed),11))
		var roles := ["chat","drink","watch","dance"] if party_v5 else ["dance","chat","drink","watch"]
		entry.role = roles[posmod(floori(elapsed/10.0)+int(entry.slot),roles.size())]
		entry.erase("nav_path")
	var goal: Vector3 = entry.p
	match String(entry.role):
		"chat": goal = Vector3(-1.4+float(int(entry.slot)%3)*.95,0,3.1)
		"drink": goal = Vector3(1.65+float(int(entry.slot)%2)*.35,0,1.15+float(int(entry.slot)%3)*.48)
		"watch": goal = Vector3(-2.1,0,-3.5+float(int(entry.slot)%3)*.45)
	if not _guest_walk(entry,goal,delta): return
	if String(entry.role)=="arrive": entry.role = "dance"
	if String(entry.role)=="dance" and not power_cut and not party_v5:
		play.pose_guest(person,_rhythm_clock()*TAU/_period()+float(entry.phase),Leisure.genre(track))
	else:
		person.animate(delta,false)
		if String(entry.role)=="drink": person.arms[1].rotation.x = -1.15+sin(elapsed*2.0)*.18
		elif String(entry.role)=="chat": person.arms[0].rotation.x = -.4+sin(elapsed*2.4)*.32

func _tick_party_events(delta: float) -> void:
	if not party_event.is_empty() or play.active() or business.modal_open(): return
	event_clock += delta
	if event_clock<50.0: return
	event_clock = 0.0
	if event_order.is_empty(): return
	party_event = event_order.pop_back()
	event_cursor += 1
	if party_event=="Apagón":
		power_cut = true
		if is_instance_valid(speaker): speaker.stream_paused = true
		for light in party_lights: light.light_energy = .10
	business._notify("Daniel: "+party_event+". Ven a hablar conmigo.")

func _event_menu() -> void:
	business._open("Daniel",party_event)
	match party_event:
		"Apagón": business._button("Ir a la batería junto al equipo",business.close)
		"Vecino pide bajar el volumen": business._button("Ir al equipo de música",business.close)
		"Competencia de baile": business._button("Participar",_event_dance)
		"Acompañar a un invitado": business._button("Acompañarlo hasta la puerta",_event_escort)
		"Recuerdos de infancia": business._button("Conversar sobre los recuerdos",_show_memory)
	business._button("Más tarde",business.close)

func _event_dance() -> void:
	party_event = ""
	play.begin_dance(false)

func _event_escort() -> void:
	for entry in guests:
		if entry.node.visible:
			escort = entry.node
			entry.erase("nav_path")
			business.close()
			business._notify("Acompaña a "+String(entry.name)+" hasta la puerta.")
			return
	_resolve_event()

func _finish_escort() -> void:
	if not is_instance_valid(escort): return
	if escort.position.distance_to(Vector3(.8,0,5.1))>.8:
		business._notify("Espera a que llegue el invitado.")
		return
	for entry in guests:
		if entry.node==escort:
			entry.desired = false
			entry.left_early = true
			escort.hide()
			break
	escort = null
	_resolve_event()

func _show_memory() -> void:
	business._open("Recuerdos de infancia","Daniel te enseña un recuerdo de cuando eran niños. La foto es un espacio reservado para una imagen real que se podrá incorporar más adelante.")
	business._button("Gracias por compartirlo",_resolve_event)

func _resolve_event() -> void:
	if party_event=="Apagón":
		power_cut = false
		if is_instance_valid(speaker): speaker.stream_paused = music_paused
		for light in party_lights: light.light_energy = 1.1
	if party_event=="Vecino pide bajar el volumen":
		quiet_music = true
		if is_instance_valid(speaker): speaker.volume_db = minf(-15.0,music_volume)
	party_event = ""
	_activity("evento")
	business.close()

func _conversation(topic: int) -> void:
	_activity("amistad")
	var lines := ["Daniel: Aquí vamos resolviendo, mano. Un día a la vez. ¿Y tú, cómo te estás adaptando?\nTú: Poco a poco. Estoy empezando de cero.", "Tú: Ha sido difícil volver, pero ya estoy buscando trabajo.\nDaniel: Tú sabes que no estás solo. Cuenta conmigo, hermano."]
	business._open("Daniel",lines[clampi(topic,0,1)])
	business._button("Seguir compartiendo",business.close)

# The downloaded glass is a visual prop only, shared by table and sip animation.
# A neutral translucent glass material works even when the downloaded GLB
# contains black baked textures or unsuitable metallic/roughness settings.
func _qa_glass_materials(node: Node,material: StandardMaterial3D) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		mesh_node.material_override = material
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children(): _qa_glass_materials(child,material)

func _qa_glass(parent: Node3D,p: Vector3) -> bool:
	var obj := _qa_prop_instance("vaso_daniel")
	if obj==null: return false
	var bounds := _qa_mesh_bounds(obj,obj.transform)
	if not bounds.has_volume():
		obj.free()
		return false
	var fit := Node3D.new()
	parent.add_child(fit)
	fit.add_child(obj)
	_qa_disable_import_collisions(obj)
	var glass_material := StandardMaterial3D.new()
	glass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_material.albedo_color = Color(.82,.91,.94,.58)
	glass_material.metallic = 0.0
	glass_material.roughness = .22
	glass_material.metallic_specular = .75
	glass_material.emission_enabled = true
	glass_material.emission = Color(.40,.49,.52)
	glass_material.emission_energy_multiplier = .14
	_qa_glass_materials(obj,glass_material)
	var factor := minf(.085/bounds.size.x,minf(.12/bounds.size.y,.085/bounds.size.z))
	fit.scale = Vector3.ONE*factor
	var bottom := Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	fit.position = p-bottom*factor
	return true

func _build_refreshments() -> void:
	rum_model = Node3D.new()
	room.add_child(rum_model)
	var shift := QA_DRINKS-Vector3(3,0,2.7) if party_v5 else Vector3.ZERO
	rum_model.position = Vector3(2.65,.89,2.55)+shift
	business._box(rum_model,Vector3(0,.14,0),Vector3(.11,.28,.11),Color("#996a36"))
	business._box(rum_model,Vector3(0,.32,0),Vector3(.05,.10,.05),Color("#b68a54"))
	business._box(rum_model,Vector3(0,.39,0),Vector3(.06,.04,.06),Color("#55452e"))
	business._box(rum_model,Vector3(0,.14,.061),Vector3(.09,.10,.01),Color("#e9d1a4"))
	for i in range(3):
		var base := Vector3(2.45+float(i)*.20,.89,2.91)+shift
		if not party_v5 or not _qa_glass(room,base):
			business._box(room,base+Vector3.UP*.05,Vector3(.08,.10,.08),Color("#b8d7d3"))
	business._box(room,Vector3(3.35,.89,2.55)+shift,Vector3(.70,.04,.42),Color("#e1d9c2"))
	food_models.clear()
	for i in range(8):
		var item: Node3D = business._box(room,Vector3(3.11+float(i%4)*.15,.94,2.45+float(i/4)*.16)+shift,Vector3(.10,.06,.07),Color("#b98244"))
		food_models.append(item)
	_refresh_refreshments()

func _refresh_refreshments() -> void:
	if is_instance_valid(rum_model): rum_model.visible = int(state.rum_servings)>0
	for i in range(food_models.size()):
		if is_instance_valid(food_models[i]): food_models[i].visible = i<int(state.food_servings)

func _toggle_music() -> void:
	music_paused = not music_paused
	if is_instance_valid(speaker):
		if not speaker.playing and not music_paused: _play_track()
		speaker.stream_paused = music_paused or power_cut
	_music_menu()

func _change_volume(amount: float) -> void:
	music_volume = clampf(music_volume+amount,-35.0,0.0)
	if is_instance_valid(speaker): speaker.volume_db = music_volume
	_music_menu()

func _select_instrumental() -> void:
	if fallback_music==null: fallback_music = _make_music_loop()
	if not is_instance_valid(speaker): return
	music_paused = false
	speaker.stream = fallback_music
	speaker.play()
	speaker.stream_paused = power_cut
	speaker.volume_db = music_volume
	_activity("musica")
	business.close()

func _make_music_loop() -> AudioStreamWAV:
	# Original short percussion/bass/chord loop; no external or copyrighted song.
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 16000
	var length := 128000
	var samples := PackedByteArray()
	samples.resize(length*2)
	var notes := [130.81,164.81,196.0,146.83,174.61,220.0,130.81,196.0]
	for i in range(length):
		var t := float(i)/16000.0
		var beat := fposmod(t,.5)
		var off := fposmod(t+.25,.5)
		var note: float = notes[int(t/.5)%notes.size()]
		var bass := sin(t*TAU*note*.5)*exp(-beat*7.0)*.24
		var chord := (sin(t*TAU*note)+.45*sin(t*TAU*note*1.5))*exp(-off*14.0)*.11
		var drum := sin(beat*TAU*(72.0+40.0*exp(-beat*25.0)))*exp(-beat*22.0)*.22
		var clave := sin(off*TAU*1330.0)*exp(-off*95.0)*.09
		samples.encode_s16(i*2,roundi(clampf(bass+chord+drum+clave,-1.0,1.0)*28000.0))
	wav.data = samples
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = length
	return wav

func speak_guest(words: String) -> void:
	# Temporary local Spanish voice for secondary characters only.
	# Daniel remains subtitle-only until his own recordings are available.
	var voices := DisplayServer.tts_get_voices_for_language("es")
	if not voices.is_empty(): DisplayServer.tts_speak(words,voices[0],70,1.0,1.0,0,true)

func _guest_conversation(name_value: String) -> void:
	var known := bool(state.contacts.get(name_value,false))
	var words := "¡Qué bolá! Me alegro de verte otra vez. ¿Cómo va todo?" if known else "Hola, Daniel me habló de ti. ¿Cómo te ha ido desde que llegaste?"
	speak_guest(words)
	business._open(name_value,words)
	business._button("Estoy empezando de cero, poco a poco.",_guest_reply.bind(name_value,0))
	business._button("Hoy prefiero disfrutar la fiesta.",_guest_reply.bind(name_value,1))
	if not party_v5: business._button("Invitar a bailar",_invite.bind(name_value))
	business._button("Nos vemos",business.close)

func _guest_reply(name_value: String,choice: int) -> void:
	if not bool(state.contacts.get(name_value,false)):
		state.contacts[name_value] = true
		business.ledger.change_reputation(name_value,2)
		business.ledger.add_message(name_value,"¡Qué bueno conocerte en casa de Daniel!")
	_activity("social")
	var words := "Tú tranquilo. Aquí todos vamos resolviendo. Si necesitas algo, pregunta." if choice==0 else "¡Así mismo! Vamos a disfrutar un rato, que hace falta."
	speak_guest(words)
	business._open(name_value,words)
	business._button("Gracias, nos vemos.",business.close)
