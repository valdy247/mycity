extends Node
const Domino = preload("res://daniel_domino.gd")
const Leisure = preload("res://leisure_rules.gd")
const Person = preload("res://street_person.gd")
const TABLE := Vector3(0,.815,-.7)
const RACK_Y := .875
const RACK_LENGTH := .76
const QA_TILE_SCALE := .72
const QA_TILE_SPACING := .068
const CHAIN_HALF_LONG := .142*QA_TILE_SCALE*.5
const CHAIN_HALF_SHORT := .074*QA_TILE_SCALE*.5
const CHAIN_GAP := .0025
const CHAIN_BOUNDS := Vector2(.54,.57)
var qa_chain_values: Array = []
var qa_chain_layout: Array = []
var qa_layout_attempts := 0
var qa_overhead := false
var pip_mesh: CylinderMesh
const SEAT := Vector3(1.07,.58,-.7)
var domino_camera: Camera3D
var party
var game
var mode := ""
var partner: Person
var opponent_nodes: Array[Node3D] = []
var table_root: Node3D
var hand_nodes: Array[Node3D] = []
var chain_nodes: Array[Node3D] = []
var tile_sound: AudioStreamPlayer3D
var place_lock := 0.0
var result_announced := false
var selected := 0
var overlay: CanvasLayer
var status: Label
var controls: HBoxContainer
var hand_hud: DominoHandHUD
var hand_blur: ColorRect
var table_ends: DominoHandHUD
var play_button: Button
var pass_button: Button
var choose_left: Button
var choose_right: Button
var choosing_end := false
var return_at := Vector3.ZERO
var prior_first := true
var prior_yaw := 0.0
var prior_pitch := 0.0
var turn_wait := 0.0
var dance_elapsed := 0.0
var taps := 0
var hits := 0
var tap_wait := 0.0
var singing := false
var feedback := ""
var feedback_time := 0.0

# A visual projection of the same hand used by Domino.play; no second game state.
class DominoHandHUD extends Control:
	var tiles: Array = []
	var selected_index := -1
	var endpoint_mode := false
	var glow_halves: Array = []

	func update_ends(values: Array, highlights: Array) -> void:
		if tiles==values and glow_halves==highlights: return
		tiles = values.duplicate(true)
		glow_halves = highlights.duplicate()
		queue_redraw()

	func update_hand(hand: Array, index: int) -> void:
		if tiles == hand and selected_index == index: return
		tiles = hand.duplicate(true)
		selected_index = index
		queue_redraw()

	func _tile_rect(index: int) -> Rect2:
		if endpoint_mode:
			var w := 34.0
			var row := float(tiles.size())*(w+16.0)-16.0
			return Rect2(Vector2((size.x-row)*.5+float(index)*(w+16.0),3),Vector2(w,64))
		var tile_width := minf(66.0, maxf(1.0, (size.x-40.0)/float(maxi(tiles.size(),1))-9.0))
		var tile_height := tile_width*1.88
		var row_width := float(tiles.size())*(tile_width+9.0)-9.0
		var x := (size.x-row_width)*.5+float(index)*(tile_width+9.0)
		var y := size.y-19.0-tile_height-(10.0 if index==selected_index else 0.0)
		return Rect2(Vector2(x,y),Vector2(tile_width,tile_height))

	func tile_at(screen_position: Vector2) -> int:
		if not is_visible_in_tree(): return -1
		var local_position := get_global_transform_with_canvas().affine_inverse()*screen_position
		for i in range(tiles.size()):
			if _tile_rect(i).has_point(local_position): return i
		return -1

	func _draw() -> void:
		var patterns := [[],[4],[0,8],[0,4,8],[0,2,6,8],[0,2,4,6,8],[0,2,3,5,6,8],[0,2,3,4,5,6,8],[0,1,2,3,5,6,7,8],[0,1,2,3,4,5,6,7,8]]
		for i in range(tiles.size()):
			var rect := _tile_rect(i)
			var is_selected := i==selected_index
			var shadow := StyleBoxFlat.new()
			shadow.bg_color = Color(0.02,0.015,0.01,.70)
			shadow.set_corner_radius_all(7)
			draw_style_box(shadow,Rect2(rect.position+Vector2(0,5),rect.size))
			var body := StyleBoxFlat.new()
			body.bg_color = Color("#fff7df") if is_selected else Color("#ede4ce")
			body.border_color = Color("#f4bf69") if is_selected else Color("#a59a83")
			body.set_border_width_all(3 if is_selected else 1)
			body.set_corner_radius_all(7)
			draw_style_box(body,rect)
			var midpoint := rect.get_center()
			draw_line(Vector2(rect.position.x+6,midpoint.y),Vector2(rect.end.x-6,midpoint.y),Color("#51483c"),2.0,true)
			if endpoint_mode and i<glow_halves.size():
				var mask := int(glow_halves[i])
				for side in range(2):
					if (mask & (1<<side))==0: continue
					var half := Rect2(rect.position+Vector2(0,rect.size.y*.5*side),Vector2(rect.size.x,rect.size.y*.5))
					for glow in range(3,0,-1):
						draw_rect(half.grow(float(glow)),Color(1.0,.76,.29,.09),false,2.0)
					draw_rect(half.grow(-1.0),Color("#ffd36a"),false,2.0)
			for side in range(2):
				var center := Vector2(midpoint.x,rect.position.y+rect.size.y*(.25 if side==0 else .75))
				var value := clampi(int(tiles[i][side]),0,9)
				for dot_index in patterns[value]:
					var dot := int(dot_index)
					var offset := Vector2(float(dot%3-1),float(floori(float(dot)/3.0)-1))*rect.size.x*.23
					draw_circle(center+offset,rect.size.x*.075,Color("#252326"),true)

