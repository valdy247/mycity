extends Node3D
const World = preload("res://cuba_world.gd")
const Person = preload("res://street_person.gd")
const Residents = preload("res://resident_simulation.gd")
const UrbanBuses = preload("res://urban_buses.gd")
const CityHuman = preload("res://city_human_visual.gd")
const MAX_WALKERS := 30
# Keep routes and explicit mission actors; replace generic street crowds later.
var ambient_population_enabled := false
const WALKER_UPDATE_INTERVAL := .065
const SIMULATE_AMBIENT_RESIDENTS := false
const CELL := 4.0
# A shared route priority: covered portal > sidewalk > curbside roadway.
const PORTAL_COST := .62
const SIDEWALK_COST := 1.0
const ROAD_COST := 18.0
var world: World
var buses: UrbanBuses
var graph := AStar3D.new()
var cells: Dictionary = {}
var destinations: Array = []
# Destination order is gameplay-significant: keep it before shuffle/priorities.
# The immutable outdoor graph allows local lookups without scanning the city.
const DESTINATION_CELL := 16.0
var destination_cells: Dictionary = {}
var indexed_destination_count := -1
var indexed_destination_graph: AStar3D
var indexed_destination_points := -1
var walkers: Array = []
var next_id := 1
var initialized := false
var building_graph := false
const BUILD_BUDGET_USEC := 1200
var build_phase := ""
var build_started_usec := 0
var build_phase_started_usec := 0
var build_work_started_usec := 0
var build_phase_work_usec := 0
var build_phase_max_block_usec := 0
var build_phase_yields := 0
var build_phase_stats: Dictionary = {}
var build_wait := .20
var elapsed := 0.0
var population_clock := 0.0
var outdoor_population_anchor := Vector3.INF
var serial := 200
var shape := CapsuleShape3D.new()
var profiles: Dictionary = {}
var resident_clock := 480.0
var resident_sim_clock := 0.0
var home_destinations: Array = []
var commerce_destinations: Array = []
var life
const MAX_PROFILES := 180

const LOCAL_WALKER_LIMIT := 6
var local_walkers: Array = []
var local_clock := 0.0
var local_serial := 40000
var local_report_clock := 0.0

func setup(city: World,bus_service: UrbanBuses,city_life = null) -> void:
	life = city_life
	if life!=null: resident_clock = Residents.now(life.state)
	world = city
	world.pedestrian_router = self
	buses = bus_service
	shape.radius = .27
	shape.height = 1.52

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/CELL),floori(p.z/CELL))

func _near_ids(p: Vector3,radius: float) -> Array:
	var result: Array = []
	var low := _cell(p-Vector3(radius,0,radius))
	var high := _cell(p+Vector3(radius,0,radius))
	for x in range(low.x,high.x+1):
		for z in range(low.y,high.y+1):
			for id in cells.get(Vector2i(x,z),[]):
				if graph.get_point_position(int(id)).distance_to(p)<=radius:
					result.append(id)
	return result

func _invalidate_destination_index() -> void:
	destination_cells.clear()
	indexed_destination_count = -1
	indexed_destination_graph = null
	indexed_destination_points = -1

func _index_destinations() -> void:
	destination_cells.clear()
	for i in range(destinations.size()):
		var p := graph.get_point_position(int(destinations[i].id))
		var cell := Vector2i(floori(p.x/DESTINATION_CELL),floori(p.z/DESTINATION_CELL))
		if not destination_cells.has(cell): destination_cells[cell] = []
		destination_cells[cell].append(i)
	indexed_destination_count = destinations.size()
	indexed_destination_graph = graph
	indexed_destination_points = graph.get_point_count()

func _destinations_near(p: Vector3,radius: float) -> Array:
	# Appended/removed destinations and a replaced/rebuilt graph are detected
	# automatically. In-place edits to existing graph points use invalidation.
	if indexed_destination_count!=destinations.size() or indexed_destination_graph!=graph or indexed_destination_points!=graph.get_point_count():
		_index_destinations()
	var low := Vector2i(floori((p.x-radius)/DESTINATION_CELL),floori((p.z-radius)/DESTINATION_CELL))
	var high := Vector2i(floori((p.x+radius)/DESTINATION_CELL),floori((p.z+radius)/DESTINATION_CELL))
	var indices: Array = []
	for x in range(low.x,high.x+1):
		for z in range(low.y,high.y+1):
			indices.append_array(destination_cells.get(Vector2i(x,z),[]))
	indices.sort()
	var result: Array = []
	for i in indices: result.append(destinations[int(i)])
	# Broad phase only: callers retain the exact original distance checks.
	return result

func _ground(p: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,.58,p.z),Vector3(p.x,-.3,p.z),1|2)
	var hit := space.intersect_ray(ray)
	if hit.is_empty(): return {}
	var base: Vector3 = hit.position
	if base.y>.26: return {}
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY,base+Vector3.UP*.83)
	query.collision_mask = 1|4|8|16
	if not space.intersect_shape(query,1).is_empty(): return {}
	return {"p":base+Vector3.UP*.015}

