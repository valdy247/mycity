extends Node
# Stream airport-quality avatars close to the camera, one initialization at a time.
static var pending: WeakRef
static var active_count := 0
const MAX_MODELS := 18
const MAX_POOLED_MODELS := 4
static var pooled_visuals: Array = []
static var pool_reuse_count := 0
# QA isolation switch: preserve models/proxies/caps while using normal unloads.
static var pool_enabled := not OS.get_cmdline_user_args().has("--no-human-pool")
static var reported_missing: Dictionary = {}
var retry_after := 0
var failed_paths: Dictionary = {}
var selected_path := ""
var person: Node3D
var visual: Node3D
var wait := 0.0
var counted := false
var attempted := false
var failed := false
var current_activity := ""
var priority_actor := false
static func watch(actor: Node3D) -> void:
	if actor.has_meta("mycity_explicit_monarca") or actor.has_node("CityHumanStream"): return
	var watcher := new()
	watcher.name = "CityHumanStream"
	watcher.person = actor
	actor.add_child(watcher)

func _enter_tree() -> void:
	add_to_group("city_human_stream_watchers")
	if counted: active_count += 1

func _exit_tree() -> void:
	if counted: active_count = maxi(0,active_count-1)

func _scene_branch() -> Node:
	var tree := get_tree()
	if tree==null or not is_instance_valid(person): return null
	if is_instance_valid(tree.current_scene) and (tree.current_scene==person or tree.current_scene.is_ancestor_of(person)):
		return tree.current_scene
	# Standalone QA scenes live under a SubViewport instead of current_scene.
	# Own the pool from that branch so destroying it also destroys pooled rigs.
	var branch: Node = person
	while branch.get_parent()!=null and branch.get_parent()!=tree.root:
		branch = branch.get_parent()
	return branch

static func _prune_pool() -> void:
	for i in range(pooled_visuals.size()-1,-1,-1):
		var value := pooled_visuals[i].visual.get_ref() as Node
		var branch := pooled_visuals[i].scene.get_ref() as Node
		if not is_instance_valid(value) or not is_instance_valid(branch) or value.is_queued_for_deletion() or branch.is_queued_for_deletion():
			pooled_visuals.remove_at(i)

func _park_visual(value: Node3D) -> bool:
	if not pool_enabled: return false
	if priority_actor or not is_instance_valid(person) or bool(person.get("story_character")) or person.has_meta("incident_role"): return false
	var branch := _scene_branch()
	if branch==null or not value.has_method("prepare_for_pool") or not bool(value.call("prepare_for_pool")): return false
	_prune_pool()
	while pooled_visuals.size()>=MAX_POOLED_MODELS:
		var retired: Node = pooled_visuals.pop_front().visual.get_ref()
		if is_instance_valid(retired): retired.queue_free()
	var pool: Node3D
	var reference: WeakRef
	if branch.has_meta("mycity_human_reuse_pool"):
		reference = branch.get_meta("mycity_human_reuse_pool") as WeakRef
	if reference!=null: pool = reference.get_ref() as Node3D
	if not is_instance_valid(pool):
		pool = Node3D.new()
		pool.name = "CityHumanReusePool"
		pool.process_mode = Node.PROCESS_MODE_DISABLED
		pool.hide()
		branch.add_child(pool)
		branch.set_meta("mycity_human_reuse_pool",weakref(pool))
	value.reparent(pool,false)
	pooled_visuals.append({"visual":weakref(value),"scene":weakref(branch),"path":String(value.get("source_path"))})
	return true

func _take_pooled_visual(path: String) -> Node3D:
	if not pool_enabled: return null
	_prune_pool()
	var branch := _scene_branch()
	for i in range(pooled_visuals.size()-1,-1,-1):
		var entry: Dictionary = pooled_visuals[i]
		if String(entry.path)!=path or entry.scene.get_ref()!=branch: continue
		pooled_visuals.remove_at(i)
		var value := entry.visual.get_ref() as Node3D
		if value.call("reuse_airport",person,path):
			pool_reuse_count += 1
			return value
		value.queue_free()
	return null

