extends Node3D
# Local-only test models. Gameplay, navigation and conversations remain owned by DanielMission.
const DIR := "res://characters/local/fiesta/"
var animator: AnimationPlayer
var clips: Dictionary = {}
var current := ""
var model: Node3D
var seated := false
var stop_time := 0.0
var walk_rate := 1.0
var asset_name := ""
var asset_path := ""
const MONARCA_FACE := "res://characters/local/fiesta/monarca_facial_v2.glb"
const MONARCA_FACE_V1 := "res://characters/local/fiesta/monarca_facial_v1.glb"
# Each imported sitting clip has a different measured shoe-to-floor offset.
const SEAT_LIFT := {"invitado_01":.011,"invitado_02":.031,"invitada_03":.053}
const HEIGHT_FIX := {"daniel":1.05}

static func resolve_asset_path(asset: String) -> String:
	if asset=="monarca":
		if FileAccess.file_exists(MONARCA_FACE): return MONARCA_FACE
		if FileAccess.file_exists(MONARCA_FACE_V1): return MONARCA_FACE_V1
	return DIR+asset+".glb"

func attach(actor: Node3D,asset: String,sit: bool = false) -> bool:
	asset_name = asset
	asset_path = resolve_asset_path(asset)
	var path: String = asset_path
	if not FileAccess.file_exists(path):
		push_warning("Fiesta V5: falta "+path)
		return false
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(ProjectSettings.globalize_path(path),state)!=OK: return false
	model = document.generate_scene(state,30) as Node3D
	if model==null: return false
	for item in model.find_children("*","AnimationPlayer",true,false):
		var candidate := item as AnimationPlayer
		for clip in candidate.get_animation_list():
			clips[String(clip).get_file().to_lower()] = clip
		if clips.has("idle") and clips.has("walk"):
			animator = candidate
			break
		clips.clear()
	if animator==null:
		model.free()
		model = null
		return false
	for key in clips:
		animator.get_animation(clips[key]).loop_mode = Animation.LOOP_NONE if key=="jump" else Animation.LOOP_LINEAR
	for item in actor.find_children("*","MeshInstance3D",true,false):
		(item as MeshInstance3D).hide()
	for item in actor.find_children("*","Label3D",true,false):
		(item as Label3D).hide()
	actor.add_child(self)
	add_child(model)
	seated = sit
	# QA seats use ground-level actor origins, not the old cartoon hip offset.
	position.y = float(SEAT_LIFT.get(asset,0.0)) if seated else 0.0
	model.scale = Vector3.ONE*float(HEIGHT_FIX.get(asset,1.0))
	for item in model.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		if mesh.mesh!=null: mesh.custom_aabb = mesh.mesh.get_aabb().grow(.9)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	animator.active = true
	# Advance from the render clock, once per frame; state changes are separate.
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	play_motion("sitting" if seated else "idle",1.0)
	var anim := animator.get_animation(clips[current])
	animator.seek(fposmod(float(actor.get_instance_id()%100)*.13,anim.length),true)
	animator.advance(0.0)
	print("Fiesta V5: ",asset," listo | ",animator.get_animation_list())
	return true

func play_motion(key: String,rate: float = 1.0) -> void:
	if not is_instance_valid(animator): return
	if not clips.has(key): key = "idle"
	if key!=current:
		animator.play(clips[key],.28)
		current = key
	animator.speed_scale = rate

func _process(delta: float) -> void:
	if is_instance_valid(animator): animator.advance(delta)

func update_motion(moving: bool,talking: bool,delta: float = .016,speed: float = 1.15) -> void:
	if seated:
		# Keep the calibrated seat pose stable, without switching the entire lower body.
		play_motion("sitting",.85)
		return
	if moving:
		stop_time = 0.0
		walk_rate = move_toward(walk_rate,clampf(speed/1.25,.6,1.3),delta*4.0)
		play_motion("walk",walk_rate)
	else:
		stop_time += delta
		# Do not restart the clip on a single frame of zero displacement.
		if current=="walk" and stop_time<.22: return
		play_motion("talk" if talking and clips.has("talk") else "idle",.85 if talking else 1.0)