func _clear(a: Vector3,b: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var d := (b-a).normalized()
	var side := Vector3(-d.z,0,d.x)*.22
	# Check low obstructions, body and head, not just the centre of the torso.
	for height in [.25,.75,1.35]:
		for shift in [Vector3.ZERO,side,-side]:
			var lift := Vector3.UP*float(height)
			var ray := PhysicsRayQueryParameters3D.create(a+lift+shift,b+lift+shift,1|4|8|16)
			if not space.intersect_ray(ray).is_empty(): return false
	return true

func _add(p: Vector3,cost: float,merge_radius: float = .45) -> int:
	var ground := _ground(p)
	if ground.is_empty(): return -1
	var at: Vector3 = ground.p
	for id in _near_ids(at,merge_radius):
		graph.set_point_weight_scale(int(id),minf(cost,graph.get_point_weight_scale(int(id))))
		return int(id)
	var id := next_id
	next_id += 1
	graph.add_point(id,at,cost)
	var key := _cell(at)
	if not cells.has(key): cells[key] = []
	cells[key].append(id)
	return id

func _run(a: Vector3,b: Vector3,cost: float) -> void:
	var count := maxi(1,ceili(a.distance_to(b)/2.1))
	for i in range(count+1):
		_add(a.lerp(b,float(i)/float(count)),cost)

func _yield_build_slice() -> void:
	_record_build_work()
	build_phase_yields += 1
	await get_tree().physics_frame
	while world.get_parent().ambient_city_suspended():
		await get_tree().physics_frame
	build_work_started_usec = Time.get_ticks_usec()

# Wall time includes yielded frames; work and max block exclude those waits.
# Keep startup costs separate from the steady-state pedestrian tick metric.
func _record_build_work() -> void:
	if build_phase.is_empty(): return
	var now := Time.get_ticks_usec()
	var work := now-build_work_started_usec
	build_phase_work_usec += work
	build_phase_max_block_usec = maxi(build_phase_max_block_usec,work)
	build_work_started_usec = now

func _next_build_phase(next_phase: String) -> void:
	if not build_phase.is_empty():
		_record_build_work()
		var now := Time.get_ticks_usec()
		var stats := {"wall_ms":(now-build_phase_started_usec)/1000.0,"work_ms":build_phase_work_usec/1000.0,"max_block_ms":build_phase_max_block_usec/1000.0,"yields":build_phase_yields}
		build_phase_stats[build_phase] = stats
		if preload("res://runtime_log.gd").diagnostics(): print("Monte BUILD ",build_phase," elapsed_ms=",(now-build_started_usec)/1000.0," wall_ms=",stats.wall_ms," work_ms=",stats.work_ms," max_block_ms=",stats.max_block_ms," yields=",stats.yields)
	build_phase = next_phase
	build_phase_started_usec = Time.get_ticks_usec()
	build_work_started_usec = build_phase_started_usec
	build_phase_work_usec = 0
	build_phase_max_block_usec = 0
	build_phase_yields = 0

func _build() -> void:
	_invalidate_destination_index()
	var started := Time.get_ticks_msec()
	var slice_start := Time.get_ticks_usec()
	build_started_usec = slice_start
	build_phase_stats.clear()
	_next_build_phase("portals")
	# Start from the actual traversable portal strips created by CubaWorld.
	for strip in world.monte_walkways:
		_run(strip.a,strip.b,PORTAL_COST)
		# Approximate strip points are navigation only, never entry doors.
		_add(strip.door,PORTAL_COST)
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
	_next_build_phase("parks")
	# Add the actual clear park paths, not an artificial indoor doorway.
	for strip in world.park_walkways:
		_run(strip.a,strip.b,SIDEWALK_COST)
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
	# Extend the existing Monte network into adjoining streets without
	# building a city-wide physics graph at startup.
	_next_build_phase("road_scope")
	var corridor_nodes: Dictionary = {}
	for edge in world.geography.roads:
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
		if world._is_monte_edge(edge):
			corridor_nodes[edge.a_id] = true
			corridor_nodes[edge.b_id] = true
	var adjacent := corridor_nodes.duplicate()
	for edge in world.geography.roads:
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
		if corridor_nodes.has(edge.a_id) or corridor_nodes.has(edge.b_id):
			adjacent[edge.a_id] = true
			adjacent[edge.b_id] = true
	_next_build_phase("street_nodes")
	for edge in world.geography.roads:
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
		if not adjacent.has(edge.a_id) and not adjacent.has(edge.b_id): continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		if a.distance_to(b)<.15: continue
		if not bool(edge.driveable):
			_run(a,b,SIDEWALK_COST)
			continue
		var d := (b-a).normalized()
		var right := Vector3(-d.z,0,d.x)
		var half_width := float(edge.width)*.5
		var count := maxi(1,ceili(a.distance_to(b)/2.0))
		for side in [-1.0,1.0]:
			var outward := right*float(side)
			for i in range(count+1):
				var center := a.lerp(b,float(i)/float(count))
				var sidewalk := center+outward*(half_width+.70)
				if not world.street_geometry.point_on_road(sidewalk):
					_add(sidewalk,SIDEWALK_COST)
				# A costly alternative along the curb, never down the middle
				# of the carriageway when there is room at the edge.
				var curb := center+outward*maxf(0.0,half_width-.55)
				if world.street_geometry.point_on_road(curb):
					_add(curb,ROAD_COST)
				if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
					await _yield_build_slice()
					slice_start = Time.get_ticks_usec()
	if world.home_root!=null:
		var home := world.home_root
		_run(home.to_global(Vector3(-3.3,0,2.75)),home.to_global(Vector3(3.3,0,2.75)),PORTAL_COST)
		_add(home.to_global(Vector3(1.25,0,2.65)),PORTAL_COST)
	_next_build_phase("connections")
	for id in graph.get_point_ids():
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
		var p := graph.get_point_position(id)
		for other in _near_ids(p,3.8):
			if int(other)<=id: continue
			var q := graph.get_point_position(int(other))
			# Long connections over traffic lanes are not shortcuts.
			var middle := p.lerp(q,.5)
			var curb_link := graph.get_point_weight_scale(id)>=ROAD_COST or graph.get_point_weight_scale(int(other))>=ROAD_COST
			if world.street_geometry.point_on_road(middle) and not curb_link and p.distance_to(q)>3.1: continue
			# Don't connect across the full roadway just because two curb nodes
			# happen to be within the graph search radius.
			if curb_link and p.distance_to(q)>2.9: continue
			if _clear(p,q): graph.connect_points(id,int(other),true)
	_next_build_phase("bridges")
	# Bridge gaps at small side streets, only along unobstructed routes.
	for id in graph.get_point_ids():
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
		if graph.get_point_connections(id).size()>1: continue
		var p := graph.get_point_position(id)
		for other in _near_ids(p,7.0):
			if int(other)==id or graph.are_points_connected(id,int(other)): continue
			var q := graph.get_point_position(int(other))
			if graph.get_point_weight_scale(id)>=ROAD_COST or graph.get_point_weight_scale(int(other))>=ROAD_COST: continue
			if world.street_geometry.point_on_road(p.lerp(q,.5)): continue
			if _clear(p,q):
				graph.connect_points(id,int(other),true)
				break
	_next_build_phase("doors")
	await _register_doors()
	_next_build_phase("commerce")
	slice_start = Time.get_ticks_usec()
	for site in world.commerce_sites:
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
		var entrance: Vector3 = site.entrance
		if _road_point(entrance): continue
		var nearest := _nearest(entrance,7.0)
		if nearest<0: continue
		var link := graph.get_point_position(nearest)
		if not world.pedestrian_segment_clear(entrance,link): continue
		var id := _add(entrance,SIDEWALK_COST,.20)
		if id<0: continue
		if id!=nearest and not graph.are_points_connected(id,nearest): graph.connect_points(id,nearest,true)
		var destination := {"id":id,"kind":"shop","site":String(site.id),"business_kind":String(site.kind)}
		commerce_destinations.append(destination)
		destinations.append(destination)
	_next_build_phase("bus_stops")
	if buses!=null:
		for stop in buses.stops:
			if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
				await _yield_build_slice()
				slice_start = Time.get_ticks_usec()
			var p: Vector3 = stop.wait
			var nearest := _nearest(p,5.0)
			if nearest<0: continue
			var q := graph.get_point_position(nearest)
			if not _clear(p,q): continue
			stop["pedestrian_managed"] = true
			destinations.append({"id":nearest,"kind":"bus","stop":stop})
		buses.alight_handler = Callable(self,"accept_alighting")
		buses.resident_release_handler = Callable(self,"release_resident")
	_next_build_phase("destinations")
	for dest in destinations:
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
		if String(dest.kind)=="home": home_destinations.append(dest)
	if SIMULATE_AMBIENT_RESIDENTS: _restore_profiles()
	initialized = true
	building_graph = false
	_next_build_phase("populate")
	_populate()
	_next_build_phase("")
	print("Monte: ",graph.get_point_count()," pedestrian waypoints, ",destinations.size()," destinations; carga distribuida ",Time.get_ticks_msec()-started," ms.")

# Only generated door panels on reachable facades are indoor destinations.
func _register_doors() -> void:
	var slice_start := Time.get_ticks_usec()
	var used: Dictionary = {}
	for entry in world.npc_doorways:
		if Time.get_ticks_usec()-slice_start>=BUILD_BUDGET_USEC:
			await _yield_build_slice()
			slice_start = Time.get_ticks_usec()
		var space := get_world_3d().direct_space_state
		var threshold: Vector3 = entry.threshold
		var normal: Vector3 = entry.normal
		var outside := threshold+normal*.48
		if _near_ids(outside,3.2).is_empty(): continue
		var ground := _ground(outside)
		if ground.is_empty(): continue
		var p: Vector3 = ground.p
		if _road_point(p): continue
		var link := _nearest(p,3.2)
		if link<0: continue
		var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*1.15,threshold-normal*.30+Vector3.UP*(p.y+1.15),1)
		if space.intersect_ray(ray).is_empty(): continue
		if not world.pedestrian_segment_clear(p,graph.get_point_position(link)): continue
		var id := _add(p,SIDEWALK_COST,.06)
		if id<0 or used.has(id): continue
		if id!=link and not graph.are_points_connected(id,link):
			graph.connect_points(id,link,true)
		used[id] = true
		destinations.append({"id":id,"kind":String(entry.kind),"door":true,"normal":normal,"threshold":threshold})

