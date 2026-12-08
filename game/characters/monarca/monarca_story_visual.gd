extends "res://party_mixamo.gd"
# Native Monarca visual, attached to the existing story actor. Gameplay,
# dialogue IDs, inventory and navigation remain owned by the original actor.
var person: Node3D
var rig: Skeleton3D
var joints: Dictionary = {}
var face_yaw := 0.0
var face_pitch := 0.0
var speaking := 0.0
var clock := 0.0
var prior := Vector3.INF
var stopped_time := 0.0
var initialized := false
var walking := false
var requested_speed := 1.0
const APPROVED_ASSET := "monarca"

func install(actor: Node3D) -> bool:
	person = actor
	actor.set_meta("mycity_explicit_monarca",true)
	# Remove any previously streamed athlete before attaching the approved rig.
	var watcher := actor.get_node_or_null("CityHumanStream")
	if is_instance_valid(watcher):
		watcher.call("release_for_explicit_visual")
		actor.remove_child(watcher)
		watcher.queue_free()
	# Use exactly the approved Fiesta V5 asset and its existing importer.
	# Never substitute the older monarca_mobile prototype.
	if not attach(actor,APPROVED_ASSET,false):
		push_error("MyCity: falta o no se pudo importar el Monarca V5: "+DIR+APPROVED_ASSET+".glb")
		return false
	for node in model.find_children("*","Skeleton3D",true,false):
		rig = node as Skeleton3D
		break
	if is_instance_valid(rig):
		for index in range(rig.get_bone_count()):
			var label := String(rig.get_bone_name(index)).to_lower().replace("_","").replace(".","").replace(":","")
			joints[label] = index
	person.call("set_motion_proxy_suppressed",true)
	person.scale = Vector3.ONE
	initialized = true
	add_to_group("mycity_humanoid_visuals")
	process_priority = 100
	print("MyCity Dairon: Monarca V5 | ",DIR+APPROVED_ASSET+".glb | ",animator.get_animation_list())
	return true

func set_walking(value: bool,speed_scale: float=1.0) -> void:
	walking = value
	requested_speed = speed_scale
	if initialized and not value and current=="walk": play_motion("idle",1.0)

func set_airport_face(yaw: float,pitch: float,strength: float) -> void:
	face_yaw = yaw
	face_pitch = pitch
	speaking = strength

func _bone(key: String) -> int:
	var target := key.to_lower()
	if joints.has(target): return int(joints[target])
	for label in joints:
		if String(label).ends_with(target): return int(joints[label])
	return -1

func _joint(index: int) -> Vector3:
	return rig.to_global(rig.get_bone_global_pose(index).origin)

func _aim(index: int,child: int,direction: Vector3,weight: float=1.0) -> void:
	if index<0 or child<0 or direction.length_squared()<.000001: return
	var current_dir := _joint(child)-_joint(index)
	if current_dir.length_squared()<.000001: return
	var inverse := (rig.global_basis*rig.get_bone_global_pose(index).basis).orthonormalized().inverse()
	var from := (inverse*current_dir.normalized()).normalized()
	var target := (inverse*direction.normalized()).normalized()
	var correction := Quaternion.IDENTITY.slerp(Quaternion(from,target),weight)
	rig.set_bone_pose_rotation(index,(rig.get_bone_pose_rotation(index)*correction).normalized())
	rig.force_update_all_bone_transforms()

func _reach(side: String,target: Vector3,weight: float=1.0) -> void:
	var upper := _bone(side+"Arm")
	var elbow := _bone(side+"ForeArm")
	var wrist := _bone(side+"Hand")
	if upper<0 or elbow<0 or wrist<0: return
	var shoulder := _joint(upper)
	var a := shoulder.distance_to(_joint(elbow))
	var b := _joint(elbow).distance_to(_joint(wrist))
	var offset := target-shoulder
	if minf(a,b)<.001 or offset.length_squared()<.000001: return
	var ray := offset.normalized()
	var distance := clampf(offset.length(),absf(a-b)+.001,a+b-.001)
	var along := (a*a+distance*distance-b*b)/(2.0*distance)
	var height := sqrt(maxf(0.0,a*a-along*along))
	var pole := Vector3.DOWN+(person.global_basis.x.normalized()*(.5 if side=="Left" else -.5))
	var bend := (pole-ray*pole.dot(ray)).normalized()
	if bend.length_squared()<.001: bend = person.global_basis.z.normalized()
	_aim(upper,elbow,ray*along+bend*height,weight)
	_aim(elbow,wrist,shoulder+ray*distance-_joint(elbow),weight)

