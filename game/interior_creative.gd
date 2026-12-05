extends Node3D
# Local desktop QA editor. Layout is independent of user:// test saves.
const DIR := "res://characters/local/fiesta/"
const SAVE := DIR+"creative_layout.json"
const ASSETS := DIR+"creative_assets/"
var host
var scene_key := "daniel"
var save_path := SAVE
var wall_style: OptionButton
var uniform_field: LineEdit
var uniform_row: HBoxContainer
var camera_min := Vector3(-6.35,.25,-5.70)
var camera_max := Vector3(3.15,2.70,3.45)
var keyboard_edit := ""
var room: Node3D
var active := false
var records: Dictionary = {}
var nodes: Dictionary = {}
var bodies: Dictionary = {}
var templates: Dictionary = {}
var selected := ""
var layer: CanvasLayer
var camera: Camera3D
var panel: PanelContainer
var choices: OptionButton
var fields: Array[LineEdit] = []
var transform_rows: Array[Control] = []
var chrome: Array[Control] = []
var tool_buttons: Dictionary = {}
var tool_mode := "select"
var transform_drag := false
var drag_id := ""
var axis_select: OptionButton
var selection_box: MeshInstance3D
var selection_title: Label
var ui_theme: Theme
var solid_box: CheckBox
var light_panel: VBoxContainer
var light_slider: HSlider
var light_drag_id := ""
var light_value: Label
var material_panel: VBoxContainer
var material_mode: OptionButton
var paint: ColorPickerButton
var hint: Label
var dialog: FileDialog
var wall: ShaderMaterial
var updating := false
var focus := Vector3(0,1.1,-1.1)
var yaw := 0.0
var pitch := -.28
var mouse_before := Input.MOUSE_MODE_CAPTURED
var previous_hud := false
var dragging := false
var place_pending := false
var missing_assets := 0
var serial := 0
var drop_pending := false

func setup(owner_node,wall_material: ShaderMaterial,scene_name: String = "daniel") -> void:
	host = owner_node
	scene_key = scene_name
	if scene_key=="calabozo":
		save_path = DIR+"creative_calabozo.json"
		camera_min = Vector3(-3.15,.25,-5.70)
		camera_max = Vector3(3.15,2.70,3.45)
	room = host.room
	wall = wall_material
	camera = Camera3D.new()
	camera.far = 45.0
	camera.near = .025
	add_child(camera)
	_make_ui()
	for child in room.get_children():
		if not child.has_meta("creative_asset"): continue
		var asset := String(child.get_meta("creative_asset"))
		var id := "base:"+asset
		var n := 2
		while nodes.has(id):
			id = "base:"+asset+":"+str(n)
			n += 1
		nodes[id] = child
		records[id] = {"asset":asset,"base":true,"solid":child.has_meta("creative_body"),"deleted":false}
		if child.has_meta("creative_texture"):
			records[id].kind = "poster"
			records[id].texture = String(child.get_meta("creative_texture"))
		if child.has_meta("creative_light"):
			records[id].kind = "light"
			var lamp := child.get_meta("creative_light") as Light3D
			records[id].energy = lamp.light_energy
		if child.has_meta("creative_body"): bodies[id] = child.get_meta("creative_body")
		_capture(id)
	_load()
	_refresh_list()