func _create_hand_hud() -> void:
	# One small screen-space blur band; the rest of the room stays sharp.
	hand_blur = ColorRect.new()
	overlay.add_child(hand_blur)
	hand_blur.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hand_blur.offset_top = -182.0
	hand_blur.offset_bottom = 0.0
	hand_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_texture : hint_screen_texture, repeat_disable, filter_linear;
void fragment() {
	vec2 p = SCREEN_PIXEL_SIZE * 5.0;
	vec3 c = texture(scene_texture, SCREEN_UV).rgb * 4.0;
	c += (texture(scene_texture, SCREEN_UV + vec2(p.x,0.0)).rgb + texture(scene_texture, SCREEN_UV - vec2(p.x,0.0)).rgb + texture(scene_texture, SCREEN_UV + vec2(0.0,p.y)).rgb + texture(scene_texture, SCREEN_UV - vec2(0.0,p.y)).rgb) * 2.0;
	c += texture(scene_texture, SCREEN_UV + p).rgb + texture(scene_texture, SCREEN_UV - p).rgb + texture(scene_texture, SCREEN_UV + vec2(p.x,-p.y)).rgb + texture(scene_texture, SCREEN_UV + vec2(-p.x,p.y)).rgb;
	float fade = smoothstep(0.0,0.36,UV.y);
	COLOR = vec4(mix(c / 16.0, vec3(0.075,0.055,0.04),0.28),fade);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	hand_blur.material = material
	hand_hud = DominoHandHUD.new()
	overlay.add_child(hand_hud)
	hand_hud.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hand_hud.offset_top = -182.0
	hand_hud.offset_bottom = 0.0
	hand_hud.offset_right = -232.0
	hand_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand_hud.resized.connect(hand_hud.queue_redraw)
	var actions := VBoxContainer.new()
	overlay.add_child(actions)
	actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	actions.offset_left = -214
	actions.offset_right = -18
	actions.offset_top = -150
	actions.offset_bottom = -16
	actions.add_theme_constant_override("separation",6)
	play_button = _qa_action_button(actions,"Jugar",_request_play)
	choose_left = _qa_action_button(actions,"",_choose_end.bind(true))
	choose_right = _qa_action_button(actions,"",_choose_end.bind(false))
	pass_button = _qa_action_button(actions,"Paso",_pass)
	choose_left.hide()
	choose_right.hide()

func _qa_action_button(parent: Control,label_value: String,callback: Callable) -> Button:
	var button := Button.new()
	button.text = label_value
	button.custom_minimum_size.y = 38
	parent.add_child(button)
	button.pressed.connect(callback)
	return button

func _request_play() -> void:
	if mode!="domino": return
	var g: Dictionary = party.state.domino
	var hand: Array = g.hands[0]
	if bool(g.done) or int(g.turn)!=0 or place_lock>0.0 or hand.is_empty(): return
	var tile: Array = hand[selected]
	var left := Domino.legal(g,tile,true)
	var right := Domino.legal(g,tile,false)
	if left and right and not g.get("chain",[]).is_empty():
		choosing_end = true
	elif left or right:
		_place(left)
	else:
		feedback = "Esta ficha no encaja."
		feedback_time = 2.0
	_refresh()

func _choose_end(left: bool) -> void:
	if not choosing_end: return
	choosing_end = false
	_place(left)
	_refresh()

func _qa_refresh_actions(g: Dictionary,hand: Array) -> void:
	if not is_instance_valid(play_button): return
	var can_act := not bool(g.done) and int(g.turn)==0 and place_lock<=0.0
	var can_left := false
	var can_right := false
	if not hand.is_empty():
		can_left = Domino.legal(g,hand[selected],true)
		can_right = Domino.legal(g,hand[selected],false)
	if not can_act or not (can_left and can_right): choosing_end = false
	play_button.visible = not choosing_end
	play_button.disabled = not can_act or not (can_left or can_right)
	choose_left.visible = choosing_end
	choose_right.visible = choosing_end
	choose_left.text = "Jugar por el %d" % int(g.left)
	choose_right.text = "Jugar por el %d" % int(g.right)
	if int(g.left)==int(g.right):
		choose_left.text += " · A"
		choose_right.text += " · B"
	var any_legal := false
	for value in hand:
		if Domino.legal(g,value,true) or Domino.legal(g,value,false):
			any_legal = true
			break
	pass_button.disabled = not can_act or any_legal
	if is_instance_valid(table_ends):
		var chain: Array = g.get("chain",[])
		# The chain stores its open left value in the first half of the
		# first tile and its open right value in the second half of the last.
		# Both ends stay marked regardless of the selected hand tile or turn.
		if chain.is_empty(): table_ends.update_ends([],[])
		elif chain.size()==1: table_ends.update_ends([chain.front()],[3])
		else: table_ends.update_ends([chain.front(),chain.back()],[1,2])

func _update_hand_hud(hand: Array) -> void:
	if not is_instance_valid(hand_hud): return
	var show_hand := mode=="domino" and not hand.is_empty()
	hand_hud.visible = show_hand
	hand_blur.visible = show_hand
	if show_hand: hand_hud.update_hand(hand,selected)

func setup(host) -> void:
	party = host
	game = host.game

func active() -> bool:
	return not mode.is_empty()

func hint() -> String:
	return ("Dominó · ←/→ ficha · E jugar · P paso · C cámara · Esc levantar" if party.party_v5 else "Dominó · ←/→ elegir · Q izquierda · E derecha · P paso · Esc levantar") if mode=="domino" else "Baile · Espacio al ritmo · E terminar"

func register_opponent(person: Node3D) -> void:
	opponent_nodes.append(person)

func clear_room() -> void:
	qa_chain_values.clear()
	qa_chain_layout.clear()
	opponent_nodes.clear()
	hand_nodes.clear()
	chain_nodes.clear()
	tile_sound = null
	table_root = null
	partner = null

func _make_tile(parent: Node3D,at: Vector3,a: int,b: int,rotation_y: float = 0.0,face: bool = true) -> Node3D:
	var tile := Node3D.new()
	parent.add_child(tile)
	tile.position = at
	tile.rotation.y = rotation_y
	party.business._box(tile,Vector3.ZERO,Vector3(.074,.022,.142),Color("#ede4ce") if face else Color("#38464a"))
	if party.party_v5: tile.scale = Vector3.ONE*QA_TILE_SCALE
	if not face: return tile
	party.business._box(tile,Vector3(0,.012,0),Vector3(.066,.003,.003),Color("#51483c"))
	for side in range(2):
		var value := a if side==0 else b
		var patterns := [[],[4],[0,8],[0,4,8],[0,2,6,8],[0,2,4,6,8],[0,2,3,5,6,8],[0,2,3,4,5,6,8],[0,1,2,3,5,6,7,8],[0,1,2,3,4,5,6,7,8]]
		for index in patterns[clampi(value,0,9)]:
			var i := int(index)
			var x := float(i%3-1)*.019
			var z := float(floori(float(i)/3.0)-1)*.019
			if party.party_v5:
				if pip_mesh==null:
					pip_mesh = CylinderMesh.new()
					pip_mesh.top_radius = .0055
					pip_mesh.bottom_radius = .0055
					pip_mesh.height = .003
					pip_mesh.radial_segments = 10
				var dot := MeshInstance3D.new()
				dot.mesh = pip_mesh
				dot.material_override = party.business._mat(Color("#171518"))
				dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				tile.add_child(dot)
				dot.position = Vector3(x,.013,z+(-.035 if side==0 else .035))
			else:
				party.business._box(tile,Vector3(x,.013,z+(-.035 if side==0 else .035)),Vector3(.009,.004,.009),Color("#252326"))
	return tile

# Each record stores the physical center and the direction from value A to B.
# A double lies across that direction. A bend connects to the outgoing half.
func _chain_half_along(double_tile: bool) -> float:
	return CHAIN_HALF_SHORT if double_tile else CHAIN_HALF_LONG

func _chain_half_across(double_tile: bool) -> float:
	return CHAIN_HALF_LONG if double_tile else CHAIN_HALF_SHORT

func _chain_extents(direction: Vector2,double_tile: bool) -> Vector2:
	var along := _chain_half_along(double_tile)
	var across := _chain_half_across(double_tile)
	return Vector2(along,across) if direction.x!=0 else Vector2(across,along)

func _chain_double(value: Array) -> bool:
	return int(value[0])==int(value[1])

func _chain_candidate(previous: Dictionary,direction: Vector2,double_tile: bool) -> Dictionary:
	var p: Vector2 = previous.p
	var old_direction: Vector2 = previous.d
	var old_along := _chain_half_along(bool(previous.double_tile))
	var old_across := _chain_half_across(bool(previous.double_tile))
	var new_along := _chain_half_along(double_tile)
	if direction==old_direction:
		p += direction*(old_along+new_along+CHAIN_GAP)
	else:
		p += old_direction*old_along*.53+direction*(old_across+new_along+CHAIN_GAP)
	return {"p":p,"d":direction,"double_tile":double_tile}

func _chain_fits(candidate: Dictionary,placed: Array) -> bool:
	var p: Vector2 = candidate.p
	var ext := _chain_extents(candidate.d,candidate.double_tile)
	if absf(p.x)+ext.x>CHAIN_BOUNDS.x or absf(p.y)+ext.y>CHAIN_BOUNDS.y: return false
	for entry in placed:
		var q: Vector2 = entry.p
		var other := _chain_extents(entry.d,entry.double_tile)
		if absf(p.x-q.x)<ext.x+other.x+.001 and absf(p.y-q.y)<ext.y+other.y+.001: return false
	return true

func _chain_directions(previous: Dictionary) -> Array[Vector2]:
	var d: Vector2 = previous.d
	# Apply the same relative quarter-turn to each OUTWARD heading.
	# The left endpoint is reversed by _grow_qa_chain, so the two arms
	# bend toward opposite sides of the table instead of both going DOWN.
	var turn := Vector2(-d.y,d.x)
	return [d,turn,-turn]

func _grow_qa_chain(chain: Array,at_left: bool) -> bool:
	var previous: Dictionary = (qa_chain_layout.front() if at_left else qa_chain_layout.back()).duplicate()
	if at_left: previous.d = -Vector2(previous.d)
	var value: Array = chain.front() if at_left else chain.back()
	for direction in _chain_directions(previous):
		var candidate := _chain_candidate(previous,direction,_chain_double(value))
		if not _chain_fits(candidate,qa_chain_layout): continue
		if at_left:
			candidate.d = -direction
			qa_chain_layout.push_front(candidate)
		else:
			qa_chain_layout.append(candidate)
		return true
	return false

func _search_qa_chain(chain: Array,placed: Array) -> bool:
	if placed.size()==chain.size(): return true
	if qa_layout_attempts>=12000: return false
	var previous: Dictionary = placed.back()
	var value: Array = chain[placed.size()]
	for direction in _chain_directions(previous):
		qa_layout_attempts += 1
		var candidate := _chain_candidate(previous,direction,_chain_double(value))
		if not _chain_fits(candidate,placed): continue
		placed.append(candidate)
		if _search_qa_chain(chain,placed): return true
		placed.pop_back()
	return false

func _layout_qa_chain(chain: Array) -> void:
	if chain==qa_chain_values and qa_chain_layout.size()==chain.size(): return
	if chain.is_empty():
		qa_chain_values.clear()
		qa_chain_layout.clear()
		return
	var preserved := false
	if not qa_chain_layout.is_empty() and chain.size()==qa_chain_values.size()+1:
		if chain.slice(1)==qa_chain_values:
			preserved = _grow_qa_chain(chain,true)
		elif chain.slice(0,chain.size()-1)==qa_chain_values:
			preserved = _grow_qa_chain(chain,false)
	if not preserved:
		var double_tile := _chain_double(chain[0])
		var first := {"p":Vector2.ZERO,"d":Vector2.RIGHT,"double_tile":double_tile}
		qa_chain_layout = [first]
		if chain.size()>1:
			# A loaded game or trapped end is laid out again as a continuous,
			# collision-free snake. Never leave detached parallel rows.
			var ext := _chain_extents(Vector2.RIGHT,double_tile)
			first.p = -CHAIN_BOUNDS+ext+Vector2(.002,.002)
			qa_layout_attempts = 0
			if not _search_qa_chain(chain,qa_chain_layout):
				qa_chain_layout.clear()
				qa_chain_values.clear()
				push_warning("Domino: no collision-free table layout found")
				return
	qa_chain_values = chain.duplicate(true)

# All four seats use the same rack geometry. Rotations are relative to
# the player's rack on the positive X edge of the table.
func _qa_rack_rotation(who: int) -> float:
	return [0.0,PI,PI*.5,-PI*.5][who]

func _qa_rack_point(who: int,offset: Vector3) -> Vector3:
	return TABLE+offset.rotated(Vector3.UP,_qa_rack_rotation(who))

func _qa_build_rack(who: int) -> void:
	var rack := Node3D.new()
	table_root.add_child(rack)
	rack.position = _qa_rack_point(who,Vector3(.66,0,0))
	rack.rotation.y = _qa_rack_rotation(who)
	party.business._box(rack,Vector3(0,.009,0),Vector3(.12,.035,RACK_LENGTH),Color("#593c26"))
	party.business._box(rack,Vector3(-.045,.040,0),Vector3(.022,.072,RACK_LENGTH),Color("#795138"))
	party.business._box(rack,Vector3(.051,.022,0),Vector3(.018,.028,RACK_LENGTH),Color("#93673f"))

func _qa_rack_tile_position(who: int,index: int,count: int) -> Vector3:
	var along := (float(index)-float(count-1)*.5)*QA_TILE_SPACING
	return _qa_rack_point(who,Vector3(.665,RACK_Y-TABLE.y,along))

func _qa_rack_tile(who: int,index: int,count: int,value: Array) -> Node3D:
	var p := _qa_rack_tile_position(who,index,count)
	if who==0 and index==selected and mode=="domino": p.y += .025
	# Every rack has real ivory dominoes; the pips face its owner.
	var node := _make_tile(table_root,p,int(value[0]),int(value[1]),PI*.5+_qa_rack_rotation(who),true)
	node.rotate_object_local(Vector3.RIGHT,1.15)
	return node

func rebuild_table() -> void:
	if not is_instance_valid(party.room): return
	if is_instance_valid(table_root):
		table_root.hide()
		table_root.queue_free()
	table_root = Node3D.new()
	party.room.add_child(table_root)
	hand_nodes.clear()
	chain_nodes.clear()
	var g: Dictionary = party.state.domino
	if party.party_v5:
		for who in range(4): _qa_build_rack(who)
	if g.is_empty(): return
	var chain: Array = g.get("chain",[])
	if party.party_v5:
		_layout_qa_chain(chain)
		for i in range(qa_chain_layout.size()):
			var tile: Array = chain[i]
			var entry: Dictionary = qa_chain_layout[i]
			var p: Vector2 = entry.p
			var direction: Vector2 = entry.d
			var angle := atan2(direction.x,direction.y)
			if bool(entry.double_tile): angle += PI*.5
			chain_nodes.append(_make_tile(table_root,TABLE+Vector3(p.x,0,p.y),int(tile[0]),int(tile[1]),angle))
	else:
		for i in range(chain.size()):
			var row := floori(float(i)/8.0)
			var col := i%8
			var reverse := row%2==1
			if reverse: col = 7-col
			var tile: Array = chain[i]
			var chain_position := TABLE+Vector3(-.57+float(col)*.155,0,-.55+float(row)*.19)
			chain_nodes.append(_make_tile(table_root,chain_position,int(tile[0]),int(tile[1]),-PI*.5 if reverse else PI*.5))
	var hand: Array = g.hands[0]
	selected = clampi(selected,0,maxi(0,hand.size()-1))
	for i in range(hand.size()):
		var tile: Array = hand[i]
		var p := TABLE+Vector3(.66,.035 if i==selected and mode=="domino" else 0.0,-.64+float(i)*.14)
		if party.party_v5:
			hand_nodes.append(_qa_rack_tile(0,i,hand.size(),tile))
		else:
			hand_nodes.append(_make_tile(table_root,p,int(tile[0]),int(tile[1]),PI*.5))
	for i in range(1,4):
		var opponent_hand: Array = g.hands[i]
		for j in range(opponent_hand.size()):
			if party.party_v5:
				_qa_rack_tile(i,j,opponent_hand.size(),opponent_hand[j])
			else:
				var p := _opponent_tile_position(i,j,opponent_hand.size())
				_make_tile(table_root,p,0,0,PI*.5 if i==1 else 0.0,false)

func _opponent_tile_position(who: int,index: int,count: int) -> Vector3:
	if party.party_v5:
		return _qa_rack_tile_position(who,index,count)
	return TABLE+Vector3(-.66,0,-.63+float(index)*.14) if who==1 else TABLE+Vector3(-.63+float(index)*.14,0,-.72 if who==2 else .72)

func _begin(kind: String) -> void:
	if active() or not party.inside: return
	party.business.close()
	mode = kind
	if kind=="domino": party.business.set_party_hud_hidden(true)
	return_at = game.player.global_position
	prior_first = game.first_person
	prior_yaw = game.yaw
	prior_pitch = game.pitch
	game.player.velocity = Vector3.ZERO
	overlay = CanvasLayer.new()
	add_child(overlay)
	overlay.layer = 12
	var panel := PanelContainer.new()
	overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -285
	panel.offset_right = 285
	panel.offset_top = -110
	panel.offset_bottom = -12
	if party.party_v5 and kind=="domino":
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		panel.offset_left = -170
		panel.offset_right = 170
		panel.offset_top = 10
		panel.offset_bottom = 158
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color(.08,.065,.05,.73)
		skin.set_corner_radius_all(10)
		skin.content_margin_left = 12
		skin.content_margin_right = 12
		skin.content_margin_top = 5
		skin.content_margin_bottom = 5
		panel.add_theme_stylebox_override("panel",skin)
	var col := VBoxContainer.new()
	panel.add_child(col)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status)
	if party.party_v5 and kind=="domino":
		var table_label := Label.new()
		table_label.text = "En la mesa"
		table_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(table_label)
		table_ends = DominoHandHUD.new()
		table_ends.endpoint_mode = true
		table_ends.custom_minimum_size = Vector2(0,70)
		table_ends.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(table_ends)
		table_ends.resized.connect(table_ends.queue_redraw)
	controls = HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(controls)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _button(label_value: String,callback: Callable) -> void:
	var button := Button.new()
	button.text = label_value
	button.custom_minimum_size.y = 40
	controls.add_child(button)
	button.pressed.connect(callback)

