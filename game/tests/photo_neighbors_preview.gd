extends SceneTree
const World = preload("res://cuba_world.gd")
const Builder = preload("res://city_builder.gd")
var world: Node3D
var camera: Camera3D
var samples: Array[float] = []
var warmup := 0.0
var previous_usec := 0
var benchmark_finished := false

class PreviewKeys extends Node:
	var select_view: Callable
	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode>=KEY_1 and event.keycode<=KEY_6:
			select_view.call(int(event.keycode-KEY_1))

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var baseline_path := ""
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--baseline-script="): baseline_path = String(arg).trim_prefix("--baseline-script=")
	if not baseline_path.is_empty():
		# Optional read-only control version; normal previews use current code.
		var control := GDScript.new()
		control.source_code = FileAccess.get_file_as_string(baseline_path)
		if control.reload()!=OK:
			quit(1)
			return
		world = control.new()
	else:
		world = World.new()
	if not world.load_map():
		quit(1)
		return
	root.add_child(world)
	var builder := Builder.new()
	root.add_child(builder)
	world.setup(builder)
	var ids := ["578108833","578108832","578108831","578108830"]
	for id in ids:
		assert(world.editable_buildings.has(id),"Missing rendered neighbor "+id)
		var building: Dictionary = world.editable_buildings[id]
		print("PREVIEW rendered=",id," | height=",building.height," | front=",building.front)
	var home: Dictionary = world.editable_buildings["578108825"]
	assert(absf(Vector3(home.front.a).distance_to(home.front.b)-5.8367085)<.001,"Residence frontage changed")
	print("PREVIEW residence geometry preserved; all four neighbors rendered: PASS")
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#a7c6d3")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = .7
	root.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-35,0)
	root.add_child(sun)
	camera = Camera3D.new()
	root.add_child(camera)
	var front: Dictionary = world.editable_buildings["578108833"].front
	var focus: Vector3 = front.mid+Vector3.UP*3.8
	camera.position = focus+Vector3(front.normal)*9.0+Vector3.UP*.5
	camera.fov = 85.0
	camera.look_at(focus)
	camera.current = true
	var controls := PreviewKeys.new()
	controls.select_view = _show_view
	root.add_child(controls)
	# Fixed street camera makes before/after timings directly comparable.
	camera.position = Vector3(-54.0,3.4,-137.0)
	camera.look_at(Vector3(-52.0,4.6,-115.0))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	world._detail_stream_update(camera.position)
	if OS.get_cmdline_user_args().has("--audit-only"):
		quit()

func _process(_delta: float) -> bool:
	if not is_instance_valid(camera): return false
	if OS.get_cmdline_user_args().has("--benchmark") and not benchmark_finished:
		warmup += _delta
		var now := Time.get_ticks_usec()
		if warmup>5.0 and previous_usec>0: samples.append(float(now-previous_usec)/1000.0)
		previous_usec = now
		if samples.size()>=240:
			benchmark_finished = true
			var total := 0.0
			for sample in samples: total += sample
			samples.sort()
			print("BENCHMARK fixed camera | frames=",samples.size()," | mean_ms=",total/samples.size()," | p95_ms=",samples[int(samples.size()*.95)]," | draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," | primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			if not OS.get_cmdline_user_args().has("--keep-open"): quit()
	return false

func _show_view(index: int) -> void:
	if index==5:
		camera.position = Vector3(-54.0,3.4,-137.0)
		camera.look_at(Vector3(-52.0,4.6,-115.0))
		return
	var ids := ["578108825","578108833","578108832","578108831","578108830"]
	var front: Dictionary = world.editable_buildings[ids[index]].front
	var focus: Vector3 = front.mid+Vector3.UP*4.3
	camera.position = focus+Vector3(front.normal)*10.0
	camera.look_at(focus)
