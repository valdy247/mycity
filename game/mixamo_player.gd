extends Node3D
# Opt-in Mixamo pilot. The existing player collider and gameplay remain authoritative.
const MODEL_PATH := "res://characters/local/mycity_v5.glb"
const NEW_MODEL_PATH := "res://characters/local/fiesta/Protagonista_MyCity_12_Animaciones.fbx"
const FACIAL_MODEL_PATH := "res://characters/local/fiesta/Protagonista_Facial_V4.fbx"
const FACIAL_MODEL_V3_PATH := "res://characters/local/fiesta/Protagonista_Facial_V3.fbx"
const FACIAL_MODEL_V2_PATH := "res://characters/local/fiesta/Protagonista_Facial_V2.fbx"
const FACIAL_MODEL_V1_PATH := "res://characters/local/fiesta/Protagonista_Facial_V1.fbx"
const REQUIRED := ["idle","walk","run","sprint","jump"]
const OPTIONAL := ["sit","punch","boxing_1","boxing_2","kick_1","kick_2","kiss"]
const WALK_SPEED := 1.65
const RUN_SPEED := 3.6
const SPRINT_SPEED := 5.8
var animator: AnimationPlayer
var clips: Dictionary = {}
var current := ""
var proxy_meshes: Array[MeshInstance3D] = []
var proxy_visibility: Array[bool] = []
var model: Node3D
const Acting = preload("res://dialogue_acting.gd")
var facial := Acting.new()
var facial_available: bool = false

static func preferred_model_path() -> String:
	if FileAccess.file_exists(FACIAL_MODEL_PATH): return FACIAL_MODEL_PATH
	if FileAccess.file_exists(FACIAL_MODEL_V3_PATH): return FACIAL_MODEL_V3_PATH
	if FileAccess.file_exists(FACIAL_MODEL_V2_PATH): return FACIAL_MODEL_V2_PATH
	if FileAccess.file_exists(FACIAL_MODEL_V1_PATH): return FACIAL_MODEL_V1_PATH
	return NEW_MODEL_PATH

func attach(actor: Node3D, model_path: String = MODEL_PATH) -> bool:
	if not FileAccess.file_exists(model_path):
		push_warning("MyCity V5: falta "+model_path+"; se conserva el personaje anterior.")
		return false
	var is_fbx := model_path.get_extension().to_lower()=="fbx"
	var document: GLTFDocument
	var state: GLTFState
	if is_fbx:
		# Godot 4.3+ supports native FBX runtime import, including embedded textures.
		if not ClassDB.class_exists("FBXDocument") or not ClassDB.class_exists("FBXState"):
			push_warning("MyCity: importador FBX no disponible.")
			return false
		document = ClassDB.instantiate("FBXDocument") as GLTFDocument
		state = ClassDB.instantiate("FBXState") as GLTFState
		state.handle_binary_image = 3
	else:
		document = GLTFDocument.new()
		state = GLTFState.new()
	if document==null or state==null: return false
	if document.append_from_file(ProjectSettings.globalize_path(model_path),state)!=OK:
		push_warning("MyCity: no se pudo leer "+model_path)
		return false
	model = document.generate_scene(state,30) as Node3D
	if model==null: return false
	for item in model.find_children("*","AnimationPlayer",true,false):
		var candidate := item as AnimationPlayer
		for clip in candidate.get_animation_list():
			var key := String(clip).get_file().to_lower()
			if key in REQUIRED or key in OPTIONAL:
				clips[key] = clip
		var complete := true
		for key in REQUIRED:
			if not clips.has(key): complete = false
		if complete:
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
		anim.loop_mode = Animation.LOOP_LINEAR if key in ["idle","walk","run","sprint","sit","boxing_1","boxing_2"] else Animation.LOOP_NONE
		if key=="jump" or (is_fbx and key in ["run","sprint"]):
			# Gameplay owns translation. Remove baked travel from the new Mixamo
			# locomotion clips while retaining the local gait and crouch.
			for track in range(anim.get_track_count()):
				if anim.track_get_type(track)!=Animation.TYPE_POSITION_3D: continue
				if not String(anim.track_get_path(track)).to_lower().contains("hips"): continue
				var n := anim.track_get_key_count(track)
				if n<2: continue
				var start: Vector3 = anim.track_get_key_value(track,0)
				var finish: Vector3 = anim.track_get_key_value(track,n-1)
				var begin_time := anim.track_get_key_time(track,0)
				var duration := maxf(.001,anim.track_get_key_time(track,n-1)-begin_time)
				for k in range(n):
					var value: Vector3 = anim.track_get_key_value(track,k)
					if is_fbx:
						if key=="jump":
							value.x = start.x
							value.z = start.z
						else:
							var phase := clampf((anim.track_get_key_time(track,k)-begin_time)/duration,0.0,1.0)
							value.x -= (finish.x-start.x)*phase
							value.z -= (finish.z-start.z)*phase
					if key=="jump": value.y = minf(value.y,start.y+.035)
					anim.track_set_key_value(track,k,value)
	for item in actor.find_children("*","MeshInstance3D",true,false):
		var proxy := item as MeshInstance3D
		proxy_meshes.append(proxy)
		proxy_visibility.append(proxy.visible)
	actor.add_child(self)
	add_child(model)
	# Both source characters are measured in meters after import. The
	# collision body's floor is at -.8 relative to the actor.
	model.position.y = -.8
	if is_fbx: _align_fbx_forward()
	for item in model.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		if mesh.mesh!=null:
			mesh.custom_aabb = mesh.mesh.get_aabb().grow(.9)
	for proxy in proxy_meshes: proxy.hide()
	animator.active = true
	animator.play(clips["idle"])
	current = "idle"
	if model_path==FACIAL_MODEL_PATH: _configure_dental_material()
	_configure_facial(actor)
	if model_path in [FACIAL_MODEL_PATH,FACIAL_MODEL_V3_PATH,FACIAL_MODEL_V2_PATH,FACIAL_MODEL_V1_PATH]:
		var report: Dictionary = facial.facial_report()
		if not bool(report.get("mouth_supported",false)) or not bool(report.get("smile_supported",false)) or not bool(report.get("blink_supported",false)):
			push_warning("MyCity: el FBX facial no expone todos los controles esperados; revisa FACE AUDIT.")
	print("MyCity: protagonista listo | ",model_path," | ",animator.get_animation_list())
	return true

