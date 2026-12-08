extends "res://carry_grip.gd"
# A banknote stack rests on the palm surface, not at the wrist joint.
# Uses the same right-hand IK as the household interactions.
const WIDTH := .125
const DEPTH := .062
const THICKNESS := .018

func ready_for(avatar: Node3D) -> bool:
	if not can_reach(avatar): return false
	if finger<0 or not digits.has("index1") or not digits.has("pinky1"):
		for i in range(rig.get_bone_count()):
			var label := String(rig.get_bone_name(i))
			for digit: String in ["index","middle","ring","pinky","thumb"]:
				var other := "little" if digit=="pinky" else digit
				for segment in range(1,5):
					var suffix := digit+str(segment)
					var alternate := other+str(segment)
					if _matches(label,["righthand"+suffix,"right"+suffix,"righthand"+alternate,"right"+alternate,suffix+"r",alternate+"r"]):
						digits[suffix] = i
		finger = int(digits.get("middle1",finger))
	return finger>=0 and digits.has("index1") and digits.has("pinky1")

func offer_point(avatar: Node3D,toward: Vector3) -> Vector3:
	if not ready_for(avatar): return Vector3.INF
	return _joint(upper_arm)+Vector3.DOWN*.34+toward.normalized()*.30

func _frame() -> Transform3D:
	var index: int = int(digits.get("index1",-1))
	var pinky: int = int(digits.get("pinky1",-1))
	if index<0 or pinky<0 or finger<0: return Transform3D(Basis.IDENTITY,Vector3.INF)
	var wrist := _joint(hand)
	var knuckles := (_joint(index)+_joint(pinky))*.5
	var length := (_joint(finger)-wrist).normalized()
	var across := _joint(pinky)-_joint(index)
	across = (across-length*across.dot(length)).normalized()
	var normal := length.cross(across).normalized()
	if minf(length.length_squared(),across.length_squared())<.5: return Transform3D(Basis.IDENTITY,Vector3.INF)
	# Measured wrist-to-knuckle distance scales the offset for either actor.
	var palm_depth := clampf(wrist.distance_to(knuckles)*.22,.014,.026)
	var center := wrist.lerp(knuckles,.76)+length*.013+normal*(palm_depth+THICKNESS*.5+.003)
	return Transform3D(Basis(across,normal,length).orthonormalized(),center)

func pose_cash(avatar: Node3D,target: Vector3,toward: Vector3,weight: float=1.0,grasp: float=1.0,palm_up: bool=true) -> Transform3D:
	if not ready_for(avatar) or not target.is_finite(): return Transform3D(Basis.IDENTITY,Vector3.INF)
	var direction := toward.normalized()
	if direction.length_squared()<.5: direction = avatar.global_basis.z.normalized()
	var palm := (direction+Vector3.UP*.13).normalized()
	var surface := Vector3.UP if palm_up else Vector3.DOWN
	# The IK target is the palm itself, but target denotes the cash center.
	# Compensate for the thickness of the hand and the stack.
	var aim_target := target-surface*.032-palm*.012
	var frame := _align_cash(avatar,aim_target,palm,surface,weight)
	if weight>=.99 and frame.origin.is_finite():
		# Resolve the residual offset using measured bone positions, not a
		# fixed coordinate on the character root. Two bounded corrections.
		for attempt in range(2):
			var error := target-frame.origin
			if error.length()<.012: break
			aim_target += error.limit_length(.12)
			frame = _align_cash(avatar,aim_target,palm,surface,weight)
	if not frame.origin.is_finite(): return frame
	var length := frame.basis.z
	var normal := frame.basis.y
	# A shallow grasp rather than a closed fist: the distal fingers support
	# the far edge of the banknotes and the thumb presses from the side.
	for digit: String in ["index","middle","ring","pinky"]:
		for segment in range(1,4):
			var bone: int = int(digits.get(digit+str(segment),-1))
			var child: int = int(digits.get(digit+str(segment+1),-1))
			if bone<0: continue
			if child<0:
				var children := rig.get_bone_children(bone)
				if not children.is_empty(): child = children[0]
			if child<0: continue
			var desired := length*.94+normal*.34
			if segment==2: desired = length*.44+normal*.90
			elif segment==3: desired = -length*.42+normal*.91
			_aim(bone,child,desired,weight*.83*grasp)
	var thumb: int = int(digits.get("thumb1",-1))
	var next_thumb: int = int(digits.get("thumb2",-1))
	if thumb>=0 and next_thumb>=0:
		var thumb_target := frame.origin+normal*(THICKNESS*.5+.008)-frame.basis.x*.035
		_aim(thumb,next_thumb,thumb_target-_joint(thumb),weight*.7*grasp)
	return _frame()

# Orient either an offering palm (up) or a receiving grip (down).
func _align_cash(avatar: Node3D,target: Vector3,palm: Vector3,surface: Vector3,weight: float) -> Transform3D:
	reach_palm(avatar,target,palm,weight)
	var frame := _frame()
	if not frame.origin.is_finite(): return frame
	var length := frame.basis.z
	var normal := frame.basis.y
	var desired := (surface-length*surface.dot(length)).normalized()
	if desired.length_squared()>.5:
		var twist := atan2(length.dot(normal.cross(desired)),normal.dot(desired))
		var axis := (_world_basis(hand).inverse()*length).normalized()
		_rotate(hand,Quaternion(axis,twist*weight))
	return _frame()

func shoulder_point(avatar: Node3D) -> Vector3:
	if not ready_for(avatar): return Vector3.INF
	return _joint(upper_arm)

func pocket_point(avatar: Node3D,toward: Vector3) -> Vector3:
	if not ready_for(avatar): return Vector3.INF
	return _joint(upper_arm)+Vector3.DOWN*.54+toward.normalized()*.12
