extends SceneTree
const Reporter = preload("res://tests/review_click_capture.gd")
var failures := 0
var observation := {"objective":"Before click","investment_phase":"neighbor","player":{"position":[1,2,3]}}
var injected := false

class Fixture extends Reporter:
	var test_folder := ""
	var now := 1000
	var image_source: Image
	var allow_click := true
	func _report_directory() -> String: return test_folder
	func _now_msec() -> int: return now
	func _snapshot_image() -> Image: return image_source.duplicate() if image_source!=null else null
	func _gameplay_cursor_captured() -> bool: return allow_click
	func tick_reporter() -> void: super._process(0.0)

class GameReceiver extends Node:
	var mouse_presses := 0
	var key_presses := 0
	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed: mouse_presses += 1
		if event is InputEventKey and event.pressed: key_presses += 1

class MenuReceiver extends Node:
	var escaped := 0
	func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS
	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE,KEY_F10]: escaped += 1

func _initialize() -> void: _run.call_deferred()
func _check(ok: bool,message: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL report editor: ",message)

func _mouse(pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = Vector2(7,9)
	event.pressed = pressed
	return event

func _key(code: Key,pressed: bool=true,ctrl: bool=false,unicode: int=0) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.ctrl_pressed = ctrl
	event.unicode = unicode
	return event

func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _open(reporter: Fixture,at: int) -> void:
	reporter.now = at
	reporter._press(Vector2(7,9))
	reporter.now = at+100
	reporter._release()

func _run() -> void:
	root.gui_embed_subwindows = true
	var folder := OS.get_cache_dir().path_join("mycity-report-editor-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	var game := GameReceiver.new()
	var menu := MenuReceiver.new()
	root.add_child(game)
	root.add_child(menu)
	var reporter := Fixture.new()
	reporter.test_folder = folder.path_join("reports")
	reporter.image_source = Image.create(12,8,false,Image.FORMAT_RGBA8)
	reporter.image_source.fill(Color.RED)
	reporter.setup(func(): return observation,func(): return injected,true)
	root.add_child(reporter)
	var previous_mouse := Input.mouse_mode
	_send(_mouse(true))
	_check(game.mouse_presses==1 and reporter.pending,"press still reaches gameplay and freezes a frame")
	observation.objective = "Changed after press"
	reporter.image_source.fill(Color.BLUE)
	reporter.now = 1120
	_send(_mouse(false))
	await process_frame
	await process_frame
	_check(reporter.editor_open and paused and reporter.saved_reports==0,"short release opens paused editor without publishing")
	_check(reporter.editor_text.has_focus(),"comment field receives keyboard focus")
	reporter.now = 1800
	reporter.tick_reporter()
	_check(reporter.pending_image!=null and reporter.editor_open,"typing past click duration preserves frozen draft")
	var game_keys := game.key_presses
	_send(_key(KEY_W,true,false,119))
	_send(_key(KEY_W,false))
	_check(game.key_presses==game_keys and reporter.editor_text.text.contains("w"),"typing W reaches text, not gameplay")
	_send(_key(KEY_F10))
	_check(menu.escaped==0 and paused and reporter.editor_open,"pause-menu hotkey cannot dismiss report pause")
	_send(_mouse(true))
	_send(_mouse(false))
	_check(reporter.saved_reports==0 and reporter.editor_open,"clicks in editor do not create another report")
	_check(not reporter._submit_comment(" ") and reporter.editor_open,"empty report requires comment or reference")
	var description := "Aquí debemos hacer la casa de Albertico más realista.\nFachada azul y balcón de \"hierro\"."
	reporter.editor_text.text = description
	_send(_key(KEY_ENTER,true,true))
	_check(reporter.saved_reports==1 and not reporter.editor_open and not paused,"Ctrl+Enter saves once and resumes prior gameplay")
	_check(Input.mouse_mode==previous_mouse and not Input.is_physical_key_pressed(KEY_W),"cursor and released keyboard state are restored")
	var report: Dictionary = reporter.last_report
	_check(report.get("description","")==description and report.observation.objective=="Before click","UTF-8 comment and press-time context remain exact")
	_check(report.release_ticks_ms==1120 and int(report.version)==2,"release time is not replaced by time spent writing")
	var restored: Variant = JSON.parse_string(FileAccess.get_file_as_string(report.metadata_path))
	var image := Image.load_from_file(report.image_path)
	_check(restored.description==description and image.get_pixel(0,0)==Color.RED,"published JSON and PNG round-trip together")
	_check(not reporter._submit_comment(description) and reporter.saved_reports==1,"duplicate submit cannot publish twice")
	_send(_key(KEY_W))
	_check(game.key_presses==game_keys+1,"a new W reaches gameplay after closing")
	_send(_key(KEY_W,false))
	# Cooldown and long hold retain gameplay behaviour without opening editor.
	reporter.now = 2000
	reporter._input(_mouse(true))
	reporter._input(_mouse(false))
	_check(not reporter.editor_open and reporter.saved_reports==1,"cooldown suppresses repeated reports")
	reporter.now = 4000
	reporter._input(_mouse(true))
	reporter.now = 4500
	reporter._input(_mouse(false))
	_check(not reporter.editor_open and reporter.pending_image==null,"holding to sweep does not open editor")
	injected = true
	reporter.now = 5000
	reporter._input(_mouse(true))
	reporter._input(_mouse(false))
	_check(not reporter.editor_open,"agent-injected click does not open editor")
	injected = false
	reporter.allow_click = false
	reporter._input(_mouse(true))
	reporter._input(_mouse(false))
	_check(not reporter.editor_open,"ordinary menu clicks retain their function")
	reporter.allow_click = true
	# Cancel keeps both gameplay and an existing menu pause unchanged.
	_open(reporter,6000)
	_send(_key(KEY_ESCAPE))
	_check(not reporter.editor_open and not paused and menu.escaped==0,"Escape cancels only the report")
	paused = true
	_open(reporter,8000)
	reporter._cancel_report()
	_check(paused,"closing report preserves a pause it did not own")
	paused = false
	# Optional local reference is copied, not moved or loaded as a game texture.
	var reference_source := folder.path_join("fachada.png")
	var reference := Image.create(9,7,false,Image.FORMAT_RGBA8)
	reference.fill(Color.GREEN)
	reference.save_png(reference_source)
	var original_hash := FileAccess.get_sha256(reference_source)
	_open(reporter,10000)
	reporter.reference_path = reference_source
	_check(reporter._submit_comment(""),"image-only report is accepted")
	var with_reference: Dictionary = reporter.last_report
	_check(with_reference.reference_image.original_name=="fachada.png" and FileAccess.get_sha256(with_reference.reference_image.image_path)==original_hash,"reference bytes and filename are retained")
	_check(FileAccess.get_sha256(reference_source)==original_hash,"source reference remains untouched")
	# Real I/O failure must keep image, comment and attachment for retry.
	var blocked := folder.path_join("blocked")
	var file := FileAccess.open(blocked,FileAccess.WRITE)
	file.store_string("test-owned file")
	file.close()
	reporter.test_folder = blocked.path_join("cannot-create")
	_open(reporter,12000)
	reporter.reference_path = reference_source
	var draft_id := reporter.draft_id
	var count_before := reporter.saved_reports
	print("Expected I/O failure follows; draft must remain available.")
	_check(not reporter._submit_comment(description) and reporter.editor_open and paused,"failed write keeps report open and paused")
	_check(reporter.pending_image!=null and reporter.editor_text.text==description and reporter.reference_path==reference_source,"failed write preserves all user content")
	_check(reporter.saved_reports==count_before and not reporter.last_error.is_empty(),"failed write announces no successful report")
	# Cancelling the attachment picker must leave the report and its pause open.
	reporter._open_reference_picker()
	await process_frame
	_send(_key(KEY_ESCAPE))
	await process_frame
	_check(reporter.editor_open and paused and not reporter.reference_picker.visible and menu.escaped==0,"Escape dismisses only attachment picker")
	reporter.test_folder = folder.path_join("reports")
	_check(reporter._submit_comment(description) and reporter.last_report.id==draft_id and reporter.saved_reports==count_before+1,"retry publishes the same draft exactly once")
	# Invalid reference retains a usable draft; free during editing restores pause.
	_open(reporter,14000)
	reporter.reference_path = folder.path_join("missing.png")
	_check(not reporter._submit_comment(description) and reporter.editor_open,"missing reference cannot publish partial metadata")
	reporter.free()
	_check(not paused,"removing editor releases its own pause")
	game.free()
	menu.free()
	if failures==0: print("Report editor: focus/input, pause restore, UTF-8, optional reference, frozen frame, cancel/retry and holds: PASS | ",folder)
	quit(0 if failures==0 else 1)
