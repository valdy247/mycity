extends Node3D
# Opt-in Mixamo pilot. The existing player collider and gameplay remain authoritative.
const MODEL_PATH := "res://characters/local/mycity_v5.glb"
const WALK_SPEED := 1.65
const RUN_SPEED := 3.6
const SPRINT_SPEED := 5.8
var animator: AnimationPlayer
var clips: Dictionary = {}
var current := ""
var proxy_meshes: Array[MeshInstance3D] = []
var proxy_visibility: Array[bool] = []
var model: Node3D

func attach(actor: Node3D, model_path: String = MODEL_PATH) -> bool:
	if not FileAccess.file_exists(model_path):
		push_warning("MyCity V5: falta "+model_path+"; se conserva el personaje anterior.")
		return false
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(ProjectSettings.globalize_path(model_path),state)!=OK:
		push_warning("MyCity V5: no se pudo leer GLB.")
		return false
	model = document.generate_scene(state,30) as Node3D
	if model==null: return false
	for item in model.find_children("*","AnimationPlayer",true,false):
		var candidate := item as AnimationPlayer
		for clip in candidate.get_animation_list():
			var key := String(clip).get_file().to_lower()
			if key in ["idle","walk","run","sprint","jump"]:
				clips[key] = clip
		if clips.size()==5:
			animator = candidate
			break
		clips.clear()
	if animator==null:
		model.free()
		model = null
		push_warning("MyCity V5: faltan animaciones, se conserva el personaje anterior.")
		return false
	for key in clips:
		var anim := animator.get_animation(clips[key])
		anim.loop_mode = Animation.LOOP_NONE if key=="jump" else Animation.LOOP_LINEAR
		if key=="jump":
			# The collision body already applies gravity and jump height.
			# Remove the baked positive vertical displacement, preserve crouch.
			for track in range(anim.get_track_count()):
				if anim.track_get_type(track)!=Animation.TYPE_POSITION_3D: continue
				if not String(anim.track_get_path(track)).to_lower().contains("hips"): continue
				if anim.track_get_key_count(track)<2: continue
				var start: Vector3 = anim.track_get_key_value(track,0)
				for k in range(anim.track_get_key_count(track)):
					var value: Vector3 = anim.track_get_key_value(track,k)
					value.y = minf(value.y,start.y+.035)
					anim.track_set_key_value(track,k,value)
	for item in actor.find_children("*","MeshInstance3D",true,false):
		var proxy := item as MeshInstance3D
		proxy_meshes.append(proxy)
		proxy_visibility.append(proxy.visible)
	actor.add_child(self)
	add_child(model)
	# Verified source bounds: Y 0..1.762 m; facing +Z, same as the proxy.
	model.position.y = -.8
	for item in model.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		if mesh.mesh!=null:
			mesh.custom_aabb = mesh.mesh.get_aabb().grow(.9)
	for proxy in proxy_meshes: proxy.hide()
	animator.active = true
	animator.play(clips["idle"])
	current = "idle"
	print("MyCity V5: Mixamo listo | ",animator.get_animation_list())
	return true

func tick(delta: float,speed: float,grounded: bool) -> void:
	if not is_instance_valid(animator): return
	var next := "idle"
	var rate := 1.0
	if not grounded:
		next = "jump"
		rate = 1.3
	elif speed>.12:
		if speed>4.65:
			next = "sprint"
			rate = clampf(speed/SPRINT_SPEED,.8,1.2)
		elif speed>2.4:
			next = "run"
			rate = clampf(speed/RUN_SPEED,.75,1.25)
		else:
			next = "walk"
			rate = clampf(speed/WALK_SPEED,.35,1.35)
	if next!=current:
		animator.speed_scale = rate
		animator.play(clips[next],.12)
		current = next
	else:
		animator.speed_scale = move_toward(animator.speed_scale,rate,delta*5.0)

func _exit_tree() -> void:
	for i in range(proxy_meshes.size()):
		if is_instance_valid(proxy_meshes[i]): proxy_meshes[i].visible = proxy_visibility[i]
