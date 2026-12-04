extends SceneTree
const World = preload("res://cuba_world.gd")
const Pedestrians = preload("res://monte_pedestrians.gd")
const Buses = preload("res://urban_buses.gd")
var failures := 0

class CityHost extends Node:
	func ambient_city_suspended() -> bool:
		return false

class TestWorld extends World:
	func pedestrian_segment_clear(_a: Vector3,_b: Vector3) -> bool:
		return true

class TestRouter extends Pedestrians:
	var populate_calls := 0
	func _ground(p: Vector3) -> Dictionary:
		return {"p":p}
	func _clear(_a: Vector3,_b: Vector3) -> bool:
		return true
	func _nearest(_p: Vector3,_radius: float) -> int:
		# Deterministic costly destination work exposes an unsliced tail.
		var until := Time.get_ticks_usec()+250
		while Time.get_ticks_usec()<until:
			pass
		return 1
	func _populate() -> void:
		populate_calls += 1

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func _run() -> void:
	var host := CityHost.new()
	var world := TestWorld.new()
	var router := TestRouter.new()
	var buses := Buses.new()
	root.add_child(host)
	host.add_child(world)
	host.add_child(router)
	host.add_child(buses)
	router.setup(world,buses)
	var first := router._add(Vector3.ZERO,1.0)
	var second := router._add(Vector3(1,0,0),1.0)
	router.graph.connect_points(first,second)
	router.destinations.append({"id":first,"kind":"home"})
	for i in range(48):
		world.commerce_sites.append({"id":"shop_%d" % i,"kind":"food","entrance":Vector3(0,0,2+i*.7)})
	for i in range(48):
		buses.stops.append({"wait":Vector3(1,0,0)})
	router.building_graph = true
	await router._build()
	_check(router.initialized and not router.building_graph,"build completes before exposing the graph")
	_check(router.commerce_destinations.size()==48,"all commerce destinations survive yielding")
	_check(router.destinations.size()==97 and router.home_destinations.size()==1,"home, commerce and bus destinations remain complete")
	for i in range(48):
		_check(String(router.commerce_destinations[i].site)=="shop_%d" % i,"commerce order remains stable")
		_check(bool(buses.stops[i].get("pedestrian_managed",false)),"bus stop ownership remains registered")
	_check(buses.alight_handler==Callable(router,"accept_alighting") and buses.resident_release_handler==Callable(router,"release_resident"),"bus release callbacks remain intact")
	_check(router.populate_calls==1,"initial population runs exactly once")
	for phase in ["commerce","bus_stops"]:
		var stats: Dictionary = router.build_phase_stats[phase]
		_check(int(stats.yields)>0,"expensive %s work yields to physics frames" % phase)
		_check(float(stats.wall_ms)>float(stats.work_ms),"%s work metric excludes yielded frames" % phase)
		_check(float(stats.max_block_ms)<float(stats.work_ms),"%s work is split across multiple blocks" % phase)
	_check(router.build_phase_stats.has("populate") and router.build_phase.is_empty(),"profiling covers population and closes cleanly")
	host.free()
	print("MyCity pedestrian build slicing: ","PASS" if failures==0 else "FAIL"," | failures: ",failures)
	quit(0 if failures==0 else 1)
