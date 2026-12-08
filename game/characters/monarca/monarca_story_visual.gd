extends "res://party_mixamo.gd"
# Native Monarca visual, attached to the existing story actor. Gameplay,
# dialogue IDs, inventory and navigation remain owned by the original actor.
var person: Node3D
var rig: Skeleton3D
var joints: Dictionary = {}
var dialogue_hold: float = 0.0
const DIALOGUE_HOLD_SECONDS: float = .50
const Acting = preload("res://dialogue_acting.gd")
var acting := Acting.new()
var clock := 0.0
var prior := Vector3.INF
var stopped_time := 0.0
var initialized := false
var walking := false
var requested_speed := 1.0
const APPROVED_ASSET := "monarca"
const CashGrip = preload("res://cash_grip.gd")
var cash_grip := CashGrip.new()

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
	acting.configure(person,rig,model)
	person.call("set_motion_proxy_suppressed",true)
	person.scale = Vector3.ONE
	initialized = true
	add_to_group("mycity_humanoid_visuals")
	process_priority = 100
	print("MyCity Dairon: Monarca V5 | ",asset_path," | ",animator.get_animation_list())
	return true

func set_walking(value: bool,speed_scale: float=1.0) -> void:
	walking = value
	requested_speed = speed_scale
	if initialized and not value and current=="walk": play_motion("idle",1.0)

# Dialogue state is binary, not a sinusoidal proxy for speech volume.
# Refresh the short lease while the line is active; clear it immediately
# when another character speaks. The lease also prevents stale Talk on exit.
func set_dialogue_speaking(active: bool) -> void:
	dialogue_hold = DIALOGUE_HOLD_SECONDS if active else 0.0
	acting.set_speaking(active)

func begin_dialogue_line(text: String,duration: float,index: int,active: bool,recording: AudioStreamPlayer=null) -> void:
	acting.begin_line(text,duration,index,active,recording)
	set_dialogue_speaking(active)

func end_dialogue() -> void:
	dialogue_hold = 0.0
	acting.stop_dialogue()

func set_airport_face(_yaw: float,_pitch: float,strength: float) -> void:
	# Compatibility for older controllers. Never layer head rotations onto
	# this native animation, or use low instantaneous strength to restart it.
	if strength>.05: set_dialogue_speaking(true)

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
	# Keep native Idle under the bounded acting accents, rather than looping
	# the same Talk movement. Locomotion and object IK retain priority.
	if in_seat: play_motion("sitting",1.0)
	elif walking: play_motion("walk",requested_speed)
	else: play_motion("idle",1.0)
	cash_grip.restore_pose()
	acting.restore()
	animator.advance(delta)
	dialogue_hold = maxf(0.0,dialogue_hold-delta)
	if dialogue_hold<=0.0: acting.set_speaking(false)
	if is_instance_valid(rig): rig.force_update_all_bone_transforms()
	acting.tick(delta,not walking and not in_seat and not holding)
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
			if is_instance_valid(carried):
				_grip_pair(carried.to_global(Vector3(-.25,0,-.07)),carried.to_global(Vector3(.25,0,-.07)))
			# Cash is solved after animation sampling by InvestmentStory.

	# Native Talk already contains head, spine and arm gestures.
	# Do not accumulate additional rotations on top of Idle or Talk.