# Albertico shares the pedestrian graph instead of crossing buildings
# with an unchecked straight-line animation.
# Temporarily transfer a real outdoor pedestrian to the stall controller.
# Keep their profile, appearance and world position. No new NPC allocation.
func take_street_customer(stand_at: Vector3,frontage: Basis,recent: Array) -> Dictionary:
	if not initialized: return {}
	var options: Array = []
	for i in range(walkers.size()):
		var agent: Dictionary = walkers[i]
		var person: Person = agent.node
		if not is_instance_valid(person) or not person.is_visible_in_tree() or person.style_id in recent: continue
		if person.has_meta("incident_role") or person.has_meta("conversation_until") or bool(agent.get("indoors",false)) or agent.has("yield_target") or float(agent.pause)>0.0: continue
		var at := person.global_position
		var distance := at.distance_to(stand_at)
		if distance<5.0 or distance>38.0 or world.street_geometry.point_on_road(at): continue
		# Exclude the player's doorstep and other door thresholds.
		if not world.garage_home_site.is_empty() and at.distance_to(world.garage_home_site.door)<5.0: continue
		var on_door := false
		for dest in destinations:
			if not bool(dest.get("door",false)): continue
			if graph.get_point_position(int(dest.id)).distance_squared_to(at)<1.0:
				on_door = true
				break
		if not on_door: options.append({"index":i,"distance":distance})
	options.shuffle()
	for option in options.slice(0,5):
		var agent: Dictionary = walkers[int(option.index)]
		var person: Person = agent.node
		for shift in [frontage.z*.95,-frontage.z*.95,frontage.x*1.25,-frontage.x*1.25]:
			var ground := _ground(stand_at+shift)
			if ground.is_empty(): continue
			var target: Vector3 = ground.p
			if world.street_geometry.point_on_road(target): continue
			var path := route_between(person.global_position,target)
			if path.size()<2: continue
			var length := 0.0
			for i in range(1,path.size()): length += path[i-1].distance_to(path[i])
			if length>55.0: continue
			walkers.remove_at(int(option.index))
			person.remove_from_group("bus_yield_walkers")
			person.phone_idle = false
			return {"agent":agent,"path":path}
	return {}

func release_street_customer(agent: Dictionary) -> void:
	if agent.is_empty() or not is_instance_valid(agent.get("node")): return
	var person: Person = agent.node
	agent.pause = 0.0
	agent.lod_dt = 0.0
	agent.erase("update_dt")
	agent.erase("update_wait")
	agent.erase("yield_target")
	agent.erase("preview_index")
	agent.erase("blocked_time")
	agent.erase("people_wait")
	agent.path = PackedVector3Array()
	agent.index = 0
	if not _choose_route(agent,true): agent.pause = .5
	person.add_to_group("bus_yield_walkers")
	walkers.append(agent)

func customer_trip(stand_at: Vector3,frontage: Basis) -> Dictionary:
	if not initialized: return {}
	var options: Array[Vector3] = [
		stand_at+frontage.z*.84,
		stand_at-frontage.z*.84,
		stand_at+frontage.x*1.18,
		stand_at-frontage.x*1.18
	]
	for option in options:
		var ground := _ground(option)
		if ground.is_empty(): continue
		var target: Vector3 = ground.p
		var end := _nearest(target,3.8)
		if end<0 or not world.pedestrian_segment_clear(graph.get_point_position(end),target): continue
		var doors: Array = []
		for dest in destinations:
			if not bool(dest.get("door",false)): continue
			var p := graph.get_point_position(int(dest.id))
			var dist := p.distance_to(target)
			if dist>=3.0 and dist<=32.0:
				doors.append({"dest":dest,"distance":dist})
		doors.sort_custom(func(a,b): return float(a.distance)<float(b.distance))
		for i in range(mini(doors.size(),18)):
			var door: Dictionary = doors[i].dest
			var start := int(door.id)
			var path := graph.get_point_path(start,end)
			if path.size()<2: continue
			var length := 0.0
			for j in range(1,path.size()):
				length += path[j-1].distance_to(path[j])
			if length>45.0: continue
			if not world.pedestrian_segment_clear(path[0],path[0]): continue
			if path[path.size()-1].distance_to(target)>.08: path.append(target)
			return {"path":path,"door":door}
	return {}

# Persistent named residents use the same collision-checked public network.
func route_between(a: Vector3,b: Vector3) -> PackedVector3Array:
	if not initialized: return PackedVector3Array()
	var start := _nearest(a,7.0)
	var finish := _nearest(b,7.0)
	if start<0 or finish<0: return PackedVector3Array()
	if not world.pedestrian_segment_clear(a,graph.get_point_position(start)): return PackedVector3Array()
	if not world.pedestrian_segment_clear(graph.get_point_position(finish),b): return PackedVector3Array()
	var middle := graph.get_point_path(start,finish)
	if middle.is_empty(): return PackedVector3Array()
	var path := PackedVector3Array([a])
	for point in middle: path.append(point)
	path.append(b)
	return path

func _nearest(p: Vector3,radius: float) -> int:
	var best := radius
	var found := -1
	for id in _near_ids(p,radius):
		if graph.get_point_connections(int(id)).is_empty(): continue
		var dist := graph.get_point_position(int(id)).distance_to(p)
		if dist<best and _clear(p,graph.get_point_position(int(id))):
			best = dist
			found = int(id)
	return found

