extends SceneTree
const World = preload("res://cuba_world.gd")
const Builder = preload("res://city_builder.gd")
var world: Node3D
var camera: Camera3D
var corner := Vector3.ZERO
var samples: Array[float] = []
var warmup := 0.0
var previous_usec := 0
var finished := false

class Views extends Node:
	var select_view: Callable
	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode>=KEY_1 and event.keycode<=KEY_3:
			select_view.call(int(event.keycode-KEY_1))

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	world = World.new()
	for arg in OS.get_cmdline_user_args():
		if not String(arg).begins_with("--baseline-facades="): continue
		var control := GDScript.new()
		var before := FileAccess.get_file_as_string(String(arg).trim_prefix("--baseline-facades="))
		# Override only the original cafe build in a compatible subclass;
		# the rest of the running city is identical for the comparison.
		var source := "extends \"res://real_facades.gd\"\n"
		for method in ["_tejas_cafe","build"]:
			var start := before.find("\nfunc "+String(method)+"(")
			var end := before.find("\nfunc ",start+1)
			if end<0: end = before.length()
			var body := before.substr(start,end-start)
			if method=="_tejas_cafe": body = body.replace("tile: Vector2i,h: float) -> bool:","tile: Vector2i,h: float,plan: Dictionary = {}) -> bool:")
			source += body+"\n"
		control.source_code = source
		if control.reload()!=OK:
			quit(1)
			return
		world.real_facades = control.new()
	if not world.load_map():
		quit(1)
		return
	root.add_child(world)
	var builder := Builder.new()
	root.add_child(builder)
	world.setup(builder)
	if not world.editable_buildings.has("360422640"):
		printerr("FAIL: Tejas cafe did not render")
		quit(1)
		return
	for fp in world.geography.footprints:
		if String(fp.id)!="360422640": continue
		var best := INF
		for p in fp.poly:
			if p.y<best:
				best = p.y
				corner = Vector3(p.x,0,p.y)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#b1cbd4")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .65
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50,-30,0)
	root.add_child(sun)
	camera = Camera3D.new()
	camera.fov = 65.0
	root.add_child(camera)
	camera.current = true
	_show_view(0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	world._detail_stream_update(camera.position)
	var controls := Views.new()
	controls.select_view = _show_view
	root.add_child(controls)
	print("TEJAS PREVIEW | id=360422640 | corner=",corner," | height=",world.editable_buildings["360422640"].height," | rendered: PASS")
	if OS.get_cmdline_user_args().has("--audit-only"): quit()

func _show_view(index: int) -> void:
	var offsets := [Vector3(-.8,4.2,-24),Vector3(-16,3.0,-12),Vector3(14,3.4,-10)]
	camera.position = corner+Vector3(offsets[index])
	camera.look_at(corner+Vector3(0,4.8,3.0))

func _process(delta: float) -> bool:
	if not is_instance_valid(camera) or finished: return false
	if not OS.get_cmdline_user_args().has("--benchmark"): return false
	warmup += delta
	var now := Time.get_ticks_usec()
	if warmup>5.0 and previous_usec>0: samples.append(float(now-previous_usec)/1000.0)
	previous_usec = now
	if samples.size()<240: return false
	finished = true
	var total := 0.0
	for sample in samples: total += sample
	samples.sort()
	print("TEJAS BENCHMARK | frames=240 | mean_ms=",total/240.0," | p95_ms=",samples[228]," | draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," | primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if not OS.get_cmdline_user_args().has("--keep-open"): quit()
	return false
