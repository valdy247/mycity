extends Node
# Opt-in gameplay QA. Only normal input events enter the game; this node never
# changes player transforms, mission phases, inventory, or checkpoints.
const COMMAND_FILE := "user://review_control.json"
const RESPONSE_FILE := "user://review_observation.json"
const PROFILES := ["/MyCityReview/Airport","/MyCityReview/AirportBenchmark","/MyCityReview/AirportPlaythrough","/MyCityReview/MissionPreviewBlocks"]
const KEYS := {"W":KEY_W,"A":KEY_A,"S":KEY_S,"D":KEY_D,"UP":KEY_UP,"DOWN":KEY_DOWN,"LEFT":KEY_LEFT,"RIGHT":KEY_RIGHT,"SHIFT":KEY_SHIFT,"CTRL":KEY_CTRL,"SPACE":KEY_SPACE,"E":KEY_E,"F":KEY_F,"G":KEY_G,"R":KEY_R,"ESCAPE":KEY_ESCAPE,"ENTER":KEY_ENTER,"TAB":KEY_TAB,"P":KEY_P,"B":KEY_B,"I":KEY_I,"X":KEY_X,"V":KEY_V,"C":KEY_C,"Q":KEY_Q,"T":KEY_T,"1":KEY_1,"2":KEY_2,"3":KEY_3,"4":KEY_4,"5":KEY_5,"6":KEY_6,"7":KEY_7,"8":KEY_8,"9":KEY_9,"0":KEY_0,"F7":KEY_F7,"F10":KEY_F10,"F11":KEY_F11}
var enabled := false
var last_id := ""
var active_id: Variant
var held: Array[int] = []
var held_buttons: Array[int] = []
var release_at := 0
var poll_left := 0.0
var frame_times: Array[float] = []
var capture_reports: Node
var injecting_input := false

static func allowed_profile(path: String) -> bool:
	var normalized := path.replace("\\","/").trim_suffix("/")
	for suffix in PROFILES:
		if normalized.ends_with(String(suffix)): return true
	return false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = OS.get_cmdline_user_args().has("--review-controls") and allowed_profile(OS.get_user_data_dir())
	if OS.get_cmdline_user_args().has("--new-story"): enabled = false
	if not enabled:
		set_process(false)
		return
	print("REVIEW CONTROLS enabled | ",OS.get_user_data_dir())
	if OS.get_cmdline_user_args().has("--review-click-capture"):
		capture_reports = load("res://tests/review_click_capture.gd").new() as Node
		capture_reports.setup(Callable(self,"_observe"),Callable(self,"_is_injected_input"),true)
		add_child(capture_reports)
	_respond("ready","ready","")

func _process(delta: float) -> void:
	if not enabled: return
	# Main owns the shared reporter. Keep the original airport capture until
	# that scene is ready, then adopt its instance instead of opening two forms.
	var scene := get_tree().current_scene
	if is_instance_valid(scene) and scene.has_method("_building_report_observation"):
		var production: Node = scene.get("capture_reports")
		if is_instance_valid(production) and capture_reports!=production:
			if is_instance_valid(capture_reports) and capture_reports.get_parent()==self:
				capture_reports.capture_enabled = false
				capture_reports.set_process_input(false)
				capture_reports.queue_free()
			capture_reports = production
			capture_reports.injected = Callable(self,"_is_injected_input")
			capture_reports.observe = Callable(self,"_observe_report")
	if is_instance_valid(capture_reports): _ensure_capture_input_order()
	frame_times.append(delta*1000.0)
	if frame_times.size()>120: frame_times.pop_front()
	if release_at>0 and Time.get_ticks_msec()>=release_at:
		_release_keys()
		_respond(active_id,"done","")
	poll_left -= delta
	if poll_left>0.0: return
	poll_left = .05
	if not FileAccess.file_exists(COMMAND_FILE): return
	var file := FileAccess.open(COMMAND_FILE,FileAccess.READ)
	if file==null: return
	if file.get_length()>65536:
		file.close()
		return
	var value: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not value is Dictionary or not value.has("id"): return
	var id := String(value.id)
	if id.is_empty() or id==last_id: return
	last_id = id
	_execute(value)

