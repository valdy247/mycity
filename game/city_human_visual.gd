extends Node
# Stream airport-quality avatars close to the camera, one initialization at a time.
static var pending: WeakRef
static var active_count := 0
const MAX_MODELS := 22
var person: Node3D
var visual: Node3D
var wait := 0.0
var counted := false
var attempted := false
var failed := false
var proxy_meshes: Array[MeshInstance3D] = []
var proxy_visibility: Array[bool] = []
var current_activity := ""
var priority_actor := false
static func watch(actor: Node3D) -> void:
	if actor.has_node("CityHumanStream"): return
	var watcher := new()
	watcher.name = "CityHumanStream"
	watcher.person = actor
	actor.add_child(watcher)

func _enter_tree() -> void:
	if counted: active_count += 1

func _exit_tree() -> void:
	if counted: active_count = maxi(0,active_count-1)

func _process(delta: float) -> void:
	wait -= delta
	if wait>0.0: return
	if not is_instance_valid(person): return
	wait = .35+float(posmod(person.get_instance_id(),7))*.025
	# An explicit mission/airport adapter owns its visual. Never attach a
	# second skeleton to the same person, including queued airport loads.
	for child in person.get_children():
		if child!=visual and child.is_in_group("mycity_humanoid_visuals"): return
	var cam := get_viewport().get_camera_3d()
	if cam==null: return
	var distance := person.global_position.distance_to(cam.global_position)
	var style := int(person.get("style_id"))
	priority_actor = bool(person.get("story_character")) or style==915
	if is_instance_valid(visual):
		if distance>55.0 and not priority_actor and not person.has_meta("incident_role"):
			# Unload the realistic mesh without showing the hidden motion rig.
			if pending!=null and pending.get_ref()==visual: pending = null
			visual.queue_free()
			visual = null
			attempted = false
			if counted: active_count = maxi(0,active_count-1)
			counted = false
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
		# Never retry a failed import continuously, even for priority actors.
		if counted: active_count = maxi(0,active_count-1)
		counted = false
		failed = true
	if failed or distance>(65.0 if priority_actor else 45.0) or not person.is_visible_in_tree(): return
	if not priority_actor and active_count>=MAX_MODELS: return
	if pending!=null:
		var other = pending.get_ref()
		if is_instance_valid(other) and not bool(other.get("initialized")): return
	var script_path := "res://daniel_humanoid.gd"
	if not ResourceLoader.exists(script_path): failed = true; return
	var adapter: Variant = load(script_path)
	if adapter==null: failed = true; return
	var female := bool(person.get("female"))
	var names: Array[String] = ["female_01","female_17"] if female else ["male_02","male_16","worker"]
	if style in [414,933]: names = ["driver","male_16"]
	elif style==813: names = ["male_16","male_02"]
	elif String(person.get("social_context"))=="worker": names = ["worker","male_02"]
	var path := ""
	if style==810:
		path = "res://characters/local/albertico.glb"
	elif style==915:
		path = "res://characters/local/daniel.glb"
	else:
		for i in range(names.size()):
			var candidate := "res://characters/local/airport_"+names[posmod(style+i,names.size())]+".glb"
			if adapter.available(candidate):
				path = candidate
				break
	if path.is_empty() or not adapter.available(path):
		push_warning("MyCity: avatar realista no disponible para estilo "+str(style))
		failed = true
		return
	proxy_meshes.clear()
	proxy_visibility.clear()
	for item in person.find_children("*","MeshInstance3D",true,false):
		proxy_meshes.append(item as MeshInstance3D)
		proxy_visibility.append(item.visible)
	visual = adapter.new()
	visual.name = "AlberticoHumanoid" if style==810 else ("MissionHumanoid" if style in [414,813,933] else "CityRealHuman")
	visual.set_meta("city_visual",not priority_actor)
	if not visual.call("attach_airport",person,path,priority_actor,0):
		visual.free()
		visual = null
		failed = true
		return
	if style==810: person.scale = Vector3(.89,1.07,.89)
	current_activity = ""
	attempted = true
	counted = not priority_actor
	if counted: active_count += 1
	pending = weakref(visual)
