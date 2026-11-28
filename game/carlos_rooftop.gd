extends Node3D
# Optional second Carlos job. Original painting stage and rewards are untouched.
const PAY := 2400
const CALL_DELAY := 45.0
const WIDTH := 3.6
const STEP := .4
const COURSE := .2
const ROWS := 12
const SIZE := Vector2(8.0,7.6)
const WALL_Z := -1.25
const SUPPLY := Vector3(-2.65,.35,2.05)
const WINDOW_SUPPLY := Vector3(2.75,.65,2.05)
const STAIR := Vector3(0,0,3.0)
var host
var game
var business
var world
var data: Dictionary
var call_time := 0.0
var active := false
var roof: Node3D
var guide: MeshInstance3D
var held_mesh: MeshInstance3D
var stack: Node3D
var window_stack: Node3D
var entrance: Dictionary = {}
var slots: Array[Dictionary] = []
var held := ""
var previous_first := false
var origin := Vector3.ZERO
var location_retry := 0.0

static func plan() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# 3.6 m wall, 1.2 x 1.0 m opening; alternating masonry bond.
	for row in range(ROWS):
		var spans := [Vector2(0,WIDTH)]
		if row>=4 and row<=8: spans = [Vector2(0,1.2),Vector2(2.4,WIDTH)]
		if row==9: spans = [Vector2(0,.8),Vector2(2.8,WIDTH)] # lintel spans middle
		for span in spans:
			var x := float(span.x)
			var end := float(span.y)
			var first := true
			while end-x>.01:
				var w := minf(end-x,STEP*.5 if first and row%2==1 else STEP)
				out.append({"p":Vector3(x+w*.5-WIDTH*.5,(row+.5)*COURSE,WALL_Z),"size":Vector3(w-.012,COURSE-.012,.19),"row":row})
				x += w
				first = false
	return out

func setup(owner_mission) -> void:
	host = owner_mission
	game = host.game
	business = host.business
	world = host.world
	var life: Dictionary = business.ledger.life_data
	if not life.has("carlos_rooftop"): life.carlos_rooftop = {"phase":"locked","placed":0,"window":false}
	data = life.carlos_rooftop
	slots = plan()

func phase() -> String:
	return String(data.get("phase","locked"))

func count() -> int:
	return clampi(int(data.get("placed",0)),0,slots.size())

func _save() -> void:
	business.ledger.save_game()

func _free_outside() -> bool:
	if host.inside or game.garage.inside or game.driving or game.taxi_riding or game.bus_riding or game.garage.riding or game.home_exit_loading or game.touch_blocked(): return false
	if game.arrival_story!=null and game.arrival_story.active(): return false
	if game.daniel_mission!=null and (game.daniel_mission.inside or game.daniel_mission.night.active()): return false
	if game.yordi_mission!=null and game.yordi_mission.robbery_active(): return false
	return true

func tick(delta: float) -> void:
	if active:
		var local := roof.to_local(game.player.global_position)
		if absf(local.x)>SIZE.x*.5-.25 or absf(local.z)>SIZE.y*.5-.25 or local.y<.35 or local.y>3.0:
			game.player.global_position = roof.to_global(STAIR+Vector3.UP*.86)
			game.player.velocity = Vector3.ZERO
		if is_instance_valid(held_mesh):
			var camera: Camera3D = game.play_camera
			held_mesh.global_position = camera.to_global(Vector3(.26,-.26,-.85))
		return
	if host._stage()!=5 or not bool(game.garage.state.get("wheel_tutorial",false)): return
	# After Daniel's first chapter, never replace its party/cell sequences.
	if phase()=="locked":
		if game.daniel_mission==null or not game.daniel_mission.completed() or not _free_outside(): return
		call_time += delta
		if call_time<CALL_DELAY: return
		data.phase = "offered"
		business.ledger.add_message("Carlos","Asere, tengo otro trabajito. Hay que terminar una pared y montar una ventana en una azotea. Llámame cuando puedas.")
		_save()
		if is_instance_valid(business.phone_ring): business.phone_ring.play()
		business._notify("Llamada de Carlos · Nuevo trabajo en una azotea. P para responder.")
	elif phase()=="accepted" and entrance.is_empty() and _free_outside():
		location_retry -= delta
		if location_retry<=0:
			location_retry = 5.0
			_find_roof()

