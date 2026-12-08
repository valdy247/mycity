extends RefCounted
# World-space grip for an upright object. The object can be re-used with
# any handle offset; camera movement never changes the player's grasp.
var rig: Skeleton3D
var hand := -1
var forearm := -1
var upper_arm := -1
var head_bone := -1
var finger := -1
var digits: Dictionary = {}
var original_rotations: Dictionary = {}

func _matches(label: String, aliases: Array) -> bool:
	var name := label.to_lower().replace("_","").replace(".","").replace(":","")
	for alias in aliases:
		if name.ends_with(String(alias)): return true
	return false

func _find_hand(avatar: Node3D) -> void:
	rig = null
	hand = -1
	forearm = -1
	upper_arm = -1
	head_bone = -1
	finger = -1
	digits.clear()
	original_rotations.clear()
	for node in avatar.find_children("*","Skeleton3D",true,false):
		var candidate := node as Skeleton3D
		var wrist := -1
		var elbow := -1
		var knuckle := -1
		for i in range(candidate.get_bone_count()):
			var label := String(candidate.get_bone_name(i))
			if _matches(label,["righthand","rhand","handr"]): wrist = i
			elif _matches(label,["rightforearm","rightlowerarm","rforearm","lowerarmr"]): elbow = i
			elif _matches(label,["righthandmiddle1","rightmiddle1","middle01r","middle1r"]): knuckle = i
		if wrist<0: continue
		rig = candidate
		hand = wrist
		forearm = elbow
		finger = knuckle
		for i in range(rig.get_bone_count()):
			var label := String(rig.get_bone_name(i))
			if _matches(label,["rightarm","rightupperarm","rupperarm","upperarmr"]): upper_arm = i
			if _matches(label,["head"]): head_bone = i
			for digit: String in ["index","middle","ring","pinky","thumb"]:
				for segment in range(1,5):
					var suffix := digit+str(segment)
					if _matches(label,["righthand"+suffix,"right"+suffix]): digits[suffix] = i
		return

func _joint(index: int) -> Vector3:
	return rig.to_global(rig.get_bone_global_pose(index).origin)

func held_transform(avatar: Node3D,proxy: Node3D,handle: Vector3) -> Transform3D:
	if not is_instance_valid(rig) or hand<0: _find_hand(avatar)
	var grip := avatar.to_global(Vector3(-.28,-.24,0))
	if is_instance_valid(rig) and hand>=0:
		grip = _joint(hand)
		# Use the palm rather than the wrist; imported models may have
		# different bone scales and finger naming conventions.
		if finger>=0:
			grip = grip.lerp(_joint(finger),.86)
		elif forearm>=0:
			grip += (grip-_joint(forearm)).normalized()*.045
	elif is_instance_valid(proxy):
		grip = proxy.to_global(Vector3(0,-.46,0))
	# The suitcase hangs upright, narrow face beside the leg, and turns
	# with the avatar. Never inherit bone scaling or wrist-roll jitter.
	var orientation := Basis(Vector3.UP,avatar.global_rotation.y+PI*.5)
	return Transform3D(orientation,grip-orientation*handle)

# Restore the sampled animation before advancing it again. In particular,
# idle/walk clips may not key every finger, so never accumulate corrections.
func restore_pose() -> void:
	if is_instance_valid(rig):
		for index in original_rotations:
			rig.set_bone_pose_rotation(int(index),original_rotations[index])
	original_rotations.clear()

func _rotate(index: int,correction: Quaternion) -> void:
	if not original_rotations.has(index):
		original_rotations[index] = rig.get_bone_pose_rotation(index)
	rig.set_bone_pose_rotation(index,(rig.get_bone_pose_rotation(index)*correction).normalized())
	rig.force_update_all_bone_transforms()

func _world_basis(index: int) -> Basis:
	return (rig.global_basis*rig.get_bone_global_pose(index).basis).orthonormalized()

func _aim(index: int,child: int,direction: Vector3,weight: float) -> void:
	if index<0 or child<0: return
	var current_dir := _joint(child)-_joint(index)
	if current_dir.length_squared()<.000001 or direction.length_squared()<.000001: return
	var inverse := _world_basis(index).inverse()
	var from := (inverse*current_dir.normalized()).normalized()
	var target := (inverse*direction.normalized()).normalized()
	_rotate(index,Quaternion.IDENTITY.slerp(Quaternion(from,target),weight))

