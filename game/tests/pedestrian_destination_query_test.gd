extends SceneTree
const Pedestrians = preload("res://monte_pedestrians.gd")
const Person = preload("res://street_person.gd")
var failures := 0

class QueryRouter extends Pedestrians:
	var availability_checks := 0
	var road_checks := 0
	func _nearest(p: Vector3,_radius: float) -> int:
		return graph.get_closest_point(p)
	func _road_point(_p: Vector3) -> bool:
		road_checks += 1
		return false
	func _destination_available(id: int,actor: Person) -> bool:
		availability_checks += 1
		return super._destination_available(id,actor)

func _initialize() -> void:
	var folder := OS.get_user_data_dir().replace("\\","/")
	if not folder.contains("/MyCityReview/") or folder.ends_with("/AirportPlaythrough"):
		printerr("DESTINATION QUERY REFUSED: use an isolated MyCityReview profile")
		quit(1)
		return
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL pedestrian destination queries: ",label)

func _nearby(router: Pedestrians,p: Vector3,radius: float) -> Array:
	if router.has_method("_destinations_near"):
		return router.call("_destinations_near",p,radius)
	return router.destinations

func _exact_ids(router: Pedestrians,rows: Array,p: Vector3,radius: float) -> Array:
	var ids: Array = []
	for row in rows:
		if router.graph.get_point_position(int(row.id)).distance_to(p)<=radius:
			ids.append(int(row.id))
	return ids

func _check_invalidation(router: Pedestrians) -> void:
	if not router.has_method("_destinations_near"): return
	var original: Array = router.destinations.duplicate()
	router.graph.add_point(5000,Vector3(.25,0,.25),1.0)
	router.destinations.append({"id":5000,"kind":"home","door":true})
	_check(_exact_ids(router,_nearby(router,Vector3.ZERO,1.0),Vector3.ZERO,1.0).has(5000),"appended destinations rebuild the index automatically")
	router.destinations.pop_back()
	router.graph.remove_point(5000)
	_check(not _exact_ids(router,_nearby(router,Vector3.ZERO,1.0),Vector3.ZERO,1.0).has(5000),"removed destinations cannot remain in the index")
	router.destinations = []
	_check(_nearby(router,Vector3.ZERO,58.0).is_empty(),"cleared destinations return no stale entries")
	router.destinations = original.duplicate()
	router.destinations.reverse()
	router.call("_invalidate_destination_index")
	_check(_exact_ids(router,_nearby(router,Vector3.ZERO,45.0),Vector3.ZERO,45.0)==_exact_ids(router,router.destinations,Vector3.ZERO,45.0),"explicit invalidation preserves changed destination order")
	router.destinations = original
	router.call("_invalidate_destination_index")
	var old_graph := router.graph
	var replacement := AStar3D.new()
	for id in old_graph.get_point_ids(): replacement.add_point(id,old_graph.get_point_position(id)+Vector3(400,0,400),1.0)
	router.graph = replacement
	_check(_exact_ids(router,_nearby(router,Vector3.ZERO,45.0),Vector3.ZERO,45.0).is_empty(),"same-sized replacement graph invalidates cached positions")
	router.graph = old_graph
	var old_position := router.graph.get_point_position(1)
	router.graph.set_point_position(1,Vector3.ZERO)
	router.call("_invalidate_destination_index")
	_check(_exact_ids(router,_nearby(router,Vector3.ZERO,1.0),Vector3.ZERO,1.0).has(1),"in-place graph edits support explicit index invalidation")
	router.graph.set_point_position(1,old_position)
	router.call("_invalidate_destination_index")

func _measure_queries(router: Pedestrians) -> void:
	var total_rows := 0
	var matches := 0
	var started := Time.get_ticks_usec()
	for i in range(120):
		var p := Vector3((i%9-4)*13.0,0,(i%7-3)*11.0)
		var radius := 45.0 if i%2==0 else 58.0
		var rows := _nearby(router,p,radius)
		total_rows += rows.size()
		matches += _exact_ids(router,rows,p,radius).size()
	print("PEDESTRIAN QUERY BENCH | samples=120 | total_us=",Time.get_ticks_usec()-started," | candidate_rows=",total_rows," | exact_matches=",matches)

func _run() -> void:
	var router := QueryRouter.new()
	root.add_child(router)
	const WIDTH := 64
	for z in range(WIDTH):
		for x in range(WIDTH):
			var id := z*WIDTH+x+1
			var p := Vector3((x-32)*4,0,(z-32)*4)
			router.graph.add_point(id,p,1.0)
			router.destinations.append({"id":id,"kind":"home","door":true})
			if x>0: router.graph.connect_points(id,id-1)
			if z>0: router.graph.connect_points(id,id-WIDTH)
	for i in range(30):
		var person := Person.new()
		router.add_child(person)
		person.style_id = 201+i
		person.position = Vector3((i%6-3)*6,0,(i/6-2)*7)
		router.walkers.append({"node":person,"path":PackedVector3Array(),"index":0,"destination":{},"pause":0.0,"speed":1.2})
	for origin in [Vector3.ZERO,Vector3(-31.9,0,16.1),Vector3(119,0,-123),Vector3(400,0,400)]:
		for radius in [0.0,4.0,45.0,58.0]:
			var expected := _exact_ids(router,router.destinations,origin,radius)
			var actual := _exact_ids(router,_nearby(router,origin,radius),origin,radius)
			_check(actual==expected,"query preserves exact destinations and original order at %s radius %.1f" % [origin,radius])
	_check_invalidation(router)
	_measure_queries(router)
	# Same seed, actors, graph and route demand before and after optimization.
	# Record the selected IDs as a reproducible behavior fingerprint.
	seed(41031)
	var selected: Array = []
	var samples: Array[int] = []
	var successes := 0
	for i in range(60):
		var agent: Dictionary = router.walkers[i%router.walkers.size()]
		var started := Time.get_ticks_usec()
		var found := router._choose_route(agent,true)
		samples.append(Time.get_ticks_usec()-started)
		if found:
			successes += 1
			selected.append(int(agent.destination.id))
			_check(agent.path.size()>=2,"selected route contains real connected graph points")
			_check(String(agent.destination.kind)!="bus","force_non_bus remains respected")
			_check(float(agent.pause)==0.0,"route selection does not pause the actor")
	_check(successes==60,"all existing actors retain a valid destination")
	var total := 0
	for value in samples: total += value
	samples.sort()
	print("PEDESTRIAN ROUTE BENCH | destinations=",router.destinations.size()," | walkers=",router.walkers.size()," | samples=",samples.size()," | mean_us=",float(total)/samples.size()," | p95_us=",samples[56]," | max_us=",samples.back()," | availability_checks=",router.availability_checks," | road_checks=",router.road_checks," | selected=",selected)
	router.free()
	print("Pedestrian destination queries: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