func _vec(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

func _read_vec(v: Variant,fallback: Vector3) -> Vector3:
	if not v is Array or v.size()!=3: return fallback
	var out := Vector3(float(v[0]),float(v[1]),float(v[2]))
	return out if out.is_finite() else fallback

func _capture(id: String) -> void:
	var node: Node3D = nodes[id]
	var row: Dictionary = records[id]
	row.p = _vec(node.position)
	row.r = _vec(node.rotation_degrees)
	row.s = _vec(node.scale)

func _skin(color: Color,edge: Color,radius: int = 7) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style

func _editor_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 13
	t.set_stylebox("panel","PanelContainer",_skin(Color("#18212cf5"),Color("#3a485a")))
	for type_name in ["Button","OptionButton","ColorPickerButton"]:
		t.set_stylebox("normal",type_name,_skin(Color("#263344"),Color("#3a485a")))
		t.set_stylebox("hover",type_name,_skin(Color("#344960"),Color("#648db7")))
		t.set_stylebox("pressed",type_name,_skin(Color("#275c8b"),Color("#70baff")))
		t.set_color("font_color",type_name,Color("#e4edf7"))
	t.set_stylebox("normal","LineEdit",_skin(Color("#101821"),Color("#38485c"),4))
	t.set_stylebox("focus","LineEdit",_skin(Color("#101821"),Color("#76baff"),4))
	t.set_color("font_color","LineEdit",Color("#e6eef8"))
	t.set_color("font_color","Label",Color("#d6e2ef"))
	return t

func _pane(preset: int,offsets: Vector4) -> PanelContainer:
	var p := PanelContainer.new()
	layer.add_child(p)
	p.theme = ui_theme
	p.set_anchors_and_offsets_preset(preset)
	p.offset_left = offsets.x
	p.offset_top = offsets.y
	p.offset_right = offsets.z
	p.offset_bottom = offsets.w
	chrome.append(p)
	return p

func _heading(parent: Control,value: String) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size",11)
	l.add_theme_color_override("font_color",Color("#91a9c1"))
	parent.add_child(l)
	return l

func _make_ui() -> void:
	layer = CanvasLayer.new()
	layer.layer = 32
	add_child(layer)
	ui_theme = _editor_theme()
	var top := _pane(Control.PRESET_TOP_WIDE,Vector4(12,12,-12,58))
	var bar := HBoxContainer.new()
	top.add_child(bar)
	var title := Label.new()
	title.text = "MYCITY  /  CREATIVO  ·  "+scene_key.to_upper()
	title.add_theme_font_size_override("font_size",15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	_button(bar,"Importar GLB",_open_import)
	_button(bar,"Guardar",_save)
	_button(bar,"Exportar ZIP",_export)
	_button(bar,"Salir · F2",close)
	var tools := _pane(Control.PRESET_TOP_LEFT,Vector4(12,70,126,372))
	var rail := VBoxContainer.new()
	tools.add_child(rail)
	rail.add_theme_constant_override("separation",6)
	_heading(rail,"HERRAMIENTAS")
	for spec in [["select","Seleccionar"],["move","Mover · G"],["rotate","Rotar · R"],["scale","Escalar"]]:
		var b := _button(rail,spec[1],_set_tool.bind(spec[0]))
		b.toggle_mode = true
		b.custom_minimum_size.y = 31
		tool_buttons[spec[0]] = b
	rail.add_child(HSeparator.new())
	_button(rail,"Colocar",_place_mode)
	_button(rail,"Dejar caer",_request_drop)
	_button(rail,"Duplicar",_duplicate)
	_button(rail,"Borrar",_delete)
	panel = _pane(Control.PRESET_RIGHT_WIDE,Vector4(-310,70,-12,-65))
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := VBoxContainer.new()
	scroll.add_child(col)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation",8)
	_heading(col,"ESCENA / OBJETO")
	choices = OptionButton.new()
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.fit_to_longest_item = false
	col.add_child(choices)
	choices.item_selected.connect(_choose)
	selection_title = _heading(col,"SIN SELECCIÓN")
	col.add_child(HSeparator.new())
	_heading(col,"TRANSFORMACIÓN")
	axis_select = OptionButton.new()
	for label in ["Libre","Eje X","Eje Y","Eje Z"]: axis_select.add_item(label)
	col.add_child(axis_select)
	for group in range(3):
		var section := VBoxContainer.new()
		col.add_child(section)
		transform_rows.append(section)
		_heading(section,["POSICIÓN · M","ROTACIÓN · °","ESCALA"][group])
		if group==2:
			uniform_row = HBoxContainer.new()
			section.add_child(uniform_row)
			_heading(uniform_row,"GENERAL ×")
			uniform_field = LineEdit.new()
			uniform_field.text = "1.0"
			uniform_field.custom_minimum_size.x = 55
			uniform_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			uniform_row.add_child(uniform_field)
			uniform_field.text_submitted.connect(_uniform_submit)
			_button(uniform_row,"Aplicar",_uniform_apply)
			_button(uniform_row,"−",_uniform_scale.bind(.90))
			_button(uniform_row,"+",_uniform_scale.bind(1.10))
		var line := HBoxContainer.new()
		section.add_child(line)
		for i in range(3):
			var cell := VBoxContainer.new()
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(cell)
			var label := _heading(cell,["X","Y","Z"][i])
			label.add_theme_color_override("font_color",[Color("#f18b8b"),Color("#8bd6a0"),Color("#83b4ff")][i])
			# No SpinBox mouse capture: type numbers or use explicit step buttons.
			var f := LineEdit.new()
			f.custom_minimum_size = Vector2(60,0)
			f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.add_child(f)
			var index := fields.size()
			fields.append(f)
			f.text_submitted.connect(_field_submitted.bind(index))
			f.focus_exited.connect(_field_commit.bind(index))
			var steps := HBoxContainer.new()
			cell.add_child(steps)
			_button(steps,"−",_step_field.bind(index,-1.0))
			_button(steps,"+",_step_field.bind(index,1.0))
	col.add_child(HSeparator.new())
	solid_box = CheckBox.new()
	solid_box.text = "Colisión sólida"
	col.add_child(solid_box)
	solid_box.toggled.connect(_solid_changed)
	light_panel = VBoxContainer.new()
	col.add_child(light_panel)
	_heading(light_panel,"ILUMINACIÓN")
	light_value = Label.new()
	light_panel.add_child(light_value)
	light_slider = HSlider.new()
	light_slider.min_value = 0.0
	light_slider.max_value = 4.0
	light_slider.step = .05
	# Only our explicit press/drag gesture changes intensity; disable native
	# slider mouse-wheel, hover, keyboard and stale drag state.
	light_slider.editable = false
	light_slider.focus_mode = Control.FOCUS_NONE
	light_slider.mouse_filter = Control.MOUSE_FILTER_STOP
	light_slider.custom_minimum_size = Vector2(0,24)
	light_panel.add_child(light_slider)
	var light_actions := HBoxContainer.new()
	light_panel.add_child(light_actions)
	_button(light_actions,"Apagar",_set_light.bind(0.0))
	_button(light_actions,"Normal",_set_light.bind(1.0))
	_button(light_actions,"Más luz",_set_light.bind(2.0))
	light_panel.hide()
	material_panel = VBoxContainer.new()
	col.add_child(material_panel)
	_heading(material_panel,"MATERIAL")
	material_mode = OptionButton.new()
	for label in ["Color corregido","Original GLB","Sin iluminación (ver textura)"]: material_mode.add_item(label)
	material_mode.fit_to_longest_item = false
	material_panel.add_child(material_mode)
	material_mode.item_selected.connect(_material_changed)
	col.add_child(HSeparator.new())
	_heading(col,"AMBIENTE · PAREDES")
	paint = ColorPickerButton.new()
	paint.text = "Color de paredes"
	paint.edit_alpha = false
	paint.color = wall.get_shader_parameter("base_tint") if wall!=null else Color.WHITE
	col.add_child(paint)
	paint.color_changed.connect(_paint)
	wall_style = OptionButton.new()
	for label in ["Pintura envejecida","Pintura lisa","Bloques de cemento","Ladrillo"]: wall_style.add_item(label)
	if scene_key=="calabozo" and wall!=null and wall.get_shader_parameter("wall_image")!=null:
		wall_style.add_item("Textura original · crema")
		wall_style.select(4)
	col.add_child(wall_style)
	wall_style.item_selected.connect(_wall_style_changed)
	var bottom := _pane(Control.PRESET_BOTTOM_WIDE,Vector4(12,-52,-12,-12))
	hint = Label.new()
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bottom.add_child(hint)
	dialog = FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters = PackedStringArray(["*.glb ; Modelo 3D GLB"])
	dialog.file_selected.connect(_import)
	layer.add_child(dialog)
	selection_box = MeshInstance3D.new()
	selection_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(selection_box)
	selection_box.hide()
	_set_tool("select")
	layer.hide()

func _button(parent: Control,label: String,action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	parent.add_child(b)
	b.pressed.connect(action)
	return b

func _set_tool(value: String) -> void:
	_finish_keyboard_edit()
	if transform_drag: _finish_transform()
	tool_mode = value
	var focused := get_viewport().gui_get_focus_owner()
	if focused!=null and not focused is LineEdit: focused.release_focus()
	place_pending = false
	for key in tool_buttons:
		(tool_buttons[key] as Button).set_pressed_no_signal(key==value)
	if hint!=null: _note("Herramienta: "+String({"select":"Seleccionar","move":"Mover","rotate":"Rotar","scale":"Escalar"}.get(value,value))+" · flechas o arrastra · Shift precisión")

func _uniform_submit(_value: String) -> void:
	_uniform_apply()

func _uniform_apply() -> void:
	var value := uniform_field.text.strip_edges().replace(",",".")
	if not value.is_valid_float() or not is_finite(value.to_float()) or value.to_float()<=0.0:
		_note("Introduce un multiplicador positivo, por ejemplo 1.5.")
		return
	_uniform_scale(value.to_float())
	uniform_field.release_focus()

func _uniform_scale(factor: float) -> void:
	if not nodes.has(selected) or _is_light(selected): return
	var n: Node3D = nodes[selected]
	var sc := n.scale
	var low := .001/minf(sc.x,minf(sc.y,sc.z))
	var high := 1000.0/maxf(sc.x,maxf(sc.y,sc.z))
	n.scale = sc*clampf(factor,low,high)
	uniform_field.text = "1.0"
	_capture(selected)
	_rebuild_body(selected)
	_sync()
	_note("Escala general aplicada · guarda para conservarla.")

func _wall_style_changed(index: int) -> void:
	if wall!=null: wall.set_shader_parameter("wall_style",index)

func _keyboard_transform(delta: float) -> void:
	var direction := Vector2(
		(1.0 if Input.is_physical_key_pressed(KEY_RIGHT) else 0.0)-(1.0 if Input.is_physical_key_pressed(KEY_LEFT) else 0.0),
		(1.0 if Input.is_physical_key_pressed(KEY_UP) else 0.0)-(1.0 if Input.is_physical_key_pressed(KEY_DOWN) else 0.0))
	if direction==Vector2.ZERO or not nodes.has(selected) or tool_mode=="select" or transform_drag:
		_finish_keyboard_edit()
		return
	if keyboard_edit!=selected:
		_finish_keyboard_edit()
		keyboard_edit = selected
	var n: Node3D = nodes[selected]
	var axis := axis_select.selected
	var fine := .2 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	if tool_mode=="move":
		var amount := delta*.80*fine
		var movement := Vector3(direction.x,0,-direction.y).rotated(Vector3.UP,yaw)
		if axis>0:
			movement = Vector3.ZERO
			movement[axis-1] = direction.y if axis==2 else (direction.x if direction.x!=0.0 else direction.y)
		n.position += movement*amount
	elif tool_mode=="rotate":
		var r := n.rotation_degrees
		if axis>0: r[axis-1] += (direction.x if direction.x!=0.0 else direction.y)*delta*60.0*fine
		else:
			r.y += direction.x*delta*60.0*fine
			r.x += direction.y*delta*60.0*fine
		n.rotation_degrees = r
	elif tool_mode=="scale" and not _is_light(selected):
		var multiplier := exp((direction.x+direction.y)*delta*.85*fine)
		var sc := n.scale
		if axis>0: sc[axis-1] = clampf(sc[axis-1]*multiplier,.001,1000.0)
		else: sc *= clampf(multiplier,.001/minf(sc.x,minf(sc.y,sc.z)),1000.0/maxf(sc.x,maxf(sc.y,sc.z)))
		n.scale = sc
	_capture(selected)
	_sync()

func _finish_keyboard_edit() -> void:
	if not keyboard_edit.is_empty() and nodes.has(keyboard_edit): _rebuild_body(keyboard_edit)
	keyboard_edit = ""

func _field_submitted(_text: String,index: int) -> void:
	_field_commit(index)
	fields[index].release_focus()

func _field_commit(index: int) -> void:
	if updating or not active or not nodes.has(selected) or not fields[index].editable: return
	var value := fields[index].text.strip_edges().replace(",",".")
	if not value.is_valid_float() or not is_finite(value.to_float()):
		_sync()
		return
	var n: Node3D = nodes[selected]
	var values := _vec(n.position)+_vec(n.rotation_degrees)+_vec(n.scale)
	if absf(float(values[index])-value.to_float())<.00051: return
	_set_field(index,value.to_float())

func _step_field(index: int,direction: float) -> void:
	if not nodes.has(selected) or not fields[index].editable: return
	var n: Node3D = nodes[selected]
	var values := _vec(n.position)+_vec(n.rotation_degrees)+_vec(n.scale)
	var step := .05 if index<3 else (5.0 if index<6 else .05)
	if Input.is_physical_key_pressed(KEY_SHIFT): step *= .2
	_set_field(index,float(values[index])+step*direction)

func _set_field(index: int,value: float) -> void:
	var n: Node3D = nodes[selected]
	if index<3:
		var p := n.position
		p[index] = clampf(value,-360.0,360.0)
		n.position = p
	elif index<6:
		var r := n.rotation_degrees
		r[index-3] = value
		n.rotation_degrees = r
	elif not _is_light(selected):
		var sc := n.scale
		sc[index-6] = clampf(value,.001,1000.0)
		n.scale = sc
	_capture(selected)
	_rebuild_body(selected)
	_sync()
	_note("Cambio sin guardar · "+String(records[selected].asset))

func _outline() -> void:
	if not is_instance_valid(selection_box): return
	selection_box.hide()
	if not active or not nodes.has(selected): return
	var n: Node3D = nodes[selected]
	var bounds: AABB = host._qa_mesh_bounds(n,n.global_transform)
	if not bounds.has_volume(): return
	bounds = bounds.grow(.012)
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#75bdff")
	mesh.surface_begin(Mesh.PRIMITIVE_LINES,mat)
	for i in range(8):
		for axis in [1,2,4]:
			var j: int = i ^ axis
			if j>i:
				mesh.surface_add_vertex(to_local(bounds.get_endpoint(i)))
				mesh.surface_add_vertex(to_local(bounds.get_endpoint(j)))
	mesh.surface_end()
	selection_box.mesh = mesh
	selection_box.show()

func open() -> void:
	if active: return
	active = true
	mouse_before = Input.mouse_mode
	previous_hud = host.business.party_hud_hidden
	host.business.set_party_hud_hidden(true)
	host.game.status.hide()
	if is_instance_valid(host.human_fps): host.human_fps.hide()
	host.game.player.velocity = Vector3.ZERO
	camera.global_position = host.game.play_camera.global_position
	camera.global_rotation = host.game.play_camera.global_rotation
	yaw = camera.global_rotation.y
	pitch = camera.global_rotation.x
	camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	layer.show()
	_refresh_list()
	_note("Clic: seleccionar · rueda: zoom · Shift + rueda: zoom fino · clic derecho: mirar · WASD: mover · Q/E: altura · F2: salir."+("\nModelos ausentes: "+str(missing_assets) if missing_assets>0 else ""))

func close() -> void:
	if not active: return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit: focused.release_focus()
	if transform_drag: _finish_transform()
	_finish_keyboard_edit()
	active = false
	light_drag_id = ""
	dragging = false
	selection_box.hide()
	place_pending = false
	drop_pending = false
	if is_instance_valid(host.human_fps): host.human_fps.show()
	dialog.hide()
	layer.hide()
	host.game.play_camera.make_current()
	host.business.set_party_hud_hidden(previous_hud)
	Input.mouse_mode = mouse_before
	host.game.player.velocity = Vector3.ZERO
	host.game._update_hud()

func _process(_delta: float) -> void:
	if active and Input.mouse_mode!=Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func tick(delta: float) -> void:
	if not active: return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): light_drag_id = ""
	if Input.mouse_mode!=Input.MOUSE_MODE_VISIBLE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if dialog.visible: return
	if transform_drag and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): _finish_transform()
	if drop_pending:
		drop_pending = false
		_drop()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): dragging = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is HSlider or choices.get_popup().visible or paint.get_popup().visible or material_mode.get_popup().visible or axis_select.get_popup().visible or wall_style.get_popup().visible:
		_finish_keyboard_edit()
		return
	_keyboard_transform(delta)
	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): move.z -= 1
	if Input.is_physical_key_pressed(KEY_S): move.z += 1
	if Input.is_physical_key_pressed(KEY_A): move.x -= 1
	if Input.is_physical_key_pressed(KEY_D): move.x += 1
	if Input.is_physical_key_pressed(KEY_Q): move.y -= 1
	if Input.is_physical_key_pressed(KEY_E): move.y += 1
	if move.length_squared()>0:
		var speed := 4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 2.0
		var next := camera.position+(move.normalized().rotated(Vector3.UP,yaw))*delta*speed
		camera.position = next.clamp(camera_min,camera_max)