func begin_domino() -> void:
	if active() or not party.inside: return
	var g: Dictionary = party.state.domino
	if bool(g.get("done",false)): _record_match(g)
	if g.is_empty() or bool(g.done):
		var match_score: Dictionary = party.state.domino_match
		if maxi(int(match_score.ours),int(match_score.theirs))>=100: party.state.domino_match = {"ours":0,"theirs":0,"hands":0}
		party.state.domino = Domino.start()
		qa_chain_values.clear()
		qa_chain_layout.clear()
	_begin("domino")
	game.player.global_position = party.ROOM+SEAT
	game.first_person = true
	game.yaw = PI*.5
	game.pitch = -.57
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game._apply_camera_mode()
	game.pivot.position.y = .95
	domino_camera = Camera3D.new()
	party.room.add_child(domino_camera)
	domino_camera.position = TABLE+Vector3.UP*2.10
	domino_camera.rotation = Vector3(-PI*.5,PI*.5,0)
	domino_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	domino_camera.size = 2.8
	domino_camera.near = .04
	domino_camera.far = 12.0
	domino_camera.make_current()
	qa_overhead = false
	if party.party_v5: _qa_domino_camera()
	selected = 0
	turn_wait = .4
	place_lock = 0.0
	result_announced = false
	feedback = ""
	feedback_time = 0.0
	choosing_end = false
	if party.party_v5:
		_button("Cámara",_toggle_qa_camera)
		_button("Salir",end_session.bind(true))
		_create_hand_hud()
	else:
		_button("←",_select.bind(-1))
		_button("→",_select.bind(1))
		_button("Izquierda",_place.bind(true))
		_button("Derecha",_place.bind(false))
		_button("Paso",_pass)
		_button("Salir",end_session.bind(true))
	rebuild_table()
	party._save()
	_refresh()

