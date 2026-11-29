extends Node3D
# First visit story, persisted separately from reusable social gatherings.
const Person = preload("res://street_person.gd")
const KikoStory = preload("res://kiko_story.gd")
const KIKO_SPOT := Vector3(-2.65,0,1.55)
var kiko: KikoStory
var kiko_cell: Person
var cell_admission := false
var sequence_busy := false
var sequence_layer: CanvasLayer
var sequence_cover: ColorRect
var ride_finished := false
var ride_line := -1
var cell_gate: Node3D
var cell_guard: Person
var reception_room: Node3D
var reception_guard: Person
var reception_door: Node3D
var reception_front: Node3D
var corridor_door: Node3D
var kiko_seated := false
var replay_full := false
var station_access: Dictionary = {}
var station_exit := Vector3.INF
var subtitle_layer: CanvasLayer
var subtitle_text: Label
var subtitle_until := 0
var departure_trip: Dictionary = {}
var departure_clock := 0.0
var return_door: Node3D
var return_other_door: Node3D
var ambient_sound: AudioStreamPlayer
var cue_sound: AudioStreamPlayer
var arrest_prompted := false
var replay_pending := false
const CELL := Vector3(65,175,0)
const CELL_SPAWN := Vector3(0,.86,1.0)
const CELL_BED := Vector3(-1.7,0,-.65)
const CELL_TOILET := Vector3(2.85,0,.15)
const CELL_SINK := Vector3(2.85,0,1.65)
const RECEPTION_DESK := Vector3(1.6,0,-.25)
const BOTTLE_PRICE := 1200
const TAXI_ALLOWANCE := 1500
var party
var game
var world
var business
var state: Dictionary
var actor: Person
var officer: Person
var cell: Node3D
var patrol: CharacterBody3D
var patrol_trip: Dictionary = {}
var ride_camera: Camera3D
var cuffs: Node3D
var bottle: Node3D
var elapsed := 0.0
var retry := 0.0
var restored := false
var ride_elapsed := 0.0
var ride_locked := false
var arrival_seen := false
var return_taxi: CharacterBody3D
var return_taxi_busy := false
var return_taxi_cover: CanvasLayer
var return_taxi_exit := Vector3.INF
var goodbye_clock := 0.0
var goodbye_target := Vector3.INF
var patrol_door: Node3D
var patrol_other_door: Node3D
var escort_active := false
var escort_clock := 0.0
var escort_stage := ""
var escort_camera: Camera3D
var escort_path := PackedVector3Array()
var escort_index := 0
var escort_wait := 0.0
var escort_base_yaw := 0.0
var look_offset := Vector2.ZERO
var escort_fade: CanvasLayer
var fade_rect: ColorRect
var daniel_cuffs: Node3D
var daniel_chain: MeshInstance3D
var arrest_second: Person
var police_lights: Array[MeshInstance3D] = []
var lead_retry := 0.0
var lead_still := 0.0
var lead_notice := false
var lead_path := PackedVector3Array()
var lead_index := 0
var lead_goal := Vector3.INF
var lead_last_detour := Vector3.INF
var lead_logged := false
var lead_blocked_at := Vector3.INF
var lead_blocked_retry := 0.0
var lead_debug_clock := 0.0

func setup(host) -> void:
	party = host
	game = host.game
	world = host.world
	business = host.business
	state = host.state
	kiko = KikoStory.new()
	add_child(kiko)
	kiko.setup(game)
	business.kiko_call = kiko.open_call
	business.kiko_objective = kiko.objective
	if (OS.get_cmdline_user_args().has("--replay-daniel") or OS.get_cmdline_user_args().has("--replay-daniel-full")) and not bool(get_tree().get_meta("daniel_replay_initialized",false)):
		get_tree().set_meta("daniel_replay_initialized",true)
		replay_pending = true
		replay_full = OS.get_cmdline_user_args().has("--replay-daniel-full")

func phase() -> String:
	return String(state.get("night_phase","party"))

func active() -> bool:
	return replay_pending or (int(state.stage)==2 and phase()!="party" and phase()!="done")

func locked() -> bool:
	return ride_locked or escort_active or return_taxi_busy or cell_admission or sequence_busy

func _save_phase(value: String) -> void:
	state.night_phase = value
	party._save()
	elapsed = 0.0
	retry = 0.0
	arrival_seen = false

func _point(key: String) -> Vector3:
	var row: Dictionary = state.get(key,{})
	return Vector3(float(row.get("x",INF)),float(row.get("y",0.0)),float(row.get("z",INF)))

func _remember(key: String,p: Vector3) -> void:
	state[key] = {"x":p.x,"y":p.y,"z":p.z}

func _mark(p: Vector3,title: String) -> void:
	if not p.is_finite(): return
	party.marker.global_position = p
	party.marker.show()
	game.garage._set_waypoint(p,title)

func _near(p: Vector3,radius: float=3.0) -> bool:
	return p.is_finite() and game.player.global_position.distance_to(p+Vector3.UP*.86)<=radius

func _ground(at: Vector3) -> Vector3:
	return game.yordi_mission._near_ground(at,null,4.0)

func _spawn(p: Vector3) -> void:
	if not p.is_finite(): return
	if not is_instance_valid(actor):
		actor = Person.new()
		add_child(actor)
		actor.setup(915)
		actor.remove_from_group("social_people")
		actor.remove_from_group("pedestrian_spacing")
		actor.set_meta("citizen_name","Daniel")
	actor.global_position = p
	actor.show()
	lead_path = PackedVector3Array()
	lead_index = 0
	lead_retry = 0.0

func _actor_near(p: Vector3) -> bool:
	if not p.is_finite(): return false
	var player_at: Vector3 = game.player.global_position-Vector3.UP*.86
	var best := Vector3.INF
	var best_score := INF
	for radius in [1.35,1.9,2.5,3.5,5.0,7.0]:
		for i in range(12):
			var angle := float(i)*TAU/12.0
			var candidate := p+Vector3(cos(angle),0,sin(angle))*float(radius)
			var ground: Vector3 = _lead_ground(candidate)
			if not ground.is_finite(): continue
			if ground.distance_to(player_at)<1.15: continue
			if not world.pedestrian_space_clear(actor,ground,.7,false): continue
			var score := ground.distance_to(p)
			if _lead_clear(p,ground): score -= 3.0
			if score<best_score:
				best = ground
				best_score = score
		if best.is_finite(): break
	if not best.is_finite(): return false
	_spawn(best)
	game.yordi_mission.walkers.erase(actor.get_instance_id())
	return true

# Daniel owns a persistent route. Never move a single frame on a detour
# and then discard it; that produced centimetre-per-second movement.
func _lead(delta: float,target: Vector3) -> void:
	if not target.is_finite(): return
	lead_retry = maxf(0.0,lead_retry-delta)
	lead_blocked_retry = maxf(0.0,lead_blocked_retry-delta)
	lead_debug_clock = maxf(0.0,lead_debug_clock-delta)
	var player_at: Vector3 = game.player.global_position-Vector3.UP*.86
	if not is_instance_valid(actor) or actor.global_position.y>70.0:
		if lead_retry>0.0: return
		lead_retry = .5
		var origin: Vector3 = party._house() if phase()=="cafe" else _point("night_cafe_entry")
		if not _actor_near(origin):
			if not lead_notice:
				lead_notice = true
				business._notify("Daniel está saliendo. Deja libre la puerta.")
			return
		lead_notice = false
		lead_path = PackedVector3Array()
		lead_retry = 0.0
		actor.remove_meta("conversation_until")
		business._notify("Daniel: Dale, mano, vamos caminando.")
	if actor.global_position.distance_to(player_at)>5.5 and not world.street_geometry.point_on_road(actor.global_position):
		actor.animate(delta,false)
		return
	if actor.global_position.distance_to(target)<2.2:
		actor.animate(delta,false)
		return
	if not lead_goal.is_finite() or lead_goal.distance_to(target)>.25:
		lead_goal = target
		lead_last_detour = Vector3.INF
		lead_blocked_at = Vector3.INF
		lead_blocked_retry = 0.0
		lead_logged = false
		lead_path = PackedVector3Array()
		lead_retry = 0.0
		lead_still = 0.0
		lead_notice = false
	if lead_index>=lead_path.size():
		if lead_retry>0.0:
			actor.animate(delta,false)
			return
		lead_path = _plan_lead(actor.global_position,target,player_at)
		if not lead_path.is_empty() and not lead_logged:
			lead_logged = true
			print("MyCity Daniel: ruta activa, puntos=",lead_path.size()," | origen=",actor.global_position," | destino=",target)
		lead_index = 0
		lead_retry = 1.0
		if lead_path.is_empty():
			lead_still += 1.0
			actor.animate(delta,false)
			if lead_still>=5.0 and not lead_notice:
				print("MyCity Daniel: sin ruta | actor=",actor.global_position," | destino=",target," | jugador=",player_at," | grafo=",game.monte_pedestrians.initialized)
				lead_notice = true
				business._notify("Daniel está buscando paso. Deja libre la acera; el destino está marcado.")
			return
	while lead_index<lead_path.size() and actor.global_position.distance_to(lead_path[lead_index])<.12:
		lead_index += 1
	if lead_index>=lead_path.size():
		actor.animate(delta,false)
		return
	var next: Vector3 = lead_path[lead_index]
	var before: Vector3 = actor.global_position
	var speed: float = game.normal_walk_speed()
	var step := before.move_toward(next,speed*delta)
	# Check each actual step. Keep the chosen waypoint until reached.
	if step.distance_to(player_at)<.85 and step.distance_to(player_at)<before.distance_to(player_at):
		actor.animate(delta,false)
		lead_still += delta
	elif _lead_clear(before,step) and world.pedestrian_space_clear(actor,step,.52):
		actor.remove_meta("conversation_until")
		actor.walk_to(next,delta,speed)
		lead_still = 0.0
		lead_notice = false
	else:
		actor.animate(delta,false)
		lead_still += delta
	if lead_still>=1.5:
		if lead_debug_clock<=0.0:
			lead_debug_clock = 5.0
			print("MyCity Daniel: paso bloqueado | origen=",before," | siguiente=",next," | jugador=",player_at," | geometria libre=",_lead_clear(before,step)," | peatones libres=",world.pedestrian_space_clear(actor,step,.52))
		lead_blocked_at = next
		lead_blocked_retry = 5.0
		game.monte_pedestrians.yield_to_runner(actor,next)
		lead_path = PackedVector3Array()
		lead_index = 0
		lead_retry = 0.0

func _plan_lead(start: Vector3,target: Vector3,player_at: Vector3) -> PackedVector3Array:
	var goals: Array[Vector3] = []
	# The door marker can be against a wall. Route to a nearby walkable point.
	for radius in [0.0,.8,1.4,2.2]:
		for i in range(1 if float(radius)==0.0 else 8):
			var angle := float(i)*TAU/8.0
			var p: Vector3 = _lead_ground(target+Vector3(cos(angle),0,sin(angle))*float(radius))
			if not p.is_finite() or p.distance_to(player_at)<.85: continue
			goals.append(p)
		if goals.size()>=5: break
	if goals.is_empty():
		# A storefront entrance can be above a layer-1 porch or near the curb.
		for radius in [3.0,4.5,6.0]:
			for i in range(12):
				var angle := float(i)*TAU/12.0
				var p := _lead_ground(target+Vector3(cos(angle),0,sin(angle))*float(radius),false)
				if p.is_finite(): goals.append(p)
			if not goals.is_empty(): break
	for goal in goals:
		if _lead_avoids_blocked(goal) and _lead_clear(start,goal) and _lead_avoids_player(start,goal,player_at): return PackedVector3Array([goal])
	var crossing := _plan_short_crossing(start,goals,player_at)
	if not crossing.is_empty(): return crossing
	var router = game.monte_pedestrians
	if router.initialized:
		# Try several reachable nodes instead of trusting only the closest
		# one, which may lie behind a portal column or on another component.
		var graph: AStar3D = router.graph
		var starts: Array = []
		for id in router._near_ids(start,10.0):
			var node: Vector3 = graph.get_point_position(int(id))
			if graph.get_point_connections(int(id)).is_empty(): continue
			if not _lead_clear(start,node) or not _lead_avoids_player(start,node,player_at): continue
			starts.append({"id":int(id),"d":start.distance_to(node)})
		starts.sort_custom(func(a,b): return float(a.d)<float(b.d))
		var ends: Array = []
		for goal in goals:
			for id in router._near_ids(goal,9.0):
				var node: Vector3 = graph.get_point_position(int(id))
				if graph.get_point_connections(int(id)).is_empty(): continue
				if not _lead_clear(node,goal): continue
				ends.append({"id":int(id),"p":goal,"d":node.distance_to(goal)+goal.distance_to(target)})
		ends.sort_custom(func(a,b): return float(a.d)<float(b.d))
		for s in starts.slice(0,8):
			for e in ends.slice(0,10):
				var path: PackedVector3Array = graph.get_point_path(int(s.id),int(e.id))
				if path.is_empty(): continue
				var usable := true
				for point in path:
					if not _lead_avoids_blocked(point):
						usable = false
						break
				if not usable: continue
				path.append(Vector3(e.p))
				return path
	# A real local detour, retained until the NPC reaches its end.
	# Prefer points that open a path to the public graph and toward the goal.
	var local := _lead_local_route(start,target,player_at)
	if not local.is_empty(): return local
	var best := Vector3.INF
	var best_score := INF
	var forward := target-start
	forward.y = 0.0
	if forward.length_squared()<.01: return PackedVector3Array()
	for radius in [2.0,3.5,5.0]:
		for angle in [0.0,.5,-.5,1.0,-1.0,PI*.5,-PI*.5,2.2,-2.2,PI]:
			var sample := start+forward.normalized().rotated(Vector3.UP,float(angle))*float(radius)
			var p: Vector3 = _lead_ground(sample,false)
			if not p.is_finite() or p.distance_to(player_at)<.85: continue
			if not _lead_clear(start,p) or not _lead_avoids_player(start,p,player_at) or not world.pedestrian_space_clear(actor,p,.65): continue
			var score := p.distance_to(target)+start.distance_to(p)*.15
			if lead_last_detour.is_finite() and p.distance_to(lead_last_detour)<1.5: score += 12.0
			if router.initialized and router._nearest(p,7.0)>=0: score -= 4.0
			if score<best_score:
				best = p
				best_score = score
	if best.is_finite():
		lead_last_detour = start
		return PackedVector3Array([best])
	return PackedVector3Array()

