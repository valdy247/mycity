extends SceneTree
const Airport = preload("res://airport.gd")
const Progress = preload("res://airport_progress.gd")
var failures := 0

class TestProgress extends Progress:
	var allow_save := true
	var save_calls := 0
	func save_game() -> bool:
		save_calls += 1
		return allow_save

class TestAirport extends Airport:
	var notices: Array[String] = []
	var sync_calls := 0
	func _ready() -> void: pass
	func _physics_process(_delta: float) -> void: pass
	func _notice(words: String) -> void: notices.append(words)
	func _refresh_objective() -> void: pass
	func _sync() -> void: sync_calls += 1
	func _airport_effect(_key: String,_db: float=-12.0,_channel: String="effects") -> void: pass

func _check(ok: bool,message: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL airport cart attach: ",message)

func _initialize() -> void:
	_run.call_deferred()

func _snapshot(progress) -> Array:
	return [progress.stage,progress.cart_attached,progress.checkpoint,progress.cart_position,progress.cart_angle,progress.first_bag,progress.ride_finished]

func _reset(airport: TestAirport,stage: int,blocked: bool,can_save: bool) -> void:
	var progress := TestProgress.new()
	progress.stage = stage
	progress.first_bag = 1
	progress.allow_save = can_save
	progress.checkpoint = Vector3(-.1759,.87084,-13.3303)
	progress.cart_position = Vector3(-.9776,.03,-14.237)
	progress.cart_angle = .35
	airport.progress = progress
	airport.player.position = progress.checkpoint
	airport.yaw = PI if blocked else 0.0
	airport.player.rotation.y = airport.yaw
	airport.cart.position = progress.cart_position
	airport.cart.rotation.y = progress.cart_angle
	airport.notices.clear()

func _run() -> void:
	var airport := TestAirport.new()
	root.add_child(airport)
	airport.player = CharacterBody3D.new()
	airport.add_child(airport.player)
	var player_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .29
	capsule.height = 1.74
	player_shape.shape = capsule
	airport.player.add_child(player_shape)
	airport.cart = Node3D.new()
	airport.add_child(airport.cart)
	var baggage: Array[Node3D] = [Node3D.new(),Node3D.new()]
	for bag in baggage: airport.cart.add_child(bag)
	# Small end of a conveyor: parked cart is clear, all three proposed
	# front positions overlap it when the player faces the belt (+Z).
	var belt := StaticBody3D.new()
	airport.add_child(belt)
	belt.position = Vector3(0,.5,-11)
	var belt_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5,1,3)
	belt_shape.shape = box
	belt.add_child(belt_shape)
	await physics_frame
	await process_frame
	_reset(airport,9,true,true)
	var before := _snapshot(airport.progress)
	var cart_before := airport.cart.global_transform
	_check(airport._cart_space_clear(airport.cart.global_position,airport.cart.global_basis),"parked loaded cart is physically clear")
	_check(airport._cart_push_pose().is_empty(),"all forward poses collide with conveyor")
	_check(airport.cart.global_transform.is_equal_approx(cart_before),"candidate query is read-only")
	airport._toggle_cart(true)
	_check(_snapshot(airport.progress)==before and airport.progress.save_calls==0,"blocked pickup does not attach, advance or save")
	_check(airport.cart.global_transform.is_equal_approx(cart_before),"blocked pickup does not teleport cart")
	_check(not airport.notices.is_empty() and airport.notices[-1].contains("Gírate"),"blocked pickup gives orientation guidance")
	for bag in baggage: _check(bag.get_parent()==airport.cart,"blocked pickup retains both physical bags")
	for id in [0,1]: _check(Progress.bag_location(airport.progress.stage,id,airport.progress.first_bag)=="cart","blocked pickup retains bag ownership")
	_reset(airport,9,false,true)
	_check(not airport._cart_push_pose().is_empty(),"turning away gives a free pose")
	airport._toggle_cart(true)
	_check(airport.progress.cart_attached and airport.progress.stage==9 and airport.progress.save_calls==1,"valid pickup commits once without advancing mission")
	_check(airport._cart_space_clear(airport.cart.global_position,airport.cart.global_basis),"committed pose is physically free")
	_check(airport.progress.cart_position.is_equal_approx(airport.cart.global_position),"saved pose equals visible pose")
	for id in [0,1]: _check(Progress.bag_location(9,id,airport.progress.first_bag)=="cart","valid pickup keeps both bags on trolley")
	_reset(airport,9,false,false)
	before = _snapshot(airport.progress)
	cart_before = airport.cart.global_transform
	airport._toggle_cart(true)
	_check(_snapshot(airport.progress)==before and airport.cart.global_transform.is_equal_approx(cart_before),"save failure rolls back ownership, checkpoint and actual cart pose")
	_check(airport.progress.save_calls==1,"failed pickup save attempted only once")
	for blocked in [true,false]:
		for can_save in [true,false]:
			_reset(airport,4,blocked,can_save)
			before = _snapshot(airport.progress)
			cart_before = airport.cart.global_transform
			var result := airport._advance("cart")
			var expected: bool = not blocked and can_save
			_check(result==expected,"optional first pickup handles collision and persistence")
			if expected:
				_check(airport.progress.stage==5 and airport.progress.cart_attached,"first pickup advances only after free pose and save")
				_check(airport._cart_space_clear(airport.cart.global_position,airport.cart.global_basis),"first pickup commits a clear pose")
			else:
				_check(_snapshot(airport.progress)==before and airport.cart.global_transform.is_equal_approx(cart_before),"failed first pickup is atomic")
	airport.free()
	if failures==0: print("Airport cart pickup: real conveyor collision, free-pose commit, both bag owners and save-failure rollback: PASS")
	quit(0 if failures==0 else 1)
