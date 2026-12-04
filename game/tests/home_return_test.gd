extends SceneTree
const Main = preload("res://main.gd")
const Home = preload("res://home_garage.gd")
const Arrival = preload("res://arrival_story.gd")
const Investment = preload("res://investment_story.gd")

class MinimalGame extends Main:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _physics_process(_delta: float) -> void: pass
	func _update_hud() -> void: pass
	func _apply_camera_mode() -> void: pass

class ActiveStory extends Arrival:
	func active() -> bool: return true
	func cinematic() -> bool: return false

class Notices extends RefCounted:
	var message := ""
	func _notify(value: String) -> void: message = value

class TestHome extends Home:
	var saves := 0
	var wall_attempts := 0
	var furniture_restored := ""
	var requested_food_action := ""
	func _save() -> void: saves += 1
	func _refresh_carried() -> void: pass
	func _refresh_tools() -> void:
		if is_instance_valid(resting_broom): resting_broom.visible = String(state.paint_tool)!="broom"
	func _refresh_furniture(id: String) -> void: furniture_restored = id
	func _refresh_paint_station() -> void: pass
	func _refresh_rice_visuals(_update_lid: bool = true) -> void: pass
	func _refresh_home_food() -> void: pass
	func _refresh_coffee_machine() -> void: pass
	func _refresh_waste() -> void: pass
	func _home_food_action() -> String: return requested_food_action
	func _place_broom_at_wall() -> bool:
		wall_attempts += 1
		return false

var failures := 0

func _check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL home return: ",message)

