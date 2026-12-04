extends Node
# Shared gameplay/QA reporter. A short click freezes the frame at press and
# opens a comment editor. The world pauses until the report is saved/cancelled.
const REPORT_DIRECTORY := "user://review_reports"
const TAP_LIMIT_MS := 350
const COOLDOWN_MS := 1000
const FEEDBACK_MS := 800
const REFERENCE_LIMIT_BYTES := 20*1024*1024
const REFERENCE_EXTENSIONS := ["png","jpg","jpeg","webp"]
var capture_enabled := false
var observe: Callable
var injected: Callable
var allowed: Callable
var capture_busy := false
var saved_reports := 0
var last_error := ""
var last_report: Dictionary = {}
var pending := false
var pressed_at := 0
var next_capture_at := 0
var pending_image: Image
var pending_observation: Dictionary = {}
var pending_click := Vector2.ZERO
var pending_frame := 0
var pending_utc := ""
var attempts := 0
var feedback_until := 0
var feedback: Label
var editor_open := false
var editor_text: TextEdit
var editor_error: Label
var editor_panel: ColorRect
var editor_previous_pause := false
var editor_previous_mouse_mode := Input.MOUSE_MODE_VISIBLE
var editor_pause_owned := false
var editor_tree: SceneTree
var released_at := 0
var draft_id := ""
var reference_path := ""
var reference_picker: FileDialog
var reference_label: Label
var reference_remove: Button

func setup(observe_callback: Callable,injected_callback: Callable,active: bool) -> void:
	observe = observe_callback
	injected = injected_callback
	capture_enabled = active

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(capture_enabled)
	set_process(capture_enabled)
	if not capture_enabled: return
	saved_reports = _existing_reports()
	_make_feedback()
	_make_editor()

func _now_msec() -> int:
	return Time.get_ticks_msec()

func _report_directory() -> String:
	return REPORT_DIRECTORY

func _existing_reports() -> int:
	var directory := DirAccess.open(_report_directory())
	if directory==null: return 0
	var count := 0
	for name in directory.get_files():
		if String(name).begins_with("report_") and String(name).ends_with(".json") and not String(name).ends_with(".tmp.json"): count += 1
	return count

func _make_feedback() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 250
	add_child(layer)
	feedback = Label.new()
	layer.add_child(feedback)
	feedback.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	feedback.offset_left = -360
	feedback.offset_right = -14
	feedback.offset_top = 34
	feedback.offset_bottom = 65
	feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feedback.add_theme_font_size_override("font_size",16)
	feedback.add_theme_color_override("font_outline_color",Color.BLACK)
	feedback.add_theme_constant_override("outline_size",4)
	feedback.hide()

func _make_editor() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 251
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	editor_panel = ColorRect.new()
	layer.add_child(editor_panel)
	editor_panel.color = Color("#0c1621dc")
	editor_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	editor_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	editor_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	panel.custom_minimum_size = Vector2(660,420)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#182a3a")
	style.set_corner_radius_all(12)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel",style)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	stack.add_theme_constant_override("separation",12)
	var title := Label.new()
	title.text = "¿Qué debemos mejorar aquí?"
	title.add_theme_font_size_override("font_size",23)
	stack.add_child(title)
	var hint := Label.new()
	hint.text = "Escribe el cambio o adjunta una imagen de referencia."
	hint.add_theme_font_size_override("font_size",16)
	stack.add_child(hint)
	editor_text = TextEdit.new()
	editor_text.name = "ReportDescription"
	editor_text.custom_minimum_size = Vector2(600,190)
	editor_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor_text.placeholder_text = "Ej.: Aquí debemos hacer la casa de Albertico más realista."
	editor_text.add_theme_font_size_override("font_size",18)
	stack.add_child(editor_text)
	var reference_actions := HBoxContainer.new()
	reference_actions.add_theme_constant_override("separation",12)
	stack.add_child(reference_actions)
	var attach := Button.new()
	attach.text = "Adjuntar imagen de referencia"
	attach.custom_minimum_size.y = 38
	attach.pressed.connect(_open_reference_picker)
	reference_actions.add_child(attach)
	reference_remove = Button.new()
	reference_remove.text = "Quitar"
	reference_remove.pressed.connect(_set_reference.bind(""))
	reference_actions.add_child(reference_remove)
	reference_remove.hide()
	reference_label = Label.new()
	reference_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reference_label.text = "Sin imagen adjunta · PNG, JPG o WebP · hasta 20 MB"
	stack.add_child(reference_label)
	editor_error = Label.new()
	editor_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	editor_error.add_theme_color_override("font_color",Color("#ffd0c8"))
	stack.add_child(editor_error)
	editor_error.hide()
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation",12)
	stack.add_child(actions)
	var cancel := Button.new()
	cancel.text = "Cancelar"
	cancel.custom_minimum_size = Vector2(145,42)
	cancel.pressed.connect(_cancel_report)
	actions.add_child(cancel)
	var save := Button.new()
	save.text = "Guardar reporte"
	save.custom_minimum_size = Vector2(190,42)
	save.pressed.connect(_save_editor_text)
	actions.add_child(save)
	var shortcut := Label.new()
	shortcut.text = "Ctrl+Enter: guardar · Esc: cancelar"
	shortcut.add_theme_font_size_override("font_size",14)
	stack.add_child(shortcut)
	editor_panel.hide()
	reference_picker = FileDialog.new()
	reference_picker.title = "Adjuntar imagen de referencia"
	reference_picker.access = FileDialog.ACCESS_FILESYSTEM
	reference_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	reference_picker.filters = PackedStringArray(["*.png ; Imagen PNG","*.jpg ; Imagen JPG","*.jpeg ; Imagen JPEG","*.webp ; Imagen WebP"])
	reference_picker.transient = true
	reference_picker.exclusive = true
	reference_picker.process_mode = Node.PROCESS_MODE_ALWAYS
	reference_picker.file_selected.connect(_select_reference)
	reference_picker.canceled.connect(func(): _focus_editor.call_deferred())
	add_child(reference_picker)