# Viewport pointer input must reach the scene even if an unrelated HUD
# Control consumes unhandled events. Leave the inspector and popups alone.
func handle_scene_pointer(event: InputEvent) -> bool:
	if not active: return false
	if event is InputEventKey and event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
		if tool_mode!="select" and not (get_viewport().gui_get_focus_owner() is LineEdit) and not dialog.visible and not choices.get_popup().visible and not axis_select.get_popup().visible and not material_mode.get_popup().visible and not wall_style.get_popup().visible and not paint.get_popup().visible:
			return true
	if _handle_light_pointer(event): return true
	if dialog.visible or choices.get_popup().visible or paint.get_popup().visible or material_mode.get_popup().visible or axis_select.get_popup().visible or wall_style.get_popup().visible: return false
	if event is InputEventMouseMotion and (dragging or transform_drag):
		handle(event)
		return true
	if not event is InputEventMouseButton: return false
	if event.button_index==MOUSE_BUTTON_RIGHT and not event.pressed and dragging:
		handle(event)
		return true
	if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and transform_drag:
		handle(event)
		return true
	for p in chrome:
		if p.get_global_rect().has_point(event.position): return false
	if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]: return false
	handle(event)
	return true

func handle(event: InputEvent) -> void:
	if not active: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_F2: close()
		elif event.keycode==KEY_ESCAPE:
			_set_tool("select")
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif not (get_viewport().gui_get_focus_owner() is LineEdit):
			if event.keycode==KEY_DELETE: _delete()
			elif event.keycode==KEY_G: _set_tool("move")
			elif event.keycode==KEY_R: _set_tool("rotate")
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			_zoom(event)
		elif event.button_index==MOUSE_BUTTON_RIGHT: dragging = event.pressed
		elif event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			var focused := get_viewport().gui_get_focus_owner()
			if focused!=null: focused.release_focus()
			if place_pending: _place_at(event.position)
			else:
				var picked := _pick(event.position)
				if picked and tool_mode!="select" and nodes.has(selected):
					transform_drag = true
					drag_id = selected
		elif event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and transform_drag:
			_finish_transform()
	if event is InputEventMouseMotion and transform_drag:
		_drag_transform(event.relative)
	elif event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x*.004
		pitch = clampf(pitch-event.relative.y*.004,-1.48,1.48)
		camera.rotation = Vector3(pitch,yaw,0)

