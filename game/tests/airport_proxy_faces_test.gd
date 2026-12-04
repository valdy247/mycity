extends SceneTree
const Airport = preload("res://airport.gd")
const Person = preload("res://street_person.gd")
var failures := 0

class TestAirport extends Airport:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _physics_process(_delta: float) -> void: pass

class RealFaceAdapter extends Node:
	var face_calls := 0
	func set_airport_face(_yaw: float,_pitch: float,_strength: float) -> void: face_calls += 1
	func set_officer_document(_document: bool,_returning: bool) -> void: pass

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL airport proxy faces: ",label)

func _run() -> void:
	var airport := TestAirport.new()
	root.add_child(airport)
	var actor := Person.new()
	airport.add_child(actor)
	airport.officer = actor
	airport.camera = Camera3D.new()
	airport.add_child(airport.camera)
	airport.camera.position = Vector3(1,1.6,2)
	var head := Node3D.new()
	var mouth := MeshInstance3D.new()
	var eye := MeshInstance3D.new()
	actor.add_child(head)
	head.add_child(mouth)
	head.add_child(eye)
	var adapter := RealFaceAdapter.new()
	adapter.name = "AirportHumanoid"
	actor.add_child(adapter)
	var face := {"actor":actor,"head":head,"mouth":mouth,"eyes":[eye],"blink":2.0,"closed":0.0}
	airport.actor_faces.append(face)
	actor.set_motion_proxy_suppressed(true)
	eye.hide()
	var old_mouth_scale := mouth.scale
	for i in range(12): airport._tick_actor_faces(1.0/60.0)
	_check(face.blink==2.0 and not eye.visible,"real avatar prevents hidden proxy blink and visibility updates")
	_check(mouth.scale==old_mouth_scale,"hidden proxy mouth is not animated")
	_check(adapter.face_calls==12 and absf(head.rotation.y)>.001,"real face still receives gaze and speech through the original pivot")
	actor.set_motion_proxy_suppressed(false)
	airport._tick_actor_faces(.05)
	_check(face.blink<2.0 and eye.visible and mouth.scale!=old_mouth_scale,"classic fallback resumes the original facial animation")
	airport.free()
	print("Airport proxy face ownership: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
