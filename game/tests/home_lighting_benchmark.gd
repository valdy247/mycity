extends SceneTree
# Real rental geometry and lights, isolated from mission/economy controllers.
const Home = preload("res://home_garage.gd")
const Business = preload("res://business_mission.gd")
const Life = preload("res://city_life.gd")
const World = preload("res://cuba_world.gd")
var failures := 0
var results: Array = []

class FixtureHome extends Home:
	func _save() -> void: pass
	func _refresh_preview() -> void: pass
	func _refresh_carried() -> void: pass
	func _refresh_tv_screen() -> void: pass

class FixtureGame extends Node3D:
	var adaptation_mode := true
	var graphics_quality := 0
	var low_graphics := true
	var first_person := true
	var cuba_world: World
	var business: Business
	var player: Node3D
	var play_camera: Camera3D
	var backpack
	var monte_services

func _initialize() -> void:
	root.hide()
	var folder := OS.get_user_data_dir().replace("\\","/")
	if not folder.ends_with("/MyCityReview/RuntimePerformance"):
		printerr("REFUSED home lighting: isolated RuntimePerformance profile required")
		quit(1)
		return
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL home lighting: ",label)

func _shadow_count(home: Home) -> int:
	var count := 0
	for node in home.interior.find_children("*","Light3D",true,false):
		if node.visible and node.shadow_enabled: count += 1
	return count

func _stats(samples: Array[float]) -> Dictionary:
	samples.sort()
	var total := 0.0
	for value in samples: total += value
	return {"count":samples.size(),"mean_ms":total/samples.size(),"p95_ms":samples[mini(samples.size()-1,floori(samples.size()*.95))],"max_ms":samples.back()}

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1000,562)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var game := FixtureGame.new()
	viewport.add_child(game)
	game.cuba_world = World.new()
	game.add_child(game.cuba_world)
	game.cuba_world.set_process(false)
	game.business = Business.new()
	game.add_child(game.business)
	game.business.ledger.persistence_enabled = false
	game.business.life = Life.new()
	game.business.life.state = {"meal":{},"minutes":600.0,"day":1,"bed_unmade":false}
	game.business.layer = CanvasLayer.new()
	game.business.add_child(game.business.layer)
	game.player = Node3D.new()
	game.add_child(game.player)
	game.play_camera = Camera3D.new()
	game.add_child(game.play_camera)
	game.play_camera.current = true
	game.play_camera.fov = 68.0
	game.play_camera.far = 38.0
	var environment := WorldEnvironment.new()
	game.add_child(environment)
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#b9d9ef")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e9e3d5")
	var home := FixtureHome.new()
	game.add_child(home)
	home.setup(game)
	home.inside = true
	# Full-switch state is fixed for all profiles; no save or interaction runs.
	for room in home.home_room_lights:
		home.state.home_lights[room] = true
		home._refresh_light_switch(room)
	for entry in home.home_windows:
		entry.window = true
		entry.curtain = true
	var night := OS.get_cmdline_user_args().has("--home-light-night")
	var daylight := 0.0 if night else 1.0
	var sample_views: Array = ["sala"] if night else ["sala","garaje","dormitorio"]
	var output_tag := "_night" if night else ""
	for quality in [0,1,2]:
		game.graphics_quality = quality
		game.low_graphics = quality==0
		for view in sample_views:
			var at: Vector3
			var target: Vector3
			match view:
				"sala":
					at = Vector3(-.9,111.55,4.55)
					target = Vector3(-4.0,111.3,-.4)
				"garaje":
					at = Vector3(1.0,111.55,4.1)
					target = Vector3(4.5,111.2,-2.3)
				_:
					at = Vector3(-1.4,111.55,-2.7)
					target = Vector3(-4.5,111.0,-4.3)
			game.player.global_position = at-Vector3.UP*.65
			game.play_camera.global_position = at
			game.play_camera.look_at(target)
			environment.environment.ambient_light_energy = home.update_home_lighting(daylight,true)
			for i in range(24): await process_frame
			var samples: Array[float] = []
			var previous := Time.get_ticks_usec()
			for i in range(120):
				await process_frame
				var now := Time.get_ticks_usec()
				samples.append(float(now-previous)/1000.0)
				previous = now
			var sample := {"quality":quality,"room":view,"day":daylight,"shadows":_shadow_count(home),"frame":_stats(samples),"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}
			results.append(sample)
			print("HOME LIGHTING sample ",JSON.stringify(sample))
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				viewport.get_texture().get_image().save_png("user://home_lighting_q%d_%s%s.png" % [quality,view,output_tag])
	# Light energy and transmission remain authoritative when inactive.
	home.update_home_lighting(0.0,false)
	_check(_shadow_count(home)==0,"leaving the interior disables its shadows")
	var file := FileAccess.open("user://home_lighting_benchmark"+output_tag+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"results":results,"failures":failures},"\t"))
	file.close()
	print("HOME LIGHTING: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