func _drag_transform(relative: Vector2) -> void:
	if not nodes.has(drag_id): return
	var n: Node3D = nodes[drag_id]
	var axis := axis_select.selected
	var fine := .2 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	var distance := maxf(.3,camera.global_position.distance_to(n.global_position))
	if tool_mode=="move":
		var amount := distance*.0018*fine
		var movement := (camera.global_transform.basis.x*relative.x-camera.global_transform.basis.y*relative.y)*amount
		if axis>0:
			var constrained := Vector3.ZERO
			constrained[axis-1] = (relative.x if axis!=2 else -relative.y)*amount
			movement = constrained
		n.position += movement
	elif tool_mode=="rotate":
		var r := n.rotation_degrees
		r[axis-1 if axis>0 else 1] += relative.x*.5*fine
		n.rotation_degrees = r
	elif tool_mode=="scale" and not _is_light(drag_id):
		var multiplier := exp(clampf((relative.x-relative.y)*.008*fine,-1.0,1.0))
		var sc := n.scale
		if axis>0: sc[axis-1] *= multiplier
		else: sc *= multiplier
		n.scale = sc.clamp(Vector3(.001,.001,.001),Vector3(1000,1000,1000))
	_capture(drag_id)
	_sync()

func _finish_transform() -> void:
	transform_drag = false
	if nodes.has(drag_id): _rebuild_body(drag_id)
	drag_id = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _zoom(event: InputEventMouseButton) -> void:
	# Dolly toward the mouse, not just the center of the screen.
	var sign_value := 1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0
	var stride := .12 if event.shift_pressed else .42
	var ray := camera.project_ray_normal(event.position)
	var next := camera.position+ray*sign_value*stride*maxf(event.factor,.1)
	camera.position = next.clamp(camera_min,camera_max)