# Same wrist twist and phalanx approach as the airport protagonist, but
# expressed in world coordinates so it works with the city avatar's basis.
func pose_hand(avatar: Node3D,weight: float) -> void:
	restore_pose()
	if not is_instance_valid(rig) or hand<0: _find_hand(avatar)
	if not is_instance_valid(rig) or hand<0 or finger<0: return
	var palm := Vector3.DOWN
	var bar := (Basis(Vector3.UP,avatar.global_rotation.y+PI*.5).x).normalized()
	var index: int = int(digits.get("index1",-1))
	var pinky: int = int(digits.get("pinky1",-1))
	_aim(hand,finger,palm,weight)
	# Use the actual palm axis while blending into the grasp.
	palm = (_joint(finger)-_joint(hand)).normalized()
	if palm.length_squared()<.001: return
	if index>=0 and pinky>=0:
		var across := _joint(pinky)-_joint(index)
		across = (across-palm*across.dot(palm)).normalized()
		var target := (bar-palm*bar.dot(palm)).normalized()
		if across.length_squared()>.001 and target.length_squared()>.001:
			if across.dot(target)<0.0: target = -target
			var twist := atan2(palm.dot(across.cross(target)),across.dot(target))
			var axis := (_world_basis(hand).inverse()*palm).normalized()
			_rotate(hand,Quaternion(axis,twist*weight))
	# Curl toward the palm, rather than using a fixed world-side sign.
	# The thumb identifies the radial edge; a cross-product gives the
	# palm normal. Choose the inward-facing normal for the right hand.
	var curl := -avatar.global_basis.x.normalized()
	var thumb: int = int(digits.get("thumb1",-1))
	if index>=0 and pinky>=0:
		var span := (_joint(pinky)-_joint(index)).normalized()
		var normal := palm.cross(span).normalized()
		if normal.length_squared()>.001:
			if normal.dot(curl)<0.0: normal = -normal
			curl = normal
	for digit: String in ["index","middle","ring","pinky"]:
		for segment in range(1,4):
			var bone: int = int(digits.get(digit+str(segment),-1))
			var child: int = int(digits.get(digit+str(segment+1),-1))
			if child<0 and bone>=0:
				var children := rig.get_bone_children(bone)
				if not children.is_empty(): child = children[0]
			if bone<0 or child<0: continue
			var desired := palm*.75+curl*.66
			if segment==2: desired = curl
			elif segment==3: desired = curl*.48-palm*.87
			_aim(bone,child,desired,weight)
	var thumb_next: int = int(digits.get("thumb2",-1))
	if thumb>=0 and thumb_next>=0:
		_aim(thumb,thumb_next,(palm*.65-curl*.60).normalized(),weight*.65)

# Real protagonist arm reach, shared by household actions. Positions are
# measured from the imported skeleton so scaling never stretches the limb.
func can_reach(avatar: Node3D) -> bool:
	if not is_instance_valid(rig) or hand<0: _find_hand(avatar)
	return is_instance_valid(rig) and upper_arm>=0 and forearm>=0 and hand>=0

func mouth_point(avatar: Node3D) -> Vector3:
	if can_reach(avatar) and head_bone>=0:
		return _joint(head_bone)+Vector3.UP*.045+avatar.global_basis.z.normalized()*.105
	return avatar.to_global(Vector3(0,.49,.14))

func reach_palm(avatar: Node3D,target: Vector3,palm_direction: Vector3,weight: float) -> Vector3:
	if not can_reach(avatar): return target
	rig.force_update_all_bone_transforms()
	var shoulder := _joint(upper_arm)
	var upper_length := shoulder.distance_to(_joint(forearm))
	var fore_length := _joint(forearm).distance_to(_joint(hand))
	if minf(upper_length,fore_length)<.001: return _joint(hand)
	var palm := palm_direction.normalized()
	var palm_length := .045
	if finger>=0: palm_length = clampf(_joint(hand).distance_to(_joint(finger))*.86,.025,.10)
	var offset := target-palm*palm_length-shoulder
	if offset.length_squared()<.000001: return _joint(hand)
	var ray := offset.normalized()
	var reach := clampf(offset.length(),absf(upper_length-fore_length)+.001,upper_length+fore_length-.002)
	var wrist := shoulder+ray*reach
	var along := (upper_length*upper_length+reach*reach-fore_length*fore_length)/(2.0*reach)
	var bend := sqrt(maxf(0.0,upper_length*upper_length-along*along))
	# Prefer the outside of the torso and downward, not through the chest.
	var pole := -avatar.global_basis.x.normalized()*.65+Vector3.DOWN
	var perpendicular := (pole-ray*pole.dot(ray)).normalized()
	if perpendicular.length_squared()<.001: perpendicular = ray.cross(avatar.global_basis.z).normalized()
	var elbow := shoulder+ray*along+perpendicular*bend
	_aim(upper_arm,forearm,elbow-shoulder,weight)
	_aim(forearm,hand,wrist-_joint(forearm),weight)
	if finger>=0: _aim(hand,finger,palm,weight)
	var solved := _joint(hand)
	if finger>=0: solved = solved.lerp(_joint(finger),.86)
	else: solved += palm*palm_length
	return solved