func _qa_domino_camera() -> void:
	if not is_instance_valid(domino_camera): return
	if qa_overhead:
		domino_camera.position = TABLE+Vector3.UP*2.10
		domino_camera.rotation = Vector3(-PI*.5,PI*.5,0)
		domino_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		domino_camera.size = 2.8
	else:
		# Seated eye-level view, looking across the rack towards the opponents.
		domino_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		domino_camera.fov = 74.0
		domino_camera.position = Vector3(1.40,1.42,-.7)
		domino_camera.look_at(party.room.to_global(Vector3(.05,.78,-.7)),Vector3.UP)

func _toggle_qa_camera() -> void:
	if mode!="domino" or not party.party_v5: return
	qa_overhead = not qa_overhead
	_qa_domino_camera()
	_refresh()

func _select(delta: int) -> void:
	if mode!="domino": return
	var hand: Array = party.state.domino.hands[0]
	if hand.is_empty(): return
	choosing_end = false
	selected = posmod(selected+delta,hand.size())
	_highlight_hand()
	_refresh()

func _place(left: bool) -> void:
	if mode!="domino": return
	var g: Dictionary = party.state.domino
	if bool(g.done) or int(g.turn)!=0 or place_lock>0.0: return
	var origin := TABLE+Vector3(.66,.035,-.64+float(selected)*.14)
	if party.party_v5 and selected<hand_nodes.size() and is_instance_valid(hand_nodes[selected]): origin = hand_nodes[selected].position
	choosing_end = false
	if Domino.play(g,selected,left):
		turn_wait = .8
		party._activity("domino")
		feedback = ""
		rebuild_table()
		_animate_tile(origin,left)
	else:
		feedback = "Esa ficha no encaja en ese extremo."
		feedback_time = 2.0
	_refresh()