func _note(value: String) -> void:
	hint.text = value

func _place_mode() -> void:
	if not nodes.has(selected): return
	if _is_light(selected):
		_note("Ajusta la posición de la lámpara con X/Y/Z.")
		return
	place_pending = true
	_note("Haz clic en el suelo para colocar el objeto seleccionado.")

func _place_at(point: Vector2) -> void:
	if not nodes.has(selected): return
	var start := camera.project_ray_origin(point)
	var direction := camera.project_ray_normal(point)
	if absf(direction.y)<.001: return
	var distance := (room.global_position.y-start.y)/direction.y
	if distance<=0.0: return
	var at := room.to_local(start+direction*distance)
	if at.x<camera_min.x or at.x>camera_max.x or at.z<camera_min.z or at.z>camera_max.z:
		_note("Selecciona un punto dentro de la casa.")
		return
	var n: Node3D = nodes[selected]
	var bounds: AABB = host._qa_mesh_bounds(n,n.transform)
	var center := bounds.get_center()
	n.position += Vector3(at.x-center.x,-bounds.position.y,at.z-center.z)
	_capture(selected)
	_rebuild_body(selected)
	place_pending = false
	_sync()
	_note("Objeto colocado. Guarda la escena al terminar.")

func _pick(point: Vector2) -> bool:
	var start := camera.project_ray_origin(point)
	var direction := camera.project_ray_normal(point)
	var best := INF
	var chosen := ""
	var near_light := ""
	var near_pixels := 32.0
	for id in nodes:
		var node: Node3D = nodes[id]
		if not is_instance_valid(node) or not node.visible: continue
		var bounds: AABB = host._qa_mesh_bounds(node,node.global_transform)
		if not bounds.has_volume(): continue
		# Tiny ceiling fixtures need a forgiving click target.
		var target := bounds.grow(.10) if _is_light(id) else bounds
		var hit: Variant = target.intersects_ray(start,direction)
		if hit is Vector3:
			var distance := start.distance_to(hit)
			if distance<best:
				best = distance
				chosen = id
		if _is_light(id) and not camera.is_position_behind(bounds.get_center()):
			var pixels := camera.unproject_position(bounds.get_center()).distance_to(point)
			if pixels<near_pixels:
				near_pixels = pixels
				near_light = id
	if chosen.is_empty(): chosen = near_light
	if not chosen.is_empty():
		selected = chosen
		_refresh_list()
		_note("Seleccionado: "+String(records[selected].asset)+(" · ajusta la intensidad." if _is_light(selected) else " · ajusta su transformación."))
		return true
	_note("No se encontró un objeto editable aquí. Prueba la lista de objetos del panel.")
	return false

func _refresh_list() -> void:
	choices.clear()
	var index := -1
	for id in records:
		if bool(records[id].get("deleted",false)) or not nodes.has(id): continue
		choices.add_item(String(records[id].asset))
		var i := choices.item_count-1
		choices.set_item_metadata(i,id)
		if id==selected: index = i
	if index<0 and choices.item_count>0: index = 0
	if index>=0:
		choices.select(index)
		selected = String(choices.get_item_metadata(index))
	else: selected = ""
	_sync()

func _choose(index: int) -> void:
	selected = String(choices.get_item_metadata(index))
	_sync()

func _is_light(id: String) -> bool:
	return nodes.has(id) and is_instance_valid(nodes[id]) and nodes[id].has_meta("creative_light")

func _apply_light(id: String,energy: float) -> void:
	if not _is_light(id): return
	var node: Node3D = nodes[id]
	var lamp := node.get_meta("creative_light") as Light3D
	if not is_instance_valid(lamp): return
	lamp.light_energy = clampf(energy,0.0,4.0)
	var spill := node.get_meta("creative_light_spill",null) as OmniLight3D
	if is_instance_valid(spill): spill.light_energy = lamp.light_energy*.22
	var mat := node.get_meta("creative_light_material",null) as StandardMaterial3D
	if mat!=null: mat.emission_energy_multiplier = lamp.light_energy*.45
	for surface in node.get_meta("creative_light_shaders",[]):
		if surface is ShaderMaterial: surface.set_shader_parameter("bulb_energy",lamp.light_energy)
	records[id].kind = "light"
	records[id].energy = lamp.light_energy