# Profiles stay in memory after the visual actor is streamed out.
# Homes are verified doorway destinations, not guessed coordinates.
# Save only compact JSON-compatible data, never graph objects or nodes.
# Rebind a saved home only when its position still matches the rebuilt graph.
func _restore_profiles() -> void:
	if life==null: return
	var saved: Dictionary = life.state.get("resident_profiles",{})
	var homes: Dictionary = {}
	for dest in home_destinations: homes[str(dest.id)] = dest
	var workplaces: Dictionary = {}
	for dest in commerce_destinations: workplaces[String(dest.site)] = dest
	for key in saved.keys().slice(0,MAX_PROFILES):
		if not saved[key] is Dictionary: continue
		var row: Dictionary = saved[key]
		var home: Dictionary = homes.get(String(row.get("home_id","")),{}).duplicate()
		var old := Vector3(float(row.get("home_x",INF)),0,float(row.get("home_z",INF)))
		if not home.is_empty() and graph.get_point_position(int(home.id)).distance_to(old)>1.0: home = {}
		# Graph point IDs can change after city edits. Rebind by location.
		if home.is_empty() and old.is_finite():
			var best := 25.0
			for dest in home_destinations:
				var distance := graph.get_point_position(int(dest.id)).distance_to(old)
				if distance<best:
					best = distance
					home = dest
		var workplace: Dictionary = workplaces.get(String(row.get("workplace","")),{})
		var style := int(key)
		var profile := row.duplicate(true)
		profile.merge({"id":"resident_"+String(key),"style":style,"home":home,"workplace":workplace,"activity":"street","active":false},true)
		Residents.advance(profile,style,resident_clock)
		profiles[String(key)] = profile
		if style<1000000: serial = maxi(serial,style)
		elif buses!=null: buses.serial = maxi(buses.serial,style)
	for key in profiles: _save_profile(profiles[key])

func _save_profile(profile: Dictionary) -> void:
	if life==null: return
	var key := str(int(profile.style))
	if not profiles.has(key): return
	if not life.state.has("resident_profiles"): life.state.resident_profiles = {}
	var home: Dictionary = profile.get("home",{})
	var workplace: Dictionary = profile.get("workplace",{})
	var row := {}
	for field in ["name","job","money","personality","hunger","energy","last_simulated","last_paid_day","last_purchase","last_work","relationship","last_greeting","objective","home_id","home_x","home_z"]:
		if profile.has(field): row[field] = profile[field]
	if not home.is_empty():
		var p := graph.get_point_position(int(home.id))
		row.home_id = str(home.id)
		row.home_x = p.x
		row.home_z = p.z
	row.workplace = String(workplace.get("site",""))
	life.state.resident_profiles[key] = row

func advance_residents() -> void:
	if not SIMULATE_AMBIENT_RESIDENTS or life==null: return
	resident_clock = Residents.now(life.state)
	if not initialized:
		var saved: Dictionary = life.state.get("resident_profiles",{})
		for key in saved:
			if saved[key] is Dictionary: Residents.advance(saved[key],int(key),resident_clock)
		return
	for key in profiles:
		var profile: Dictionary = profiles[key]
		Residents.advance(profile,int(key),resident_clock)
		_save_profile(profile)

func greet_resident(style: int) -> void:
	var profile: Dictionary = profiles.get(str(style),{})
	if profile.is_empty(): return
	Residents.greet(profile,resident_clock)
	_save_profile(profile)

func release_resident(style: int) -> void:
	var profile: Dictionary = profiles.get(str(style),{})
	if not profile.is_empty():
		profile.active = false
		_save_profile(profile)

func _profile_for(style: int,at: Vector3) -> Dictionary:
	var first_names: Array[String] = ["Maritza","Yanelis","Lidia","Dailen","Marta","Alina"] if posmod(style,3)==1 else ["Rafael","Yunier","Carlos","Omar","Ernesto","Luis"]
	var surnames: Array[String] = ["Pérez","García","Rodríguez","Hernández","Díaz","Martínez"]
	var key := str(style)
	if profiles.has(key):
		var existing: Dictionary = profiles[key]
		Residents.advance(existing,style,resident_clock)
		return existing
	var home: Dictionary = {}
	var best := INF
	for dest in home_destinations:
		var p := graph.get_point_position(int(dest.id))
		var distance := p.distance_squared_to(at)
		if distance<best:
			best = distance
			home = dest
	var job: String = ["comercio","servicios","oficio","estudio"][posmod(style,4)]
	var workplace: Dictionary = {}
	if not commerce_destinations.is_empty(): workplace = commerce_destinations[posmod(style,commerce_destinations.size())]
	var profile := {"id":"resident_"+key,"style":style,"name":first_names[posmod(floori(float(style)/3.0),first_names.size())]+" "+surnames[posmod(floori(float(style)/3.0),surnames.size())],"home":home,"workplace":workplace,"money":200+posmod(style*37,800),"activity":"street","job":job,"last_work":-1000.0,"last_purchase":-1000.0}
	Residents.advance(profile,style,resident_clock)
	# Never evict known residents to create new identities.
	if profiles.size()<MAX_PROFILES:
		profiles[key] = profile
		_save_profile(profile)
	return profile

func _attach_profile(agent: Dictionary) -> void:
	if not SIMULATE_AMBIENT_RESIDENTS: return
	var person: Person = agent.node
	var profile := _profile_for(person.style_id,person.global_position)
	profile.active = true
	agent.profile = profile
	person.set_meta("citizen_name",profile.name)
	person.set_meta("citizen_id",profile.id)
	person.set_meta("resident_style",int(profile.style))
	person.set_meta("resident_job",profile.job)
	person.set_meta("resident_personality",profile.personality)

# Road nodes may connect opposite sidewalks, but never serve as places
# to wait, socialize, spawn or finish an ordinary pedestrian trip.
func _road_point(p: Vector3) -> bool:
	return world.street_geometry.point_on_road(p)

func _safe_destination(id: int) -> bool:
	return graph.has_point(id) and graph.get_point_weight_scale(id)<ROAD_COST and not _road_point(graph.get_point_position(id))

func _destination_available(id: int,actor: Person) -> bool:
	if not _safe_destination(id): return false
	var p := graph.get_point_position(id)
	var reserved := 0
	for entry in walkers:
		if entry.node==actor or not is_instance_valid(entry.node) or bool(entry.get("indoors",false)): continue
		var other: Person = entry.node
		if other.global_position.distance_squared_to(p)<5.0: reserved += 1
		elif int(entry.get("destination",{}).get("id",-1))==id: reserved += 1
		if reserved>=2: return false
	return true

