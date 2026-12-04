extends SceneTree
# Interactive mission-builder entry. All state preparation is confined to an
# explicit copied profile; the player's normal and AirportPlaythrough saves
# are never opened by this script.
const Main = preload("res://main.gd")
const ArrivalStory = preload("res://arrival_story.gd")
const MapCache = preload("res://city_map_cache.gd")
const CachedTextures = preload("res://cached_havana_textures.gd")
const SAVE := "user://mycity_adaptation_v1.json"
const SEED_VERSION := 2
const MISSIONS := {
	"blocks": {"profile":"/MyCityReview/MissionPreviewBlocks","title":"Carlos · Bloques y ventana"}
}
var mission_id := ""
var game: PreviewMain
var loading: CanvasLayer
var loading_label: Label
var seeded_this_launch := false
var at_worksite := false
var failed := false
var warm_thread: Thread
var load_started := 0
var loading_metrics: Dictionary = {}

static func _prepare_city() -> Dictionary:
	var began := Time.get_ticks_msec()
	var data := MapCache.prepare()
	if data.is_empty(): return {}
	var texture_start := Time.get_ticks_msec()
	var textures := CachedTextures.new()
	var args := OS.get_cmdline_user_args()
	textures.prepare_images(args.has("--medium-graphics") or args.has("--high-graphics"))
	data.textures = textures
	data.texture_ms = Time.get_ticks_msec()-texture_start
	data.texture_hits = textures.cache_hits
	data.texture_misses = textures.cache_misses
	data.worker_ms = Time.get_ticks_msec()-began
	return data

func _finalize() -> void:
	if warm_thread!=null:
		warm_thread.wait_to_finish()
		warm_thread = null

