extends SceneTree
# Noninteractive capture in the dedicated benchmark profile. Never seeds or
# resets saves and never targets any user-controlled window.
const Airport = preload("res://airport.tscn")
const Progress = preload("res://airport_progress.gd")
const GAMEPLAY_FILES := ["pilar_business_v1.json","pilar_atares_inventory.json","mycity_adaptation_v1.json","mycity_adaptation_inventory_v1.json","mycity_chapter1_v2.json"]
const OUTPUT := "C:/mycity/airport-migration-portrait.png"

func _initialize() -> void:
	_run.call_deferred()

func _save_fingerprints() -> Dictionary:
	var result := {}
	for name in GAMEPLAY_FILES:
		var path := "user://"+String(name)
		result[name] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"
	return result

func _run() -> void:
	var folder := OS.get_user_data_dir().replace("\\","/").trim_suffix("/")
	if not folder.ends_with("MyCityReview/AirportCapture"):
		printerr("FAIL portrait capture: requires isolated AirportCapture user directory")
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--new-story"):
		printerr("FAIL portrait capture: reset argument is not allowed")
		quit(1)
		return
	var before := _save_fingerprints()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1000,650)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var airport := Airport.instantiate()
	# This must precede _ready() and any load/sync/animation callbacks.
	airport.progress.save_enabled = false
	viewport.add_child(airport)
	# _ready may read a saved checkpoint, but this shot uses local state only.
	airport.progress.stage = 1
	airport.progress.cart_attached = false
	airport._sync()
	var started := Time.get_ticks_msec()
	while airport.airport_preparing:
		await process_frame
		if Time.get_ticks_msec()-started>60000:
			printerr("FAIL portrait capture: airport loading timed out")
			quit(1)
			return
	airport.progress.stage = 1
	airport._sync()
	airport.player.position = Vector3(-2.7,.91,-24.8)
	airport.player.velocity = Vector3.ZERO
	airport.yaw = PI
	airport.pitch = -.14
	airport.player.rotation.y = airport.yaw
	airport.camera.rotation.x = airport.pitch
	for i in range(90): await process_frame
	await RenderingServer.frame_post_draw
	var picture := viewport.get_texture().get_image()
	if picture==null or picture.is_empty() or picture.save_png(OUTPUT)!=OK:
		printerr("FAIL portrait capture: screenshot could not be saved")
		quit(1)
		return
	if before!=_save_fingerprints():
		printerr("FAIL portrait capture: gameplay save fingerprint changed")
		quit(1)
		return
	print("AIRPORT PORTRAIT: PASS | ",OUTPUT," | size=",picture.get_size()," | loaded=",airport.airport_load_finished," | saves unchanged")
	quit(0)
