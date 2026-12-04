extends SceneTree
const Human = preload("res://daniel_humanoid.gd")
const Person = preload("res://street_person.gd")
var failures := 0

class TestPerson extends Person:
	func _request_real_visual() -> void: pass

class TestHuman extends Human:
	func _initialize_model() -> void: pass

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL human proxy visibility: ",label)

func _run() -> void:
	var actor := TestPerson.new()
	root.add_child(actor)
	actor.setup(810)
	var eyes: Array = actor.facial_eyes.duplicate()
	var limbs: Array = actor.limbs.duplicate()
	var human := TestHuman.new()
	human.set_meta("city_visual",true)
	_check(human.attach_airport(actor,"res://characters/local/airport_worker.glb",true,0),"adapter attaches to original motion rig")
	_check(actor.motion_proxy_suppressed,"loading suppresses hidden proxy facial work")
	var blink_before := actor.blink_clock
	for i in range(20): actor.animate(1.0/60.0,true,1.4)
	_check(actor.blink_clock==blink_before,"hidden proxy does not advance facial blinking")
	for eye in eyes: _check(not eye.visible,"hidden eyes remain hidden without per-frame visibility policing")
	_check(actor.limbs==limbs and actor.facial_eyes==eyes,"proxy pivots and eye nodes remain intact")
	_check(absf(actor.limbs[0].rotation.x)>.001,"hidden motion pivots still animate")
	human.model = Node3D.new()
	human.add_child(human.model)
	human.snapshot = Node3D.new()
	human.add_child(human.snapshot)
	human.initialized = true
	human._set_detail(true)
	human.set_render_mode(1)
	_check(actor.motion_proxy_suppressed,"static human mode keeps proxies suppressed")
	human.set_render_mode(2)
	_check(not actor.motion_proxy_suppressed,"classic mode restores proxy facial work")
	actor.animate(.05,false)
	_check(actor.blink_clock<blink_before,"classic proxy blinking resumes")
	for eye in eyes: _check(eye.visible,"classic mode restores captured eye visibility")
	human.set_render_mode(0)
	_check(actor.motion_proxy_suppressed,"returning to the real human suppresses proxy work again")
	for i in range(20):
		actor.animate(1.0/60.0,false)
		human._process(1.0/60.0)
	for eye in eyes: _check(not eye.visible,"real human animation cannot re-enable hidden proxy eyes")
	human._abort("test fallback")
	_check(not actor.motion_proxy_suppressed,"failed avatar restores proxy facial work")
	for eye in eyes: _check(eye.visible,"failed avatar restores original eye visibility")
	actor.free()
	print("Human proxy visibility, motion pivots, classic/static toggles and fallback: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