func _execute(command: Dictionary) -> void:
	if not enabled: return
	var id: Variant = command.id
	var operation := String(command.get("command",command.get("op","state"))).to_lower()
	if bool(_read(capture_reports,"editor_open",false)) and operation in ["keys","press","mouse","look","click"]:
		_respond(id,"busy","A player report is being edited; gameplay input is suspended.")
		return
	if operation=="stop":
		_release_keys()
		_respond(id,"done","")
		return
	if operation=="state":
		_respond(id,"done","")
		return
	if operation=="keys" or operation=="press" or operation=="mouse":
		if release_at>0:
			_respond(id,"busy","Send stop before replacing held input.")
			return
		var mouse_hold := operation=="mouse"
		if mouse_hold and String(command.get("button","LEFT")).to_upper()!="LEFT":
			_respond(id,"error","Unsupported game mouse button")
			return
		var names: Variant = command.get("keys",[] if mouse_hold else [command.get("key","E")])
		if not names is Array or (names.is_empty() and not mouse_hold) or names.size()>5:
			_respond(id,"error","keys must contain at most five names and may be empty only for mouse")
			return
		var codes: Array[int] = []
		for name in names:
			var key := String(name).to_upper()
			if not KEYS.has(key):
				_respond(id,"error","Unsupported game key: "+key)
				return
			if not codes.has(int(KEYS[key])): codes.append(int(KEYS[key]))
		var seconds := float(command.get("seconds",.12 if operation=="press" else .5))
		if not is_finite(seconds):
			_respond(id,"error","Invalid key duration")
			return
		active_id = id
		for code in codes:
			held.append(code)
			_key_event(code,true)
		if mouse_hold:
			held_buttons.append(MOUSE_BUTTON_LEFT)
			_mouse_button_event(MOUSE_BUTTON_LEFT,true)
		release_at = Time.get_ticks_msec()+roundi(clampf(seconds,.05,4.0)*1000.0)
		_respond(id,"active","")
		return
	if operation=="look":
		var dx := float(command.get("dx",0.0))
		var dy := float(command.get("dy",0.0))
		if not is_finite(dx) or not is_finite(dy):
			_respond(id,"error","Invalid mouse motion")
			return
		var event := InputEventMouseMotion.new()
		event.relative = Vector2(clampf(dx,-2000.0,2000.0),clampf(dy,-2000.0,2000.0))
		event.screen_relative = event.relative
		event.position = get_viewport().get_mouse_position()
		event.global_position = event.position
		event.window_id = get_tree().root.get_window_id()
		_dispatch_input(event)
		_respond(id,"done","")
		return
	if operation=="click":
		if not held_buttons.is_empty():
			_respond(id,"busy","Send stop before clicking with a held mouse button.")
			return
		var point := Vector2(float(command.get("x",0.0)),float(command.get("y",0.0)))
		var size := get_viewport().get_visible_rect().size
		if not point.is_finite() or not Rect2(Vector2.ZERO,size).has_point(point):
			_respond(id,"error","Click must lie inside the game viewport")
			return
		for pressed in [true,false]:
			var event := InputEventMouseButton.new()
			event.position = point
			event.global_position = point
			event.window_id = get_tree().root.get_window_id()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = pressed
			_dispatch_input(event)
		_respond(id,"done","")
		return
	if operation=="screenshot":
		if DisplayServer.get_name()=="headless":
			_respond(id,"error","Viewport capture requires a rendering driver")
			return
		_capture(id)
		return
	_respond(id,"error","Unknown review command")