func _open_reference_picker() -> void:
	if editor_open and is_instance_valid(reference_picker): reference_picker.popup_centered_ratio(.75)

func _reference_error(path: String) -> String:
	if not REFERENCE_EXTENSIONS.has(path.get_extension().to_lower()): return "Usa una imagen PNG, JPG o WebP."
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null: return "No se pudo leer la imagen seleccionada."
	var size := file.get_length()
	file.close()
	if size<=0: return "La imagen seleccionada está vacía."
	if size>REFERENCE_LIMIT_BYTES: return "La imagen no puede superar 20 MB."
	return ""

func _select_reference(path: String) -> void:
	var error := _reference_error(path)
	if not error.is_empty():
		_set_editor_error(error)
		return
	_set_reference(path)
	_focus_editor.call_deferred()

func _set_reference(path: String) -> void:
	reference_path = path
	if is_instance_valid(reference_label): reference_label.text = "Referencia: "+path.get_file() if not path.is_empty() else "Sin imagen adjunta · PNG, JPG o WebP · hasta 20 MB"
	if is_instance_valid(reference_remove): reference_remove.visible = not path.is_empty()

func _feedback(message: String,success: bool) -> void:
	if not is_instance_valid(feedback): return
	feedback.text = message
	feedback.modulate = Color("#d9f4cb") if success else Color("#ffd0c8")
	feedback.show()
	feedback_until = _now_msec()+FEEDBACK_MS

func _process(_delta: float) -> void:
	var now := _now_msec()
	if pending and not editor_open and now-pressed_at>TAP_LIMIT_MS: _clear_pending()
	if feedback_until>0 and now>=feedback_until:
		feedback_until = 0
		if is_instance_valid(feedback): feedback.hide()

func _snapshot_image() -> Image:
	if DisplayServer.get_name()=="headless": return null
	var texture := get_viewport().get_texture()
	return texture.get_image() if texture!=null else null

func _input(event: InputEvent) -> void:
	var is_injected := injected.is_valid() and bool(injected.call())
	if editor_open:
		if is_injected:
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed:
			var key: int = event.keycode if event.keycode!=KEY_NONE else event.physical_keycode
			if is_instance_valid(reference_picker) and reference_picker.visible:
				if key==KEY_ESCAPE:
					get_viewport().set_input_as_handled()
					reference_picker.hide()
					_focus_editor.call_deferred()
				elif key==KEY_F10: get_viewport().set_input_as_handled()
				return
			if key==KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_cancel_report()
			elif key==KEY_F10:
				# GameMenu processes while paused; it must not close a prior pause.
				get_viewport().set_input_as_handled()
			elif key in [KEY_ENTER,KEY_KP_ENTER] and event.ctrl_pressed:
				get_viewport().set_input_as_handled()
				_save_editor_text()
		# Normal characters continue to TextEdit's GUI input. Gameplay nodes
		# are paused, and GUI buttons must never start another capture.
		return
	if not capture_enabled or is_injected: return
	if allowed.is_valid() and not bool(allowed.call()):
		_clear_pending()
		return
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT: return
	if event.pressed:
		if _gameplay_cursor_captured(): _press(event.position)
	else:
		_release()
		if editor_open:
			# Do not let the release that opened this modal activate a button
			# behind it and undo the pause in the same input dispatch.
			get_viewport().set_input_as_handled()