func _pass() -> void:
	if mode!="domino": return
	var g: Dictionary = party.state.domino
	if int(g.turn)!=0 or bool(g.done) or place_lock>0.0: return
	choosing_end = false
	if Domino.pass_turn(g):
		turn_wait = .8
		party._save()
	else:
		feedback = "Tienes una ficha que puedes colocar."
		feedback_time = 2.0
	_refresh()

func _npc_turn() -> void:
	var g: Dictionary = party.state.domino
	var who := int(g.turn)
	var hand: Array = g.hands[who]
	var index := -1
	var score := -1
	var left := true
	for i in range(hand.size()):
		var tile: Array = hand[i]
		if not Domino.legal(g,tile,true) and not Domino.legal(g,tile,false): continue
		var points := int(tile[0])+int(tile[1])
		if points>score:
			index = i
			score = points
			left = Domino.legal(g,tile,true)
	var placed := false
	var origin := _opponent_tile_position(who,index,hand.size())
	if index>=0: placed = Domino.play(g,index,left)
	else: Domino.pass_turn(g)
	if who>0 and who<=opponent_nodes.size():
		var person = opponent_nodes[who-1]
		if is_instance_valid(person):
			var arm: Node3D = person.arms[1]
			var tween := create_tween()
			tween.tween_property(arm,"rotation:x",-1.5,.20)
			tween.tween_property(arm,"rotation:x",-1.0,.24)
	party._save()
	rebuild_table()
	if placed:
		_animate_tile(origin,left)
	_refresh()