func _retire_visual() -> void:
	if pending!=null and pending.get_ref()==visual: pending = null
	if not _park_visual(visual): visual.queue_free()
	visual = null
	attempted = false
	if counted: active_count = maxi(0,active_count-1)
	counted = false

func _process(delta: float) -> void:
	wait -= delta
	if wait>0.0: return
	if not is_instance_valid(person): return
	if person.has_meta("mycity_explicit_monarca"):
		release_for_explicit_visual()
		set_process(false)
		return
	wait = .35+float(posmod(person.get_instance_id(),7))*.025
	# An explicit mission/airport adapter owns its visual. Never attach a
	# second skeleton to the same person, including queued airport loads.
	for child in person.get_children():
		if child!=visual and child.is_in_group("mycity_humanoid_visuals"):
			if int(person.get("style_id"))==810:
				for label in person.find_children("AlberticoJerseyNumber*","Label3D",true,false):
					(label as Label3D).layers = 0
					(label as Label3D).hide()
				for label in person.get_children():
					if label is Label3D and label.text=="Albertico": label.visible = bool(child.get("initialized"))
			return
	var cam := get_viewport().get_camera_3d()
	if cam==null: return
	var distance := person.global_position.distance_to(cam.global_position)
	var style := int(person.get("style_id"))
	if style==810:
		# Legacy local revisions may still expose the jersey label even when
		# all primitive body parts are disabled. Never display that proxy.
		for item in person.find_children("AlberticoJerseyNumber*","Label3D",true,false):
			(item as Label3D).layers = 0
			(item as Label3D).hide()
		var ready_model := is_instance_valid(visual) and bool(visual.get("initialized"))
		for child in person.get_children():
			if child.is_in_group("mycity_humanoid_visuals") and bool(child.get("initialized")): ready_model = true
		for child in person.get_children():
			if child is Label3D and child.text=="Albertico": child.visible = ready_model
	priority_actor = bool(person.get("story_character")) or style in [810,915]
	if is_instance_valid(visual):
		if (distance>52.0 or not person.is_visible_in_tree()) and not priority_actor and not person.has_meta("incident_role"):
			# Unload the realistic mesh without showing the hidden motion rig.
			_retire_visual()
			return
		if bool(visual.get("initialized")):
			var role := String(person.get_meta("city_idle_activity",""))
			if person.has_meta("incident_role") or float(person.get("stride_weight"))>.15: role = ""
			elif String(person.get("social_context"))=="bus_wait" and role.is_empty(): role = "idle"
			if role!=current_activity:
				visual.call("set_ambient_activity",role,float(posmod(person.get_instance_id(),100))*.2)
				current_activity = role
		return
	if attempted:
		if counted: active_count = maxi(0,active_count-1)
		counted = false
		attempted = false
		if not selected_path.is_empty(): failed_paths[selected_path] = true
		retry_after = Time.get_ticks_msec()+4000
	if Time.get_ticks_msec()<retry_after: return
	if failed or distance>(65.0 if priority_actor else 48.0) or not person.is_visible_in_tree(): return
	if not priority_actor and active_count>=MAX_MODELS:
		# Reclaim distant ambient slots rather than keeping the nearest
		# sidewalk actors invisible while offscreen models occupy the budget.
		if distance>32.0: return
		var farthest: Node = null
		var far_distance := distance+10.0
		for watcher in get_tree().get_nodes_in_group("city_human_stream_watchers"):
			if watcher==self or not bool(watcher.get("counted")): continue
			var other_person := watcher.get("person") as Node3D
			var other_visual := watcher.get("visual") as Node3D
			if not is_instance_valid(other_person) or not is_instance_valid(other_visual): continue
			if not bool(other_visual.get("initialized")) or other_person.has_meta("incident_role"): continue
			var d := other_person.global_position.distance_to(cam.global_position)
			if d>far_distance:
				far_distance = d
				farthest = watcher
		if farthest==null: return
		farthest.call("release_ambient_visual")
	if pending!=null:
		var other = pending.get_ref()
		if is_instance_valid(other) and not bool(other.get("initialized")): return
	var script_path := "res://daniel_humanoid.gd"
	if not ResourceLoader.exists(script_path): failed = true; return
	var adapter: Variant = load(script_path)
	if adapter==null: failed = true; return
	var female := bool(person.get("female"))
	var names := PackedStringArray(["female_01","female_17"]) if female else PackedStringArray(["male_02","male_16","worker"])
	if style in [414,933]: names = PackedStringArray(["driver","male_16"])
	elif style==813: names = PackedStringArray(["male_16","male_02"])
	elif String(person.get("social_context"))=="worker": names = PackedStringArray(["worker","male_02"])
	var path := ""
	if style==810:
		path = "res://characters/local/albertico.glb"
	elif style==915:
		path = "res://characters/local/daniel.glb"
	else:
		for i in range(names.size()):
			var candidate := "res://characters/local/airport_"+names[posmod(style+i,names.size())]+".glb"
			if adapter.available(candidate) and not failed_paths.has(candidate):
				path = candidate
				break
	# The local airport assets may not all be installed in an older checkout.
	# Use another existing skinned human for background actors only.
	if (path.is_empty() or not adapter.available(path)) and not priority_actor:
		for candidate in ["res://characters/local/human_realistic.glb","res://characters/local/airport_male_02.glb","res://characters/local/airport_female_01.glb","res://characters/local/airport_male_16.glb","res://characters/local/airport_female_17.glb","res://characters/local/airport_worker.glb","res://characters/local/daniel.glb"]:
			if adapter.available(candidate) and not failed_paths.has(candidate):
				path = candidate
				break
	if path.is_empty() or not adapter.available(path) or failed_paths.has(path):
		var key := "story_"+str(style) if priority_actor else "ambient_models"
		if not reported_missing.has(key):
			reported_missing[key] = true
			push_warning("MyCity: no hay avatar real disponible: "+key+"; comprobar characters/local. Nunca se muestra el proxy geometrico.")
		failed_paths.clear()
		retry_after = Time.get_ticks_msec()+20000
		return
	selected_path = path
	visual = _take_pooled_visual(path) if not priority_actor and not person.has_meta("incident_role") else null
	if visual==null:
		visual = adapter.new()
		visual.name = "AlberticoHumanoid" if style==810 else ("MissionHumanoid" if style in [414,813,933] else "CityRealHuman")
		visual.set_meta("city_visual",true)
		if not visual.call("attach_airport",person,path,priority_actor,0):
			visual.free()
			visual = null
			failed_paths[path] = true
			retry_after = Time.get_ticks_msec()+4000
			return
	if style==810: person.scale = Vector3(.89,1.07,.89)
	current_activity = ""
	attempted = true
	counted = not priority_actor
	if counted: active_count += 1
	pending = weakref(visual)
	if preload("res://runtime_log.gd").diagnostics(): print("MyCity peatones: cargando modelo real ",path," | activos=",active_count)

func release_ambient_visual() -> void:
	if not counted or not is_instance_valid(visual): return
	_retire_visual()
	retry_after = Time.get_ticks_msec()+2500

# Explicit named actors must not share a generic visual or queued loader.
func release_for_explicit_visual() -> void:
	if is_instance_valid(visual):
		if pending!=null and pending.get_ref()==visual: pending = null
		visual.hide()
		visual.set_process(false)
		if visual.get_parent()!=null: visual.get_parent().remove_child(visual)
		visual.queue_free()
	visual = null
	if counted: active_count = maxi(0,active_count-1)
	counted = false
	attempted = false
	set_process(false)