func _key(code: Key,physical: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = true
	if physical: event.physical_keycode = code
	else: event.keycode = code
	return event

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := MinimalGame.new()
	root.add_child(game)
	var home := TestHome.new()
	game.add_child(home)
	game.garage = home
	home.game = game
	home.business = Notices.new()
	home.state = {"paint_tool":"broom","paint_carry":"","paint_stock":{"azul":120},"paint_active":"","paint_charge":0,"part":"","inventory":{"moto:wheel_a":2},"held_furniture":"","furniture":{"mesa":{"p":[-3.1,0,.8],"removed":false}},"rice_recipe":{"hand":"","stock":{"arroz":9}},"home_food":{"hand":"","stock":{"carne":6},"plate":[],"plate_dirty":false,"table_plate":["arroz"],"table_used_plate":true},"coffee_machine":{"rag_held":false,"replacement":false,"phase":"missing","dirty":2},"waste_hand":{},"waste_items":[],"waste_overflow":[],"broom_placement":{"position":[2.0,.05,3.0],"yaw":.7}}
	home.resting_broom = Node3D.new()
	home.add_child(home.resting_broom)
	home.resting_broom.position = Vector3(2.0,.05,3.0)
	home.resting_broom.hide()
	var original_pose := home.resting_broom.transform
	for indoors in [true,false]:
		home.inside = indoors
		home.state.paint_tool = "broom"
		_check(home.return_home_tool(),"broom can be returned inside and outside")
		_check(home.state.paint_tool.is_empty() and home.resting_broom.visible,"return releases hands and restores visible broom")
		_check(home.wall_attempts==0 and home.resting_broom.transform==original_pose,"return uses saved resting position without requiring a wall")
	_check(home.state.broom_placement.position==[2.0,.05,3.0],"broom saved placement is retained")
	var story := ActiveStory.new()
	game.add_child(story)
	game.arrival_story = story
	story.phase = "morning"
	story.carry = -1
	home.state.paint_tool = "brush"
	game.cargo_requested = true
	game._input(_key(KEY_G,true))
	_check(home.state.paint_tool.is_empty() and not game.cargo_requested,"physical G reaches household return before Chapter 1 consumes it")
	home.state.paint_tool = "broom"
	game._input(_key(KEY_X))
	_check(home.state.paint_tool.is_empty(),"X remains a tool-return alias in Chapter 1")
	story.carry = 0
	home.state.paint_tool = "broom"
	_check(not game._home_return_input(_key(KEY_G)) and story.carry==0 and home.state.paint_tool=="broom","suitcase checkpoint keeps exclusive cargo ownership")
	story.carry = -1
	var investment := Investment.new()
	story.add_child(investment)
	story.investment = investment
	investment.phase = "clean"
	_check(game._home_return_input(_key(KEY_G)) and home.state.paint_tool=="broom" and investment.phase=="clean","required sweeping cannot be bypassed with G")
	investment.phase = "unload"
	investment.carry = "aceite"
	_check(not game._home_return_input(_key(KEY_G)) and investment.carry=="aceite","mission delivery remains protected")
	investment.carry = ""
	investment.carry_table = true
	_check(not game._home_return_input(_key(KEY_X)) and investment.carry_table,"mission table remains protected")
	investment.carry_table = false
	home.state.paint_tool = ""
	_check(not game._home_return_input(_key(KEY_G)),"empty hands leave G available to the existing vehicle handler")
	home.state.held_furniture = "mesa"
	var original_furniture: Dictionary = home.state.furniture.duplicate(true)
	_check(home.return_home_item() and home.furniture_restored=="mesa" and home.state.held_furniture.is_empty(),"carried furniture returns home")
	_check(home.state.furniture==original_furniture,"furniture returns to its saved position without losing layout")
	home.state.part = "moto:wheel_a"
	home.return_home_item()
	_check(home.state.part.is_empty() and home.state.inventory["moto:wheel_a"]==3,"paid vehicle part returns to inventory exactly once")
	home.state.paint_carry = "azul"
	home.return_home_item()
	_check(home.state.paint_stock.azul==420 and home.state.paint_carry.is_empty(),"carried paint returns to its station without loss")
	home.state.rice_recipe.hand = "arroz"
	home.return_home_item()
	_check(home.state.rice_recipe.hand.is_empty() and home.state.rice_recipe.stock.arroz==9,"unused rice returns without changing stock")
	home.state.home_food.hand = "carne"
	home.return_home_item()
	_check(home.state.home_food.hand.is_empty() and home.state.home_food.stock.carne==6,"raw food returns without changing stock")
	home.state.home_food.hand = "plato"
	home.state.home_food.plate = ["arroz","carne"]
	home.state.home_food.plate_dirty = true
	home.return_home_item()
	_check(home.state.home_food.hand.is_empty() and home.state.home_food.stored_plate.ingredients==["arroz","carne"] and home.state.home_food.stored_plate.dirty,"plate contents and dirt are retained while freeing hands")
	home.requested_food_action = "[E] Recoger plato guardado"
	home._home_food_interact()
	_check(home.state.home_food.plate==["arroz","carne"] and home.state.home_food.plate_dirty and home.state.home_food.stored_plate.is_empty(),"stored plate can be retrieved without cleaning or eating it")
	home.state.home_food.hand = ""
	home.state.coffee_machine.rag_held = true
	home.return_home_item()
	_check(not home.state.coffee_machine.rag_held and home.state.coffee_machine.dirty==2,"returning rag does not clean the kitchen")
	home.state.coffee_machine.replacement = true
	home.return_home_item()
	_check(not home.state.coffee_machine.replacement and home.state.coffee_machine.replacement_stored and home.state.coffee_machine.phase=="missing","bought replacement is kept without installing it or skipping cleaning")
	var rubbish := {"kind":"paint_can","volume":3,"color":"azul"}
	home.state.waste_hand = rubbish.duplicate(true)
	home.return_home_item()
	_check(home.state.waste_hand.is_empty() and home.state.waste_overflow==[rubbish],"rubbish is retained at home rather than destroyed")
	home.state.home_food.hand = "carne"
	home.home_food_busy = true
	home.return_home_item()
	_check(home.state.home_food.hand=="carne","return cannot interrupt an active food animation")
	game.free()
	if failures==0: print("Home return: G/X Chapter 1 routing, wall-free tool return, saved layout, inventory preservation and protected mission cargo: PASS")
	quit(0 if failures==0 else 1)