func begin_dance(vocal: bool = false) -> void:
	if active() or not party.inside: return
	if party.power_cut:
		party.business._notify("Daniel está resolviendo la corriente.")
		return
	_begin("dance")
	singing = vocal
	dance_elapsed = 0.0
	taps = 0
	hits = 0
	tap_wait = 0.0
	game.player.global_position = party.ROOM+Vector3(0,.86,1.35)
	game.first_person = false
	game.yaw = PI
	game.pitch = -.20
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game._apply_camera_mode()
	game.arm.spring_length = 2.4
	_button("¡Al ritmo!",_tap)
	_button("Terminar",end_session.bind(true))
	_refresh()

func _tap() -> void:
	if mode!="dance" or tap_wait>0.0: return
	var period: float = party._period()
	var phase := fposmod(float(party._rhythm_clock()),period)
	var good := minf(phase,period-phase)<.16
	if good: hits += 1
	taps += 1
	tap_wait = period*.7
	feedback = "¡Bien!" if good else "Sigue el pulso"
	feedback_time = .6
	if taps>=12: end_session(true)
	else: _refresh()

func pose_guest(person,phase: float,genre: String) -> void:
	var strength := .30 if genre=="salsa" else (.21 if genre=="bachata" else .38)
	person.rotation.y = sin(phase*.5)*.22
	for i in range(2):
		var beat := phase+float(i)*PI
		person.arms[i].rotation.x = -.6+sin(beat)*strength
		person.arms[i].rotation.z = (-1.0 if i==0 else 1.0)*(.22+.12*cos(beat))
		person.limbs[i].rotation.x = sin(beat)*strength*.55
		person.knees[i].rotation.x = maxf(0.0,-sin(beat))*.22