func _gameplay_cursor_captured() -> bool:
	return Input.mouse_mode==Input.MOUSE_MODE_CAPTURED

func _press(position: Vector2) -> void:
	if editor_open or pending or capture_busy or _now_msec()<next_capture_at: return
	pressed_at = _now_msec()
	pending_click = position
	pending_frame = Engine.get_frames_drawn()
	pending_utc = Time.get_datetime_string_from_system(true)+"Z"
	var observation: Variant = observe.call() if observe.is_valid() else {}
	pending_observation = observation.duplicate(true) if observation is Dictionary else {}
	capture_busy = true
	pending_image = _snapshot_image()
	capture_busy = false
	if pending_image==null or pending_image.is_empty():
		_clear_pending()
		next_capture_at = _now_msec()+COOLDOWN_MS
		_fail("Could not read the visible game frame.")
		return
	pending = true

func _clear_pending() -> void:
	pending = false
	pending_image = null
	pending_observation = {}
	draft_id = ""
	released_at = 0
	reference_path = ""

func _release() -> void:
	if not pending: return
	if _now_msec()-pressed_at>TAP_LIMIT_MS:
		_clear_pending()
		return
	pending = false
	released_at = _now_msec()
	attempts += 1
	draft_id = "report_%d_%d_%d_%d" % [int(Time.get_unix_time_from_system()*1000.0),OS.get_process_id(),pressed_at,attempts]
	_open_editor()

func _open_editor() -> void:
	if editor_open or pending_image==null or pending_image.is_empty(): return
	editor_tree = get_tree()
	editor_previous_pause = editor_tree.paused
	editor_previous_mouse_mode = Input.mouse_mode
	editor_pause_owned = not editor_previous_pause
	editor_open = true
	editor_tree.paused = true
	_release_pressed_input()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(feedback): feedback.hide()
	feedback_until = 0
	if is_instance_valid(editor_text): editor_text.text = ""
	_set_reference("")
	if is_instance_valid(editor_error):
		editor_error.text = ""
		editor_error.hide()
	if is_instance_valid(editor_panel): editor_panel.show()
	_focus_editor.call_deferred()

func _focus_editor() -> void:
	if editor_open and is_instance_valid(editor_text): editor_text.grab_focus()

func _release_pressed_input() -> void:
	# Only clear engine input state; do not synthesize gameplay actions.
	if Input.has_method("release_pressed_events"): Input.call("release_pressed_events")

func _close_editor() -> void:
	if not editor_open: return
	if is_instance_valid(editor_text) and editor_text.is_inside_tree(): editor_text.release_focus()
	if is_instance_valid(reference_picker): reference_picker.hide()
	if is_instance_valid(editor_panel): editor_panel.hide()
	# Clear keys entered in the form and restore the cursor before the world
	# resumes, so typing W/E cannot turn into movement or an interaction.
	_release_pressed_input()
	Input.mouse_mode = editor_previous_mouse_mode
	if is_instance_valid(editor_tree) and editor_pause_owned and editor_tree.paused:
		editor_tree.paused = editor_previous_pause
	editor_pause_owned = false
	editor_tree = null
	editor_open = false
	_clear_pending()
	# Feedback lasts less than this cooldown, so the next frozen frame does
	# not contain the notice from the previous report.
	next_capture_at = _now_msec()+COOLDOWN_MS

func _cancel_report() -> void:
	_close_editor()

func _save_editor_text() -> void:
	if is_instance_valid(editor_text): _submit_comment(editor_text.text)

func _set_editor_error(message: String) -> void:
	if is_instance_valid(editor_error):
		editor_error.text = message
		editor_error.show()

