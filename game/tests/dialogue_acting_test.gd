extends SceneTree
const Acting = preload("res://dialogue_acting.gd")

func _initialize() -> void:
	if Acting.gesture_weights(.8,0).x<=.0 or Acting.gesture_weights(.8,1).y<=.0:
		quit(1)
		return
	if Acting.gesture_weights(2.2,0)!=Vector3.ZERO:
		push_error("Gesture must include genuine resting intervals")
		quit(1)
		return
	if Acting.gesture_weights(.8,0).is_equal_approx(Acting.gesture_weights(.8,1)):
		push_error("Adjacent dialogue lines must vary gestures")
		quit(1)
		return
	var acting := Acting.new()
	acting.begin_line("Hola, amigo.",2.0,1,true)
	acting.tick(.2,false)
	if acting.mouth<=0.0 or acting.body_weight!=0.0:
		push_error("Mouth may move independently of locked hands")
		quit(1)
		return
	acting.stop_dialogue()
	acting.tick(.6,false)
	if acting.mouth>.001:
		quit(1)
		return
	var meter = preload("res://dialogue_voice_meter.gd")
	if meter.strength_from_db(-65.0)!=0.0 or meter.strength_from_db(-10.0)<.99:
		push_error("Voice gate must reject silence and accept audible speech")
		quit(1)
		return
	acting.begin_line("mamá",1.0,0,true)
	if acting._articulation(0.0)!=Vector3.ZERO or acting._articulation(.4).x<=0.0:
		push_error("Bilabial closures and vowels must differ")
		quit(1)
		return
	print("Dialogue acting regression: OK")
	quit()
