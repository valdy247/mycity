extends Node3D
# Native named NPC visual. The future gameplay parent owns motion/collision.
signal model_ready
signal model_failed(reason: String)

const MODEL_PATH := "res://characters/monarca/monarca_mobile.glb"
static var cached_scene: PackedScene
static var cached_player_path := NodePath()
static var cached_idle_clip: StringName = &""
static var cached_walk_clip: StringName = &""
static var source_load_count := 0

var model: Node3D
var animation_player: AnimationPlayer
var idle_clip: StringName = &""
var walk_clip: StringName = &""
var initialized := false
var walking := false
var requested_speed_scale := 1.0

static func _find_clip(player: AnimationPlayer,terms: Array) -> StringName:
	for name in player.get_animation_list():
		for term in terms:
			if String(name).to_lower().contains(String(term)): return name
	return &""

static func _own_children(scene_root: Node,node: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_own_children(scene_root,child)

static func _prepare_scene() -> Error:
	if cached_scene!=null: return OK
	var error := OK
	var template: Node3D
	if FileAccess.file_exists(MODEL_PATH):
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		error = document.append_from_file(ProjectSettings.globalize_path(MODEL_PATH),state)
		if error!=OK: return error
		template = document.generate_scene(state) as Node3D
	elif ResourceLoader.exists(MODEL_PATH):
		# Exported projects remap GLB sources to imported PackedScenes. Raw
		# FileAccess cannot resolve that remap; ResourceLoader can.
		var imported := ResourceLoader.load(MODEL_PATH) as PackedScene
		if imported!=null: template = imported.instantiate() as Node3D
	else:
		return ERR_FILE_NOT_FOUND
	if template==null: return ERR_INVALID_DATA
	var selected_player: AnimationPlayer
	var idle: StringName = &""
	var walk: StringName = &""
	for item in template.find_children("*","AnimationPlayer",true,false):
		var candidate := item as AnimationPlayer
		var candidate_idle := _find_clip(candidate,["quieto","idle"])
		var candidate_walk := _find_clip(candidate,["caminar","walk"])
		if not candidate_idle.is_empty() and not candidate_walk.is_empty():
			selected_player = candidate
			idle = candidate_idle
			walk = candidate_walk
			break
	if selected_player==null:
		template.free()
		return ERR_INVALID_DATA
	selected_player.stop()
	selected_player.autoplay = &""
	selected_player.get_animation(idle).loop_mode = Animation.LOOP_LINEAR
	selected_player.get_animation(walk).loop_mode = Animation.LOOP_LINEAR
	for item in template.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Godot's runtime GLTF loader can leave this disabled on the varied
		# body palette even though the GLB contains COLOR_0. Apply once to the
		# shared template so cap, watch, chain and cloth retain authored colors.
		for surface in range(mesh.mesh.get_surface_count()):
			var material := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if material!=null: material.vertex_color_use_as_albedo = true
	_own_children(template,template)
	var packed := PackedScene.new()
	error = packed.pack(template)
	if error==OK:
		cached_player_path = template.get_path_to(selected_player)
		cached_idle_clip = idle
		cached_walk_clip = walk
		cached_scene = packed
		source_load_count += 1
	template.free()
	return error

static func clear_scene_cache() -> void:
	# Existing actors keep their resources; the next actor reloads the source.
	cached_scene = null
	cached_player_path = NodePath()
	cached_idle_clip = &""
	cached_walk_clip = &""

static func scene_cache_info() -> Dictionary:
	return {"prepared":cached_scene!=null,"source_load_count":source_load_count}

func _ready() -> void:
	# This visual is authoritative; it does not create a CityHumanStream watcher.
	add_to_group("mycity_humanoid_visuals")
	var error := _prepare_scene()
	if error!=OK:
		_fail("Could not prepare native Monarca GLB: "+str(error))
		return
	model = cached_scene.instantiate() as Node3D
	if model==null:
		_fail("Could not instantiate the cached Monarca scene")
		return
	add_child(model)
	animation_player = model.get_node_or_null(cached_player_path) as AnimationPlayer
	if animation_player==null:
		_fail("Native Monarca AnimationPlayer is missing")
		return
	idle_clip = cached_idle_clip
	walk_clip = cached_walk_clip
	initialized = true
	_apply_motion()
	model_ready.emit()

func set_walking(value: bool,speed_scale: float=1.0) -> void:
	# Calls made before add_child/_ready are intentionally retained.
	walking = value
	requested_speed_scale = maxf(0.0,speed_scale) if not is_nan(speed_scale) and not is_inf(speed_scale) else 1.0
	if initialized: _apply_motion()

func _apply_motion() -> void:
	var clip := walk_clip if walking else idle_clip
	var speed := requested_speed_scale if walking else 1.0
	if not is_equal_approx(animation_player.speed_scale,speed): animation_player.speed_scale = speed
	if animation_player.current_animation!=clip or not animation_player.is_playing():
		animation_player.play(clip,.12)

func _fail(reason: String) -> void:
	initialized = false
	remove_from_group("mycity_humanoid_visuals")
	push_error("El Monarca: "+reason)
	model_failed.emit(reason)
