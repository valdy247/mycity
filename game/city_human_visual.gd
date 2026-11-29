extends Node
# Stream airport-quality avatars close to the camera, one initialization at a time.
static var pending: WeakRef
static var active_count := 0
const MAX_MODELS := 22
var person: Node3D
var visual: Node3D
var wait := 0.0
var counted := false
var failed := false
var proxy_meshes: Array[MeshInstance3D] = []
var proxy_visibility: Array[bool] = []
var current_activity := ""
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
	var cam := get_viewport().get_camera_3d()
	if cam==null: return
	var distance := person.global_position.distance_to(cam.global_position)
	if is_instance_valid(visual):
		if distance>55.0 and not person.has_meta("incident_role"):
			# Restore the original proxy outside the active visual area.
			if pending!=null and pending.get_ref()==visual: pending = null
			visual.queue_free()
			visual = null
			if counted: active_count = maxi(0,active_count-1)
			counted = false
			for i in range(proxy_meshes.size()):
				if is_instance_valid(proxy_meshes[i]): proxy_meshes[i].visible = proxy_visibility[i]
			return
		if bool(visual.get("initialized")):
			var role := String(person.get_meta("city_idle_activity",""))
			if person.has_meta("incident_role") or float(person.get("stride_weight"))>.15: role = ""
			elif String(person.get("social_context"))=="bus_wait" and role.is_empty(): role = "idle"
			if role!=current_activity:
				visual.call("set_ambient_activity",role,float(posmod(person.get_instance_id(),100))*.2)
				current_activity = role
		return
	if counted:
		# A failed adapter restores its own fallback; never repeatedly reload it.
		active_count = maxi(0,active_count-1)
		counted = false
		failed = true
	if failed or distance>45.0 or not person.is_visible_in_tree() or active_count>=MAX_MODELS: return
	if pending!=null:
		var other = pending.get_ref()
		if is_instance_valid(other) and not bool(other.get("initialized")): return
	var script_path := "res://daniel_humanoid.gd"
	if not ResourceLoader.exists(script_path): failed = true; return
	var adapter: Variant = load(script_path)
	if adapter==null: failed = true; return
	var female := bool(person.get("female"))
	var style := int(person.get("style_id"))
	var names: Array[String] = ["female_01","female_17"] if female else ["male_02","male_16","worker"]
	var path := "res://characters/local/airport_"+names[posmod(style,names.size())]+".glb"
	if not adapter.available(path): failed = true; return
	proxy_meshes.clear()
	proxy_visibility.clear()
	for item in person.find_children("*","MeshInstance3D",true,false):
		proxy_meshes.append(item as MeshInstance3D)
		proxy_visibility.append(item.visible)
	visual = adapter.new()
	visual.name = "CityRealHuman"
	visual.set_meta("city_visual",true)
	if not visual.call("attach_airport",person,path,false,0):
		visual.free()
		visual = null
		failed = true
		return
	current_activity = ""
	counted = true
	active_count += 1
	pending = weakref(visual)
