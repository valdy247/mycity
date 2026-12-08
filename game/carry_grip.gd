extends RefCounted
# World-space grip for an upright object. The object can be re-used with
# any handle offset; camera movement never changes the player's grasp.
var rig: Skeleton3D
var hand := -1
var forearm := -1
var finger := -1

func _matches(label: String, aliases: Array) -> bool:
	var name := label.to_lower().replace("_","").replace(".","").replace(":","")
	for alias in aliases:
		if name.ends_with(String(alias)): return true
	return false

func _find_hand(avatar: Node3D) -> void:
	rig = null
	hand = -1
	forearm = -1
	finger = -1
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
			grip = grip.lerp(_joint(finger),.65)
		elif forearm>=0:
			grip += (grip-_joint(forearm)).normalized()*.045
	elif is_instance_valid(proxy):
		grip = proxy.to_global(Vector3(0,-.46,0))
	# The suitcase hangs upright, narrow face beside the leg, and turns
	# with the avatar. Never inherit bone scaling or wrist-roll jitter.
	var orientation := Basis(Vector3.UP,avatar.global_rotation.y+PI*.5)
	return Transform3D(orientation,grip-orientation*handle)
