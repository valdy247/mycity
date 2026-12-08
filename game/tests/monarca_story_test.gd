extends SceneTree
const Person = preload("res://street_person.gd")
const Visual = preload("res://characters/monarca/monarca_story_visual.gd")
const Start = preload("res://chapter_start.gd")
const CashGrip = preload("res://cash_grip.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor := Person.new()
	root.add_child(actor)
	actor.set_meta("mycity_explicit_monarca",true)
	actor.setup(810)
	var visual := Visual.new()
	visual.name = "AlberticoHumanoid"
	if not FileAccess.file_exists(Visual.resolve_asset_path(Visual.APPROVED_ASSET)):
		push_error("Missing approved Fiesta V5 monarca.glb; do not use older prototype")
		quit(1)
		return
	if not visual.install(actor):
		push_error("El Monarca story integration failed")
		quit(1)
		return
	if visual.asset_name!="monarca" or not visual.clips.has("talk"):
		push_error("Wrong Monarca asset or missing native Talk animation")
		quit(1)
		return
	if visual.asset_path in [Visual.MONARCA_FACE,Visual.MONARCA_FACE_V1]:
		var face: Dictionary = visual.acting.facial_report()
		if not bool(face.mouth_supported) or not bool(face.blink_supported) or not bool(face.smile_supported) or not bool(face.brow_supported):
			push_error("Facial V1 must expose mouth, eyelids, smile and brow controls")
			quit(1)
			return
		for vowel: String in ["aa","ee","oo"]:
			if not visual.acting.supports_expression(vowel):
				push_error("Missing composed vowel "+vowel)
				quit(1)
				return
	preload("res://city_human_visual.gd").watch(actor)
	await process_frame
	await process_frame
	if actor.has_node("CityHumanStream") or not visual.is_in_group("mycity_humanoid_visuals"):
		push_error("Named Monarca visual must own the actor exclusively")
		quit(1)
		return
	actor.animate(.016,true,1.4)
	if not visual.walking:
		quit(1)
		return
	actor.animate(.016,false)
	# Dialogue acts over the native Idle without repeatedly restarting clips.
	visual.begin_dialogue_line("Oye, conozco una tienda.",3.0,2,true)
	for frame in range(120):
		visual.set_dialogue_speaking(true)
		visual._process(.016)
		if visual.current!="idle":
			push_error("Acting must not restart the native base animation")
			quit(1)
			return
	visual.end_dialogue()
	visual._process(.016)
	if visual.current!="idle" or visual.acting.speaking:
		push_error("Listener must return to Idle")
		quit(1)
		return
	# A prop handover overrides Talk so that the IK owns the hands.
	actor.set_meta("mycity_money_prop",true)
	visual.set_dialogue_speaking(true)
	visual._process(.016)
	if visual.current!="idle":
		push_error("Talk must not override the cash pose")
		quit(1)
		return
	actor.remove_meta("mycity_money_prop")
	visual.set_dialogue_speaking(false)
	var grip = visual.cash_grip
	if not grip.ready_for(actor):
		push_error("Monarca V5 must expose an articulated right palm for cash")
		quit(1)
		return
	var direction := Vector3.FORWARD
	var target: Vector3 = grip.offer_point(actor,direction)
	var pose: Transform3D = grip.pose_cash(actor,target,direction)
	if not pose.origin.is_finite() or pose.basis.y.dot(Vector3.UP)<.65:
		push_error("Cash must rest on an upward-facing palm")
		quit(1)
		return
	var wrist: Vector3 = grip.rig.to_global(grip.rig.get_bone_global_pose(grip.hand).origin)
	if (pose.origin-wrist).dot(pose.basis.y)<CashGrip.THICKNESS*.5:
		push_error("Banknotes intersect the wrist instead of resting on the palm")
		quit(1)
		return
	grip.restore_pose()
	var data := Start.preview_life("return_door")
	if visual.walking or not Start.valid("return_door") or data.adaptation.investment_stage!="return_door":
		quit(1)
		return
	print("Monarca story integration: OK")
	quit()