func _handle_light_pointer(event: InputEvent) -> bool:
	if not light_panel.is_visible_in_tree() or dialog.visible or choices.get_popup().visible or paint.get_popup().visible or material_mode.get_popup().visible or axis_select.get_popup().visible or wall_style.get_popup().visible:
		light_drag_id = ""
		return false
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and not light_drag_id.is_empty():
			light_drag_id = ""
			return true
		if not light_slider.get_global_rect().has_point(event.position): return false
		if event.button_index==MOUSE_BUTTON_LEFT and event.pressed and _is_light(selected):
			light_drag_id = selected
			_light_from_pointer(event.position.x)
		# Swallow wheel and other clicks over the slider without changing it.
		return true
	if event is InputEventMouseMotion and not light_drag_id.is_empty():
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT)==0 or light_drag_id!=selected:
			light_drag_id = ""
			return false
		_light_from_pointer(event.position.x)
		return true
	return false

func _light_from_pointer(x: float) -> void:
	if light_drag_id!=selected or not _is_light(selected): return
	var rect := light_slider.get_global_rect()
	var fraction := clampf((x-rect.position.x)/maxf(rect.size.x,1.0),0.0,1.0)
	_set_light(snappedf(lerpf(light_slider.min_value,light_slider.max_value,fraction),light_slider.step))

func _set_light(value: float) -> void:
	if not _is_light(selected): return
	light_slider.set_value_no_signal(value)
	_light_changed(value)

func _light_changed(value: float) -> void:
	if updating or not _is_light(selected): return
	_apply_light(selected,value)
	light_value.text = "Intensidad de luz · %d%%" % roundi(value*100.0)
	_note("Intensidad modificada. Guarda para conservarla.")

func _sync() -> void:
	if light_drag_id!=selected: light_drag_id = ""
	updating = true
	var valid := nodes.has(selected) and is_instance_valid(nodes[selected])
	var is_light := valid and _is_light(selected)
	for i in range(fields.size()): fields[i].editable = valid and (not is_light or i<6)
	solid_box.disabled = not valid or is_light
	solid_box.visible = valid and not is_light
	transform_rows[2].visible = valid and not is_light
	selection_title.text = ("LUZ" if is_light else "OBJETO 3D") if valid else "SIN SELECCIÓN"
	light_panel.visible = is_light
	material_panel.visible = valid and not is_light and not bool(records.get(selected,{}).get("base",false))
	if material_panel.visible: material_mode.select(clampi(int(records[selected].get("material_mode",0)),0,2))
	if is_light:
		var lamp := nodes[selected].get_meta("creative_light") as Light3D
		light_slider.value = lamp.light_energy
		light_value.text = "Intensidad de luz · %d%%" % roundi(lamp.light_energy*100.0)
	if valid:
		var n: Node3D = nodes[selected]
		var values := _vec(n.position)+_vec(n.rotation_degrees)+_vec(n.scale)
		for i in range(9): fields[i].text = String.num(float(values[i]),3)
		solid_box.button_pressed = bool(records[selected].solid)
	updating = false
	_outline()

func _solid_changed(value: bool) -> void:
	if updating or not records.has(selected) or _is_light(selected): return
	records[selected].solid = value
	_rebuild_body(selected)

func _rebuild_body(id: String) -> void:
	if bodies.has(id) and is_instance_valid(bodies[id]):
		bodies[id].free()
	bodies.erase(id)
	if _is_light(id) or not bool(records[id].solid) or bool(records[id].deleted): return
	var n: Node3D = nodes[id]
	var bounds: AABB = host._qa_mesh_bounds(n,n.transform)
	if not bounds.has_volume(): return
	bodies[id] = host._qa_collision(bounds.get_center(),bounds.size)

func _request_drop() -> void:
	if not nodes.has(selected) or _is_light(selected): return
	drop_pending = true

# Inspect visible mesh triangles, not just collision bodies. Imported
# decorative GLBs may intentionally have no physics collision, and table
# colliders can be lower than the real tabletop.
func _drop_surface(node: Node,excluded: Node3D,origin: Vector3,best: float) -> float:
	if node==excluded or node==self or node==host.daniel_actor: return best
	if is_instance_valid(host.play) and node==host.play.table_root: return best
	if node.has_meta("citizen_name"): return best
	if node is Node3D and not (node as Node3D).is_visible_in_tree(): return best
	if node is CharacterBody3D or node is Light3D or node is Camera3D: return best
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh!=null:
			var transform_value := mesh_node.global_transform
			if absf(transform_value.basis.determinant())>.00000001:
				var inv := transform_value.affine_inverse()
				var local_start := inv*origin
				var local_dir := (inv.basis*Vector3.DOWN).normalized()
				var world_bounds := transform_value*mesh_node.get_aabb()
				if world_bounds.end.y>=best and world_bounds.position.y<=origin.y and mesh_node.get_aabb().intersects_ray(local_start,local_dir)!=null:
					var faces := mesh_node.mesh.get_faces()
					for i in range(0,faces.size()-2,3):
						var hit: Variant = Geometry3D.ray_intersects_triangle(local_start,local_dir,faces[i],faces[i+1],faces[i+2])
						if hit is Vector3:
							var world_hit: Vector3 = transform_value*hit
							if world_hit.y<=origin.y+.001 and world_hit.y>best:
								best = world_hit.y
	for child in node.get_children():
		best = _drop_surface(child,excluded,origin,best)
	return best

func _drop() -> void:
	if not nodes.has(selected) or _is_light(selected): return
	var n: Node3D = nodes[selected]
	var bounds: AABB = host._qa_mesh_bounds(n,n.global_transform)
	if not bounds.has_volume(): return
	var center := bounds.get_center()
	# Start at the base plus a small tolerance: never jump to a shelf
	# above the object. Preserve X/Z, rotation and scale.
	var origin := Vector3(center.x,bounds.position.y+.025,center.z)
	var floor_y := room.global_position.y
	var support := _drop_surface(room,n,origin,floor_y)
	if support>origin.y or bounds.position.y<floor_y-.03:
		_note("Eleva primero el objeto por encima de la superficie.")
		return
	n.position.y += support-bounds.position.y+.002
	_capture(selected)
	_rebuild_body(selected)
	_sync()
	_note("Objeto apoyado a %.2f m de altura. Guarda para conservarlo." % (support-floor_y))