func _leave_road(agent: Dictionary) -> bool:
	var person: Person = agent.node
	var at := person.global_position
	var candidates := _near_ids(at,12.0)
	candidates.sort_custom(func(a,b): return graph.get_point_position(int(a)).distance_squared_to(at)<graph.get_point_position(int(b)).distance_squared_to(at))
	var tested := 0
	for id_value in candidates:
		var id := int(id_value)
		if not _safe_destination(id): continue
		var p := graph.get_point_position(id)
		if not world.pedestrian_space_clear(person,p,.85,false): continue
		tested += 1
		if tested>6: break
		if not world.pedestrian_segment_clear(at,p): continue
		agent.path = PackedVector3Array([p])
		agent.index = 0
		agent.destination = {"id":id,"kind":"walk"}
		agent.pause = 0.0
		person.remove_meta("conversation_until")
		person.social_context = "street"
		return true
	return false

func _choose_route(agent: Dictionary,force_non_bus: bool = false) -> bool:
	var person: Person = agent.node
	if _road_point(person.global_position) and _leave_road(agent): return true
	var start := _nearest(person.global_position,6.0)
	if start<0: return false
	var nearby: Array = []
	var origin := graph.get_point_position(start)
	for dest in _destinations_near(origin,45.0):
		if force_non_bus and String(dest.kind)=="bus": continue
		var p := graph.get_point_position(int(dest.id))
		var dist := origin.distance_to(p)
		if dist<5.0 or dist>45.0: continue
		if not _destination_available(int(dest.id),person): continue
		if String(dest.kind)=="bus":
			var stop: Dictionary = dest.stop
			if stop.queue.size()>=4: continue
		nearby.append(dest)
	nearby.shuffle()
	var profile: Dictionary = agent.get("profile",{})
	if not profile.is_empty():
		var home: Dictionary = profile.get("home",{})
		# In the evening favor the resident's own doorway if reachable.
		if String(profile.get("objective","")) in ["descansar","volver a casa"] and not home.is_empty() and _destination_available(int(home.id),person):
			var home_path := graph.get_point_path(start,int(home.id))
			if not home_path.is_empty():
				agent.path = home_path
				agent.index = 0
				agent.destination = home
				agent.pause = 0.0
				profile.activity = "home"
				person.social_context = "homeward"
				return true
		if String(profile.get("objective","")) in ["trabajar","estudiar"] and not force_non_bus:
			var workplace: Dictionary = profile.get("workplace",{})
			if not workplace.is_empty() and _destination_available(int(workplace.id),person) and resident_clock-float(profile.get("last_work",-1000.0))>=180.0:
				var work_path := PackedVector3Array()
				if origin.distance_to(graph.get_point_position(int(workplace.id)))<155.0:
					work_path = graph.get_point_path(start,int(workplace.id))
				if work_path.size()>=2:
					agent.path = work_path
					agent.index = 0
					agent.destination = workplace
					agent.pause = 0.0
					profile.activity = "work"
					person.social_context = "workward"
					return true
			nearby.sort_custom(func(a,b): return int(String(a.kind)=="shop")>int(String(b.kind)=="shop"))
	if not profile.is_empty() and String(profile.get("objective",""))=="comer":
		nearby.sort_custom(func(a,b): return int(String(a.get("business_kind",""))=="cafe")>int(String(b.get("business_kind",""))=="cafe"))
	# A quarter of residents actively seek a bus stop rather than leaving
	# all transport demand to random selection among hundreds of doors.
	if not force_non_bus and posmod(person.style_id,4)==0 and String(profile.get("objective",""))!="comer":
		nearby.sort_custom(func(a,b): return int(String(a.kind)=="bus")>int(String(b.kind)=="bus"))
	for i in range(mini(nearby.size(),6)):
		var dest: Dictionary = nearby[i]
		var path := graph.get_point_path(start,int(dest.id))
		if path.size()<2: continue
		var route_length := 0.0
		for j in range(1,path.size()): route_length += path[j-1].distance_to(path[j])
		if route_length>65.0: continue
		agent.path = path
		agent.index = 0
		agent.destination = dest
		person.social_context = "shopping" if String(dest.kind)=="shop" else "street"
		if not profile.is_empty(): profile.activity = String(dest.kind)
		agent.pause = 0.0
		return true
	var neighbors: Array = []
	for candidate in graph.get_point_connections(start):
		if _destination_available(int(candidate),person): neighbors.append(candidate)
	if neighbors.is_empty(): return false
	var end := int(neighbors[randi_range(0,neighbors.size()-1)])
	agent.path = graph.get_point_path(start,end)
	agent.index = 0
	agent.destination = {"id":end,"kind":"walk"}
	person.social_context = "street"
	agent.pause = 0.0
	return true

func accept_alighting(node: Node3D) -> bool:
	if not ambient_population_enabled: return false
	if not initialized or not node is Person or walkers.size()>=MAX_WALKERS+8: return false
	var person := node as Person
	var at := person.global_position
	var start := _nearest(at,7.0)
	if start<0 or not _clear(at,graph.get_point_position(start)): return false
	var agent := {"node":person,"path":PackedVector3Array(),"index":0,"destination":{},"pause":0.0,"speed":1.35}
	_attach_profile(agent)
	if not _choose_route(agent,true):
		if agent_has_profile(agent): agent.profile.active = false
		return false
	person.reparent(self,true)
	CityHuman.watch(person)
	person.show()
	person.add_to_group("bus_yield_walkers")
	walkers.append(agent)
	return true

func agent_has_profile(agent: Dictionary) -> bool:
	return agent.has("profile") and not agent.profile.is_empty()

func _resident_style(at: Vector3) -> int:
	# Reuse the same identity when its neighborhood streams back in.
	for key in profiles:
		var profile: Dictionary = profiles[key]
		if bool(profile.get("active",false)): continue
		var home: Dictionary = profile.get("home",{})
		if home.is_empty(): continue
		if graph.get_point_position(int(home.id)).distance_squared_to(at)<1225.0:
			return int(key)
	if profiles.size()>=MAX_PROFILES:
		var best := INF
		var selected := -1
		for key in profiles:
			var profile: Dictionary = profiles[key]
			if bool(profile.get("active",false)): continue
			var home: Dictionary = profile.get("home",{})
			var distance := graph.get_point_position(int(home.id)).distance_squared_to(at) if not home.is_empty() else 1000000.0
			if distance<best:
				best = distance
				selected = int(key)
		return selected
	serial += 1
	return serial

