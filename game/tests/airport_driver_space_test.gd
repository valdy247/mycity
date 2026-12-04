extends SceneTree
const Airport = preload("res://airport.gd")
const Person = preload("res://street_person.gd")

class MinimalAirport extends Airport:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _physics_process(_delta: float) -> void: pass

var failures := 0

func _check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL airport driver space: ",message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var airport := MinimalAirport.new()
	root.add_child(airport)
	airport.driver = Person.new()
	airport.add_child(airport.driver)
	airport.taxi = Node3D.new()
	airport.add_child(airport.taxi)
	airport.player = CharacterBody3D.new()
	airport.add_child(airport.player)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = .29
	shape.height = 1.74
	collision.shape = shape
	airport.player.add_child(collision)
	airport.message = Label.new()
	airport.add_child(airport.message)
	var floor := StaticBody3D.new()
	airport.add_child(floor)
	var floor_collision := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(20,.2,20)
	floor_collision.shape = floor_shape
	floor_collision.position.y = -.1
	floor.add_child(floor_collision)
	airport._make_driver_personal_space()
	airport.player.position = Vector3(0,.88,-1.5)
	await physics_frame
	await physics_frame
	for i in range(45):
		airport.player.velocity = Vector3(0,-.1,4)
		airport.player.move_and_slide()
		await physics_frame
	var separation := Vector2(airport.player.position.x,airport.player.position.z).length()
	_check(separation>.56 and separation<.75,"player capsule stops at the driver's body")
	var route: Array[Vector3] = [Vector3(0,0,-2)]
	airport.player.position = Vector3(0,.88,-1)
	var original := airport.driver.position
	_check(airport._driver_walk_route(route,0,1.0)==0 and airport.driver.position==original,"swept route cannot cross player even with a large delta")
	for i in range(40): airport._driver_walk_route(route,0,.02)
	_check(airport.message.text.contains("Deja espacio al chofer"),"blocked route explains how to resume")
	airport.player.position = Vector3(3,.88,0)
	var index := 0
	for i in range(150): index = airport._driver_walk_route(route,index,.02)
	_check(index==1 and airport.driver.position.distance_to(route[0])<.01,"driver reaches trunk after player clears the route")
	var returning: Array[Vector3] = [Vector3(0,0,-2),Vector3(0,0,.30)]
	airport.player.position = Vector3(0,.88,-.7)
	index = 0
	for i in range(100): index = airport._driver_walk_route(returning,index,.02)
	_check(index==1,"blocked return waits without finishing the driver's route")
	airport.player.position = Vector3(3,.88,0)
	for i in range(200): index = airport._driver_walk_route(returning,index,.02)
	_check(index==2,"return route resumes after the player steps aside")
	airport.camera = Camera3D.new()
	airport.player.add_child(airport.camera)
	airport.door = Node3D.new()
	airport.opposite_door = Node3D.new()
	airport.taxi.add_child(airport.door)
	airport.taxi.add_child(airport.opposite_door)
	airport.mission_panel = PanelContainer.new()
	airport.prompt = Label.new()
	airport.dialogue = Label.new()
	airport.marker = Node3D.new()
	airport.cinema_fade = ColorRect.new()
	for item in [airport.mission_panel,airport.prompt,airport.dialogue,airport.marker,airport.cinema_fade]: airport.add_child(item)
	airport._seat_player(false)
	_check(airport.driver_personal_space.collision_layer==0,"seating disables outdoor driver collision before reparenting")
	_check(airport.driver.get_parent()==airport.taxi,"driver is seated in taxi without a mission skip")
	_check(airport.progress.stage==0,"personal space never advances mission progress")
	airport.free()
	if failures==0: print("Airport driver: physical separation, blocked swept route, trunk/return resume and seated collision disable: PASS")
	quit(0 if failures==0 else 1)