class PreviewMain extends Main:
	func _ready() -> void:
		super._ready()
		set_process(false)
		set_physics_process(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	func _yordi_enabled() -> bool:
		# A builder preview must not offer Yordi while the selected job runs.
		return false

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	at_worksite = args.has("--mission-preview-at-worksite")
	for argument in args:
		if String(argument).begins_with("--mission-preview="):
			mission_id = String(argument).trim_prefix("--mission-preview=")
	if not MISSIONS.has(mission_id):
		_fail("explicit supported --mission-preview=blocks is required")
		return
	var folder := OS.get_user_data_dir().replace("\\","/").trim_suffix("/")
	if not folder.ends_with(String(MISSIONS[mission_id].profile)):
		_fail("requires the exact isolated profile "+String(MISSIONS[mission_id].profile)+"; actual="+folder)
		return
	for argument in args:
		if argument in ["--new-story","--replay-home-arrival","--replay-fare","--replay-daniel","--vat-read-only-checkpoint"]:
			_fail("incompatible replay/reset flag: "+String(argument))
			return
	if not FileAccess.file_exists(SAVE):
		_fail("a copied source checkpoint is required; use start_mission_preview.ps1")
		return
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not value is Dictionary or not value.get("city_life",{}) is Dictionary or not value.has("cash"):
		_fail("copied checkpoint is invalid")
		return
	var preview: Dictionary = value.city_life.get("mission_preview",{})
	if String(preview.get("id",""))!=mission_id or int(preview.get("seed_version",0))!=SEED_VERSION:
		if not _write_seed(_seed_blocks(value)):
			_fail("could not prepare isolated mission checkpoint")
			return
		seeded_this_launch = true
	set_meta("mycity_adaptation",true)
	root.title = "MyCity · Vista previa · "+String(MISSIONS[mission_id].title)
	_start.call_deferred()

func _dictionary(owner: Dictionary,key: String) -> Dictionary:
	if not owner.get(key,{}) is Dictionary: owner[key] = {}
	if not owner.has(key): owner[key] = {}
	return owner[key]

func _seed_blocks(source: Dictionary) -> Dictionary:
	var value := source.duplicate(true)
	var life := _dictionary(value,"city_life")
	var adaptation := _dictionary(life,"adaptation")
	adaptation.merge({"step":2,"dropped":[true,true],"fare_scene_done":true,"fare_revision":ArrivalStory.FARE_REVISION,"fare_lines_completed":ArrivalStory.FARE_LINES.size(),"taxi_payment_pending":false,"bags_given_to_albertico":true,"morning_complete":true,"investment_complete":true,"investment_stage":"done"},true)
	value.stage = 4
	# Preserve paid stock: put an old held crate back into this copied warehouse.
	var pending := _dictionary(value,"pending")
	var carried := String(value.get("carry",""))
	if not carried.is_empty(): pending[carried] = int(pending.get(carried,0))+1
	value.carry = ""
	var paint := _dictionary(life,"carlos_paint")
	paint.merge({"stage":5,"painted":{},"brush":false,"charge":0,"color":"blue","paint_version":2,"home_location_version":2,"call_dialogue_version":3},true)
	life.carlos_rooftop = {"phase":"accepted" if at_worksite else "locked","placed":0,"window":false}
	var garage := _dictionary(life,"garage")
	garage.merge({"house":true,"rented":true,"wheel_tutorial":true,"part":"","held_furniture":"","paint_carry":"","paint_tool":"","paint_active":"","paint_charge":0,"waste_hand":{},"gps":{}},true)
	_dictionary(garage,"bathroom").merge({"need":0.0,"rate":0.0,"hands_dirty":false,"flush":false},true)
	_dictionary(garage,"home_food")["hand"] = ""
	_dictionary(garage,"rice_recipe")["hand"] = ""
	_dictionary(garage,"coffee_machine").merge({"phase":"idle","remaining":0.0,"rag_held":false,"replacement":false},true)
	_dictionary(life,"backpack").merge({"held":"","held_dirty":false},true)
	var daniel := _dictionary(life,"daniel_party")
	daniel.merge({"stage":3,"night_phase":"done","gathering_pending":false,"completed_at":float(life.get("day",2))*1440.0+float(life.get("minutes",600.0))},true)
	# Keep inactive contacts out of the selected preview. Their real save is untouched.
	life.yordi_ps5 = {"stage":0,"reward_paid":false,"police":false,"delivered":false}
	life.yordi_replay_version = 2
	life.kiko_story = {"met":false,"released":false,"called":false}
	life.meal = {}
	life.minutes = 600.0
	life.fullness = 95.0
	life.fatigue = 0.0
	life.illness_minutes = 0.0
	life.overfull_minutes = 0.0
	life.mission_preview = {"id":"blocks","seed_version":SEED_VERSION,"entry":"worksite" if at_worksite else "incoming_call","source_cash":value.cash,"prepared_at":Time.get_datetime_string_from_system(),"prerequisites_simulated":["Albertico investment completed","Carlos painting completed","bicycle wheel installed","Daniel chapter completed"],"source_profile_unchanged":true}
	return value

func _write_seed(value: Dictionary) -> bool:
	var backup := "user://mission_preview_source_blocks.json"
	if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(SAVE,backup)!=OK: return false
	var temp := SAVE+".preview.tmp"
	var output := FileAccess.open(temp,FileAccess.WRITE)
	if output==null: return false
	output.store_string(JSON.stringify(value))
	output.flush()
	var error := output.get_error()
	output.close()
	if error!=OK: return false
	var checked: Variant = JSON.parse_string(FileAccess.get_file_as_string(temp))
	if not checked is Dictionary or not checked.get("city_life",{}) is Dictionary: return false
	return DirAccess.rename_absolute(temp,SAVE)==OK

func _make_loading() -> void:
	loading = CanvasLayer.new()
	loading.layer = 200
	root.add_child(loading)
	var background := ColorRect.new()
	background.color = Color("#172330")
	loading.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_label = Label.new()
	loading_label.text = "VISTA PREVIA · BLOQUES Y VENTANA\nPreparando la ciudad…"
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_label.add_theme_font_size_override("font_size",25)
	background.add_child(loading_label)
	loading_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _start() -> void:
	load_started = Time.get_ticks_msec()
	_make_loading()
	await process_frame
	await RenderingServer.frame_post_draw
	loading_label.text = "VISTA PREVIA · BLOQUES Y VENTANA\nPreparando mapa y texturas…"
	warm_thread = Thread.new()
	var prepared: Dictionary = {}
	if warm_thread.start(_prepare_city)==OK:
		while warm_thread.is_alive():
			loading_label.text = "VISTA PREVIA · BLOQUES Y VENTANA\nPreparando mapa y texturas · %d s" % ((Time.get_ticks_msec()-load_started)/1000)
			await process_frame
		prepared = warm_thread.wait_to_finish()
	else:
		push_warning("No se pudo iniciar la preparación en segundo plano; se usa la carga normal.")
	warm_thread = null
	if not prepared.is_empty():
		set_meta("mycity_warmed_map",prepared)
		for key in ["worker_ms","topology_ms","texture_ms","texture_hits","texture_misses"]: loading_metrics[key] = prepared.get(key,0)
	loading_label.text = "VISTA PREVIA · BLOQUES Y VENTANA\nMontando edificios y sistemas…"
	await process_frame
	await RenderingServer.frame_post_draw
	var world_started := Time.get_ticks_msec()
	if OS.get_cmdline_user_args().has("--review-controls"):
		var controller := load("res://tests/review_player_controller.gd").new() as Node
		root.add_child(controller)
	game = PreviewMain.new()
	game.name = "MyCityMissionPreview"
	root.add_child(game)
	current_scene = game
	loading_metrics.world_ms = Time.get_ticks_msec()-world_started
	if game.business==null or game.carlos_mission==null or game.cuba_world==null or game.garage==null:
		_fail("required game systems were not created")
		return
	var roof = game.carlos_mission.get("rooftop")
	if roof==null:
		_fail("the current build does not contain Carlos' rooftop mission")
		return
	await physics_frame
	await physics_frame
	await process_frame
	if game.arrival_story==null or game.arrival_story.active():
		_fail("prepared checkpoint unexpectedly entered an earlier story")
		return
	var destination: Vector3 = game.cuba_world.home_spawn if at_worksite else _outside_spawn()
	if not destination.is_finite():
		_fail("no safe outside spawn was found near the existing home")
		return
	game.garage.inside = false
	game.player.global_position = destination
	game.player.velocity = Vector3.ZERO
	game.first_person = true
	game._face_cuba_home()
	game._apply_camera_mode()
	# Every builder session restores viewing conditions, including resumes.
	# The selected QA profile retains the wall, care episode and wallet.
	game.business.life.state.minutes = 600.0
	game.business.life.state.fullness = 95.0
	game.business.life.state.fatigue = 0.0
	game.garage.state.bathroom.need = 0.0
	game._update_visual_lighting(true)
	# The selected job keeps its real phone, objective, materials and reward.
	# Only its previous chapters and waiting period are prepared by this entry.
	game.business.daniel_call = Callable()
	game.business.yordi_call = Callable()
	game.business.kiko_call = Callable()
	game.business.daniel_objective = Callable()
	game.business.yordi_objective = Callable()
	game.business.kiko_objective = Callable()
	if at_worksite:
		game.business.close()
		# An existing preview keeps its placed blocks, window and paid state.
		# Only an unaccepted copied offer is advanced to the selected worksite.
		if String(roof.phase()) in ["locked","offered"]: roof.data.phase = "accepted"
		roof._find_roof()
		if roof.entrance.is_empty():
			_fail("no real residential rooftop passed the mission's physical checks")
			return
		roof._enter()
		if not roof.active:
			_fail("rooftop entrance refused; outside=%s free_hands=%s" % [roof._free_outside(),game.garage._free_hands()])
			return
		# New floor/wall bodies must enter physics before player simulation starts.
		await physics_frame
		await physics_frame
		await process_frame
		var stand: Vector3 = game.player.global_position
		var support := game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(stand,stand-Vector3.UP*1.3,2))
		if support.is_empty() or absf(float(support.position.y)-float(roof.origin.y))>.12:
			_fail("the selected rooftop worksite has no registered supporting floor")
			return
	elif String(roof.phase())=="locked": roof.call_time = maxf(0.0,float(roof.CALL_DELAY)-1.0)
	game.set_process(true)
	game.set_physics_process(true)
	game.business.ledger.save_game()
	loading_metrics.total_ms = Time.get_ticks_msec()-load_started
	loading_metrics.mission = mission_id
	var metrics_file := FileAccess.open("user://mission_preview_loading.json",FileAccess.WRITE)
	if metrics_file!=null: metrics_file.store_string(JSON.stringify(loading_metrics))
	print("MyCity PREVIEW CARGA | total_ms=",loading_metrics.total_ms," | mundo_ms=",loading_metrics.world_ms," | texturas_ms=",loading_metrics.get("texture_ms",0)," | cache_texturas=",loading_metrics.get("texture_hits",0),"/",loading_metrics.get("texture_hits",0)+loading_metrics.get("texture_misses",0))
	loading.queue_free()
	_preview_badge()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("MISSION PREVIEW READY | mission=",mission_id," | phase=",roof.phase()," | active=",roof.active," | blocks=",roof.count(),"/",roof.slots.size()," | cash=",game.business.ledger.cash," | profile=",OS.get_user_data_dir()," | seeded=",seeded_this_launch)
	game.business._notify("Segunda misión de Carlos · Prepara la mezcla, extiende mortero y coloca tres bloques con E." if at_worksite else "Vista previa · Carlos te llamará para trabajar con bloques y una ventana. P: teléfono.")