# Use the same walkable ground layers as the city pedestrian graph.
# The protagonist's collider must not invalidate an entire planned route.
var lead_capsule := CapsuleShape3D.new()

func _lead_ground(at: Vector3,sidewalk: bool=true) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,.58,at.z),Vector3(at.x,-.45,at.z),1|2)
	ray.exclude = [game.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y<.65: return Vector3.INF
	var p: Vector3 = hit.position
	if p.y>.27: return Vector3.INF
	p.y += .025
	if sidewalk and world.street_geometry.point_on_road(p): return Vector3.INF
	if not _lead_clear(p,p): return Vector3.INF
	return p

func _lead_clear(a: Vector3,b: Vector3) -> bool:
	lead_capsule.radius = .22
	lead_capsule.height = 1.50
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = lead_capsule
	q.collision_mask = 1|4|8|16
	q.exclude = [game.player.get_rid()]
	q.transform = Transform3D(Basis.IDENTITY,a+Vector3.UP*.93)
	var start_hits := space.intersect_shape(q,1)
	q.transform = Transform3D(Basis.IDENTITY,b+Vector3.UP*.93)
	if not space.intersect_shape(q,1).is_empty(): return false
	if a.distance_squared_to(b)<.0001: return start_hits.is_empty()
	if not start_hits.is_empty(): return false
	q.transform = Transform3D(Basis.IDENTITY,a+Vector3.UP*.93)
	q.motion = b-a
	var fraction := space.cast_motion(q)
	return fraction.size()>=2 and fraction[0]>=.995

func _lead_avoids_player(a: Vector3,b: Vector3,p: Vector3) -> bool:
	var flat := Vector3(p.x,a.y,p.z)
	var end := Vector3(b.x,a.y,b.z)
	var closest := Geometry3D.get_closest_point_to_segment(flat,a,end) if a.distance_squared_to(end)>.001 else a
	if closest.distance_to(flat)>=.78: return true
	# Allow walking away from the player when already too close.
	return end.distance_to(flat)>a.distance_to(flat)+.25 and closest.distance_to(flat)>=a.distance_to(flat)-.04

# Small bounded search around the porch/column when the city graph cannot
# connect the doorstep. Each edge is physically checked before it is used.
func _lead_local_route(start: Vector3,target: Vector3,player_at: Vector3) -> PackedVector3Array:
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	var positions: Dictionary = {Vector2i.ZERO:start}
	var parent: Dictionary = {}
	var tried: Dictionary = {Vector2i.ZERO:true}
	var best := Vector2i.ZERO
	var best_score := start.distance_to(target)
	var index := 0
	while index<queue.size() and index<180:
		var key: Vector2i = queue[index]
		index += 1
		var here: Vector3 = positions[key]
		for offset in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1)]:
			var next: Vector2i = key+offset
			if abs(next.x)>7 or abs(next.y)>7 or positions.has(next): continue
			var p: Vector3
			if tried.has(next):
				p = tried[next] if tried[next] is Vector3 else Vector3.INF
			else:
				p = _lead_ground(start+Vector3(float(next.x)*.8,0,float(next.y)*.8),false)
				tried[next] = p
			if not p.is_finite() or not _lead_avoids_blocked(p): continue
			if not _lead_avoids_player(here,p,player_at) or not _lead_clear(here,p): continue
			positions[next] = p
			parent[next] = key
			queue.append(next)
			var score := p.distance_to(target)
			if world.street_geometry.point_on_road(p): score += 1.0
			if lead_last_detour.is_finite() and p.distance_to(lead_last_detour)<1.5: score += 8.0
			if score<best_score-.2:
				best = next
				best_score = score
		if best_score<start.distance_to(target)-3.0: break
	if best==Vector2i.ZERO: return PackedVector3Array()
	var route := PackedVector3Array()
	var cursor := best
	while cursor!=Vector2i.ZERO:
		route.insert(0,Vector3(positions[cursor]))
		cursor = parent[cursor]
	lead_last_detour = start
	return route

func _dialog(title: String,body: String,next: String,callback: Callable) -> void:
	business._open(title,body)
	business._button(next,callback)

func ready() -> bool:
	if active() or party.completed(): return false
	var activities: Dictionary = state.activities
	return activities.size()>=3 or int(state.get("rum_servings",6))<=0

const SHOP_VERSION := 2
const SHOP_ROOM := Vector3(95,175,0)
var shop_interior: Node3D
var shop_sign: Node3D
var shop_seller: Person
var shop_previous_first := true

func _resolve_corner_shop() -> bool:
	if int(state.get("night_shop_version",0))==SHOP_VERSION and _point("night_cafe_entry").is_finite():
		_build_shop_sign()
		return true
	var home: Vector3 = party._house()
	if not home.is_finite(): return false
	# Reuse a residential facade on the opposite side of the street.
	# No new building over the existing OSM geometry.
	var home_normal := Vector3.ZERO
	var door_distance := INF
	for entry in world.npc_doorways:
		if String(entry.get("kind",""))!="home": continue
		var p: Vector3 = entry.threshold
		var distance := p.distance_to(home)
		if distance<door_distance:
			door_distance = distance
			home_normal = Vector3(entry.normal)
	var road: Dictionary = {}
	var road_center := Vector3.INF
	var best_road := INF
	for edge in world.geography.roads_near(home,28.0):
		if not bool(edge.get("driveable",false)): continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var q := Geometry3D.get_closest_point_to_segment(home,a,b)
		var direction := q-home
		direction.y = 0.0
		if direction.length_squared()<.01: continue
		var facing := direction.normalized().dot(home_normal)
		if home_normal.length_squared()>.1 and facing<.35: continue
		var score := direction.length()+(1.0-facing)*6.0
		if score<best_road:
			best_road = score
			road = edge
			road_center = q
	if road.is_empty(): return false
	var across := road_center-home
	across.y = 0.0
	across = across.normalized()
	var lateral := Vector3(-across.z,0,across.x)
	var selected: Dictionary = {}
	var best := INF
	for entry in world.npc_doorways:
		if String(entry.get("kind",""))!="home": continue
		var door: Vector3 = entry.threshold
		var normal: Vector3 = entry.normal
		var offset := door-road_center
		if offset.dot(across)<maxf(1.0,float(road.get("width",5.0))*.25): continue
		if offset.dot(across)>22.0 or absf(offset.dot(lateral))>24.0: continue
		if normal.dot(-across)<.45: continue
		var site: Dictionary = game.carlos_mission._door_data(entry)
		if site.is_empty(): continue
		var p: Vector3 = site.p
		var score := absf(offset.dot(lateral))*2.5+home.distance_to(p)
		if score<best:
			best = score
			selected = site
	# If a column blocks the closest door, allow the next residence on
	# the opposite frontage, rather than returning to a remote cafeteria.
	if selected.is_empty():
		for entry in world.npc_doorways:
			if String(entry.get("kind",""))!="home": continue
			var candidate: Vector3 = entry.threshold
			var offset := candidate-road_center
			var normal: Vector3 = entry.normal
			if offset.dot(across)<2.0 or offset.dot(across)>28.0: continue
			if absf(offset.dot(lateral))>35.0 or normal.dot(-across)<.2: continue
			var site: Dictionary = game.carlos_mission._door_data(entry)
			if site.is_empty(): continue
			var score := absf(offset.dot(lateral))*3.0+home.distance_to(Vector3(site.p))
			if score<best:
				best = score
				selected = site
	if selected.is_empty(): return false
	var door: Vector3 = selected.door
	var entrance: Vector3 = selected.p
	var normal: Vector3 = selected.normal
	_remember("night_cafe",entrance)
	_remember("night_cafe_entry",entrance)
	_remember("night_cafe_door",door)
	_remember("night_cafe_normal",normal)
	_remember("night_cross_axis",across)
	_remember("night_cross_center",road_center)
	state.night_cafe_name = "Casa de Marta"
	state.night_shop_version = SHOP_VERSION
	party._save()
	_build_shop_sign()
	print("MyCity Daniel: venta frente a casa | casa=",home," | venta=",entrance," | distancia=",home.distance_to(entrance))
	return true

func _build_shop_sign() -> void:
	if is_instance_valid(shop_sign): return
	var door := _point("night_cafe_door")
	var normal := _point("night_cafe_normal")
	if not door.is_finite() or not normal.is_finite(): return
	shop_sign = Node3D.new()
	add_child(shop_sign)
	shop_sign.global_position = door+normal*.12+Vector3.UP*2.26
	shop_sign.rotation.y = atan2(normal.x,normal.z)
	business._box(shop_sign,Vector3.ZERO,Vector3(.74,.27,.035),Color("#d6c5a1"))
	var label: Label3D = business._label(shop_sign,"SE VENDE RON",Vector3(0,0,.025),Color("#493e2f"))
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.pixel_size = .0024
	label.font_size = 32
	label.outline_size = 0

func _enter_corner_shop() -> void:
	_save_phase("shop")
	business.close()
	party.marker.hide()
	shop_previous_first = game.first_person
	if is_instance_valid(shop_interior): shop_interior.queue_free()
	shop_interior = Node3D.new()
	add_child(shop_interior)
	shop_interior.position = SHOP_ROOM
	var wall := Color("#bcb39d")
	_solid(shop_interior,Vector3(0,-.10,0),Vector3(5,.2,5.5),Color("#a69b87"),2)
	_solid(shop_interior,Vector3(0,2.95,0),Vector3(5,.2,5.5),wall)
	for x in [-2.45,2.45]: _solid(shop_interior,Vector3(float(x),1.45,0),Vector3(.1,2.9,5.5),wall)
	for z in [-2.70,2.70]: _solid(shop_interior,Vector3(0,1.45,float(z)),Vector3(5,2.9,.1),wall)
	business._box(shop_interior,Vector3(0,1.0,2.62),Vector3(.95,2,.08),Color("#645747"))
	_solid(shop_interior,Vector3(0,.52,-.55),Vector3(1.8,1.04,.68),Color("#79624a"))
	_solid(shop_interior,Vector3(0,.62,-2.2),Vector3(2.0,1.2,.45),Color("#746650"))
	for i in range(6):
		var at := Vector3(-.8+float(i)*.27,1.34,-2.2)
		business._box(shop_interior,at,Vector3(.09,.27,.09),Color("#946a3c") if i<3 else Color("#59733d"))
		business._box(shop_interior,at+Vector3.UP*.17,Vector3(.045,.08,.045),Color("#bc965d"))
		business._box(shop_interior,at+Vector3(0,0,.05),Vector3(.07,.08,.012),Color("#e0caa4"))
	var light := OmniLight3D.new()
	shop_interior.add_child(light)
	light.position = Vector3(0,2.65,0)
	light.omni_range = 7.0
	light.light_energy = 1.1
	shop_seller = Person.new()
	shop_interior.add_child(shop_seller)
	shop_seller.setup(931)
	shop_seller.remove_from_group("social_people")
	shop_seller.remove_from_group("pedestrian_spacing")
	shop_seller.position = Vector3(0,0,-1.35)
	shop_seller.rotation.y = 0.0
	business._label(shop_seller,"Marta",Vector3(0,2.02,0))
	_spawn(SHOP_ROOM+Vector3(-1.45,0,.55))
	actor.rotation.y = PI
	game.player.global_position = SHOP_ROOM+Vector3(.35,.86,1.65)
	game.player.velocity = Vector3.ZERO
	game.first_person = true
	game.yaw = 0.0
	game.pitch = -.08
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game._apply_camera_mode()
	game._update_visual_lighting(true)
	business._notify("Daniel: Buenas, Marta. ¿Te queda una botella de ron?")