func _submit_comment(text: String) -> bool:
	if not editor_open or capture_busy: return false
	if is_instance_valid(editor_text) and editor_text.text!=text: editor_text.text = text
	if text.strip_edges().is_empty() and reference_path.is_empty():
		_set_editor_error("Escribe qué debemos mejorar o adjunta una imagen antes de guardar.")
		_focus_editor()
		return false
	capture_busy = true
	var result := _publish(text)
	capture_busy = false
	if result: _close_editor()
	return result

func _exit_tree() -> void:
	if editor_open: _close_editor()
	else: _clear_pending()

func _fail(reason: String) -> void:
	last_error = reason
	print("REVIEW REPORT ERROR | ",reason)
	if editor_open:
		_set_editor_error("No se pudo guardar. Tu texto y captura siguen aquí; vuelve a intentarlo.")
	else: _feedback("No se pudo guardar la captura",false)

func _publish(description: String) -> bool:
	if pending_image==null or pending_image.is_empty() or draft_id.is_empty():
		_fail("The report draft has no captured frame.")
		return false
	if not reference_path.is_empty():
		var reference_error := _reference_error(reference_path)
		if not reference_error.is_empty():
			_fail(reference_error)
			return false
	var folder := _report_directory()
	var result := DirAccess.make_dir_recursive_absolute(folder)
	if result!=OK:
		_fail("Report directory could not be created: "+str(result))
		return false
	var id := draft_id
	var stem := folder.path_join(id)
	var image_path := stem+".png"
	var temporary_image := stem+".tmp.png"
	result = pending_image.save_png(temporary_image)
	if result!=OK:
		_fail("PNG could not be written: "+str(result))
		return false
	result = DirAccess.rename_absolute(temporary_image,image_path)
	if result!=OK:
		_fail("PNG could not be published: "+str(result))
		return false
	var metadata_path := stem+".json"
	var report := {"version":2,"id":id,"sequence":saved_reports+1,"description":description,"image_path":ProjectSettings.globalize_path(image_path),"metadata_path":ProjectSettings.globalize_path(metadata_path),"observation":pending_observation,"ticks_ms":pressed_at,"frame":pending_frame,"captured_at_utc":pending_utc,"click_position":[pending_click.x,pending_click.y],"release_ticks_ms":released_at,"submitted_at_utc":Time.get_datetime_string_from_system(true)+"Z","image_size":[pending_image.get_width(),pending_image.get_height()]}
	if not reference_path.is_empty():
		var reference_final := stem+"_reference."+reference_path.get_extension().to_lower()
		var reference_temporary := stem+"_reference.tmp"
		result = DirAccess.copy_absolute(reference_path,reference_temporary)
		if result!=OK:
			_fail("Reference image could not be copied: "+str(result))
			return false
		# Recheck the copied bytes in case the original changed while copying.
		var copied := FileAccess.open(reference_temporary,FileAccess.READ)
		if copied==null:
			_fail("Copied reference image could not be read.")
			return false
		var copied_size := copied.get_length()
		copied.close()
		if copied_size<=0 or copied_size>REFERENCE_LIMIT_BYTES:
			_fail("Copied reference image exceeds the supported size.")
			return false
		var digest := FileAccess.get_sha256(reference_temporary)
		if digest.is_empty():
			_fail("Reference image checksum could not be read.")
			return false
		result = DirAccess.rename_absolute(reference_temporary,reference_final)
		if result!=OK:
			_fail("Reference image could not be published: "+str(result))
			return false
		report.reference_image = {"image_path":ProjectSettings.globalize_path(reference_final),"original_name":reference_path.get_file(),"sha256":digest}
	var file := FileAccess.open(stem+".tmp.json",FileAccess.WRITE)
	if file==null:
		_fail("Report metadata could not be opened; PNG retained at "+ProjectSettings.globalize_path(image_path))
		return false
	file.store_string(JSON.stringify(report))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error!=OK:
		_fail("Report metadata could not be written; PNG retained at "+ProjectSettings.globalize_path(image_path))
		return false
	result = DirAccess.rename_absolute(stem+".tmp.json",metadata_path)
	if result!=OK:
		_fail("Report metadata could not be published; PNG retained at "+ProjectSettings.globalize_path(image_path))
		return false
	saved_reports += 1
	last_error = ""
	last_report = report
	DisplayServer.clipboard_set(JSON.stringify(report))
	print("REVIEW REPORT saved | id=",id," | image=",report.image_path," | metadata=",report.metadata_path)
	_feedback("Captura #%d guardada" % saved_reports,true)
	return true