func _floor() -> void:
	if not nodes.has(selected) or _is_light(selected): return
	var n: Node3D = nodes[selected]
	var bounds: AABB = host._qa_mesh_bounds(n,n.transform)
	n.position.y -= bounds.position.y
	_capture(selected)
	_rebuild_body(selected)
	_sync()

func _paint(value: Color) -> void:
	if wall!=null: wall.set_shader_parameter("base_tint",value)

func _open_import() -> void:
	dialog.popup_centered_ratio(.75)

# Keep the imported albedo, UVs, vertex colors and texture resources.
# Material overrides are per instance, never edits to the source GLB.
func _apply_import_material(node: Node,mode: int) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh!=null:
			if not mesh_node.has_meta("creative_original_materials"):
				var originals: Array[Material] = []
				for i in range(mesh_node.mesh.get_surface_count()):
					originals.append(mesh_node.get_active_material(i))
				mesh_node.set_meta("creative_original_materials",originals)
			var stored: Array = mesh_node.get_meta("creative_original_materials")
			for i in range(stored.size()):
				var original := stored[i] as BaseMaterial3D
				if mode==1 or original==null:
					mesh_node.set_surface_override_material(i,stored[i])
					continue
				var mat := original.duplicate() as BaseMaterial3D
				# Some generated assets use a black tint over valid baked colors.
				var tint := mat.albedo_color
				if mat.albedo_texture!=null and maxf(tint.r,maxf(tint.g,tint.b))<.035:
					mat.albedo_color = Color(1.0,1.0,1.0,tint.a)
				if mode==2:
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				elif mat.shading_mode!=BaseMaterial3D.SHADING_MODE_UNSHADED:
					mat.metallic = minf(mat.metallic,.15)
					mat.metallic_texture = null
					mat.roughness = maxf(mat.roughness,.48)
					mat.ao_enabled = false
					if not mat.emission_enabled:
						mat.emission_enabled = true
						mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
						mat.emission = mat.albedo_color
						mat.emission_texture = mat.albedo_texture
						mat.emission_energy_multiplier = .32
					else:
						mat.emission_energy_multiplier = maxf(mat.emission_energy_multiplier,.32)
				mesh_node.set_surface_override_material(i,mat)
	for child in node.get_children(): _apply_import_material(child,mode)

func _material_changed(mode: int) -> void:
	if updating or not nodes.has(selected) or _is_light(selected): return
	records[selected].material_mode = mode
	_apply_import_material(nodes[selected],mode)
	_note("Material actualizado. Guarda para conservarlo.")

func _template(asset: String) -> Node3D:
	if templates.has(asset): return (templates[asset] as Node3D).duplicate() as Node3D
	var path := ASSETS+asset
	if asset!=asset.get_file() or not asset.ends_with(".glb") or not FileAccess.file_exists(path): return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image = 3 # Embed original images uncompressed at runtime.
	if doc.append_from_file(ProjectSettings.globalize_path(path),state)!=OK: return null
	var obj := doc.generate_scene(state) as Node3D
	if obj==null: return null
	host._qa_disable_import_collisions(obj)
	templates[asset] = obj
	return obj.duplicate() as Node3D

func _spawn(id: String,asset: String) -> bool:
	var obj := _template(asset)
	if obj==null: return false
	var root := Node3D.new()
	room.add_child(root)
	root.add_child(obj)
	nodes[id] = root
	_apply_import_material(root,0)
	return true

func _new_id() -> String:
	serial += 1
	return "new:"+str(Time.get_ticks_usec())+":"+str(serial)

func _import(path: String) -> void:
	if path.get_extension().to_lower()!="glb": return
	var root := ProjectSettings.globalize_path(ASSETS)
	if DirAccess.make_dir_recursive_absolute(root)!=OK:
		_note("No se pudo crear la carpeta de modelos.")
		return
	var digest := FileAccess.get_sha256(path)
	if digest.is_empty(): return
	var asset := digest.substr(0,16)+"_"+path.get_file().get_basename().validate_filename()+".glb"
	var dest := root.path_join(asset)
	if not FileAccess.file_exists(dest) and DirAccess.copy_absolute(path,dest)!=OK:
		_note("No se pudo copiar el GLB.")
		return
	var id := _new_id()
	if not _spawn(id,asset):
		_note("GLB no válido o no compatible.")
		return
	var n: Node3D = nodes[id]
	var bounds: AABB = host._qa_mesh_bounds(n,n.transform)
	if not bounds.has_volume():
		n.free()
		nodes.erase(id)
		_note("Modelo sin geometría visible.")
		return
	var factor := minf(1.0,1.2/maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z)))
	n.scale = Vector3.ONE*factor
	var at := room.to_local(camera.global_position-camera.global_transform.basis.z*1.4)
	at = at.clamp(Vector3(camera_min.x,0,camera_min.z),Vector3(camera_max.x,2.0,camera_max.z))
	at.y = 0.0
	n.position = at-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*factor
	records[id] = {"asset":asset,"base":false,"solid":false,"deleted":false,"material_mode":0}
	_capture(id)
	selected = id
	_refresh_list()
	_note("Importado. Ajusta posición, rotación y escala; guarda al terminar.")

func _duplicate() -> void:
	if not nodes.has(selected): return
	var source: Dictionary = records[selected]
	if bool(source.base):
		_note("Para duplicar un mueble original, importa su GLB desde el disco.")
		return
	var id := _new_id()
	if not _spawn(id,String(source.asset)): return
	var n: Node3D = nodes[id]
	n.transform = nodes[selected].transform
	n.position.x += .25
	records[id] = source.duplicate(true)
	_apply_import_material(n,int(records[id].get("material_mode",0)))
	_capture(id)
	_rebuild_body(id)
	selected = id
	_refresh_list()