# Enamel uses a dedicated surface, not the skin material. Preserve the
# embedded color atlas and avoid bright, plastic-like specular highlights.
func _configure_dental_material() -> void:
	var surfaces: int = 0
	for item in model.find_children("*","MeshInstance3D",true,false):
		var mesh: MeshInstance3D = item as MeshInstance3D
		if mesh.mesh==null: continue
		for index in range(mesh.mesh.get_surface_count()):
			var material: Material = mesh.get_active_material(index)
			if not material is StandardMaterial3D: continue
			if not material.resource_name.to_lower().contains("mycitydentalenamel"): continue
			var enamel: StandardMaterial3D = material.duplicate() as StandardMaterial3D
			enamel.roughness = .46
			enamel.metallic = 0.0
			enamel.metallic_specular = .24
			enamel.emission_enabled = false
			mesh.set_surface_override_material(index,enamel)
			surfaces += 1
	print("MyCity DENTAL: enamel surfaces=",surfaces)
	if surfaces==0: push_warning("MyCity DENTAL: named enamel material not found; embedded atlas retained.")

func _configure_facial(actor: Node3D) -> void:
	var skeleton: Skeleton3D = null
	for item in model.find_children("*","Skeleton3D",true,false):
		skeleton = item as Skeleton3D
		break
	facial.configure(actor,skeleton,model)
	var report: Dictionary = facial.facial_report()
	facial_available = not facial.shapes.is_empty() or bool(report.get("jaw_bone",false))
	# No body overrides: grip, hygiene and locomotion own the limbs.
	process_priority = 90
	set_process(facial_available)

func begin_dialogue_line(text: String,duration: float,index: int,active: bool,recording: AudioStreamPlayer=null) -> void:
	if facial_available: facial.begin_line(text,duration,index,active,recording)

func end_dialogue() -> void:
	facial.stop_dialogue()

func _process(delta: float) -> void:
	if not facial_available: return
	facial.restore()
	facial.tick(delta,false)

func _align_fbx_forward() -> void:
	# Determine the forward direction from the bind-pose feet, so FBX
	# coordinate conversion cannot make the avatar walk backwards.
	for item in model.find_children("*","Skeleton3D",true,false):
		var skeleton := item as Skeleton3D
		var foot := -1
		var toe := -1
		for i in range(skeleton.get_bone_count()):
			var bone_name := String(skeleton.get_bone_name(i)).to_lower().replace("_","")
			if bone_name.ends_with("leftfoot"): foot = i
			if bone_name.ends_with("lefttoebase"): toe = i
		if foot<0 or toe<0: continue
		var local_dir := skeleton.get_bone_global_rest(toe).origin-skeleton.get_bone_global_rest(foot).origin
		var world_dir := skeleton.global_transform.basis*local_dir
		var actor_dir := global_transform.basis.inverse()*world_dir
		actor_dir.y = 0.0
		if actor_dir.length_squared()>.000001:
			model.rotation.y -= atan2(actor_dir.x,actor_dir.z)
		return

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
	# The engine is authoritative: another action may have changed the clip
	# while the cached locomotion state was still idle.
	if next!=current or String(animator.assigned_animation)!=String(clips[next]) or not animator.is_playing():
		animator.speed_scale = rate
		animator.play(clips[next],.12)
		current = next
	else:
		animator.speed_scale = move_toward(animator.speed_scale,rate,delta*5.0)

# Call at teleports and when a cinematic takes ownership of movement.
# Do not restart Idle every frame: allow its breathing cycle to continue.
func stop_locomotion() -> void:
	if not is_instance_valid(animator) or not clips.has("idle"): return
	if current!="idle" or String(animator.assigned_animation)!=String(clips["idle"]) or not animator.is_playing():
		animator.play(clips["idle"],.08)
		current = "idle"
	animator.speed_scale = 1.0

func _exit_tree() -> void:
	facial.restore()
	for i in range(proxy_meshes.size()):
		if is_instance_valid(proxy_meshes[i]): proxy_meshes[i].visible = proxy_visibility[i]