func _leave_corner_shop() -> void:
	if is_instance_valid(shop_interior): shop_interior.queue_free()
	shop_interior = null
	shop_seller = null
	var at := _point("night_cafe_entry")
	game.player.global_position = at+Vector3.UP*.86
	game.player.velocity = Vector3.ZERO
	game.first_person = shop_previous_first
	game._apply_camera_mode()
	game._update_visual_lighting(true)
	_actor_near(at)

func propose() -> void:
	if active() or party.completed(): return
	if not _resolve_corner_shop():
		business._notify("No se encontró una puerta válida al frente de casa de Daniel.")
		return
	state.rum_servings = 0
	party._refresh_refreshments()
	party._save()
	_dialog("Daniel","Mano, se acabó la bebida. Vamos a comprar una botella aquí al frente.","Sí, dale, vamos.",_depart)

func _depart() -> void:
	restored = true
	if is_instance_valid(party.daniel_actor):
		actor = party.daniel_actor
		actor.reparent(self,true)
	_save_phase("cafe")
	party._exit()
	_mark(_point("night_cafe_entry"),String(state.night_cafe_name))
	if _actor_near(party._house()):
		business._notify("Sigue a Daniel. La cafetería está marcada.")
	else:
		business._notify("Daniel está saliendo. Deja libre la puerta.")
		lead_retry = 0.0

func objective() -> String:
	match phase():
		"cafe":
			if not is_instance_valid(actor) or actor.global_position.y>70.0: return "Espera a Daniel junto a la puerta."
			return "Ve con Daniel a la cafetería."
		"shop": return "Compra una botella de ron en casa de Marta."
		"return": return "Regresa a casa de Daniel con la botella."
		"police": return "Habla con el policía."
		"patrol": return "Traslado a la Cuarta Unidad · mueve el ratón para mirar."
		"station": return "Sigue al agente."
		"reception": return "Sigue al agente hasta el calabozo."
		"cell": return "Descansa en la litera izquierda hasta las 7:00 AM. Puedes usar el baño." if kiko.met() else "Habla con Kiko antes de descansar."
		"processing": return "Habla con el agente y recupera tus pertenencias."
		"release": return "Despídete de Daniel."
		"taxi": return "Sube al taxi que Daniel preparó para ti."
	return ""

func action() -> String:
	if not active() or locked() or game.taxi_riding or game.driving or game.bus_riding: return ""
	match phase():
		"cafe":
			if _near(_point("night_cafe_entry"),2.1): return "[E] Entrar a casa de Marta"
		"shop":
			if _near(SHOP_ROOM+Vector3(0,0,0),2.0): return "[E] Comprar botella"
			return "[E] Acércate al mostrador"
		"police": return ""
		"patrol":
			if not is_instance_valid(patrol) or _near(patrol.global_position,5.0): return "[E] Subir a la patrulla"
		"station": return ""
		"reception": return ""
		"cell":
			if _near(CELL+KIKO_SPOT,1.65): return "[E] Hablar con Kiko"
			if _near(CELL+CELL_TOILET,1.05): return "[E] Usar el baño"
			if _near(CELL+CELL_SINK,1.05): return "[E] Lavarte las manos"
			if _near(CELL+CELL_BED,1.65): return "[E] Descansar hasta mañana" if kiko.met() else "[E] Habla primero con Kiko"
			if _near(CELL+Vector3(1.8,0,-.85),1.65): return "[E] Conversar con Daniel"
			return "[E] Ver indicaciones del calabozo"
		"processing": return ""
		"release": return ""
		"taxi":
			if is_instance_valid(return_taxi) and (_near(return_taxi_exit,2.0) or _near(return_taxi.global_position,3.0)): return "[E] Subir al taxi"
	return ""

func interact() -> bool:
	if action().is_empty(): return false
	match phase():
		"cafe": _enter_corner_shop()
		"shop":
			if not _near(SHOP_ROOM+Vector3(0,0,0),2.0): return true
			var cost := mini(BOTTLE_PRICE,maxi(0,int(business.ledger.cash)))
			var body := "Dependiente: Aquí tienes la botella. Son %d CUP." % BOTTLE_PRICE
			if cost<BOTTLE_PRICE: body = "Daniel: Mano, yo pongo lo que falta. Tú tranquilo."
			party.speak_guest("Aquí tienes la botella.")
			_dialog(String(state.night_cafe_name),body,"Comprar · %d CUP" % cost,_buy.bind(cost))
		"patrol": _begin_escort()
		"cell":
			if _near(CELL+KIKO_SPOT,1.65):
				if kiko_seated and is_instance_valid(kiko_cell):
					kiko_seated = false
					kiko_cell.position = KIKO_SPOT
					for leg in kiko_cell.limbs: leg.rotation.x = 0.0
					for knee in kiko_cell.knees: knee.rotation.x = 0.0
				kiko.cell_dialog(kiko_cell)
			elif _near(CELL+CELL_TOILET,1.05): _cell_bath(false)
			elif _near(CELL+CELL_SINK,1.05): _cell_bath(true)
			elif _near(CELL+CELL_BED,1.65):
				if not kiko.met():
					business._notify("Habla con Kiko antes de descansar.")
					return true
				_dialog("Calabozo","Daniel: Bueno, mano, trata de descansar. Mañana será otro día.","Dormir hasta mañana",_sleep)
			elif _near(CELL+Vector3(1.8,0,-.85),1.65):
				_dialog("Daniel","Coño, mano... salimos cinco minutos y mira cómo terminamos. Mañana resolvemos.","Volver",business.close)
			else:
				_dialog("Calabozo","La litera izquierda es tuya. Daniel está junto a la otra. El baño y el lavamanos están a la derecha.","Entendido",business.close)
		"taxi": _return_taxi_trip()
	return true

func _buy(cost: int) -> void:
	if phase()!="shop": return
	if not bool(state.get("night_bottle_paid",false)):
		cost = mini(cost,maxi(0,int(business.ledger.cash)))
		business.ledger.cash -= cost
		business.ledger.expenses += cost
		state.night_bottle_paid = true
	_save_phase("return")
	business.close()
	_leave_corner_shop()
	_make_bottle()
	_mark(party._house(),"Casa de Daniel")
	business._notify("Daniel: Dale, vamos, que los muchachos están esperando.")

func _make_bottle() -> void:
	if is_instance_valid(bottle): return
	bottle = Node3D.new()
	game.play_camera.add_child(bottle)
	bottle.position = Vector3(.30,-.27,-.55)
	business._box(bottle,Vector3.ZERO,Vector3(.09,.22,.09),Color("#8e683c"))
	business._box(bottle,Vector3(0,.145,0),Vector3(.045,.08,.045),Color("#b18a54"))
	business._box(bottle,Vector3(0,0,.049),Vector3(.075,.075,.012),Color("#ead6b0"))

func _station() -> Vector3:
	var pin: Vector3 = world.geography.project(23.12240,-82.37411)
	var known: Vector3 = world.incident_services.get("police",pin)
	if known.distance_to(pin)<45.0: pin = known
	var at := _ground(pin)
	if at.is_finite(): return at
	var choices: Array = game.incidents._berths(pin,45.0)
	for entry in choices:
		var near := _ground(Vector3(entry.p)+Vector3(entry.right)*2.2)
		if near.is_finite(): return near
	return Vector3.INF

func _stop() -> void:
	var station := _station()
	if not station.is_finite():
		business._notify("Buscando entrada segura a la Cuarta Unidad.")
		return
	_remember("night_station",station)
	_remember("night_stop",game.player.global_position-Vector3.UP*.86)
	_save_phase("police")
	_police_scene()
	business._notify("Policía: Buenas noches, un momento por favor.")

func _uniform(parent: Node3D,style: int) -> Person:
	var person := Person.new()
	parent.add_child(person)
	person.setup(style)
	person.remove_from_group("social_people")
	person.remove_from_group("pedestrian_spacing")
	person.social_context = "police"
	var shirt := Color("#3c5a76")
	var trousers := Color("#344656")
	for child in person.get_children():
		if child is MeshInstance3D:
			if absf(child.position.y-1.18)<.02: child.material_override = person._material(shirt)
			elif absf(child.position.y-.88)<.02: child.material_override = person._material(trousers)
	for leg in person.limbs:
		for part in leg.get_children():
			if part is MeshInstance3D: part.material_override = person._material(trousers)
			elif part is Node3D:
				for lower in part.get_children():
					if lower is MeshInstance3D and lower.position.y>-.3: lower.material_override = person._material(trousers)
	for arm in person.arms:
		for part in arm.get_children():
			if part is MeshInstance3D and part.position.y>-.2: part.material_override = person._material(shirt)
	person._part(person,"head",Vector3(0,1.81,-.005),Vector3(.32,.115,.32),Color("#304455"))
	person._part(person,"head",Vector3(0,1.765,.14),Vector3(.28,.035,.21),Color("#263746"))
	person._part(person,"box",Vector3(-.09,1.28,.13),Vector3(.045,.048,.012),Color("#d5c68d"))
	return person

func _line(words: String,duration: float = 3.2) -> void:
	if not is_instance_valid(subtitle_layer):
		subtitle_layer = CanvasLayer.new()
		add_child(subtitle_layer)
		subtitle_layer.layer = 52
		subtitle_text = Label.new()
		subtitle_layer.add_child(subtitle_text)
		subtitle_text.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		subtitle_text.offset_left = 36
		subtitle_text.offset_right = -36
		subtitle_text.offset_top = -115
		subtitle_text.offset_bottom = -60
		subtitle_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		subtitle_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		subtitle_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		subtitle_text.add_theme_font_size_override("font_size",20)
		subtitle_text.add_theme_color_override("font_outline_color",Color.BLACK)
		subtitle_text.add_theme_constant_override("outline_size",6)
		subtitle_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_text.text = words
	subtitle_text.show()
	subtitle_until = Time.get_ticks_msec()+int(duration*1000.0)

func _process(delta: float) -> void:
	if is_instance_valid(subtitle_text) and Time.get_ticks_msec()>=subtitle_until: subtitle_text.hide()
	if is_instance_valid(kiko): kiko.tick(delta)

func _physics_process(delta: float) -> void:
	if departure_trip.is_empty(): return
	var body: CharacterBody3D = departure_trip.body
	if not is_instance_valid(body):
		departure_trip = {}
		return
	departure_clock += delta
	if game.incidents._drive_trip(departure_trip,delta) or departure_clock>=24.0:
		body.velocity = Vector3.ZERO
		body.remove_from_group("autonomous_traffic")
		body.add_to_group("traffic_parked")
		departure_trip = {}