func _delete() -> void:
	if not nodes.has(selected): return
	var id := selected
	records[id].deleted = true
	(nodes[id] as Node3D).hide()
	_rebuild_body(id)
	selected = ""
	_refresh_list()
	_note("Objeto eliminado de esta escena. Guarda para conservar el cambio.")

func _save() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit: focused.release_focus()
	if transform_drag: _finish_transform()
	_finish_keyboard_edit()
	var data := {"version":1,"scene":scene_key,"wall":paint.color.to_html(false),"wall_style":wall_style.selected,"objects":records}
	if wall_style.item_count>4: data.wall_texture = "pared_4ta.png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var file := FileAccess.open(save_path+".tmp",FileAccess.WRITE)
	if file==null:
		_note("No se pudo guardar el layout.")
		return false
	file.store_string(JSON.stringify(data,"  "))
	file.close()
	var result := DirAccess.rename_absolute(ProjectSettings.globalize_path(save_path+".tmp"),ProjectSettings.globalize_path(save_path))
	_note("Escena guardada en "+save_path.get_file()+"" if result==OK else "No se pudo publicar el layout; los cambios siguen abiertos.")
	return result==OK

func _zip_add(zip: ZIPPacker,source: String,relative: String) -> bool:
	if not FileAccess.file_exists(source): return false
	var bytes := FileAccess.get_file_as_bytes(source)
	if bytes.is_empty() or zip.start_file(relative)!=OK: return false
	var result := zip.write_file(bytes)
	var closed := zip.close_file()
	return result==OK and closed==OK

func _export() -> void:
	if not _save(): return
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if folder.is_empty(): folder = ProjectSettings.globalize_path(DIR)
	var path := folder.path_join("MyCity_"+scene_key+"_"+str(int(Time.get_unix_time_from_system()))+".zip")
	var zip := ZIPPacker.new()
	if zip.open(path)!=OK:
		_note("No se pudo crear el ZIP.")
		return
	var ok := _zip_add(zip,save_path,"characters/local/fiesta/"+save_path.get_file())
	var seen: Dictionary = {}
	var omitted := 0
	if wall_style.item_count>4:
		if not _zip_add(zip,DIR+"pared_4ta.png","characters/local/fiesta/pared_4ta.png"): omitted += 1
	if scene_key=="calabozo":
		for texture_name in ["suelo_4ta.png","techo_4ta.png","bombillo_4ta.glb"]:
			if FileAccess.file_exists(DIR+texture_name):
				if not _zip_add(zip,DIR+texture_name,"characters/local/fiesta/"+texture_name): omitted += 1
	for id in records:
		var row: Dictionary = records[id]
		if String(row.get("kind",""))=="light": continue
		if String(row.get("kind",""))=="poster":
			var filename := String(row.get("texture",""))
			if filename==filename.get_file() and not filename.is_empty():
				if not _zip_add(zip,DIR+filename,"characters/local/fiesta/"+filename): omitted += 1
			continue
		var base := bool(row.get("base",false))
		if not base and bool(row.get("deleted",false)): continue
		var asset := String(row.get("asset",""))
		if asset.is_empty() or asset!=asset.get_file(): continue
		var relative := "characters/local/fiesta/"+(asset+".glb" if base else "creative_assets/"+asset)
		if seen.has(relative): continue
		seen[relative] = true
		if not _zip_add(zip,"res://"+relative,relative): omitted += 1
	var result := zip.close()
	if not ok or result!=OK:
		_note("No se pudo finalizar el ZIP correctamente.")
		return
	_note("ZIP exportado: "+path.get_file()+(" · faltan "+str(omitted)+" modelos" if omitted>0 else ""))
	OS.shell_open(folder)

func _load() -> void:
	if not FileAccess.file_exists(save_path): return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not raw is Dictionary or int(raw.get("version",0))!=1 or String(raw.get("scene","daniel"))!=scene_key: return
	if raw.get("wall") is String:
		paint.color = Color.from_string(raw.wall,paint.color)
		_paint(paint.color)
	var saved_style := int(raw.get("wall_style",0))
	# Existing layouts predate the custom texture. Enable it on first install.
	if wall_style.item_count>4 and not raw.has("wall_texture"): saved_style = 4
	wall_style.select(clampi(saved_style,0,wall_style.item_count-1))
	_wall_style_changed(wall_style.selected)
	var saved: Variant = raw.get("objects",{})
	if not saved is Dictionary: return
	for id in saved:
		var row: Variant = saved[id]
		if not row is Dictionary: continue
		# Retire the original imported full cage, not the new built-in gate.
		if scene_key=="calabozo" and String(row.get("asset","")).to_lower()=="759d69984186a838_reja.glb": continue
		var is_base := bool(row.get("base",false))
		if is_base and not nodes.has(id):
			records[id] = row
			missing_assets += 1
			continue
		if not is_base:
			if bool(row.get("deleted",false)): continue
			if not _spawn(id,String(row.get("asset",""))):
				records[id] = row
				missing_assets += 1
				continue
		var n: Node3D = nodes[id]
		var previous: Transform3D = n.transform
		var old_solid := bool(records.get(id,{}).get("solid",false))
		n.position = _read_vec(row.get("p"),n.position)
		n.rotation_degrees = _read_vec(row.get("r"),n.rotation_degrees)
		n.scale = _read_vec(row.get("s"),n.scale).clamp(Vector3(.001,.001,.001),Vector3(1000,1000,1000))
		records[id] = row
		if not is_base: _apply_import_material(n,clampi(int(row.get("material_mode",0)),0,2))
		n.visible = not bool(row.get("deleted",false))
		if _is_light(id):
			var lamp := n.get_meta("creative_light") as Light3D
			_apply_light(id,float(row.get("energy",lamp.light_energy)))
		if not is_base or not n.transform.is_equal_approx(previous) or old_solid!=bool(row.get("solid",false)) or not n.visible:
			_rebuild_body(id)

func _exit_tree() -> void:
	for obj in templates.values():
		if is_instance_valid(obj): obj.free()
	templates.clear()