func _key_event(code: int,pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.shift_pressed = held.has(KEY_SHIFT)
	event.ctrl_pressed = held.has(KEY_CTRL)
	event.window_id = get_tree().root.get_window_id()
	_dispatch_input(event)

func _mouse_button_event(button: int,pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = get_viewport().get_mouse_position()
	event.global_position = event.position
	event.window_id = get_tree().root.get_window_id()
	event.button_index = button
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held_buttons.has(MOUSE_BUTTON_LEFT) else 0
	event.pressed = pressed
	_dispatch_input(event)

func _is_injected_input() -> bool:
	return injecting_input

func _ensure_capture_input_order() -> void:
	# Input traverses siblings in reverse order. Observe clicks before the
	# active scene consumes them, including after a normal scene change.
	var parent := get_parent()
	if parent!=null and get_index()!=parent.get_child_count()-1:
		parent.move_child(self,parent.get_child_count()-1)

func _dispatch_input(event: InputEvent) -> void:
	var previous := injecting_input
	injecting_input = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	injecting_input = previous

func _release_keys() -> void:
	var release := held.duplicate()
	var buttons := held_buttons.duplicate()
	held.clear()
	held_buttons.clear()
	release_at = 0
	for code in release: _key_event(int(code),false)
	for button in buttons: _mouse_button_event(int(button),false)

func _exit_tree() -> void:
	_release_keys()

func _capture(id: Variant) -> void:
	_respond(id,"capturing","")
	await RenderingServer.frame_post_draw
	if not is_inside_tree(): return
	var img := get_viewport().get_texture().get_image()
	if img==null or img.is_empty():
		_respond(id,"error","Empty game viewport")
		return
	var folder := "user://review_captures"
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder+"/"+String(id).sha256_text().substr(0,16)+".png"
	var result := img.save_png(path)
	_respond(id,"done" if result==OK else "error","" if result==OK else "Could not save viewport",{"image_path":ProjectSettings.globalize_path(path),"image_size":[img.get_width(),img.get_height()]})

func _read(object: Variant,key: String,fallback: Variant = null) -> Variant:
	if typeof(object)==TYPE_OBJECT and not is_instance_valid(object): return fallback
	if object is Dictionary: return object.get(key,fallback)
	if typeof(object)!=TYPE_OBJECT: return fallback
	for property in object.get_property_list():
		if String(property.name)==key: return object.get(key)
	return fallback

func _safe(value: Variant,depth: int = 0) -> Variant:
	if depth>3: return null
	if typeof(value)==TYPE_OBJECT and not is_instance_valid(value): return null
	if value is Vector3: return [value.x,value.y,value.z]
	if value is Vector2: return [value.x,value.y]
	if value is Transform3D: return {"origin":_safe(value.origin,depth+1)}
	if value is Node3D and is_instance_valid(value):
		return {"name":String(value.name),"position":_safe(value.global_position),"rotation":_safe(value.global_rotation),"visible":value.is_visible_in_tree()}
	if value is Dictionary:
		var result := {}
		for key in value:
			var item: Variant = value[key]
			if typeof(item) in [TYPE_CALLABLE,TYPE_RID]: continue
			result[String(key)] = _safe(item,depth+1)
		return result
	if value is Array or value is PackedVector3Array:
		var result := []
		for i in range(mini(value.size(),32)): result.append(_safe(value[i],depth+1))
		return result
	if value is String or value is StringName: return String(value)
	if value is int or value is float or value is bool or value==null: return value
	return null

func _observe_report() -> Dictionary:
	var result := _observe()
	var scene := get_tree().current_scene
	if is_instance_valid(scene) and scene.has_method("_selected_building_report"):
		result.selection = scene._selected_building_report()
	return result

func _observe() -> Dictionary:
	var scene := get_tree().current_scene
	if not is_instance_valid(scene): return {"scene":"loading"}
	var result := {"scene":String(scene.name),"scene_path":scene.scene_file_path,"ticks_ms":Time.get_ticks_msec(),"held_keys":held,"held_mouse_buttons":held_buttons,"mouse_mode":Input.mouse_mode,"viewport_size":_safe(get_viewport().get_visible_rect().size)}
	result.player = _safe(_read(scene,"player"))
	result.camera = _safe(get_viewport().get_camera_3d())
	result.yaw = _read(scene,"yaw")
	result.pitch = _read(scene,"pitch")
	for field in ["objective","prompt","dialogue","message","status","exit_message"]:
		var item: Variant = _read(scene,field)
		result[field] = item if item is String else _read(item,"text","")
	var progress: Variant = _read(scene,"progress")
	result.airport_stage = _read(progress,"stage")
	result.airport_preparing = _read(scene,"airport_preparing",false)
	result.menu_open = _read(scene,"menu_open",false)
	var arrival: Variant = _read(scene,"arrival_story")
	var investment: Variant = _read(arrival,"investment")
	var morning: Variant = _read(arrival,"morning")
	if String(result.objective).is_empty(): result.objective = _read(_read(arrival,"objective"),"text","")
	if String(result.prompt).is_empty(): result.prompt = _read(_read(arrival,"subtitle"),"text","")
	result.arrival_phase = _read(arrival,"phase")
	result.investment_phase = _read(investment,"phase")
	result.morning_phase = _read(morning,"phase")
	result.click_reports = {"enabled":is_instance_valid(capture_reports) and bool(capture_reports.capture_enabled),"editing":_read(capture_reports,"editor_open",false),"saved":_read(capture_reports,"saved_reports",0),"last_error":_read(capture_reports,"last_error","")}
	result.investment_carry = _safe(_read(investment,"carry"))
	var business: Variant = _read(scene,"business")
	var ledger: Variant = _read(business,"ledger")
	result.ledger_stage = _read(ledger,"stage")
	result.cash = _read(ledger,"cash")
	result.mission_heading = _read(_read(business,"mission_heading"),"text","")
	result.mission_next = _read(_read(business,"mission_next"),"text","")
	result.anchors = {}
	for entry in [{"key":"scene","node":scene},{"key":"arrival","node":arrival},{"key":"investment","node":investment},{"key":"morning","node":morning}]:
		var owner: Variant = entry.node
		if typeof(owner)!=TYPE_OBJECT or not is_instance_valid(owner): continue
		var owner_key := String(entry.key)
		var targets := {}
		for field in ["cart","taxi","cab","officer","driver","previous","bags","actor","clerk","table","fridge","neighbor","home","marker","cargo_marker","carry_table"]:
			var value: Variant = _read(owner,field)
			if value!=null: targets[field] = _safe(value)
		var script := owner.get_script() as Script
		if script!=null:
			for name in script.get_script_constant_map():
				var value: Variant = script.get_script_constant_map()[name]
				if value is Vector3: targets[String(name)] = _safe(value)
		result.anchors[owner_key] = targets
	var city: Variant = _read(scene,"cuba_world")
	result.world_home = _safe(_read(city,"garage_home_site"))
	result.world_factory = _safe(_read(city,"food_factory"))
	var sorted := frame_times.duplicate()
	sorted.sort()
	var total := 0.0
	for sample in sorted: total += sample
	result.metrics = {"fps":Engine.get_frames_per_second(),"mean_frame_ms":total/maxi(1,sorted.size()),"p95_frame_ms":sorted[mini(sorted.size()-1,int(sorted.size()*.95))] if not sorted.is_empty() else 0.0,"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,"physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,"node_count":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"static_memory":Performance.get_monitor(Performance.MEMORY_STATIC)}
	return result

func _respond(id: Variant,status: String,message: String,extra: Dictionary = {}) -> void:
	var reply := {"id":id,"status":status,"message":message,"observation":_observe()}
	reply.merge(extra)
	var file := FileAccess.open(RESPONSE_FILE+".tmp",FileAccess.WRITE)
	if file==null: return
	file.store_string(JSON.stringify(reply))
	file.close()
	DirAccess.rename_absolute(RESPONSE_FILE+".tmp",RESPONSE_FILE)
