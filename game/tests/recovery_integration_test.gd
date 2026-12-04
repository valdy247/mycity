extends SceneTree
const Main = preload("res://main.gd")
const World = preload("res://cuba_world.gd")
const Home = preload("res://home_garage.gd")
var failures := 0
class Fixture extends Main:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _physics_process(_delta: float) -> void: pass
	func _apply_camera_mode() -> void: pass
	func _update_visual_lighting(_force: bool=false) -> void: pass
	func _update_hud() -> void: pass
	func gameplay_input() -> bool: return true
	func touch_blocked() -> bool: return false
func _initialize() -> void: _run.call_deferred()
func check(value: bool,label: String) -> void:
	if not value:
		failures += 1
		printerr("FAIL recovery integration: ",label)
func _run() -> void:
	var game := Fixture.new()
	root.add_child(game)
	game.player = CharacterBody3D.new()
	game.add_child(game.player)
	game.player.position = Vector3(100,1,100)
	game.player_shape = CollisionShape3D.new()
	game.player_shape.shape = CapsuleShape3D.new()
	game.player.add_child(game.player_shape)
	game.player.collision_layer = 2
	game.player.collision_mask = 1
	game.pivot = Node3D.new()
	game.add_child(game.pivot)
	game.play_camera = Camera3D.new()
	game.add_child(game.play_camera)
	game.play_camera.position = Vector3(5,2,10)
	game.cuba_world = World.new()
	game.add_child(game.cuba_world)
	game.cuba_world.set_process(false)
	var poly := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,5),Vector2(0,5)])
	var record := {"id":"fixture-osm","poly":poly,"height":6.0,"name":"Selected house","district_profile":"columns"}
	game.cuba_world.editable_buildings[record.id] = record
	game.cuba_world.geography._index(game.cuba_world.geography.footprint_cells,Vector3.ZERO,Vector3(10,0,5),record)
	var body := StaticBody3D.new()
	game.cuba_world.add_child(body)
	body.position = Vector3(5,3,2.5)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10,6,5)
	collider.shape = box
	body.add_child(collider)
	await physics_frame
	await physics_frame
	var selected := game._selected_building_report()
	check(selected.get("id","")=="fixture-osm","ray identifies the aimed OSM house")
	var gps := game.cuba_world.geography.unproject(Vector3(5,2,5))
	check(absf(float(selected.get("lat",0.0))-float(gps.lat))<.000001 and absf(float(selected.get("lon",0.0))-float(gps.lon))<.000001,"GPS comes from the hit building, far from player")
	check(selected.get("architecture","")=="columns","architectural metadata survives")
	game._setup_building_reporter()
	var reporter := game.capture_reports
	game._setup_building_reporter()
	check(game.capture_reports==reporter,"only one capture/editor service is installed")
	check(reporter.allowed.call(),"outdoor reporter is active")
	game._toggle_building_reports()
	check(not reporter.allowed.call(),"F7 disables the shared reporter")
	game._toggle_building_reports()
	game._start_free_flight()
	check(game.free_flight and game.player.collision_layer==0 and game.player.collision_mask==0,"flight removes all player collisions")
	check(game._can_report_building(),"single reporter supports flight")
	game.player.position += Vector3(10,50,10)
	game.flight_return_requested = true
	game._finish_free_flight()
	check(game.player.position.is_equal_approx(Vector3(100,1,100)) and not game.free_flight,"R returns to takeoff")
	check(game.player.collision_layer==2 and game.player.collision_mask==1,"landing restores original collision masks")
	game.garage = Home.new()
	game.add_child(game.garage)
	game.garage.interior = Node3D.new()
	game.garage.add_child(game.garage.interior)
	game.garage.inside = false
	check(not game.garage.interior.visible,"elevated interior hidden outside and in flight")
	game.garage.inside = true
	check(game.garage.interior.visible and not game._can_report_building(),"entering shows interior and prevents capture during home actions")
	game.free()
	print("Recovery integration: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