func _outside_spawn() -> Vector3:
	var anchor: Vector3 = game.cuba_world.home_spawn
	var ground_y := anchor.y-.86
	var space := game.get_world_3d().direct_space_state
	for shift in [Vector3.ZERO,Vector3(.6,0,0),Vector3(-.6,0,0),Vector3(0,0,.6),Vector3(0,0,-.6),Vector3(.9,0,.9),Vector3(-.9,0,-.9)]:
		var at: Vector3 = anchor+shift
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.2,at-Vector3.UP*1.8,1|2))
		if hit.is_empty() or hit.normal.y<.65 or absf(float(hit.position.y)-ground_y)>.40: continue
		var point: Vector3 = hit.position+Vector3.UP*.86
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = game.player_shape.shape
		query.transform = Transform3D(Basis.IDENTITY,point)
		query.collision_mask = 1|4|8|32
		query.exclude = [game.player.get_rid()]
		if space.intersect_shape(query,1).is_empty(): return point
	return Vector3.INF

func _preview_badge() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	root.add_child(layer)
	var badge := Label.new()
	badge.position = Vector2(14,80)
	badge.text = "VISTA PREVIA · Bloques y ventana"
	badge.add_theme_color_override("font_color",Color("#ffe8a3"))
	badge.add_theme_color_override("font_outline_color",Color("#172330"))
	badge.add_theme_constant_override("outline_size",5)
	badge.add_theme_font_size_override("font_size",17)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(badge)

func _fail(message: String) -> void:
	failed = true
	printerr("MISSION PREVIEW ERROR: ",message)
	quit(1)
