extends Node3D
# Local-only test models. Gameplay, navigation and conversations remain owned by DanielMission.
const DIR := "res://characters/local/fiesta/"
var animator: AnimationPlayer
var clips: Dictionary = {}
var current := ""
var model: Node3D
var seated := false

func attach(actor: Node3D,asset: String,sit: bool = false) -> bool:
	var path := DIR+asset+".glb"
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
	# Existing seated proxy is offset down .34 m; imported rigs already lower the pelvis.
	position.y = .34 if seated else 0.0
	for item in model.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		if mesh.mesh!=null: mesh.custom_aabb = mesh.mesh.get_aabb().grow(.9)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	animator.active = true
	play_motion("sitting" if seated else "idle",1.0)
	var anim := animator.get_animation(clips[current])
	animator.seek(fposmod(float(actor.get_instance_id()%100)*.13,anim.length),true)
	print("Fiesta V5: ",asset," listo | ",animator.get_animation_list())
	return true

func play_motion(key: String,rate: float = 1.0) -> void:
	if not is_instance_valid(animator): return
	if not clips.has(key): key = "idle"
	if key!=current:
		animator.play(clips[key],.18)
		current = key
	animator.speed_scale = rate

func update_motion(moving: bool,talking: bool) -> void:
	if seated:
		play_motion("sitting_talking" if talking and clips.has("sitting_talking") else "sitting")
	elif moving: play_motion("walk",.75)
	elif talking: play_motion("talk",.85)
	else: play_motion("idle")