func _populate() -> void:
	if not ambient_population_enabled: return
	var camera := get_viewport().get_camera_3d()
	if camera==null: return
	var at := camera.global_position
	# Pause the ambient crowd while indoors; preserve existing positions.
	if at.y>70.0: return
	outdoor_population_anchor = at
	for i in range(walkers.size()-1,-1,-1):
		var person: Person = walkers[i].node
		if person.has_meta("incident_role"): continue
		if person.global_position.distance_to(at)>85.0:
			if agent_has_profile(walkers[i]): walkers[i].profile.active = false
			person.queue_free()
			walkers.remove_at(i)
	if walkers.size()>=MAX_WALKERS: return
	# Spawn at verified door thresholds first. Avoid visible pop-in.
	var doors: Array = []
	for dest in _destinations_near(at,58.0):
		if not bool(dest.get("door",false)): continue
		var p := graph.get_point_position(int(dest.id))
		var distance := p.distance_to(at)
		if distance<10.0 or distance>58.0: continue
		if camera.is_position_in_frustum(p+Vector3.UP*.9): continue
		doors.append(int(dest.id))
	doors.shuffle()
	var candidates := doors
	if candidates.is_empty():
		for id in _near_ids(at,55.0):
			var p := graph.get_point_position(int(id))
			if p.distance_to(at)>12.0 and not camera.is_position_in_frustum(p+Vector3.UP*.9):
				candidates.append(id)
		candidates.shuffle()
	var added := 0
	var attempts := 0
	var scanned := 0
	for id in candidates:
		if walkers.size()>=MAX_WALKERS or added>=1 or attempts>=1 or scanned>=80: break
		scanned += 1
		if graph.get_point_connections(int(id)).is_empty(): continue
		# Roadway nodes are for fallback travel, not ordinary population spawns.
		if graph.get_point_weight_scale(int(id))>=ROAD_COST: continue
		var p := graph.get_point_position(int(id))
		if _road_point(p) or p.distance_to(at)<7.0: continue
		if not world.pedestrian_space_clear(null,p,1.0,false): continue
		var safe := true
		var local_count := 0
		for agent in walkers:
			var other: Person = agent.node
			if not is_instance_valid(other) or bool(agent.get("indoors",false)): continue
			var distance := other.global_position.distance_to(p)
			if distance<12.0: local_count += 1
			if distance<1.6 or local_count>=6:
				safe = false
				break
		if not safe: continue
		attempts += 1
		var person := Person.new()
		add_child(person)
		serial += 1
		var style := _resident_style(p) if SIMULATE_AMBIENT_RESIDENTS else serial
		if style<0:
			person.queue_free()
			return
		person.setup(style,false,true)
		person.global_position = p
		CityHuman.watch(person)
		var agent := {"node":person,"path":PackedVector3Array(),"index":0,"destination":{},"pause":0.0,"speed":1.12+float(posmod(style,7))*.065}
		_attach_profile(agent)
		agent.speed = float(agent.speed)*person.gait
		if _choose_route(agent):
			person.add_to_group("bus_yield_walkers")
			walkers.append(agent)
			added += 1
		else:
			if agent_has_profile(agent): agent.profile.active = false
			person.queue_free()

# A horn gives a walker a checked path out of the bus lane, not a
# teleport. After reaching safety the normal destination planner resumes.
func yield_to_bus(stop: Dictionary,bus: CharacterBody3D) -> void:
	var center: Vector3 = stop.position
	var direction: Vector3 = stop.direction
	var side := Vector3(-direction.z,0,direction.x)
	var approach := maxf(0.0,(center-bus.global_position).dot(direction))
	for agent in walkers:
		var person: Person = agent.node
		if person.has_meta("incident_role") or bool(agent.get("indoors",false)) or agent.has("yield_target"): continue
		var at := person.global_position
		var offset := at-center
		if absf(offset.dot(side))>1.55 or offset.dot(direction)<-approach-4.7 or offset.dot(direction)>5.6: continue
		var wait: Vector3 = stop.wait
		var along := offset.dot(direction)
		for shift in [0.0,1.0,-1.0,2.0,-2.0]:
			var candidate := wait+direction*(along+float(shift))
			if world.street_geometry.point_on_road(candidate): continue
			var ground := _ground(candidate)
			if ground.is_empty(): continue
			var target: Vector3 = ground.p
			if world.pedestrian_segment_clear(at,target):
				person.remove_meta("conversation_until")
				agent.yield_target = target
				break

# Only called by the story runner when his immediate path is blocked.
# Idle/walking residents make room using their existing yield behaviour.
func yield_to_runner(runner: Person,target: Vector3) -> void:
	var origin := runner.global_position
	var direction := target-origin
	direction.y = 0.0
	if direction.length_squared()<.01: return
	direction = direction.normalized()
	var side := Vector3(-direction.z,0,direction.x)
	for agent in walkers:
		var person: Person = agent.node
		if not is_instance_valid(person) or person==runner or not person.is_visible_in_tree(): continue
		if person.has_meta("incident_role") or bool(agent.get("indoors",false)) or agent.has("yield_target"): continue
		var at := person.global_position
		var offset := at-origin
		if absf(offset.y)>1.0 or offset.dot(direction)<-.4 or offset.dot(direction)>3.5 or absf(offset.dot(side))>1.0: continue
		var moved := false
		for sign_value in [1.0,-1.0]:
			for shift in [1.25,1.8,2.3]:
				var candidate := at+side*float(sign_value)*float(shift)
				if world.street_geometry.point_on_road(candidate): continue
				var ground := _ground(candidate)
				if ground.is_empty(): continue
				var safe: Vector3 = ground.p
				if not world.pedestrian_segment_clear(at,safe) or not world.pedestrian_space_clear(person,safe,.75,false): continue
				person.remove_meta("conversation_until")
				agent.pause = 0.0
				agent.yield_target = safe
				moved = true
				break
			if moved: break

func _walker_update_dt(agent: Dictionary,delta: float,common_due: bool,style: int) -> float:
	# Keep each walker's elapsed time, spreading the same work across frames.
	# A stable phase does not consume the random stream used to choose routes.
	var phase := float(posmod(style,16))*WALKER_UPDATE_INTERVAL/16.0
	agent.update_dt = float(agent.get("update_dt",0.0))+delta
	agent.update_wait = float(agent.get("update_wait",phase))-delta
	var urgent := agent.has("yield_target") or bool(agent.get("incident_replan",false))
	if urgent:
		if not common_due: return 0.0
	elif float(agent.update_wait)>0.0: return 0.0
	var dt := float(agent.update_dt)
	agent.update_dt = 0.0
	# Keep the original phase even after a long frame; never schedule a burst
	# of catch-up movement or synchronize everyone again after a pause.
	agent.update_wait = WALKER_UPDATE_INTERVAL-fposmod(-float(agent.update_wait),WALKER_UPDATE_INTERVAL)
	return dt