func objective() -> String:
	match phase():
		"offered": return "Carlos tiene otro trabajo. Responde en el teléfono."
		"accepted":
			if not active: return "Ve a la entrada marcada y sube a la azotea (E)." if not entrance.is_empty() else "Buscando una azotea residencial adecuada."
			if count()<slots.size(): return "Azotea · Coloca los bloques en la guía azul (%d/%d)." % [count(),slots.size()]
			if not bool(data.get("window",false)): return "Instala la ventana en el hueco (E)."
			return "Trabajo terminado · Habla con Carlos para cobrar."
		"done": return "Baja por la escalera (E)." if active else ""
	return ""

func open_call() -> void:
	business._open("Carlos", "Tengo un trabajo en una azotea: levantar la pared que falta y montar la ventana." if phase()=="offered" else objective())
	if phase()=="offered": business._button("Aceptar trabajo",_accept)
	elif phase()=="accepted":
		business._button("Marcar entrada",_mark)
	business._button("Cerrar",business.close)

func _accept() -> void:
	if phase()!="offered": return
	data.phase = "accepted"
	_save()
	business.close()
	_find_roof()

func _mark() -> void:
	if entrance.is_empty(): _find_roof()
	else: game.garage._set_waypoint(entrance.p,"Carlos · Entrada a la azotea")
	business.close()

func _find_roof() -> void:
	if not game.monte_pedestrians.initialized: return
	var anchor: Vector3 = world.geography.project(host.CARLOS_LAT,host.CARLOS_LON)
	var candidates: Array = []
	for key in world.editable_buildings:
		var b: Dictionary = world.editable_buildings[key]
		var c: Vector3 = b.center
		var h := float(b.get("height",0))
		if bool(b.get("protected",false)) or h<3.0 or h>18.0 or c.distance_to(anchor)>220.0: continue
		if String(b.get("name","Edificio"))!="Edificio": continue
		var poly: PackedVector2Array = b.poly
		var fits := true
		for x in [-4.35,0.0,4.35]:
			for z in [-4.15,0.0,4.15]:
				if not Geometry2D.is_point_in_polygon(Vector2(c.x+x,c.z+z),poly): fits = false
		if not fits: continue
		var score := c.distance_to(anchor)
		if String(key)==String(data.get("building","")): score -= 10000.0
		candidates.append({"id":String(key),"b":b,"score":score})
	candidates.sort_custom(func(a,b): return float(a.score)<float(b.score))
	for option in candidates.slice(0,30):
		var b: Dictionary = option.b
		var c: Vector3 = b.center
		var h := float(b.height)
		var poly: PackedVector2Array = b.poly
		var clear := true
		for x in [-3.8,-1.9,0.0,1.9,3.8]:
			for z in [-3.6,-1.8,0.0,1.8,3.6]:
				var top := Vector3(c.x+x,h+3.0,c.z+z)
				var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top,top-Vector3.UP*3.3,1))
				if hit.is_empty() or absf(float(hit.position.y)-h)>.18: clear = false
		if not clear: continue
		var best: Dictionary = {}
		var best_dist := INF
		for entry in world.npc_doorways:
			if String(entry.kind)!="home": continue
			var door: Vector3 = entry.threshold
			var normal: Vector3 = entry.normal
			if not Geometry2D.is_point_in_polygon(Vector2(door.x-normal.x*.3,door.z-normal.z*.3),poly): continue
			if door.distance_to(c)>best_dist: continue
			if not world.garage_home_site.is_empty() and door.distance_to(world.garage_home_site.door)<3.0: continue
			var site: Dictionary = host._door_data(entry)
			if site.is_empty(): continue
			best = site
			best_dist = door.distance_to(c)
		if best.is_empty(): continue
		entrance = best
		origin = Vector3(c.x,h+.08,c.z)
		data.building = option.id
		_save()
		game.garage._set_waypoint(entrance.p,"Carlos · Entrada a la azotea")
		business._notify("Azotea localizada. Sigue el GPS y sube por la entrada.")
		return

func _solid(p: Vector3, size: Vector3, color: Color, layer: int=1) -> StaticBody3D:
	return game.garage._solid(roof,p,size,color,layer)

func _invisible_guard(p: Vector3,size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	roof.add_child(body)
	body.position = p
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)

