extends SceneTree
const Roof = preload("res://carlos_rooftop.gd")
const Ledger = preload("res://business_ledger.gd")
var failures := 0

class FakeBusiness extends RefCounted:
	var ledger = Ledger.new()
	var phone_ring = null
	var notices := 0
	var rewards := 0
	func _notify(_message: String) -> void: notices += 1
	func close() -> void: pass
	func modal_open() -> bool: return false
	func show_mission_reward(_amount: String,_description: String) -> void: rewards += 1

class FakeGarage extends RefCounted:
	var state := {"wheel_tutorial":true}
	func _free_hands() -> bool: return true
	func _set_waypoint(_at: Vector3,_title: String) -> void: pass

class FakeWorld extends RefCounted:
	var incident_services := {"hospital":Vector3(10,.06,12)}

class FakeDaniel extends RefCounted:
	func completed() -> bool: return true

class FakeGame extends Node3D:
	var garage = FakeGarage.new()
	var daniel_mission = FakeDaniel.new()
	var player: CharacterBody3D
	var first_person := false
	var driving := false
	var camera_refreshes := 0
	func _apply_camera_mode() -> void: camera_refreshes += 1

class FakeHost extends RefCounted:
	var game
	var business
	var world = FakeWorld.new()
	func _stage() -> int: return 5

class ProbeRoof extends Roof:
	var forced_action := ""
	var stair_focus := false
	func _free_outside() -> bool: return true
	func _find_roof() -> void: pass
	func _place_visual(_i: int) -> void: pass
	func _refresh_guide() -> void: pass
	func _lintel() -> void: pass
	func _aim(point: Vector3,_extent: Vector3,_reach: float = 3.0) -> bool:
		return stair_focus and point.is_equal_approx(STAIR+Vector3.UP*.3)
	func action_text() -> String:
		return forced_action if not forced_action.is_empty() else super.action_text()

func _check(ok: bool,label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL Carlos rooftop: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var slots := Roof.plan()
	var okay := not slots.is_empty()
	var last_row := -1
	for slot in slots:
		var p: Vector3 = slot.p
		var size: Vector3 = slot.size
		var row := int(slot.row)
		if row<last_row or size.x<=0 or absf(p.x)+size.x*.5>Roof.WIDTH*.5+.01: okay = false
		if row>=4 and row<=8 and absf(p.x)<.6+size.x*.5-.005: okay = false
		if row==9 and absf(p.x)<1.0+size.x*.5-.005: okay = false
		last_row = row
	_check(okay,"masonry plan preserves positive staggered blocks and the window/lintel opening")
	var game := FakeGame.new()
	root.add_child(game)
	game.player = CharacterBody3D.new()
	game.add_child(game.player)
	var business := FakeBusiness.new()
	business.ledger.persistence_enabled = false
	business.ledger.cash = 1000
	var host := FakeHost.new()
	host.game = game
	host.business = business
	var mission := ProbeRoof.new()
	game.add_child(mission)
	mission.setup(host)
	mission.call_time = Roof.CALL_DELAY-.1
	mission.tick(.2)
	_check(mission.phase()=="offered" and business.ledger.messages.size()==1 and business.notices==1,"entry reaches the real offer and notification from the locked phase")
	mission.tick(60.0)
	_check(business.ledger.messages.size()==1,"offer is not sent twice")
	mission._accept()
	_check(mission.phase()=="accepted" and mission.count()==0 and not bool(mission.data.window),"acceptance starts an untouched construction job")
	mission.active = true
	mission.data.placed = slots.size()
	mission.data.window = true
	mission.data.care = "recovered"
	mission.forced_action = "[E] Cobrar a Carlos"
	mission.interact()
	mission.interact()
	_check(mission.phase()=="done" and business.ledger.cash==1000+Roof.PAY and business.ledger.revenue==Roof.PAY and business.rewards==1,"completion pays exactly once even with repeated interaction")
	mission.forced_action = ""
	mission.stair_focus = true
	mission.held = "window"
	_check(mission.action_text()=="[E] Bajar por la escalera","carried material does not hide the staircase action")
	mission.roof = Node3D.new()
	mission.add_child(mission.roof)
	mission.held_mesh = MeshInstance3D.new()
	mission.roof.add_child(mission.held_mesh)
	mission.window_stack = Node3D.new()
	mission.roof.add_child(mission.window_stack)
	mission.entrance = {"p":Vector3(3,.06,4)}
	mission.previous_first = true
	mission.leave()
	_check(not mission.active and mission.held.is_empty() and mission.held_mesh==null and mission.roof==null,"leaving returns the carried preview material and releases the temporary roof")
	_check(game.player.global_position.is_equal_approx(Vector3(3,.92,4)) and game.first_person and game.camera_refreshes==1,"leaving restores the player at the entrance and the prior camera mode")
	_check(mission.count()==slots.size() and mission.phase()=="done","leaving preserves the completed construction state")
	mission.data.care = "market"
	var cash_before: int = business.ledger.cash
	mission.care._buy_supplies()
	mission.care._buy_supplies()
	_check(business.ledger.cash==cash_before-180 and mission.care.state()=="delivery","market order is charged once")
	mission.data.care = "market"
	mission.data.supplies_paid = false
	business.ledger.cash = 0
	mission.care._buy_supplies()
	_check(mission.care.state()=="market" and business.ledger.cash==0,"insufficient cash cannot create a paid order")
	mission.care._borrow_supplies()
	_check(mission.care.state()=="delivery" and business.ledger.cash==0,"neighbor can advance supplies without negative wallet")
	game.free()
	print("Carlos rooftop geometry and lifecycle: ","PASS" if failures==0 else "FAIL"," · ",slots.size()," blocks · failures=",failures)
	quit(0 if failures==0 else 1)