func _sound_wave(kind: String,looped: bool) -> AudioStreamWAV:
	var rate := 16000
	var seconds := 2.0 if looped else .5
	var count := int(seconds*float(rate))
	var bytes := PackedByteArray()
	bytes.resize(count*2)
	for i in range(count):
		var t := float(i)/float(rate)
		var value := 0.0
		if kind=="engine":
			value = sin(TAU*48.0*t)*.06+sin(TAU*96.0*t)*.02+sin(TAU*144.0*t)*.012
		elif kind=="fan":
			value = sin(TAU*53.0*t)*.013+sin(TAU*106.0*t)*.006
		else:
			var decay := exp(-t*13.0)
			value = (sin(TAU*187.0*t)+sin(TAU*489.0*t)*.6+sin(TAU*1127.0*t)*.35)*decay*.14
			if kind=="keys": value += sin(TAU*1870.0*t)*exp(-t*9.0)*.09
		bytes.encode_s16(i*2,roundi(clampf(value,-1.0,1.0)*32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = bytes
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = count
	return stream

func _play_ambient(kind: String) -> void:
	if not is_instance_valid(ambient_sound):
		ambient_sound = AudioStreamPlayer.new()
		add_child(ambient_sound)
	ambient_sound.stream = _sound_wave(kind,true)
	ambient_sound.volume_db = -18.0
	ambient_sound.play()

func _stop_ambient() -> void:
	if is_instance_valid(ambient_sound): ambient_sound.stop()

func _cue(kind: String) -> void:
	if not is_instance_valid(cue_sound):
		cue_sound = AudioStreamPlayer.new()
		add_child(cue_sound)
	cue_sound.stream = _sound_wave(kind,false)
	cue_sound.volume_db = -9.0
	cue_sound.play()

func _fade_to(alpha: float,duration: float) -> void:
	if not is_instance_valid(sequence_layer):
		sequence_layer = CanvasLayer.new()
		add_child(sequence_layer)
		sequence_layer.layer = 54
		sequence_cover = ColorRect.new()
		sequence_layer.add_child(sequence_cover)
		sequence_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sequence_cover.color = Color(0,0,0,0)
		sequence_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tween := create_tween()
	tween.tween_property(sequence_cover,"color:a",alpha,duration)
	await tween.finished
	if alpha<=0.0:
		sequence_layer.queue_free()
		sequence_layer = null

func _walk_scene(person: Person,destination: Vector3,duration: float) -> void:
	if not is_instance_valid(person): return
	var origin := person.global_position
	var direction := destination-origin
	person.rotation.y = atan2(direction.x,direction.z)
	var t := 0.0
	while t<duration and is_instance_valid(person):
		await get_tree().process_frame
		if not is_instance_valid(person): return
		var dt := get_process_delta_time()
		t += dt
		person.global_position = origin.lerp(destination,clampf(t/duration,0,1))
		person.animate(dt,true)
	if is_instance_valid(person): person.animate(.1,false)

func _look_at_point(at: Vector3) -> void:
	var direction: Vector3 = at-game.player.global_position
	game.yaw = atan2(-direction.x,-direction.z)
	game.pitch = -.06
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)

func _police_scene() -> void:
	if not is_instance_valid(actor): _actor_near(_point("night_stop"))
	if not is_instance_valid(officer):
		officer = _uniform(self,900)
		var p := _ground(_point("night_stop")+Vector3(-1.4,0,1.4))
		officer.global_position = p if p.is_finite() else _point("night_stop")+Vector3(-1.4,0,1.4)
	_prepare_patrol()

func _prepare_patrol(at: Vector3 = Vector3.INF, arrival: bool = false) -> bool:
	if is_instance_valid(patrol): return true
	var body: CharacterBody3D = game.monte_services._body(false,0)
	body.name = "Patrulla_Daniel"
	if not at.is_finite(): at = _point("night_stop")
	for option in game.incidents._berths(at,32.0 if arrival else 24.0):
		if not game.incidents._clear_pose(body,option): continue
		if arrival:
			var access: Dictionary = game.incidents._rescue_foot_access(option,at)
			if access.is_empty(): continue
			station_access = access
			station_exit = Vector3(access.spawn)
		body.global_position = Vector3(option.p)+Vector3.UP*.065
		var d: Vector3 = option.d
		body.rotation.y = atan2(d.x,d.z)
		body.remove_from_group("autonomous_traffic")
		body.add_to_group("traffic_parked")
		# Build a hollow passenger cabin using the already-tested arrival vehicle.
		if is_instance_valid(game.arrival_story):
			for child in body.get_children():
				if child is MeshInstance3D or child is Label3D: child.hide()
			var visual := Node3D.new()
			body.add_child(visual)
			var story = game.arrival_story
			var old_lid: Node3D = story.lid
			var old_door: Node3D = story.door
			var old_other: Node3D = story.opposite_door
			story._car_shell(visual,Color("#e5e6e4"),true,true)
			patrol_door = story.door
			patrol_other_door = story.opposite_door
			story.lid = old_lid
			story.door = old_door
			story.opposite_door = old_other
			var driver: Person = _uniform(body,906)
			driver.remove_from_group("social_people")
			driver.remove_from_group("pedestrian_spacing")
			driver.position = Vector3(.39,.17,.19)
			driver.scale = Vector3.ONE*.74
			for leg in driver.limbs: leg.rotation.x = -1.45
			for knee in driver.knees: knee.rotation.x = 1.35
			for arm in driver.arms: arm.rotation.x = -1.15
		business._box(body,Vector3(0,1.77,-.2),Vector3(.72,.10,.21),Color("#252e37"))
		police_lights.clear()
		police_lights.append(business._box(body,Vector3(-.20,1.87,-.2),Vector3(.29,.17,.20),Color("#377cc5")))
		police_lights.append(business._box(body,Vector3(.20,1.87,-.2),Vector3(.29,.17,.20),Color("#b03c39")))
		for side in [-1.0,1.0]:
			var label: Label3D = business._label(body,"PNR",Vector3(float(side)*.94,.77,.15),Color.WHITE)
			label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			label.rotation.y = float(side)*PI*.5
			business._box(body,Vector3(float(side)*.89,.80,.26),Vector3(.045,.16,.88),Color("#315b78"))
		patrol = body
		return true
	body.queue_free()
	return false

func _police_dialogue() -> void:
	if is_instance_valid(officer): _look_at_point(officer.global_position)
	var lines := ["Agente: Buenas noches. Carnés de identidad, por favor.","Daniel: Oficial, el mío lo dejé en la casa.","Tú: Yo tampoco lo tengo encima.","Agente: Tendrán que acompañarnos a la unidad."]
	for line in lines:
		_line(line,2.65)
		await get_tree().create_timer(2.65).timeout
	sequence_busy = false
	_arrest()

func _arrest() -> void:
	if DisplayServer.tts_is_speaking(): DisplayServer.tts_stop()
	if is_instance_valid(bottle): bottle.queue_free()
	_save_phase("patrol")
	business.close()
	_begin_escort()

func _ring(parent: Node3D,at: Vector3,radius: float) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius
	mesh.outer_radius = radius+.013
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	parent.add_child(ring)
	ring.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#aab5bf")
	mat.metallic = .75
	mat.roughness = .32
	ring.material_override = mat
	return ring

func _show_cuffs() -> void:
	if is_instance_valid(cuffs): return
	cuffs = Node3D.new()
	game.play_camera.add_child(cuffs)
	cuffs.position = Vector3(0,-.27,-.52)
	# Visible hands and forearms, rather than floating rings.
	for side in [-1.0,1.0]:
		var x := float(side)
		var arm: MeshInstance3D = business._box(cuffs,Vector3(x*.15,-.075,.10),Vector3(.095,.10,.29),Color("#a97856"))
		arm.rotation.y = -x*.28
		business._box(cuffs,Vector3(x*.10,0,-.095),Vector3(.095,.09,.125),Color("#b68862"))
		var ring := _ring(cuffs,Vector3(x*.10,0,-.015),.047)
		ring.rotation.x = PI*.5
	business._box(cuffs,Vector3(0,0,-.015),Vector3(.09,.018,.025),Color("#aab5bf"))

func _pose_daniel_cuffs() -> void:
	if not is_instance_valid(actor) or actor.arms.size()<2: return
	for arm in actor.arms:
		var side := signf(arm.position.x)
		arm.rotation = Vector3(-1.13,0,-side*.33)
	if not is_instance_valid(daniel_cuffs):
		daniel_cuffs = Node3D.new()
		actor.add_child(daniel_cuffs)
		for arm in actor.arms:
			_ring(daniel_cuffs,Vector3.ZERO,.054)
		daniel_chain = business._box(daniel_cuffs,Vector3.ZERO,Vector3(.035,.025,.1),Color("#aab5bf"))
	var left: Vector3 = actor.to_local(actor.arms[0].to_global(Vector3(0,-.43,0)))
	var right: Vector3 = actor.to_local(actor.arms[1].to_global(Vector3(0,-.43,0)))
	for i in range(2):
		var ring: MeshInstance3D = daniel_cuffs.get_child(i)
		ring.position = left if i==0 else right
		ring.rotation = actor.arms[i].rotation
	var diff := right-left
	daniel_chain.position = (left+right)*.5
	if diff.length()>.01:
		daniel_chain.basis = Basis.looking_at(diff.normalized(),Vector3.UP)
		daniel_chain.scale = Vector3(.025,.025,diff.length())

func _clear_daniel_cuffs() -> void:
	if is_instance_valid(daniel_cuffs): daniel_cuffs.queue_free()
	daniel_cuffs = null
	daniel_chain = null
	if is_instance_valid(actor):
		for arm in actor.arms: arm.rotation = Vector3.ZERO

func _flash_patrol() -> void:
	if police_lights.size()!=2: return
	var flash := fmod(elapsed,.64)<.32
	if is_instance_valid(police_lights[0]): police_lights[0].visible = flash
	if is_instance_valid(police_lights[1]): police_lights[1].visible = not flash

func _begin_escort() -> void:
	if locked(): return
	business.close()
	_police_scene()
	if not is_instance_valid(patrol):
		_dialog("Traslado","La patrulla no encuentra dónde detenerse.","Continuar a la unidad",_arrive_station)
		return
	escort_active = true
	escort_stage = "cuff"
	escort_clock = 0.0
	escort_wait = 0.0
	escort_index = 0
	look_offset = Vector2.ZERO
	game.player.velocity = Vector3.ZERO
	game.avatar.hide()
	party.marker.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var at: Vector3 = game.player.global_position-Vector3.UP*.86
	# Put the officer in front, using a verified free point.
	var forward: Vector3 = -game.play_camera.global_basis.z
	forward.y = 0.0
	if forward.length_squared()<.01: forward = Vector3.FORWARD
	for angle in [0.0,.65,-.65,1.3,-1.3,PI]:
		var p := _lead_ground(at+forward.normalized().rotated(Vector3.UP,float(angle))*1.05,false)
		if not p.is_finite() or not _lead_clear(at,p): continue
		officer.global_position = p
		break
	var face: Vector3 = officer.global_position-at
	escort_base_yaw = atan2(-face.x,-face.z)
	escort_camera = Camera3D.new()
	add_child(escort_camera)
	escort_camera.global_position = at+Vector3.UP*1.54
	escort_camera.rotation = Vector3(-.13,escort_base_yaw,0)
	escort_camera.near = .035
	escort_camera.fov = 80
	escort_camera.make_current()
	if is_instance_valid(cuffs): cuffs.queue_free()
	cuffs = null
	if not is_instance_valid(actor) or actor.global_position.distance_to(at)>4.0:
		_actor_near(at)
	if is_instance_valid(actor):
		actor.remove_meta("conversation_until")
		arrest_second = _uniform(self,903)
		var side: Vector3 = actor.global_position-at
		side.y = 0.0
		if side.length_squared()<.01: side = Vector3.RIGHT
		var guard_at := _lead_ground(actor.global_position+side.normalized()*.85,false)
		if not guard_at.is_finite(): guard_at = _lead_ground(actor.global_position+Vector3(0,0,.9),false)
		if guard_at.is_finite(): arrest_second.global_position = guard_at
		else:
			arrest_second.queue_free()
			arrest_second = null
	_line("Agente: Pongan las manos al frente.")

func _face_person(person: Person,target: Vector3,delta: float) -> void:
	if not is_instance_valid(person): return
	var dir := target-person.global_position
	person.rotation.y = lerp_angle(person.rotation.y,atan2(dir.x,dir.z),minf(1.0,delta*9.0))

func _escort_tick(delta: float) -> void:
	if not is_instance_valid(patrol):
		_end_escort_camera()
		_arrive_station()
		return
	escort_clock += delta
	_flash_patrol()
	var at: Vector3 = game.player.global_position-Vector3.UP*.86
	if escort_stage=="cuff":
		_face_person(officer,at,delta)
		if is_instance_valid(officer):
			officer.animate(delta,false)
			for arm in officer.arms:
				arm.rotation.x = lerpf(arm.rotation.x,-1.05,minf(1.0,delta*4.0))
		if is_instance_valid(arrest_second) and is_instance_valid(actor):
			_face_person(arrest_second,actor.global_position,delta)
			for arm in arrest_second.arms: arm.rotation.x = -1.05
		if escort_clock>=.65:
			if not is_instance_valid(cuffs): _cue("keys")
			_show_cuffs()
			if cuffs.get_parent()!=escort_camera:
				cuffs.reparent(escort_camera,false)
				cuffs.position = Vector3(0,-.27,-.52)
			_pose_daniel_cuffs()
		if escort_clock>=2.6:
			escort_stage = "walk"
			escort_clock = 0.0
			escort_path = _escort_route(at)
			escort_index = 0
			_line("Agente: Caminen hacia la patrulla.")
	elif escort_stage=="walk":
		_pose_daniel_cuffs()
		if escort_path.is_empty() or escort_index>=escort_path.size():
			if at.distance_to(patrol.global_position)<2.8 or escort_clock>18.0:
				_begin_boarding()
			else:
				escort_wait += delta
				if escort_wait>=.6:
					escort_wait = 0.0
					escort_path = _escort_route(at)
					escort_index = 0
		else:
			var next: Vector3 = escort_path[escort_index]
			var step := at.move_toward(next,1.9*delta)
			if _lead_clear(at,step):
				game.player.global_position = step+Vector3.UP*.86
				var dir := next-at
				if dir.length_squared()>.001:
					escort_base_yaw = lerp_angle(escort_base_yaw,atan2(-dir.x,-dir.z),minf(1.0,delta*3.0))
				if step.distance_to(next)<.10: escort_index += 1
				escort_wait = 0.0
			else:
				escort_wait += delta
				if escort_wait>=1.5:
					escort_path = _escort_route(at)
					escort_index = 0
					escort_wait = 0.0
			# Escort walks alongside, Daniel follows on the other side.
			var forward := next-at
			forward.y = 0.0
			if forward.length_squared()>.01:
				forward = forward.normalized()
				var side := Vector3(-forward.z,0,forward.x)
				_escort_person(officer,at+forward*.5+side*.75,delta)
				_escort_person(actor,at-forward*.45-side*.95,delta)
				if is_instance_valid(arrest_second): _escort_person(arrest_second,at-forward*1.2-side*.95,delta)
			_pose_daniel_cuffs()
			if escort_clock>18.0: _begin_boarding()
	elif escort_stage=="board":
		# Fade only for the seated transition, not for the street escort.
		if is_instance_valid(fade_rect):
			fade_rect.color = Color(0,0,0,clampf((escort_clock-.7)/.55,0.0,1.0))
		if escort_clock>=1.35:
			_end_escort_camera()
			_start_patrol()
			return
	if is_instance_valid(escort_camera):
		escort_camera.global_position = game.player.global_position+Vector3.UP*.68
		if escort_stage=="walk":
			escort_camera.global_position.y += sin(escort_clock*12.0)*.025
		escort_camera.rotation = Vector3(clampf(-.13+look_offset.y,-.9,.45),escort_base_yaw+look_offset.x,0)

func _escort_person(person: Person,target: Vector3,delta: float) -> void:
	if not is_instance_valid(person): return
	var ground := _lead_ground(target,false)
	if not ground.is_finite():
		person.animate(delta,false)
		return
	var start := person.global_position
	var step := start.move_toward(ground,2.2*delta)
	if _lead_clear(start,step):
		person.remove_meta("conversation_until")
		person.walk_to(ground,delta,2.2)
	else: person.animate(delta,false)

func _escort_route(at: Vector3) -> PackedVector3Array:
	var side: Vector3 = patrol.global_basis.x
	if (at-patrol.global_position).dot(side)<0.0: side = -side
	var target: Vector3 = patrol.global_position+side*1.45-patrol.global_basis.z*.72
	var ground := _lead_ground(target,false)
	if ground.is_finite() and _lead_clear(at,ground): return PackedVector3Array([ground])
	for shift in [1.0,-1.0,2.0,-2.0]:
		var near := _lead_ground(target+patrol.global_basis.z*float(shift),false)
		if near.is_finite() and _lead_clear(at,near): return PackedVector3Array([near])
	if ground.is_finite(): return _plan_lead(at,ground,at)
	return PackedVector3Array()

func _begin_boarding() -> void:
	escort_stage = "board"
	escort_clock = 0.0
	var side: Vector3 = patrol.global_basis.x
	var at: Vector3 = game.player.global_position
	var rear: Node3D = patrol_other_door if (at-patrol.global_position).dot(side)>0.0 else patrol_door
	if is_instance_valid(rear):
		var tween := create_tween().bind_node(rear)
		tween.tween_property(rear,"rotation:y",-signf(rear.position.x)*1.05,.45)
	escort_fade = CanvasLayer.new()
	add_child(escort_fade)
	escort_fade.layer = 50
	fade_rect = ColorRect.new()
	escort_fade.add_child(fade_rect)
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0,0,0,0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line("Agente: Suban a la patrulla.")

func _end_escort_camera() -> void:
	escort_active = false
	if is_instance_valid(cuffs) and is_instance_valid(escort_camera) and cuffs.get_parent()==escort_camera:
		cuffs.reparent(game.play_camera,false)
	if is_instance_valid(escort_camera): escort_camera.queue_free()
	escort_camera = null
	if is_instance_valid(escort_fade): escort_fade.queue_free()
	escort_fade = null
	fade_rect = null
	game.play_camera.make_current()
	if is_instance_valid(patrol_door): patrol_door.rotation.y = 0.0
	if is_instance_valid(patrol_other_door): patrol_other_door.rotation.y = 0.0

func handle_look(relative: Vector2) -> void:
	if not locked(): return
	look_offset.x = clampf(look_offset.x-relative.x*.003,-1.72,1.72)
	look_offset.y = clampf(look_offset.y-relative.y*.003,-.72,.45)
	if ride_locked and is_instance_valid(ride_camera):
		ride_camera.rotation = Vector3(look_offset.y-.06,PI+look_offset.x,0)

func _start_patrol() -> void:
	if locked(): return
	if not _prepare_patrol():
		_dialog("Traslado","No hay una parada libre para la patrulla. Los agentes organizan el traslado.","Continuar a la unidad",_arrive_station)
		return
	var route: Dictionary = game.incidents._car_trip(patrol,_point("night_station"),38.0)
	if route.is_empty():
		_dialog("Traslado","La patrulla debe tomar otra ruta.","Continuar a la unidad",_arrive_station)
		return
	patrol_trip = route.trip
	_play_ambient("engine")
	patrol.remove_from_group("traffic_parked")
	patrol.add_to_group("autonomous_traffic")
	ride_locked = true
	ride_elapsed = 0.0
	ride_finished = false
	ride_line = -1
	look_offset = Vector2.ZERO
	business.close()
	game.player_shape.set_deferred("disabled",true)
	game.player.velocity = Vector3.ZERO
	game.avatar.hide()
	ride_camera = Camera3D.new()
	patrol.add_child(ride_camera)
	ride_camera.position = Vector3(.34,1.38,-.78)
	ride_camera.near = .035
	ride_camera.fov = 82
	ride_camera.rotation = Vector3(-.06,PI,0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var cabin_light := OmniLight3D.new()
	patrol.add_child(cabin_light)
	cabin_light.position = Vector3(0,1.48,-.45)
	cabin_light.omni_range = 2.0
	cabin_light.light_energy = .45
	ride_camera.make_current()
	if is_instance_valid(cuffs):
		cuffs.reparent(ride_camera,false)
		cuffs.position = Vector3(0,-.29,-.54)
	if not is_instance_valid(actor):
		_spawn(patrol.global_position)
	if is_instance_valid(actor):
		actor.reparent(patrol,false)
		actor.position = Vector3(-.38,.16,-.72)
		actor.rotation = Vector3.ZERO
		actor.scale = Vector3.ONE*.74
		for child in actor.get_children():
			if child is Label3D: child.hide()
		for leg in actor.limbs: leg.rotation.x = -1.4
		for knee in actor.knees: knee.rotation.x = 1.35
		_pose_daniel_cuffs()
	if is_instance_valid(officer): officer.hide()
	if is_instance_valid(arrest_second): arrest_second.hide()
	business._notify("Traslado a la Cuarta Unidad.")

func _clear_patrol() -> void:
	_end_escort_camera()
	if is_instance_valid(actor) and is_instance_valid(patrol) and actor.get_parent()==patrol:
		actor.reparent(self,true)
		actor.scale = Vector3.ONE
		for child in actor.get_children():
			if child is Label3D: child.hide()
		for leg in actor.limbs: leg.rotation.x = 0.0
		for knee in actor.knees: knee.rotation.x = 0.0
		actor.rotation.x = 0.0
		actor.rotation.z = 0.0
	if is_instance_valid(cuffs):
		cuffs.reparent(game.play_camera,false)
		cuffs.position = Vector3(0,-.29,-.54)
	if is_instance_valid(ride_camera): ride_camera.queue_free()
	if is_instance_valid(patrol): patrol.queue_free()
	if is_instance_valid(officer): officer.queue_free()
	if is_instance_valid(arrest_second): arrest_second.queue_free()
	arrest_second = null
	police_lights.clear()
	patrol = null
	officer = null
	patrol_trip = {}
	_stop_ambient()
	ride_locked = false
	game.player_shape.set_deferred("disabled",false)
	game.play_camera.make_current()
	game._apply_camera_mode()

func _finish_patrol_scene() -> void:
	await _fade_to(1.0,.8)
	_arrive_station()
	await _fade_to(0.0,.65)
	sequence_busy = false

func _arrive_station() -> void:
	business.close()
	_clear_patrol()
	_save_phase("station")
	var at := _point("night_station")
	if not at.is_finite(): return
	game.player.global_position = at+Vector3.UP*.86
	game.player.velocity = Vector3.ZERO
	_actor_near(at)
	_mark(at,"Cuarta Unidad de Policía")
	_show_cuffs()
	station_access = {}
	station_exit = Vector3.INF
	if _prepare_patrol(at,true) and station_exit.is_finite():
		if is_instance_valid(patrol_door):
			var side: Vector3 = patrol.global_basis.x
			var sign_side := signf((station_exit-patrol.global_position).dot(side))
			var seat: Vector3 = patrol.to_global(Vector3(sign_side*.34,.75,-.72))
			game.player.global_position = seat
			_look_at_point(station_exit)
			game.player_shape.set_deferred("disabled",true)
			if is_instance_valid(actor):
				actor.global_position = patrol.to_global(Vector3(-sign_side*.38,.16,-.72))
				actor.scale = Vector3.ONE*.74
				actor.rotation.y = patrol.rotation.y
				for leg in actor.limbs: leg.rotation.x = -1.4
				for knee in actor.knees: knee.rotation.x = 1.35
		else:
			game.player.global_position = station_exit+Vector3.UP*.86
	if not is_instance_valid(officer): officer = _uniform(self,900)
	var guard_base := station_exit if station_exit.is_finite() else at
	var officer_at := _ground(guard_base+Vector3(1.2,0,1.5))
	officer.global_position = officer_at if officer_at.is_finite() else guard_base+Vector3(1.2,0,0)
	_look_at_point(officer.global_position)

func _solid(parent: Node3D,p: Vector3,size: Vector3,color: Color,layer: int=1) -> void:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = p
	body.collision_layer = layer
	business._box(body,Vector3.ZERO,size,color)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

func _player_walk(target: Vector3,duration: float) -> void:
	_look_at_point(target)
	var motion := create_tween()
	motion.tween_property(game.player,"global_position",target+Vector3.UP*.86,duration)
	await motion.finished

func _station_escort() -> void:
	if sequence_busy: return
	sequence_busy = true
	party.marker.hide()
	var at := _point("night_station")
	if is_instance_valid(patrol) and station_exit.is_finite():
		var side: Vector3 = patrol.global_basis.x
		var sign_side := signf((station_exit-patrol.global_position).dot(side))
		var rear: Node3D = patrol_other_door if sign_side>0 else patrol_door
		_look_at_point(station_exit)
		_line("Agente: Bajen de la patrulla.")
		if is_instance_valid(rear):
			var opening := create_tween()
			opening.tween_property(rear,"rotation:y",-signf(rear.position.x)*1.05,.6)
			_cue("door")
			await opening.finished
		await _player_walk(station_exit,.9)
		game.player_shape.set_deferred("disabled",false)
		if is_instance_valid(actor):
			actor.scale = Vector3.ONE
			var other := _ground(station_exit+Vector3(.8,0,.6))
			actor.global_position = other if other.is_finite() else station_exit+Vector3(.8,0,0)
			for leg in actor.limbs: leg.rotation.x = 0.0
			for knee in actor.knees: knee.rotation.x = 0.0
			_pose_daniel_cuffs()
		if is_instance_valid(rear):
			var closing := create_tween()
			closing.tween_property(rear,"rotation:y",0.0,.4)
			_cue("door")
			await closing.finished
		_line("Agente: Por aquí. Síganme.")
		var route: PackedVector3Array = station_access.get("path",PackedVector3Array())
		for point in route:
			var origin: Vector3 = game.player.global_position-Vector3.UP*.86
			if not _lead_clear(origin,point): break
			var direction := (point-origin).normalized()
			var seconds := maxf(.35,origin.distance_to(point)/1.6)
			if is_instance_valid(officer):
				var ahead := _ground(point+direction*.9)
				if ahead.is_finite() and _lead_clear(officer.global_position,ahead): _walk_scene(officer,ahead,seconds)
			if is_instance_valid(actor):
				var behind := _ground(point-direction*.8+Vector3(direction.z,0,-direction.x)*.55)
				if behind.is_finite() and _lead_clear(actor.global_position,behind): _walk_scene(actor,behind,seconds)
			await _player_walk(point,seconds)
	else:
		var origin: Vector3 = game.player.global_position-Vector3.UP*.86
		var target := _ground(origin+Vector3(0,0,-2.2))
		_line("Agente: Por aquí. Síganme.")
		if target.is_finite() and _lead_clear(origin,target):
			if is_instance_valid(officer):
				var ahead := _ground(target+Vector3(0,0,-.8))
				if ahead.is_finite() and _lead_clear(officer.global_position,ahead): _walk_scene(officer,ahead,1.6)
			if is_instance_valid(actor):
				var behind := _ground(target+Vector3(.8,0,.8))
				if behind.is_finite() and _lead_clear(actor.global_position,behind): _walk_scene(actor,behind,1.6)
			await _player_walk(target,1.6)
	await _fade_to(1.0,.45)
	_clear_patrol()
	_enter_reception(false,false,true)
	await _fade_to(0.0,.55)
	sequence_busy = false
	_reception_sequence(false,true)

func _hinged_door(parent: Node3D,at: Vector3,paint: Color) -> Node3D:
	var hinge := Node3D.new()
	parent.add_child(hinge)
	hinge.position = at
	_solid(hinge,Vector3(.76,1.07,0),Vector3(1.52,2.14,.09),paint)
	business._box(hinge,Vector3(1.31,1.03,.075),Vector3(.17,.045,.06),Color("#a6aaa6"))
	business._box(hinge,Vector3(1.31,1.03,-.075),Vector3(.17,.045,.06),Color("#a6aaa6"))
	return hinge

func _swing_door(door_node: Node3D,angle: float) -> void:
	if not is_instance_valid(door_node): return
	_cue("keys")
	var swing := create_tween()
	swing.tween_property(door_node,"rotation:y",angle,.65)
	await swing.finished
	_cue("door")

func _build_reception() -> void:
	if is_instance_valid(reception_room): return
	var room := Node3D.new()
	add_child(room)
	reception_room = room
	room.position = CELL+Vector3(0,0,15)
	var wall := Color("#b9b9ac")
	_solid(room,Vector3(0,-.1,0),Vector3(8,.2,8),Color("#777b76"),2)
	_solid(room,Vector3(0,3.1,0),Vector3(8,.2,8),wall)
	for x in [-3.9,3.9]: _solid(room,Vector3(float(x),1.5,0),Vector3(.2,3,8),wall)
	for z in [-3.9,3.9]:
		for x in [-2.4,2.4]:
			_solid(room,Vector3(float(x),1.5,float(z)),Vector3(3.2,3,.2),wall)
		_solid(room,Vector3(0,2.65,float(z)),Vector3(1.6,.7,.2),wall)
	reception_door = _hinged_door(room,Vector3(-.76,0,-3.9),Color("#4b555c"))
	reception_front = _hinged_door(room,Vector3(-.76,0,3.9),Color("#59696b"))
	_solid(room,Vector3(0,-.1,4.8),Vector3(2.8,.2,2.0),Color("#777b76"),2)
	_solid(room,Vector3(0,3.1,4.8),Vector3(2.8,.2,2.0),wall)
	for x in [-1.4,1.4]: _solid(room,Vector3(float(x),1.5,4.8),Vector3(.2,3,2.0),wall)
	_solid(room,Vector3(0,1.5,5.8),Vector3(2.8,3,.2),wall)
	_solid(room,Vector3(1.6,.55,-1.5),Vector3(2.5,1.10,.8),Color("#6c6f65"))
	_solid(room,Vector3(-3.2,1.1,-2.8),Vector3(.75,2.2,.65),Color("#77796f"))
	for y in [.5,1.0,1.5,2.0]:
		business._box(room,Vector3(-3.2,float(y),-2.46),Vector3(.64,.025,.025),Color("#444b48"))
		business._box(room,Vector3(-3.2,float(y)+.15,-2.44),Vector3(.14,.035,.04),Color("#b2b4ab"))
	for x in [1.15,1.55,1.95]:
		business._box(room,Vector3(float(x),1.12,-1.45),Vector3(.24,.025,.32),Color("#d4cfb8"))
	business._box(room,Vector3(2.45,1.17,-1.55),Vector3(.27,.13,.20),Color("#343b39"))
	business._box(room,Vector3(2.45,1.26,-1.55),Vector3(.29,.06,.08),Color("#222a28"))
	business._box(room,Vector3(0,2.93,0),Vector3(1.7,.08,.19),Color("#dddccc"))
	var light := OmniLight3D.new()
	room.add_child(light)
	light.position = Vector3(0,2.7,0)
	light.omni_range = 10.0
	light.light_energy = 1.0
	var guard := _uniform(room,900)
	reception_guard = guard
	guard.remove_from_group("social_people")
	guard.remove_from_group("pedestrian_spacing")
	guard.position = Vector3(1.6,0,-2.2)
	guard.rotation.y = 0.0

func _enter_reception(processing: bool = false,keep_position: bool = false,entry: bool = false) -> void:
	_save_phase("processing" if processing else "reception")
	business.close()
	party.marker.hide()
	if is_instance_valid(cell) and cell!=reception_room: cell.queue_free()
	_build_reception()
	cell = reception_room
	if not keep_position:
		_place_indoor(reception_room.global_position+Vector3(0,.86,4.7 if entry else 2.5))
		_spawn(reception_room.global_position+Vector3(.6,0,5.1) if entry else reception_room.global_position+Vector3(-1.5,0,.7))
	_play_ambient("fan")
	business._notify("Por la mañana · Recupera tus pertenencias." if processing else "Recepción de la Cuarta Unidad.")

func _reception_sequence(processing: bool,entry: bool = false) -> void:
	if sequence_busy or not is_instance_valid(reception_room): return
	sequence_busy = true
	var room_at := reception_room.global_position
	if entry:
		_look_at_point(room_at+Vector3(0,1,3.9))
		await _swing_door(reception_front,-PI*.5)
		_walk_scene(actor,room_at+Vector3(.5,0,2.45),1.4)
		await _player_walk(room_at+Vector3(0,0,2.1),1.4)
		await _swing_door(reception_front,0.0)
	_walk_scene(actor,room_at+Vector3(-.6,0,.25),1.4)
	await _player_walk(room_at+Vector3(.9,0,.05),1.4)
	if is_instance_valid(reception_guard): _look_at_point(reception_guard.global_position)
	var lines := ["Agente: Ya comprobamos sus datos. Pueden retirarse.","Agente: Aquí tienen sus pertenencias. Procuren llevar sus documentos."] if processing else ["Agente: Nombres y apellidos, por favor.","Agente: Vamos a comprobar sus datos.","Agente: Sus pertenencias quedan aquí hasta mañana.","Agente: Acompáñenme al calabozo."]
	for line in lines:
		_line(line,2.65)
		await get_tree().create_timer(2.65).timeout
	if processing:
		_walk_scene(actor,room_at+Vector3(.6,0,2.6),1.5)
		await _player_walk(room_at+Vector3(0,0,2.6),1.5)
		await _swing_door(reception_front,-PI*.5)
		_walk_scene(actor,room_at+Vector3(.5,0,4.7),1.2)
		await _player_walk(room_at+Vector3(0,0,4.7),1.2)
		_finish_processing()
	else:
		sequence_busy = false
		_enter_cell(true)

func _enter_cell(escorted: bool = false) -> void:
	_save_phase("cell")
	business.close()
	party.marker.hide()
	if is_instance_valid(cuffs): cuffs.queue_free()
	cuffs = null
	_clear_daniel_cuffs()
	if is_instance_valid(cell) and cell!=reception_room: cell.queue_free()
	_build_reception()
	cell = Node3D.new()
	add_child(cell)
	cell.position = CELL
	var wall := Color("#92928a")
	# The jail is an isolated interior. Enclose the corridor beyond the bars
	# so the city below and the sky cannot be seen from inside the cell.
	_solid(cell,Vector3(0,-.1,1.15),Vector3(8,.2,8.3),Color("#777b76"),2)
	_solid(cell,Vector3(0,3.1,1.15),Vector3(8,.2,8.3),wall)
	for x in [-3.9,3.9]:
		_solid(cell,Vector3(float(x),1.5,1.15),Vector3(.2,3,8.3),wall)
	for x in [-2.4,2.4]:
		_solid(cell,Vector3(float(x),1.5,5.2),Vector3(3.2,3,.2),Color("#84877f"))
	_solid(cell,Vector3(0,2.65,5.2),Vector3(1.6,.7,.2),wall)
	corridor_door = _hinged_door(cell,Vector3(-.76,0,5.2),Color("#4b555c"))
	_solid(cell,Vector3(0,-.1,8.15),Vector3(2.7,.2,6.1),Color("#777b76"),2)
	_solid(cell,Vector3(0,3.1,8.15),Vector3(2.7,.2,6.1),wall)
	for x in [-1.35,1.35]: _solid(cell,Vector3(float(x),1.5,8.15),Vector3(.2,3,6.1),wall)
	var hall_light := OmniLight3D.new()
	cell.add_child(hall_light)
	hall_light.position = Vector3(0,2.7,8.15)
	hall_light.omni_range = 6.5
	hall_light.light_energy = .85
	business._box(cell,Vector3(0,2.94,8.15),Vector3(.19,.08,1.35),Color("#dddccc"))
	_solid(cell,Vector3(0,1.5,-2.9),Vector3(8,3,.2),wall)
	for i in range(26):
		var x := -3.8+float(i)*.30
		if x>-.85 and x<.85: continue
		_solid(cell,Vector3(x,1.5,2.85),Vector3(.055,3,.055),Color("#4b5151"))
	for y in [.20,1.2,2.75]:
		for x in [-2.4,2.4]:
			_solid(cell,Vector3(float(x),float(y),2.85),Vector3(3.1,.06,.06),Color("#4b5151"))
	for x in [-2.4,2.4]:
		var barrier := StaticBody3D.new()
		cell.add_child(barrier)
		barrier.position = Vector3(float(x),1.5,2.85)
		var block := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(3.1,3,.10)
		block.shape = shape
		barrier.add_child(block)
	var gate := Node3D.new()
	cell_gate = gate
	cell.add_child(gate)
	gate.position = Vector3(-.85,0,2.85)
	for i in range(7):
		_solid(gate,Vector3(float(i)*.275,1.5,0),Vector3(.055,3,.055),Color("#4b5151"))
	for y in [.2,1.2,2.75]:
		_solid(gate,Vector3(.825,float(y),0),Vector3(1.7,.06,.06),Color("#4b5151"))
	var gate_block := StaticBody3D.new()
	gate.add_child(gate_block)
	gate_block.position = Vector3(.825,1.5,0)
	var gate_col := CollisionShape3D.new()
	var gate_shape := BoxShape3D.new()
	gate_shape.size = Vector3(1.7,3,.10)
	gate_col.shape = gate_shape
	gate_block.add_child(gate_col)
	_solid(cell,Vector3(-1.7,.37,-1.5),Vector3(2.6,.22,.75),Color("#666762"))
	_solid(cell,Vector3(1.8,.37,-1.5),Vector3(2.6,.22,.75),Color("#666762"))
	for x in [-1.7,1.8]:
		for dx in [-1.05,1.05]: _solid(cell,Vector3(float(x)+float(dx),.13,-1.5),Vector3(.12,.26,.65),Color("#555b59"))
		business._box(cell,Vector3(float(x),.52,-1.5),Vector3(2.45,.08,.69),Color("#85877c"))
		business._box(cell,Vector3(float(x)-.91,.59,-1.5),Vector3(.40,.09,.57),Color("#aaa99c"))
	_build_cell_bath()
	var light := OmniLight3D.new()
	cell.add_child(light)
	light.position = Vector3(0,2.75,0)
	light.omni_range = 10.0
	light.light_energy = 1.0
	if not escorted:
		_place_indoor(CELL+CELL_SPAWN)
		_spawn(CELL+Vector3(1.8,0,-.85))
	elif not is_instance_valid(actor): _spawn(reception_room.global_position+Vector3(-.6,0,.25))
	kiko_cell = Person.new()
	cell.add_child(kiko_cell)
	kiko_cell.setup(942)
	kiko_cell.remove_from_group("social_people")
	kiko_cell.remove_from_group("pedestrian_spacing")
	_solid(cell,Vector3(-3.25,.34,1.55),Vector3(.7,.2,1.7),Color("#666762"))
	_solid(cell,Vector3(-3.25,.12,1.55),Vector3(.4,.24,1.4),Color("#555b59"))
	kiko_cell.position = KIKO_SPOT+Vector3(-.3,-.35,0)
	kiko_cell.rotation.y = PI*.5
	kiko_seated = true
	for leg in kiko_cell.limbs: leg.rotation.x = -1.45
	for knee in kiko_cell.knees: knee.rotation.x = 1.35
	var guard := _uniform(cell,900)
	guard.remove_from_group("social_people")
	guard.remove_from_group("pedestrian_spacing")
	guard.position = Vector3(-1.55,0,4.1)
	cell_guard = guard
	if escorted:
		cell_admission = true
		var room_at := reception_room.global_position
		_look_at_point(reception_door.global_position)
		_walk_scene(reception_guard,room_at+Vector3(0,0,-3.0),1.4)
		_walk_scene(actor,room_at+Vector3(-.65,0,-.3),.6)
		await _player_walk(room_at+Vector3(-.45,0,-.4),.8)
		_walk_scene(actor,room_at+Vector3(.45,0,-2.8),1.5)
		await _player_walk(room_at+Vector3(0,0,-2.5),1.5)
		await _swing_door(reception_door,-PI*.5)
		_walk_scene(reception_guard,CELL+Vector3(-.55,0,6.1),3.8)
		_walk_scene(actor,CELL+Vector3(.5,0,6.4),3.8)
		await _player_walk(CELL+Vector3(0,0,6.5),3.8)
		await _swing_door(corridor_door,PI*.5)
		_walk_scene(actor,CELL+Vector3(.55,0,4.55),1.2)
		await _player_walk(CELL+Vector3(0,0,4.25),1.2)
		_line("Agente: Pasen al calabozo.")
		_look_at_point(CELL+Vector3(0,1,1))
		for arm in guard.arms: arm.rotation.x = -.9
		_cue("keys")
		var opening := create_tween()
		opening.tween_property(gate,"rotation:y",-PI*.5,.75)
		await opening.finished
		for arm in guard.arms: arm.rotation.x = 0.0
		var entry := create_tween().set_parallel(true)
		entry.tween_property(game.player,"global_position",CELL+CELL_SPAWN,1.6)
		_walk_scene(actor,CELL+Vector3(.4,0,1.0),1.6)
		await entry.finished
		_walk_scene(actor,CELL+Vector3(1.8,0,-.85),1.1)
		var closing := create_tween()
		closing.tween_property(gate,"rotation:y",0.0,.8)
		_cue("door")
		await closing.finished
		await get_tree().create_timer(.35).timeout
		cell_admission = false
	_line("Daniel: Asere, esto sí que no estaba en los planes.")

func _place_indoor(at: Vector3) -> void:
	game.player.global_position = at
	game.player.velocity = Vector3.ZERO
	game.player_shape.set_deferred("disabled",false)
	game.first_person = true
	game.yaw = 0.0
	game.pitch = -.08
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game._apply_camera_mode()
	game._update_visual_lighting(true)
	# The station waypoint is only meaningful outdoors.
	game.garage.waypoint_active = false
	game.garage.state.gps = {}
	game.taxis.set_garage_destination(Vector3.ZERO,"")
	party._save()

func _build_cell_bath() -> void:
	var ceramic := Color("#c4c5b8")
	# Basic institutional fixtures, original procedural geometry.
	_solid(cell,Vector3(3.45,.24,.15),Vector3(.52,.48,.54),ceramic)
	business._box(cell,Vector3(3.45,.49,.15),Vector3(.64,.10,.64),ceramic)
	business._box(cell,Vector3(3.40,.55,.15),Vector3(.34,.025,.36),Color("#686f69"))
	business._box(cell,Vector3(3.66,.77,.15),Vector3(.20,.46,.52),ceramic)
	_solid(cell,Vector3(3.47,.76,1.65),Vector3(.60,.16,.57),ceramic)
	business._box(cell,Vector3(3.46,.85,1.65),Vector3(.34,.025,.36),Color("#78837e"))
	business._box(cell,Vector3(3.66,.96,1.65),Vector3(.14,.13,.055),Color("#929a98"))

func _cell_bath(wash: bool) -> void:
	if phase()!="cell": return
	var bathroom: Dictionary = game.garage.state.get("bathroom",{})
	if wash:
		bathroom.hands_dirty = false
		business._notify("Te lavaste las manos.")
	else:
		bathroom.need = 0.0
		bathroom.rate = randf_range(.28,.45)
		bathroom.hands_dirty = true
		# Institutional toilet flushes as part of the interaction.
		bathroom.flush = false
		game.garage.bath_warned = false
		business._notify("Usaste el baño. Puedes lavarte las manos.")
	game.garage.state.bathroom = bathroom
	game.garage._save()
	party._save()

func _finish_processing() -> void:
	if phase()!="processing": return
	_save_phase("release")
	business.close()
	sequence_busy = true
	await _fade_to(1.0,.45)
	_release_scene()
	await _fade_to(0.0,.65)
	sequence_busy = false

func _sleep() -> void:
	if phase()!="cell" or not kiko.met(): return
	var life = business.life
	var duration: float = fposmod(7.0*60.0-float(life.state.minutes),1440.0)
	# Never keep the player an extra day just because it is nearly 7 AM.
	if float(life.state.minutes)>=420.0 and float(life.state.minutes)<720.0: duration = 0.0
	game.garage._advance_home_sleep(duration)
	life.advance_sleep_economy(duration)
	life.advance_game_minutes(duration)
	life.state.fatigue = maxf(0.0,float(life.state.fatigue)-minf(55.0,duration*.12))
	life.state.party_alcohol = maxf(0.0,float(life.state.get("party_alcohol",0.0))-duration*.45)
	life._update_hud()
	sequence_busy = true
	business.close()
	_save_phase("processing")
	var eyes := create_tween()
	eyes.tween_property(game.pivot,"rotation:x",1.0,.6)
	await eyes.finished
	await _fade_to(1.0,.85)
	var morning := Label.new()
	sequence_layer.add_child(morning)
	morning.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	morning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	morning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	morning.text = "AL DÍA SIGUIENTE\n7:00 AM"
	morning.add_theme_font_size_override("font_size",30)
	morning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	await get_tree().create_timer(1.4).timeout
	morning.queue_free()
	game.player.global_position = CELL+CELL_SPAWN
	_look_at_point(CELL+Vector3(0,1,4.5))
	await _fade_to(0.0,.7)
	_line("Agente: Levántense, pueden salir.")
	if is_instance_valid(cell_guard):
		for arm in cell_guard.arms: arm.rotation.x = -.9
	await _swing_door(cell_gate,-PI*.5)
	if is_instance_valid(cell_guard):
		for arm in cell_guard.arms: arm.rotation.x = 0.0
	_line("Kiko: No se olviden de llamarme, asere.")
	if is_instance_valid(actor): _walk_scene(actor,CELL+Vector3(.55,0,4.2),2.0)
	await _player_walk(CELL+Vector3(0,0,4.2),2.0)
	await _swing_door(corridor_door,PI*.5)
	if is_instance_valid(actor): _walk_scene(actor,CELL+Vector3(.5,0,10.0),3.6)
	await _player_walk(CELL+Vector3(0,0,10.0),3.6)
	await _swing_door(reception_door,-PI*.5)
	if is_instance_valid(reception_guard): reception_guard.global_position = reception_room.global_position+Vector3(1.6,0,-2.2)
	if is_instance_valid(actor): _walk_scene(actor,reception_room.global_position+Vector3(-.6,0,.7),2.8)
	await _player_walk(reception_room.global_position+Vector3(0,0,.5),2.8)
	_enter_reception(true,true)
	sequence_busy = false

func _release_scene() -> void:
	if is_instance_valid(cell) and cell!=reception_room: cell.queue_free()
	if is_instance_valid(reception_room): reception_room.queue_free()
	reception_room = null
	cell = null
	_stop_ambient()
	var at := _point("night_station")
	game.player.global_position = at+Vector3.UP*.86
	game.player.velocity = Vector3.ZERO
	_actor_near(at)
	_prepare_return_taxi(at)
	_mark(at,"Salida · Cuarta Unidad")
	game._update_visual_lighting(true)
	business._notify("Los agentes los dejan salir.")

func _farewell() -> void:
	if sequence_busy or phase()!="release": return
	if not _prepare_return_taxi(_point("night_station")):
		business._notify("Daniel está esperando que se libere una parada para el taxi.")
		return
	sequence_busy = true
	if is_instance_valid(actor):
		_look_at_point(actor.global_position)
		_face_person(actor,game.player.global_position,.5)
	_line("Daniel: Mira, mano, vete en este taxi, que te va a llevar a tu casa. Yo me encargo de eso.",4.6)
	await get_tree().create_timer(4.4).timeout
	if is_instance_valid(actor):
		var goal := _ground(return_taxi_exit+Vector3(.7,0,.65))
		if goal.is_finite() and _lead_clear(actor.global_position,goal):
			var seconds := clampf(actor.global_position.distance_to(goal)/1.7,.6,5.0)
			_look_at_point(goal)
			await _walk_scene(actor,goal,seconds)
	var door_node := _taxi_rear()
	if is_instance_valid(door_node):
		if is_instance_valid(actor):
			_face_person(actor,door_node.global_position,.5)
			for arm in actor.arms: arm.rotation.x = -.7
		await _swing_door(door_node,-signf(door_node.position.x)*1.05)
		if is_instance_valid(actor):
			for arm in actor.arms: arm.rotation.x = 0.0
	_go_home()
	sequence_busy = false

func _go_home() -> void:
	if phase()!="release": return
	_save_phase("taxi")
	business.close()
	_mark(return_taxi_exit,"Taxi a casa")
	goodbye_clock = 0.0
	goodbye_target = Vector3.INF
	business._notify("Sube al taxi. Daniel se encargó del viaje.")

func _taxi_rear() -> Node3D:
	if not is_instance_valid(return_taxi): return null
	var side: Vector3 = return_taxi.global_basis.x
	return return_other_door if (return_taxi_exit-return_taxi.global_position).dot(side)>0.0 else return_door

func _taxi_shell() -> void:
	return_door = null
	return_other_door = null
	if is_instance_valid(game.arrival_story):
		for child in return_taxi.get_children():
			if child is MeshInstance3D or child is Label3D: child.hide()
		var visual := Node3D.new()
		return_taxi.add_child(visual)
		var story = game.arrival_story
		var old_lid: Node3D = story.lid
		var old_door: Node3D = story.door
		var old_other: Node3D = story.opposite_door
		story._car_shell(visual,Color("#d3a843"),true,false)
		return_door = story.door
		return_other_door = story.opposite_door
		story.lid = old_lid
		story.door = old_door
		story.opposite_door = old_other
		business._box(return_taxi,Vector3(0,1.81,-.25),Vector3(.54,.18,.28),Color("#e8cd79"))
		for side in [-1.0,1.0]:
			var plaque: Label3D = business._label(return_taxi,"TAXI",Vector3(0,1.81,-.25+float(side)*.15),Color("#282827"))
			plaque.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			plaque.rotation.y = 0.0 if float(side)>0.0 else PI
		var driver := Person.new()
		return_taxi.add_child(driver)
		driver.setup(414)
		driver.remove_from_group("social_people")
		driver.remove_from_group("pedestrian_spacing")
		driver.position = Vector3(.39,.17,.19)
		driver.scale = Vector3.ONE*.74
		for leg in driver.limbs: leg.rotation.x = -1.45
		for knee in driver.knees: knee.rotation.x = 1.35
		for arm in driver.arms: arm.rotation.x = -1.15

func _park_return_taxi(at: Vector3, radius: float) -> bool:
	for option in game.incidents._berths(at,radius):
		if not game.incidents._clear_pose(return_taxi,option): continue
		var p: Vector3 = option.p
		var d: Vector3 = option.d
		var side: Vector3 = option.right
		var exit := _ground(p+side*2.4)
		if not exit.is_finite() or exit.distance_to(p)<1.45 or exit.distance_to(p)>5.0: continue
		return_taxi.global_position = p+Vector3.UP*.065
		return_taxi.rotation.y = atan2(d.x,d.z)
		return_taxi_exit = exit
		return true
	return false

func _prepare_return_taxi(at: Vector3) -> bool:
	if is_instance_valid(return_taxi): return true
	if not at.is_finite(): return false
	return_taxi = game.taxis._make_taxi(0)
	return_taxi.name = "TaxiRegresoDaniel"
	return_taxi.add_to_group("traffic_parked")
	if _park_return_taxi(at,28.0):
		_taxi_shell()
		return true
	return_taxi.queue_free()
	return_taxi = null
	return false

func _return_taxi_trip() -> void:
	if return_taxi_busy or not is_instance_valid(return_taxi): return
	return_taxi_busy = true
	business.close()
	game.player.velocity = Vector3.ZERO
	game.first_person = true
	game._apply_camera_mode()
	var origin: Vector3 = game.player.global_position-Vector3.UP*.86
	if _lead_clear(origin,return_taxi_exit) and origin.distance_to(return_taxi_exit)>.2:
		await _player_walk(return_taxi_exit,clampf(origin.distance_to(return_taxi_exit)/1.5,.35,2.0))
	var door_node := _taxi_rear()
	if is_instance_valid(door_node):
		_look_at_point(door_node.global_position)
		await _swing_door(door_node,-signf(door_node.position.x)*1.05)
		game.player_shape.set_deferred("disabled",true)
		var seat: Vector3 = return_taxi.to_global(Vector3(signf(door_node.position.x)*.34,.75,-.72))
		var board := create_tween()
		board.tween_property(game.player,"global_position",seat,.8)
		await board.finished
		await _swing_door(door_node,0.0)
	_play_ambient("engine")
	await _fade_to(1.0,.6)
	await get_tree().create_timer(1.5).timeout
	var home: Vector3 = world.garage_home_site.get("door",world.home_spawn)
	var old_pos: Vector3 = return_taxi.global_position
	var old_angle: float = return_taxi.rotation.y
	var old_exit := return_taxi_exit
	return_taxi.global_position = Vector3(0,-100,0)
	if not _park_return_taxi(home,28.0) and not _park_return_taxi(home,45.0):
		return_taxi.global_position = old_pos
		return_taxi.rotation.y = old_angle
		return_taxi_exit = old_exit
		game.player.global_position = old_exit+Vector3.UP*.86
		game.player_shape.set_deferred("disabled",false)
		_stop_ambient()
		await _fade_to(0.0,.55)
		return_taxi_busy = false
		business._notify("No hay una parada libre junto a casa. Intenta subir otra vez.")
		return
	var exit := return_taxi_exit
	door_node = _taxi_rear()
	if is_instance_valid(door_node):
		game.player.global_position = return_taxi.to_global(Vector3(signf(door_node.position.x)*.34,.75,-.72))
	else:
		var side := (exit-return_taxi.global_position)
		side.y = 0.0
		game.player.global_position = exit-side.normalized()*.45+Vector3.UP*.86
	game.player.velocity = Vector3.ZERO
	_look_at_point(exit)
	await _fade_to(0.0,.65)
	if is_instance_valid(door_node): await _swing_door(door_node,-signf(door_node.position.x)*1.05)
	await _player_walk(exit,.9)
	game.player_shape.set_deferred("disabled",false)
	if is_instance_valid(door_node): await _swing_door(door_node,0.0)
	_stop_ambient()
	_look_at_point(home)
	return_taxi_busy = false
	state.night_taxi_taken = true
	state.night_taxi_arrived = true
	_remember("night_taxi_dropoff",exit)
	var parked: CharacterBody3D = return_taxi
	return_taxi = null
	_complete()
	await get_tree().create_timer(1.2).timeout
	if not is_instance_valid(parked): return
	var target := parked.global_position+parked.global_basis.z*42.0
	var departure: Dictionary = game.incidents._car_trip(parked,target,18.0)
	if not departure.is_empty():
		parked.remove_from_group("traffic_parked")
		parked.add_to_group("autonomous_traffic")
		departure_trip = departure.trip
		departure_clock = 0.0

func _complete() -> void:
	if phase()!="taxi" or int(state.stage)!=2: return
	state.stage = 3
	state.night_phase = "done"
	state.completed_at = float(business.life.state.day)*1440.0+float(business.life.state.minutes)
	if not bool(state.get("night_reward_claimed",false)):
		business.ledger.change_reputation("Daniel",10)
		state.night_reward_claimed = true
	business.ledger.add_message("Daniel","Descansa, mano. Nos vemos pronto.")
	kiko.after_release()
	party.marker.hide()
	if is_instance_valid(actor): actor.queue_free()
	party._save()
	business.show_mission_reward("MISIÓN CUMPLIDA","Una noche que no olvidarás · Amistad recuperada")

func _prepare_replay() -> bool:
	var station := _point("night_station")
	if not station.is_finite(): station = _station()
	if not station.is_finite(): return false
	var save: String = business.ledger.save_path
	if FileAccess.file_exists(save):
		var backup := save+".before_daniel_replay_"+str(Time.get_ticks_usec())
		if DirAccess.copy_absolute(save,backup)!=OK:
			push_error("MyCity: no se pudo respaldar la partida para repetir Daniel.")
			replay_pending = false
			return false
		print("MyCity: respaldo antes de repetir Daniel: ",backup)
	if int(state.stage)>=3: state.night_reward_claimed = true
	state.erase("completed_at")
	state.erase("night_taxi_taken")
	state.erase("night_taxi_arrived")
	state.erase("night_taxi_dropoff")
	kiko.state.met = false
	kiko.state.released = false
	state.stage = 2
	_remember("night_station",station)
	if replay_full:
		var stop := _point("night_stop")
		if not stop.is_finite(): stop = party._house()
		if stop.is_finite():
			_remember("night_stop",stop)
			_save_phase("police")
		else: _save_phase("station")
	else: _save_phase("station")
	replay_pending = false
	return true

func tick(delta: float) -> void:
	if replay_pending:
		if not _prepare_replay(): return
	if not active(): return
	if not restored:
		# Migrate old cafe checkpoints to the new across-the-street shop.
		if phase() in ["cafe","shop","return"] and not _resolve_corner_shop():
			retry += delta
			if retry>=3.0:
				retry = 0.0
				business._notify("Buscando el punto de venta frente a Daniel.")
			return
		restored = true
		match phase():
			"cafe":
				game.player.global_position = party._house()+Vector3.UP*.86
				game.player.velocity = Vector3.ZERO
				lead_retry = 0.0
				_mark(_point("night_cafe_entry"),String(state.night_cafe_name))
			"shop": _enter_corner_shop()
			"return":
				game.player.global_position = _point("night_cafe_entry")+Vector3.UP*.86
				game.player.velocity = Vector3.ZERO
				lead_retry = 0.0
				_make_bottle()
				_mark(party._house(),"Casa de Daniel")
			"police","patrol":
				var stop := _point("night_stop")
				if stop.is_finite(): game.player.global_position = stop+Vector3.UP*.86
				_police_scene()
				if phase()=="patrol": _begin_escort()
			"station": _arrive_station()
			"reception": _enter_reception()
			"cell": _enter_cell()
			"processing": _enter_reception(true)
			"release": _release_scene()
			"taxi":
				var resume_at := _point("night_taxi_dropoff") if bool(state.get("night_taxi_arrived",false)) else _point("night_station")
				if resume_at.is_finite(): game.player.global_position = resume_at+Vector3.UP*.86
				game.player.velocity = Vector3.ZERO
				if bool(state.get("night_taxi_arrived",false)):
					_complete()
					return
				if _prepare_return_taxi(_point("night_station")): _mark(return_taxi_exit,"Taxi a casa")
	elapsed += delta
	if return_taxi_busy or cell_admission or sequence_busy: return
	if escort_active:
		_escort_tick(delta)
		return
	if ride_locked:
		ride_elapsed += delta
		game.player.global_position = patrol.global_position+Vector3.UP*.8
		_flash_patrol()
		if is_instance_valid(actor): _pose_daniel_cuffs()
		if not ride_finished: ride_finished = game.incidents._drive_trip(patrol_trip,delta)
		var lines := ["Daniel: Coño, asere, mira en lo que nos metimos.","Tú: Tranquilo, mano, nosotros no hemos hecho nada.","Daniel: Tú no sabes cómo funcionan las cosas aquí."]
		if ride_elapsed>=4.5 and ride_elapsed<14.5:
			var index := mini(2,floori((ride_elapsed-4.5)/3.33))
			if index!=ride_line:
				ride_line = index
				_line(lines[index],3.2)
		if ride_elapsed>=14.5 and not sequence_busy:
			sequence_busy = true
			_finish_patrol_scene()
		return
	# Recover old saves and physics glitches without skipping the mission.
	if phase() in ["cell","reception","processing"] and is_instance_valid(cell):
		var local: Vector3 = game.player.global_position-cell.global_position
		var limit_z := 2.70 if phase()=="cell" else 3.65
		if absf(local.x)>3.75 or local.y<.35 or local.y>3.0 or local.z>limit_z or local.z<(-2.75 if phase()=="cell" else -3.65):
			_place_indoor(cell.global_position+(CELL_SPAWN if phase()=="cell" else Vector3(0,.86,2.5)))
	if business.modal_open(): return
	match phase():
		"cafe": _lead(delta,_point("night_cafe_entry"))
		"shop":
			if is_instance_valid(shop_seller): shop_seller.animate(delta,false)
			if is_instance_valid(actor): actor.animate(delta,false)
		"return":
			_lead(delta,party._house())
			retry = maxf(0.0,retry-delta)
			if retry<=0.0 and not game.taxi_riding and not game.driving and not game.bus_riding and _near(party._house(),10.0):
				retry = 2.0
				_stop()
		"station":
			_station_escort()
		"reception":
			if elapsed>=.6: _reception_sequence(false)
		"processing":
			if elapsed>=.6: _reception_sequence(true)
		"police":
			_flash_patrol()
			if is_instance_valid(officer): officer.animate(delta,false)
			if elapsed>=1.5 and not arrest_prompted:
				arrest_prompted = true
				sequence_busy = true
				_police_dialogue()
		"patrol":
			_flash_patrol()
			if is_instance_valid(officer): officer.animate(delta,false)
		"cell":
			if is_instance_valid(kiko_cell) and not kiko_seated: kiko_cell.animate(delta,false)
			if is_instance_valid(actor): actor.animate(delta,false)
		"release":
			if elapsed>=1.3 and retry<=0.0:
				retry = 3.0
				_farewell()
			retry = maxf(0.0,retry-delta)
		"taxi":
			if not is_instance_valid(return_taxi) and not bool(state.get("night_taxi_arrived",false)) and retry<=0.0:
				retry = 3.0
				if _prepare_return_taxi(_point("night_station")): _mark(return_taxi_exit,"Taxi a casa")
			retry = maxf(0.0,retry-delta)
			if is_instance_valid(actor): actor.animate(delta,false)
			if game.taxi_riding:
				if not bool(state.get("night_taxi_taken",false)):
					state.night_taxi_taken = true
					party._save()
			elif bool(state.get("night_taxi_arrived",false)):
				var home: Vector3 = world.garage_home_site.get("door",world.home_spawn)
				if _near(home,6.0) or game.garage.inside: _complete()

func on_taxi_arrival(at: Vector3) -> void:
	if not active() or phase()!="taxi": return
	var home: Vector3 = world.garage_home_site.get("door",world.home_spawn)
	if at.distance_to(home)>45.0: return
	state.night_taxi_arrived = true
	_remember("night_taxi_dropoff",at-Vector3.UP*.86)
	party._save()
	business._notify("Llegaste al barrio. Entra en casa para terminar la misión.")

func _lead_avoids_blocked(p: Vector3) -> bool:
	return lead_blocked_retry<=0.0 or not lead_blocked_at.is_finite() or p.distance_to(lead_blocked_at)>.9

# Dedicated short crossing for this mission: connect the two sidewalks
# with a clear segment instead of requiring a city-wide graph route.
func _plan_short_crossing(start: Vector3,goals: Array[Vector3],player_at: Vector3) -> PackedVector3Array:
	var center := _point("night_cross_center")
	var axis := _point("night_cross_axis")
	if not center.is_finite() or not axis.is_finite() or goals.is_empty(): return PackedVector3Array()
	axis.y = 0.0
	axis = axis.normalized()
	if phase()=="return": axis = -axis
	var tangent := Vector3(-axis.z,0,axis.x)
	var best := PackedVector3Array()
	var best_length := INF
	for offset in [0.0,2.0,-2.0,4.0,-4.0,6.0,-6.0,8.0,-8.0]:
		var line := center+tangent*float(offset)
		var near_points: Array[Vector3] = []
		var far_points: Array[Vector3] = []
		for depth in [2.5,3.5,4.5,5.5,6.5,8.0,10.0,12.0]:
			var near := _lead_ground(line-axis*float(depth))
			var far := _lead_ground(line+axis*float(depth))
			if near.is_finite() and _lead_avoids_blocked(near): near_points.append(near)
			if far.is_finite() and _lead_avoids_blocked(far): far_points.append(far)
		for near in near_points:
			if not _lead_clear(start,near) or not _lead_avoids_player(start,near,player_at): continue
			for far in far_points:
				if not _lead_clear(near,far): continue
				for goal in goals:
					if not _lead_clear(far,goal): continue
					var length := start.distance_to(near)+near.distance_to(far)+far.distance_to(goal)
					if length<best_length:
						best_length = length
						best = PackedVector3Array([near,far,goal])
		if not best.is_empty() and absf(float(offset))>=4.0: break
	return best