func _enter() -> void:
	if entrance.is_empty() or not _free_outside() or not game.garage._free_hands(): return
	active = true
	previous_first = game.first_person
	roof = Node3D.new()
	add_child(roof)
	roof.global_position = origin
	_solid(Vector3(0,-.055,0),Vector3(SIZE.x,.11,SIZE.y),Color("#a6a39a"),2)
	for sign_value in [-1.0,1.0]:
		_solid(Vector3(sign_value*SIZE.x*.5,.42,0),Vector3(.16,.84,SIZE.y),Color("#b5b2a6"))
		_solid(Vector3(0,.42,sign_value*SIZE.y*.5),Vector3(SIZE.x,.84,.16),Color("#b5b2a6"))
		_invisible_guard(Vector3(sign_value*SIZE.x*.5,2.4,0),Vector3(.16,4.8,SIZE.y))
		_invisible_guard(Vector3(0,2.4,sign_value*SIZE.y*.5),Vector3(SIZE.x,4.8,.16))
	# Three finished walls, open sky; the fourth wall is the player's work.
	_solid(Vector3(0,1.2,-3.05),Vector3(WIDTH,2.4,.2),Color("#beb6a5"))
	for sign_value in [-1.0,1.0]:
		_solid(Vector3(sign_value*(WIDTH*.5+.10),1.2,-2.15),Vector3(.2,2.4,1.8),Color("#beb6a5"))
	# Stair access represented by hatch and marker (no jumping to the street).
	business._box(roof,STAIR+Vector3(0,.025,0),Vector3(1.1,.05,1.15),Color("#70695e"))
	business._label(roof,"ESCALERA · E",STAIR+Vector3.UP*.85)
	stack = Node3D.new()
	roof.add_child(stack)
	stack.position = SUPPLY
	for i in range(12):
		business._box(stack,Vector3(float(i%3)*.43-.43,floorf(float(i)/3.0)*.21-.21,0),Vector3(.39,.19,.19),Color("#91918a"))
	window_stack = Node3D.new()
	roof.add_child(window_stack)
	window_stack.position = WINDOW_SUPPLY
	_window_visual(window_stack,Vector3.ZERO)
	window_stack.visible = not bool(data.get("window",false))
	var worker := preload("res://street_person.gd").new()
	roof.add_child(worker)
	worker.setup(806)
	worker.remove_from_group("social_people")
	worker.position = Vector3(2.8,0,.3)
	business._label(worker,"Carlos",Vector3(0,2.03,0))
	for i in range(count()): _place_visual(i)
	if count()>=_lintel_start(): _lintel()
	if bool(data.get("window",false)): _window_visual(roof,Vector3(0,1.3,WALL_Z))
	_refresh_guide()
	game.player.global_position = roof.to_global(STAIR+Vector3.UP*.86)
	game.player.velocity = Vector3.ZERO
	game.first_person = true
	game.yaw = 0.0
	game.pitch = -.10
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game._apply_camera_mode()
	business._notify("Carlos: Recoge un bloque, llévalo a la guía azul y colócalo con E.")

func _lintel_start() -> int:
	for i in range(slots.size()):
		if int(slots[i].row)>=9: return i
	return slots.size()

func _lintel() -> void:
	_solid(Vector3(0,1.9,WALL_Z),Vector3(2.0,.2,.20),Color("#aaa79e"))

func _place_visual(i: int) -> void:
	var slot: Dictionary = slots[i]
	_solid(slot.p,slot.size,Color("#a4a39b"))

func _window_visual(root: Node3D,p: Vector3) -> void:
	var color := Color("#8c7761")
	for sign_value in [-1.0,1.0]:
		business._box(root,p+Vector3(sign_value*.575,0,0),Vector3(.05,1.0,.12),color)
		business._box(root,p+Vector3(0,sign_value*.475,0),Vector3(1.2,.05,.12),color)
	business._box(root,p,Vector3(.04,.95,.12),color)
	var glass: MeshInstance3D = business._box(root,p,Vector3(1.10,.90,.035),Color("#8bb5c8"))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.48,.72,.86,.32)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.material_override = mat