func _grip_pair(first: Vector3,second: Vector3,weight: float=1.0) -> void:
	var right := _bone("RightArm")
	var left := _bone("LeftArm")
	if right<0 or left<0: return
	if _joint(right).distance_squared_to(first)+_joint(left).distance_squared_to(second)>_joint(right).distance_squared_to(second)+_joint(left).distance_squared_to(first):
		var swap := first
		first = second
		second = swap
	_reach("Right",first,weight)
	_reach("Left",second,weight)

func _process(delta: float) -> void:
	if not initialized or not is_instance_valid(person) or not is_visible_in_tree(): return
	clock += delta
	var at := person.global_position
	var in_seat := bool(person.get_meta("mycity_seated",false))
	if prior.is_finite():
		var distance := Vector2(at.x-prior.x,at.z-prior.z).length()
		stopped_time = stopped_time+delta if distance<.0008 else 0.0
		if walking and (in_seat or stopped_time>.10 or distance>1.0): set_walking(false)
	prior = at
	var bags_active := float(person.get_meta("mycity_luggage_reach",0.0))>.01
	var holding := bags_active or is_instance_valid(person.get("carried")) or person.has_meta("mycity_grip_prop") or person.has_meta("mycity_money_prop")
	# The approved asset has real Talk and Sitting clips, unlike the old pilot.
	if in_seat: play_motion("sitting",1.0)
	elif walking: play_motion("walk",requested_speed)
	elif speaking>.05 and not holding: play_motion("talk",1.0)
	else: play_motion("idle",1.0)
	animator.advance(delta)
	if not is_instance_valid(rig): return
	rig.force_update_all_bone_transforms()
	var forward := person.global_basis.z.normalized()
	var bend := float(person.get_meta("mycity_luggage_bend",0.0))
	model.position.y = -.26*bend if not in_seat else 0.0
	if not in_seat and bend>.01:
		for side: String in ["Left","Right"]:
			_aim(_bone(side+"UpLeg"),_bone(side+"Leg"),(forward*.65+Vector3.DOWN).normalized(),bend)
			_aim(_bone(side+"Leg"),_bone(side+"Foot"),(Vector3.DOWN-forward*.5).normalized(),bend)
	var bags: Array = person.get_meta("mycity_luggage_grips",[])
	var weight := float(person.get_meta("mycity_luggage_reach",0.0))
	if bags.size()>=2 and is_instance_valid(bags[0]) and is_instance_valid(bags[1]) and weight>.01:
		_grip_pair(bags[0].to_global(Vector3(0,.506,0)),bags[1].to_global(Vector3(0,.506,0)),weight)
	else:
		var raw_prop: Variant = person.get_meta("mycity_grip_prop") if person.has_meta("mycity_grip_prop") else null
		var prop: Node3D = raw_prop as Node3D if is_instance_valid(raw_prop) else null
		if is_instance_valid(prop):
			var local := prop.to_local(person.global_position)
			var edge := 1.0 if local.x>=0.0 else -1.0
			_grip_pair(prop.to_global(Vector3(edge*.63,-.055,-.22)),prop.to_global(Vector3(edge*.63,-.055,.22)))
		else:
			var raw_carried: Variant = person.get("carried")
			var carried: Node3D = raw_carried as Node3D if is_instance_valid(raw_carried) else null
			var raw_money: Variant = person.get_meta("mycity_money_prop") if person.has_meta("mycity_money_prop") else null
			var money: Node3D = raw_money as Node3D if is_instance_valid(raw_money) else null
			if is_instance_valid(carried):
				_grip_pair(carried.to_global(Vector3(-.25,0,-.07)),carried.to_global(Vector3(.25,0,-.07)))
			elif is_instance_valid(money):
				_reach("Right",money.global_position+Vector3.DOWN*.035)

	# Preserve the authored Talk clip. Only add a subtle head gesture while idle.
	var head := _bone("Head")
	if head>=0 and current=="idle" and not in_seat:
		var rotation := rig.get_bone_pose_rotation(head)
		rig.set_bone_pose_rotation(head,(rotation*Quaternion(Vector3.UP,face_yaw)*Quaternion(Vector3.RIGHT,face_pitch)).normalized())
	# Speech setters are refreshed by the dialogue controller only.
	speaking = move_toward(speaking,0.0,delta*5.0)