func tick(delta: float) -> void:
	if world.get_parent().ambient_city_suspended(): return
	_tick_local_population(delta)
	# Keep monotonic elapsed time, initialized from the saved city clock.
	if SIMULATE_AMBIENT_RESIDENTS and life!=null and life.state.has("day"):
		resident_clock = Residents.now(life.state)
		if resident_clock-resident_sim_clock>=15.0:
			resident_sim_clock = resident_clock
			advance_residents()
	else: resident_clock += delta
	if not initialized:
		if building_graph: return
		build_wait -= delta
		if build_wait>0.0: return
		building_graph = true
		_build()
		return
	var active_camera := get_viewport().get_camera_3d()
	if active_camera!=null and active_camera.global_position.y>70.0: return
	elapsed += delta
	var common_due := elapsed>=WALKER_UPDATE_INTERVAL
	if common_due:
		population_clock += elapsed
		elapsed = 0.0
		if population_clock>=.5:
			population_clock = 0.0
			_populate()
	var camera := get_viewport().get_camera_3d()
	for i in range(walkers.size()-1,-1,-1):
		var agent: Dictionary = walkers[i]
		var person: Person = agent.node
		if person.has_meta("incident_role"):
			agent.erase("update_dt")
			agent.erase("update_wait")
			continue
		var dt := _walker_update_dt(agent,delta,common_due,person.style_id)
		if dt<=0.0: continue
		if bool(agent.get("incident_replan",false)):
			agent.erase("incident_replan")
			agent.erase("yield_target")
			agent.pause = 0.0
			if not _choose_route(agent,true): agent.pause = .5
		var distance_sq := person.global_position.distance_squared_to(camera.global_position) if camera!=null else 0.0
		person.visible = not bool(agent.get("indoors",false)) and distance_sq<5625.0
		if distance_sq>4900.0 and not agent.has("yield_target"): continue
		# Far pedestrians retain their route but use fewer collision/animation
		# updates. Near the player and during incidents the full rate remains.
		agent.lod_dt = float(agent.get("lod_dt",0.0))+dt
		if distance_sq>4900.0 and float(agent.lod_dt)<.20 and not agent.has("yield_target"): continue
		var actor_dt: float = agent.lod_dt
		agent.lod_dt = 0.0
		var on_road := _road_point(person.global_position)
		var idle := not on_road and float(agent.pause)>0.0 and not bool(agent.get("indoors",false))
		var roles: Array[String] = ["idle","smoke","eat","phone","idle"]
		person.set_meta("city_idle_activity",roles[posmod(person.style_id,roles.size())] if idle else "")
		person.phone_idle = false
		if on_road and not bool(agent.get("indoors",false)):
			person.remove_meta("conversation_until")
			var current_path: PackedVector3Array = agent.path
			if float(agent.pause)>0.0 or int(agent.index)>=current_path.size():
				agent.road_retry = maxf(0.0,float(agent.get("road_retry",0.0))-actor_dt)
				if float(agent.road_retry)>0.0:
					person.animate(actor_dt,false)
					continue
				agent.pause = 0.0
				if not _choose_route(agent,true):
					agent.road_retry = .4
					agent.pause = .5
					continue
		if agent.has("yield_target"):
			var safe: Vector3 = agent.yield_target
			var step := person.global_position.move_toward(safe,1.8*actor_dt)
			if world.pedestrian_segment_clear(person.global_position,step) and world.pedestrian_space_clear(person,step):
				if person.walk_to(safe,actor_dt,1.8):
					agent.erase("yield_target")
					agent.pause = 0.0 if _road_point(person.global_position) else 6.0
			else:
				agent.erase("yield_target")
			continue
		if person.conversation_active(actor_dt): continue
		if float(agent.pause)>0.0:
			agent.pause = maxf(0.0,float(agent.pause)-actor_dt)
			person.animate(actor_dt,false)
			if float(agent.pause)<=0.0:
				if bool(agent.get("indoors",false)):
					# Stay inside during the resident's rest window instead of
					# repeatedly stepping out and re-entering the same door.
					if agent_has_profile(agent) and String(agent.profile.activity)=="home" and String(agent.profile.get("objective","")) in ["descansar","volver a casa"]:
						agent.pause = 8.0
						continue
					if not world.pedestrian_segment_clear(person.global_position,person.global_position) or not world.pedestrian_space_clear(person,person.global_position,.75,false):
						agent.pause = .5
						continue
					agent.indoors = false
					person.show()
				if not _choose_route(agent): agent.pause = .5
			continue
		var path: PackedVector3Array = agent.path
		var index := int(agent.index)
		if index>=path.size():
			var dest: Dictionary = agent.destination
			if on_road:
				if not _leave_road(agent): _choose_route(agent,true)
				continue
			if String(dest.get("kind",""))=="bus" and buses!=null:
				if buses.join_stop(dest.stop,person):
					person.remove_from_group("bus_yield_walkers")
					# Keep identity reserved while the person is on a bus.
					walkers.remove_at(i)
					continue
			if agent_has_profile(agent) and dest.has("site"):
				var profile: Dictionary = agent.profile
				if String(profile.activity)=="work":
					profile.last_work = resident_clock
					_save_profile(profile)
					profile.activity = "working"
					agent.pause = 20.0
					person.social_context = "worker"
					continue
				if life!=null and float(profile.get("hunger",0.0))>=40.0 and String(dest.get("business_kind",""))=="cafe" and resident_clock-float(profile.last_purchase)>60.0:
					var spent: int = life.citizen_purchase(String(dest.site),int(profile.money))
					if spent>0:
						Residents.purchase(profile,spent,resident_clock)
						_save_profile(profile)
						person.social_context = "shopping"
						agent.pause = 5.0
						continue
			# Simulated indoor visits are only allowed at a verified door.
			if bool(dest.get("door",false)) and person.global_position.distance_to(graph.get_point_position(int(dest.id)))<.14:
				var normal: Vector3 = dest.normal
				person.rotation.y = atan2(-normal.x,-normal.z)
				agent.indoors = true
				person.hide()
				agent.pause = 3.0+float(posmod(person.style_id,8))
				if agent_has_profile(agent) and String(agent.profile.activity)=="home": agent.pause = 25.0
			else:
				# Local sidewalk activity instead of continuous route churn.
				agent.pause = 9.0+float(posmod(person.style_id,5))*3.0
			continue
		var p: Vector3 = path[index]
		# Recheck the live scene: walkers use scripted movement rather than
		# CharacterBody3D, so never advance into a new obstacle.
		var crossing_speed := float(agent.speed)*(1.25 if on_road else 1.0)
		var step := person.global_position.move_toward(p,maxf(.12,crossing_speed*actor_dt))
		# Always sweep the actual next step; the longer preview only needs
		# refreshing when the waypoint changes or every quarter second.
		var preview_due := int(agent.get("preview_index",-1))!=index or float(agent.get("preview_wait",0.0))<=0.0
		agent.preview_wait = float(agent.get("preview_wait",0.0))-actor_dt
		var route_clear := true
		if preview_due:
			agent.preview_index = index
			agent.preview_wait = .25
			route_clear = person.global_position.distance_to(p)<=.12 or _clear(person.global_position,p)
		if not world.pedestrian_space_clear(person,step):
			# Try a small checked sidestep, without walking through others
			# or leaving a portal for the roadway.
			var heading := (p-person.global_position).normalized()
			var side := Vector3(-heading.z,0,heading.x)
			var moved := false
			for direction in [-1.0,1.0]:
				var candidate := step+side*float(direction)*minf(.18,float(agent.speed)*actor_dt)
				if world.street_geometry.point_on_road(candidate) and not world.street_geometry.point_on_road(person.global_position): continue
				if not world.pedestrian_space_clear(person,candidate) or not world.pedestrian_segment_clear(person.global_position,candidate): continue
				person.walk_to(candidate,actor_dt,float(agent.speed))
				moved = true
				break
			if moved:
				agent.people_wait = 0.0
			else:
				person.animate(actor_dt,false)
				agent.people_wait = float(agent.get("people_wait",0.0))+actor_dt
				if float(agent.people_wait)>(.5 if on_road else 2.0):
					agent.people_wait = 0.0
					if not on_road or not _leave_road(agent): _choose_route(agent,true)
			continue
		agent.people_wait = 0.0
		if not world.pedestrian_segment_clear(person.global_position,step) or not route_clear:
			person.animate(actor_dt,false)
			agent["blocked_time"] = float(agent.get("blocked_time",0.0))+actor_dt
			if float(agent.blocked_time)>=.65:
				agent.blocked_time = 0.0
				var from_id := -1
				var to_id := graph.get_closest_point(p)
				if index>0: from_id = graph.get_closest_point(path[index-1])
				var disconnected := from_id>0 and to_id>0 and from_id!=to_id and graph.are_points_connected(from_id,to_id)
				if disconnected: graph.disconnect_points(from_id,to_id,true)
				_choose_route(agent)
				if disconnected: graph.connect_points(from_id,to_id,true)
			continue
		agent["blocked_time"] = 0.0
		if person.walk_to(p,actor_dt,crossing_speed):
			agent.index = index+1

