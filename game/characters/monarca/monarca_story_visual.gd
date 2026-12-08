extends "res://characters/monarca/monarca_actor.gd"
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

func install(actor: Node3D) -> bool:
	person = actor
	var proxies := actor.find_children("*","MeshInstance3D",true,false)
	var labels := actor.find_children("*","Label3D",true,false)
	actor.add_child(self)
	if not initialized: return false
	for node in model.find_children("*","Skeleton3D",true,false):
		rig = node as Skeleton3D
		break
	if not is_instance_valid(rig):
		hide()
		return false
	for i in range(rig.get_bone_count()):
		joints[String(rig.get_bone_name(i)).to_lower()] = i
	for item in proxies:
		(item as MeshInstance3D).hide()
	for item in labels:
		var label := item as Label3D
		if label.text=="23": label.hide()
	person.call("set_motion_proxy_suppressed",true)
	person.scale = Vector3.ONE
	animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	process_priority = 100
	print("MyCity Albertico: El Monarca nativo listo.")
	return true

func set_airport_face(yaw: float,pitch: float,strength: float) -> void:
	face_yaw = yaw
	face_pitch = pitch
	speaking = strength

func _bone(key: String) -> int:
	return int(joints.get(key.to_lower(),-1))

func _joint(index: int) -> Vector3:
	return rig.to_global(rig.get_bone_global_pose(index).origin)

func _aim(index: int,child: int,direction: Vector3,weight: float=1.0) -> void:
	if index<0 or child<0 or direction.length_squared()<.000001: return
	var current := _joint(child)-_joint(index)
	if current.length_squared()<.000001: return
	var inverse := (rig.global_basis*rig.get_bone_global_pose(index).basis).orthonormalized().inverse()
	var from := (inverse*current.normalized()).normalized()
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
	if not initialized or not is_instance_valid(person) or not is_instance_valid(rig) or not is_visible_in_tree(): return
	clock += delta
	var at := person.global_position
	var seated := bool(person.get_meta("mycity_seated",false))
	if prior.is_finite():
		var distance := Vector2(at.x-prior.x,at.z-prior.z).length()
		stopped_time = stopped_time+delta if distance<.0008 else 0.0
		if walking and (seated or stopped_time>.10 or distance>1.0): set_walking(false)
	prior = at
	animation_player.advance(delta)
	rig.force_update_all_bone_transforms()
	var forward := person.global_basis.z.normalized()
	var bend := float(person.get_meta("mycity_luggage_bend",0.0))
	model.position.y = -.36 if seated else -.26*bend
	if seated or bend>.01:
		for side: String in ["Left","Right"]:
			_aim(_bone(side+"UpLeg"),_bone(side+"Leg"),forward if seated else (forward*.65+Vector3.DOWN).normalized(),1.0 if seated else bend)
			_aim(_bone(side+"Leg"),_bone(side+"Foot"),Vector3.DOWN if seated else (Vector3.DOWN-forward*.5).normalized(),1.0 if seated else bend)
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
			elif seated:
				_grip_pair(person.to_global(Vector3(-.18,.92,.30)),person.to_global(Vector3(.18,.92,.30)))
			elif not walking and speaking>.05:
				_reach("Right",person.to_global(Vector3(-.24,1.10+sin(clock*5.0)*.055,.22)),clampf(speaking*.8,0.0,.65))
	# The native asset has no facial morph targets. Use modest head motion,
	# not a fabricated mouth animation. All body clips remain native.
	var head := _bone("Head")
	if head>=0 and not walking:
		var rotation := rig.get_bone_pose_rotation(head)
		rig.set_bone_pose_rotation(head,(rotation*Quaternion(Vector3.UP,face_yaw)*Quaternion(Vector3.RIGHT,face_pitch)).normalized())
	# Speech setters are refreshed by the dialogue controller only.
	speaking = move_toward(speaking,0.0,delta*5.0)
