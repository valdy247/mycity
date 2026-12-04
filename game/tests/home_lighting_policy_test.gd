extends SceneTree
const Home = preload("res://home_garage.gd")
var failures := 0

class FixtureGame extends Node3D:
	var graphics_quality := 0
	var player: Node3D

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL home lighting policy: ",label)

func _shadowed(home: Home) -> Array:
	var result: Array = []
	for light in home.interior.find_children("*","Light3D",true,false):
		if light.visible and light.shadow_enabled: result.append(light)
	return result

func _run() -> void:
	var game := FixtureGame.new()
	root.add_child(game)
	game.player = Node3D.new()
	game.add_child(game.player)
	game.player.position = Vector3(-3,111,1)
	var home := Home.new()
	home.house_ultra = false
	game.add_child(home)
	home.game = game
	home.state = {"home_lights":{}}
	home.interior = Node3D.new()
	home.add_child(home.interior)
	home.interior.position = home.ROOM
	var specs := {"sala":Vector3(-3,2,1),"dormitorio":Vector3(-3,2,-4),"garaje":Vector3(3,2,1),"baño":Vector3(5,2,-4)}
	for room in specs:
		var light := OmniLight3D.new()
		home.interior.add_child(light)
		light.position = specs[room]
		light.light_energy = 1.1
		home._register_room_light(room,light)
	var fill := OmniLight3D.new()
	home.interior.add_child(fill)
	fill.position = Vector3(-2,2,4)
	fill.set_meta("no_home_shadow",true)
	home._register_room_light("sala",fill)
	for room in ["sala","dormitorio","garaje"]:
		var light := SpotLight3D.new()
		home.interior.add_child(light)
		light.position = specs[room]+Vector3(-2,0,0)
		var material := StandardMaterial3D.new()
		home.home_windows.append({"daylight_source":light,"pane_material":material,"window":true,"curtain":true,"room":room})
	for quality in [0,1,2]:
		game.graphics_quality = quality
		var ambient := home.update_home_lighting(1.0,true)
		_check(is_equal_approx(ambient,.009),"quality preserves original ambient")
		_check(_shadowed(home).size()==[2,4,7][quality],"profile has its expected shadow budget")
		_check(home.home_windows[0].daylight_source.shadow_enabled,"current-room window keeps its wall/furniture shadows")
		_check(not fill.shadow_enabled,"authored unshadowed fill remains unshadowed")
		for room in specs:
			var light := home.home_room_lights[room][0] as OmniLight3D
			_check(light.visible and is_equal_approx(light.light_energy,1.1),"room light energy and visibility unchanged")
		for entry in home.home_windows:
			_check(entry.daylight_source.visible and is_equal_approx(entry.daylight_source.light_energy,1.65),"daylight energy preserved")
	var initial := home.home_lighting_signature.duplicate()
	home.update_home_lighting(1.0,true)
	_check(initial==home.home_lighting_signature,"unchanged update reuses exact signature")
	game.graphics_quality = 0
	home.home_windows[0].curtain = false
	home.home_windows[0].window = false
	home.update_home_lighting(1.0,true)
	_check(is_equal_approx(home.home_windows[0].daylight_source.light_energy,1.65*.72*.07),"closed curtain and window transmission remain authoritative")
	home.state.home_lights.sala = false
	home._refresh_light_switch("sala")
	home.update_home_lighting(1.0,true)
	_check(not home.home_room_lights.sala[0].visible and not home.home_room_lights.sala[0].shadow_enabled,"switch immediately releases shadow slot")
	game.player.position = Vector3(-3,111,-4)
	home.update_home_lighting(1.0,true)
	_check(home.home_shadow_room=="dormitorio" and home.home_windows[1].daylight_source.shadow_enabled,"moving to a room updates shadow priority")
	game.player.position.z = -2.2
	home.update_home_lighting(1.0,true)
	_check(home.home_shadow_room=="dormitorio","doorway overlap prevents a shadow-room flip")
	game.player.position.z = -1.9
	home.update_home_lighting(1.0,true)
	_check(home.home_shadow_room=="sala","crossing doorway overlap eventually selects the next room")
	home.update_home_lighting(0.0,true)
	for entry in home.home_windows:
		_check(not entry.daylight_source.visible and not entry.daylight_source.shadow_enabled,"night disables daylight sources")
	home.update_home_lighting(0.0,false)
	_check(_shadowed(home).is_empty(),"leaving home releases all shadow maps")
	home.house_ultra = true
	_check(is_equal_approx(home.update_home_lighting(1.0,true),.12),"Ultra ambient is retained")
	_check(is_equal_approx(home.home_windows[1].daylight_source.light_energy,2.25),"Ultra daylight is retained")
	game.free()
	print("Home lighting policy: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