func _refresh() -> void:
	if not is_instance_valid(status): return
	if mode=="domino":
		var g: Dictionary = party.state.domino
		var hand: Array = g.hands[0]
		if party.party_v5:
			var score: Dictionary = party.state.domino_match
			var turn_text := "Fin de la mano" if bool(g.done) else ("Tu turno" if int(g.turn)==0 else "Turno del jugador "+str(int(g.turn)+1))
			status.text = "%s · %d – %d / 100" % [turn_text,int(score.ours),int(score.theirs)]
			if feedback_time>0.0: status.text += "\n"+feedback
			elif bool(g.done): status.text += "\n"+String(g.log)
			_update_hand_hud(hand)
			_qa_refresh_actions(g,hand)
			return
		var chosen := "%d-%d" % hand[selected] if not hand.is_empty() else "—"
		status.text = "%s · Ficha %s · Extremos %d / %d\n%s" % ["Fin de la mano" if bool(g.done) else ("Tu turno" if int(g.turn)==0 else "Turno del jugador "+str(int(g.turn)+1)),chosen,int(g.left),int(g.right),feedback if feedback_time>0 else String(g.log)]
		var match_score: Dictionary = party.state.domino_match
		status.text += "\nParejas: %d – %d / 100 tantos" % [int(match_score.ours),int(match_score.theirs)]
		_update_hand_hud(hand)
		if not party.party_v5 or qa_overhead:
			var readable := PackedStringArray()
			for i in range(hand.size()):
				var value: String = "%d-%d" % hand[i]
				readable.append("["+value+"]" if i==selected else value)
			status.text += "\nTus fichas: "+"  ".join(readable)
	elif mode=="dance":
		var period: float = party._period()
		var phase := fposmod(float(party._rhythm_clock()),period)
		var now := minf(phase,period-phase)<.16
		status.text = "%s · %s · %d/%d\n%s" % ["Canto rítmico" if singing else Leisure.genre(party.track).capitalize(),"¡AHORA!" if now else "Espera el pulso",hits,taps,feedback if feedback_time>0.0 else "Espacio para seguir el ritmo"]

func handle(event: InputEvent) -> bool:
	if not active(): return false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ESCAPE,KEY_R]: end_session(true)
		elif mode=="domino":
			match event.keycode:
				KEY_LEFT: _select(-1)
				KEY_RIGHT: _select(1)
				KEY_Q:
					if party.party_v5: _request_play()
					else: _place(true)
				KEY_E:
					if party.party_v5: _request_play()
					else: _place(false)
				KEY_P: _pass()
				KEY_C: _toggle_qa_camera()
		elif mode=="dance":
			if event.keycode==KEY_SPACE: _tap()
			elif event.keycode==KEY_E: end_session(true)
		return true
	if mode=="domino" and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if is_instance_valid(hand_hud) and hand_hud.is_visible_in_tree():
			var hud_index := hand_hud.tile_at(event.position)
			if hud_index>=0:
				choosing_end = false
				selected = hud_index
				_highlight_hand()
				_refresh()
				return true
			# In the seated view the HUD is the selection surface.
			return false
		var camera: Camera3D = domino_camera if is_instance_valid(domino_camera) else game.play_camera
		var best := 38.0
		var index := -1
		for i in range(hand_nodes.size()):
			if not is_instance_valid(hand_nodes[i]) or camera.is_position_behind(hand_nodes[i].global_position): continue
			var distance := camera.unproject_position(hand_nodes[i].global_position).distance_to(event.position)
			if distance<best:
				best = distance
				index = i
		if index>=0:
			selected = index
			_highlight_hand()
			_refresh()
			return true
	return event is InputEventMouseMotion

