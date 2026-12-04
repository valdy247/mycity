extends SceneTree
const Main = preload("res://main.gd")
const Carlos = preload("res://carlos_mission.gd")
const Roof = preload("res://carlos_rooftop.gd")
const Care = preload("res://carlos_care.gd")
const World = preload("res://cuba_world.gd")
var failures := 0
class Minimal extends Main:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _physics_process(_delta: float) -> void: pass
class CountWorld extends World:
	var ticks := 0
	func tick(_delta: float) -> void: ticks += 1

func check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL interior pause: ",label)

func _initialize() -> void: run.call_deferred()
func run() -> void:
	var game := Minimal.new()
	root.add_child(game)
	var world := CountWorld.new()
	game.add_child(world)
	game.city_world = world
	game.cuba_world = world
	var mission := Carlos.new()
	game.add_child(mission)
	game.carlos_mission = mission
	var roof := Roof.new()
	mission.add_child(roof)
	mission.rooftop = roof
	roof.data = {"care":"none"}
	roof.care = Care.new(roof)
	roof.active = true
	game._tick_outdoor_free_play(.1)
	check(world.ticks==1 and not game.ambient_city_suspended(),"rooftop continues outside simulation")
	for phase in ["triage","market","delivery","handoff","observation","discharge"]:
		roof.data.care = phase
		game._tick_outdoor_free_play(.1)
		check(world.ticks==1 and game.ambient_city_suspended(),"ward pauses city during "+phase)
	roof.active = false
	roof.data.care = "travelling"
	game._tick_outdoor_free_play(.1)
	check(world.ticks==2 and not game.ambient_city_suspended(),"travel restores city")
	mission.inside = true
	game._tick_outdoor_free_play(.1)
	check(world.ticks==2,"painting interior pauses city")
	mission.inside = false
	roof.data.care = "recovered"
	game._tick_outdoor_free_play(.1)
	check(world.ticks==3,"leaving interior resumes city immediately")
	game.free()
	print("Carlos interior city pause: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
