extends SceneTree
# Real mapped city, no player missions or gameplay checkpoint modifications.
const World = preload("res://cuba_world.gd")
const Builder = preload("res://city_builder.gd")
const FreeCamera = preload("res://review_free_camera.gd")
const IDS := ["397336695","668462303","668462304"]
const CAPTURE := "user://tejas_opposite_view.png"
var world: Node3D
var camera: Camera3D
var view_index := 0
var samples: Array[float] = []
var warmup := 0.0
var previous_usec := 0
var finished := false

class Views extends Node:
	var select_view: Callable
	func _unhandled_input(event: InputEvent) -> void:
		if not event is InputEventKey or not event.pressed or event.echo: return
		if event.keycode>=KEY_1 and event.keycode<=KEY_4:
			select_view.call(int(event.keycode-KEY_1))
		elif event.keycode==KEY_ESCAPE: get_tree().quit()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.title = "MyCity · Esquina frente a Tejas"
	world = World.new()
	if not world.load_map():
		printerr("OPPOSITE TEJAS PREVIEW ERROR: local OSM unavailable")
		world.free()
		quit(1)
		return
	root.add_child(world)
	var builder := Builder.new()
	root.add_child(builder)
	# The standalone preview must not generate and then discard surface detail.
	world.havana_textures.set_quality(0)
	world.setup(builder)
	for id in IDS:
		if not world.editable_buildings.has(id) or String(world.editable_buildings[id].get("name",""))!="Esquina frente a Tejas":
			printerr("OPPOSITE TEJAS PREVIEW ERROR: expected facade missing | id=",id)
			quit(1)
			return
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#b4cedc")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#eef0e8")
	environment.environment.ambient_light_energy = .70
	root.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-32,0)
	sun.light_color = Color("#fff5dc")
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	root.add_child(sun)
	camera = FreeCamera.new()
	camera.fov = 50
	camera.far = 450
	root.add_child(camera)
	camera.make_current()
	_show_view(3 if OS.get_cmdline_user_args().has("--portal-detail") else 0)
	var measuring := OS.get_cmdline_user_args().has("--benchmark")
	Engine.max_fps = 0 if measuring else 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if measuring else DisplayServer.VSYNC_ENABLED)
	var controls := Views.new()
	controls.select_view = _show_view
	root.add_child(controls)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var caption := Label.new()
	caption.text = "VUELO LIBRE · WASD mover · Espacio/E subir · Ctrl/Q bajar · Shift rápido\nMantén clic derecho para mirar · Rueda: velocidad · 1–3: Tejas · 4: portal\nSuelta clic derecho para usar el cursor · Esc: liberar mirada / salir"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.position = Vector2(12,10)
	caption.add_theme_font_size_override("font_size",16)
	caption.add_theme_color_override("font_color",Color("#fff5df"))
	caption.add_theme_color_override("font_outline_color",Color("#152332"))
	caption.add_theme_constant_override("outline_size",6)
	layer.add_child(caption)
	print("OPPOSITE TEJAS PREVIEW READY | ids=",IDS," | view=",view_index+1," | no missions | profile=",OS.get_user_data_dir())
	if OS.get_cmdline_user_args().has("--capture-once"):
		await _capture_once()

func _show_view(index: int) -> void:
	view_index = clampi(index,0,3)
	var positions := [Vector3(-408,2.5,410),Vector3(-386,2.3,439),Vector3(-414,17,433),Vector3(-402,10,407)]
	var targets := [Vector3(-379,5.0,403),Vector3(-374,3.4,412),Vector3(-378,4.8,402),Vector3(-389,1.8,402)]
	camera.position = positions[view_index]
	camera.look_at(targets[view_index])
	world._detail_stream_update(camera.position)
	warmup = 0
	previous_usec = 0
	samples.clear()
	finished = false

func _capture_once() -> void:
	# Allow the normal frame-budgeted stream to reach both target facade tiles
	# before saving. A six-frame snapshot can catch their panes mid-load.
	for i in range(180):
		await process_frame
		var complete := true
		for tile in [Vector2i(-5,4),Vector2i(-4,4)]:
			var entry: Dictionary = world.detail_stream_tiles.get(tile,{})
			if not entry.is_empty() and int(entry.next)<entry.items.size(): complete = false
		if i>=5 and complete: break
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(CAPTURE)
	if error!=OK:
		printerr("OPPOSITE TEJAS CAPTURE ERROR: ",error)
		quit(1)
		return
	print("OPPOSITE TEJAS CAPTURE | path=",ProjectSettings.globalize_path(CAPTURE)," | view=",view_index+1)
	if not OS.get_cmdline_user_args().has("--keep-open"): quit(0)

func _process(delta: float) -> bool:
	if not is_instance_valid(camera) or finished: return false
	if not OS.get_cmdline_user_args().has("--benchmark"): return false
	if OS.get_cmdline_user_args().has("--capture-once"): return false
	warmup += delta
	var now := Time.get_ticks_usec()
	if warmup>3.0 and previous_usec>0: samples.append(float(now-previous_usec)/1000.0)
	previous_usec = now
	if samples.size()<180: return false
	finished = true
	var total := 0.0
	for sample in samples: total += sample
	samples.sort()
	print("OPPOSITE TEJAS BENCHMARK | view=",view_index+1," | frames=180 | mean_ms=",total/180.0," | p95_ms=",samples[171]," | draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," | primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if not OS.get_cmdline_user_args().has("--keep-open"):
		quit(0)
	else:
		Engine.max_fps = 60
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	return false