func tick(delta: float) -> void:
	if not active(): return
	feedback_time = maxf(0.0,feedback_time-delta)
	place_lock = maxf(0.0,place_lock-delta)
	if mode=="domino":
		var g: Dictionary = party.state.domino
		if bool(g.done) and not result_announced and place_lock<=0.0:
			result_announced = true
			_record_match(g)
			party.business._notify("¡Buena partida! "+String(g.log))
			for i in range(opponent_nodes.size()):
				var person = opponent_nodes[i]
				if not is_instance_valid(person): continue
				if int(g.winner)==(i+1)%2:
					var tween := create_tween()
					tween.tween_property(person.arms[0],"rotation:x",-2.2,.25)
					tween.tween_property(person.arms[0],"rotation:x",-1.0,.50)
		if not bool(g.done) and int(g.turn)!=0 and place_lock<=0.0:
			turn_wait -= delta
			if turn_wait<=0.0:
				turn_wait = .85
				_npc_turn()
	elif mode=="dance":
		dance_elapsed += delta
		tap_wait = maxf(0.0,tap_wait-delta)
		var phase := float(party._rhythm_clock())*TAU/float(party._period())
		var genre := Leisure.genre(party.track)
		var strength := .30 if genre=="salsa" else (.20 if genre=="bachata" else .38)
		game.avatar.rotation.y = sin(phase*.5)*.27
		game.avatar.position.y = absf(sin(phase))*.025
		for i in range(2):
			var pulse := sin(phase+float(i)*PI)
			game.limb_arms[i].rotation.x = -.55+pulse*strength
			game.limb_arms[i].rotation.z = (-1.0 if i==0 else 1.0)*(.2+.1*pulse)
			game.limb_legs[i].rotation.x = pulse*strength*.65
		if is_instance_valid(partner):
			var goal: Vector3 = party.ROOM+Vector3(1.05,0,1.35)
			if partner.global_position.distance_to(goal)>.18: partner.walk_to(goal,delta,1.3)
			else: pose_guest(partner,phase+PI,genre)
	_refresh()

func end_session(reward: bool = true) -> void:
	if not active(): return
	var was := mode
	if is_instance_valid(domino_camera): domino_camera.queue_free()
	domino_camera = null
	game.play_camera.make_current()
	mode = ""
	if was=="domino": party.business.set_party_hud_hidden(false)
	game.interact_requested = false
	party.interaction_after = Time.get_ticks_msec()+650
	place_lock = 0.0
	if is_instance_valid(overlay): overlay.queue_free()
	overlay = null
	hand_hud = null
	hand_blur = null
	table_ends = null
	play_button = null
	pass_button = null
	choose_left = null
	choose_right = null
	choosing_end = false
	status = null
	game.player.global_position = return_at
	game.player.velocity = Vector3.ZERO
	game.first_person = prior_first
	game.yaw = prior_yaw
	game.pitch = prior_pitch
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	for arm in game.limb_arms: arm.rotation = Vector3.ZERO
	for leg in game.limb_legs: leg.rotation = Vector3.ZERO
	game.avatar.position.y = 0.0
	game._apply_camera_mode()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if was=="dance" and reward and taps>0:
		party._activity("canto" if singing else "baile")
		party.business._notify("Ritmo: %d de %d aciertos" % [hits,taps])
	partner = null
	rebuild_table()
	party._save()

func _highlight_hand() -> void:
	for i in range(hand_nodes.size()):
		if is_instance_valid(hand_nodes[i]): hand_nodes[i].position.y = (RACK_Y if party.party_v5 else TABLE.y)+(.025 if i==selected and mode=="domino" else 0.0)

func _animate_tile(origin: Vector3,left: bool) -> void:
	if chain_nodes.is_empty(): return
	var tile: Node3D = chain_nodes[0] if left else chain_nodes.back()
	var target := tile.position
	tile.position = origin+Vector3.UP*.08
	place_lock = .34
	var tween := create_tween().bind_node(tile)
	tween.tween_property(tile,"position",target+Vector3.UP*.04,.22)
	tween.tween_property(tile,"position",target,.10)
	tween.tween_callback(_clack)

func _clack() -> void:
	if not is_instance_valid(party.room): return
	if not is_instance_valid(tile_sound):
		tile_sound = AudioStreamPlayer3D.new()
		party.room.add_child(tile_sound)
		tile_sound.position = TABLE
		tile_sound.unit_size = 2.0
		tile_sound.volume_db = -13.0
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = 22050
		var samples := PackedByteArray()
		samples.resize(1764*2)
		for i in range(1764):
			var time := float(i)/22050.0
			var decay := exp(-time*82.0)
			var pulse := (sin(time*TAU*1830.0)*.52+sin(time*TAU*720.0)*.30)*decay
			samples.encode_s16(i*2,roundi(pulse*20000.0))
		wav.data = samples
		tile_sound.stream = wav
	tile_sound.play()

func _record_match(g: Dictionary) -> void:
	if not bool(g.get("done",false)) or bool(g.get("scored",false)): return
	var match_score: Dictionary = party.state.domino_match
	if int(g.winner)==0:
		match_score.ours = int(match_score.ours)+Domino.points(g.hands[1])+Domino.points(g.hands[3])
	elif int(g.winner)==1:
		match_score.theirs = int(match_score.theirs)+Domino.points(g.hands[0])+Domino.points(g.hands[2])
	match_score.hands = int(match_score.hands)+1
	g.scored = true
	party._save()
	if maxi(int(match_score.ours),int(match_score.theirs))>=100:
		party.business._notify("Torneo terminado · %d – %d" % [int(match_score.ours),int(match_score.theirs)])