func _refresh_guide() -> void:
	if is_instance_valid(guide): guide.queue_free()
	guide = null
	if count()>=slots.size() and bool(data.get("window",false)): return
	var p: Vector3 = slots[count()].p if count()<slots.size() else Vector3(0,1.3,WALL_Z)
	var size: Vector3 = slots[count()].size if count()<slots.size() else Vector3(1.2,1.0,.2)
	guide = business._box(roof,p,size,Color.BLUE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.1,.55,1.0,.40)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	guide.material_override = mat

func _aim(p: Vector3,extent: Vector3,reach: float=3.0) -> bool:
	var camera: Camera3D = game.play_camera
	var at := roof.to_global(p)
	if camera.global_position.distance_to(at)>reach: return false
	var local := roof.to_local(camera.global_position)
	var end := roof.to_local(camera.global_position-camera.global_basis.z*reach)
	return AABB(p-extent,extent*2).intersects_segment(local,end)!=null

func action_text() -> String:
	if active:
		if held.is_empty() and _aim(STAIR+Vector3.UP*.3,Vector3(.6,.45,.6)): return "[E] Bajar por la escalera"
		if count()>=slots.size() and bool(data.get("window",false)) and phase()!="done" and _aim(Vector3(2.8,1,.3),Vector3(.55,1,.55)): return "[E] Cobrar a Carlos"
		if held=="block" and count()<slots.size() and _aim(slots[count()].p,Vector3(.24,.15,.18)): return "[E] Alinear y colocar bloque"
		if held=="window" and _aim(Vector3(0,1.3,WALL_Z),Vector3(.6,.5,.2)): return "[E] Instalar ventana"
		if held.is_empty() and count()<slots.size() and _aim(SUPPLY,Vector3(.75,.75,.4)): return "[E] Recoger bloque"
		if held.is_empty() and count()>=slots.size() and not bool(data.get("window",false)) and _aim(WINDOW_SUPPLY,Vector3(.65,.55,.3)): return "[E] Recoger ventana"
		return "Lleva el material a la guía azul." if not held.is_empty() else "Mira los materiales o la escalera."
	if phase()=="accepted" and not entrance.is_empty() and _free_outside() and host._aim_door_at(entrance): return "[E] Subir a la azotea de Carlos"
	return ""

func _pickup(kind: String) -> void:
	if not game.garage._free_hands(): return
	held = kind
	held_mesh = business._box(roof,Vector3.ZERO,Vector3(.39,.19,.19) if kind=="block" else Vector3(.5,.42,.06),Color("#a4a39b") if kind=="block" else Color("#9b856d"))
	if kind=="window": window_stack.hide()

func _drop_held() -> void:
	held = ""
	if is_instance_valid(held_mesh): held_mesh.queue_free()
	held_mesh = null
	if is_instance_valid(window_stack): window_stack.visible = not bool(data.get("window",false))

func interact() -> bool:
	var action := action_text()
	if not active:
		if action.contains("Subir a la azotea"):
			_enter()
			return true
		return false
	if action.contains("Bajar por"): leave()
	elif action.contains("Recoger bloque"): _pickup("block")
	elif action.contains("Recoger ventana"): _pickup("window")
	elif action.contains("colocar bloque"):
		_place_visual(count())
		data.placed = count()+1
		if count()==_lintel_start(): _lintel()
		_drop_held()
		_refresh_guide()
		_save()
	elif action.contains("Instalar ventana"):
		data.window = true
		_window_visual(roof,Vector3(0,1.3,WALL_Z))
		_drop_held()
		_refresh_guide()
		_save()
	elif action.contains("Cobrar a Carlos"):
		if phase()=="accepted" and count()==slots.size() and bool(data.get("window",false)):
			data.phase = "done"
			business.ledger.cash += PAY
			business.ledger.revenue += PAY
			business.ledger.change_reputation("Carlos",8)
			business.ledger.add_message("Carlos","Buen trabajo en la azotea. Te ganaste %d CUP." % PAY)
			_save()
			business.show_mission_reward("+%d CUP" % PAY,"Pared y ventana terminadas")
	return true

func leave() -> void:
	if not active: return
	_drop_held()
	active = false
	if is_instance_valid(roof): roof.queue_free()
	roof = null
	guide = null
	window_stack = null
	game.player.global_position = entrance.p+Vector3.UP*.86
	game.player.velocity = Vector3.ZERO
	game.first_person = previous_first
	game._apply_camera_mode()
	_save()