# Small, independently checked local sidewalk paths keep streets populated
# during the distributed city graph build. Never create fake human meshes,
# move narrative actors, or use the carriageway as a spawn point.
func _local_has_model(person: Node3D) -> bool:
	for child in person.get_children():
		if child.is_in_group("mycity_humanoid_visuals") and bool(child.get("initialized")): return true
	return false

func _tick_local_population(delta: float) -> void:
	if not ambient_population_enabled: return
	var camera := get_viewport().get_camera_3d()
	if camera==null or camera.global_position.y>70.0 or world.get_parent().ambient_city_suspended(): return
	var focus := camera.global_position
	local_clock += delta
	if local_clock<.16: return
	var dt := minf(local_clock,.30)
	local_clock = 0.0
	var normal_near := 0
	for agent in walkers:
		var actor: Node3D = agent.node
		if is_instance_valid(actor) and actor.is_visible_in_tree() and actor.global_position.distance_to(focus)<38.0 and _local_has_model(actor):
			normal_near += 1
	for i in range(local_walkers.size()-1,-1,-1):
		var entry: Dictionary = local_walkers[i]
		var person: Person = entry.node
		if not is_instance_valid(person):
			local_walkers.remove_at(i)
			continue
		var distance := person.global_position.distance_to(focus)
		if distance>62.0 or (distance>27.0 and normal_near+local_walkers.size()>LOCAL_WALKER_LIMIT):
			person.queue_free()
			local_walkers.remove_at(i)
			continue
		if person.conversation_active(dt): continue
		if float(entry.pause)>0.0:
			entry.pause = maxf(0.0,float(entry.pause)-dt)
			person.animate(dt,false)
			continue
		var target: Vector3 = entry.b if bool(entry.forward) else entry.a
		var next := person.global_position.move_toward(target,1.10*dt)
		if _road_point(next) or not world.pedestrian_space_clear(person,next) or not world.pedestrian_segment_clear(person.global_position,next):
			person.animate(dt,false)
			entry.pause = 1.0
			entry.forward = not bool(entry.forward)
			continue
		if person.walk_to(target,dt,1.10):
			entry.forward = not bool(entry.forward)
			entry.pause = 2.0+float(posmod(person.style_id,4))
	local_report_clock += dt
	if local_report_clock>=5.0 and preload("res://runtime_log.gd").diagnostics():
		local_report_clock = 0.0
		var real_count := 0
		for entry in local_walkers:
			if is_instance_valid(entry.node) and _local_has_model(entry.node): real_count += 1
		print("MyCity PEATONES | red=",initialized," | normales=",walkers.size()," | locales=",local_walkers.size()," | modelos locales=",real_count," | normales visibles cerca=",normal_near)
	if normal_near+local_walkers.size()>=LOCAL_WALKER_LIMIT: return
	_spawn_local_walker(focus)

func _spawn_local_walker(focus: Vector3) -> void:
	var candidates: Array = []
	for edge in world.geography.roads_near(focus,44.0):
		if not bool(edge.driveable): continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var length := a.distance_to(b)
		if length<3.4: continue
		var direction := (b-a).normalized()
		var right := Vector3(-direction.z,0,direction.x)
		var along := clampf((focus-a).dot(direction),1.7,length-1.7)
		for side in [-1.0,1.0]:
			for shift in [0.0,-5.0,5.0,-10.0,10.0]:
				var at := clampf(along+float(shift),1.7,length-1.7)
				for offset in [1.05,1.65,.70,2.15]:
					var p := a+direction*at+right*float(side)*(float(edge.width)*.5+float(offset))
					var distance := p.distance_to(focus)
					if distance<7.0 or distance>36.0: continue
					candidates.append({"p":p,"direction":direction,"distance":distance,"run":minf(3.2,minf(at,length-at))})
	candidates.sort_custom(func(a,b): return float(a.distance)<float(b.distance))
	var scanned := 0
	var checked: Dictionary = {}
	for candidate in candidates:
		var p: Vector3 = candidate.p
		var crowded := false
		for entry in local_walkers:
			if is_instance_valid(entry.node) and entry.node.global_position.distance_to(p)<5.0:
				crowded = true
				break
		if crowded or not world.pedestrian_space_clear(null,p,1.2,false) or _road_point(p): continue
		var cell := Vector2i(roundi(p.x*2.0),roundi(p.z*2.0))
		if checked.has(cell): continue
		checked[cell] = true
		scanned += 1
		if scanned>48: break
		var direction: Vector3 = candidate.direction
		var run: float = candidate.run
		var ga := _ground(p-direction*run)
		var gb := _ground(p+direction*run)
		var gp := _ground(p)
		if ga.is_empty() or gb.is_empty() or gp.is_empty(): continue
		var a: Vector3 = ga.p
		var b: Vector3 = gb.p
		var center: Vector3 = gp.p
		if _road_point(a) or _road_point(b) or _road_point(a.lerp(b,.5)): continue
		if not _clear(a,b) or not world.pedestrian_segment_clear(a,b): continue
		local_serial += 1
		var person := Person.new()
		add_child(person)
		person.setup(local_serial,false,true)
		person.global_position = center
		person.rotation.y = atan2(direction.x,direction.z)
		local_walkers.append({"node":person,"a":a,"b":b,"forward":true,"pause":0.0})
		var loader: Variant = load("res://city_human_visual.gd")
		if loader!=null: loader.watch(person)
		return
