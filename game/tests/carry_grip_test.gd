extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var avatar := Node3D.new()
	root.add_child(avatar)
	var rig := Skeleton3D.new()
	avatar.add_child(rig)
	rig.add_bone("mixamorig:RightForeArm")
	rig.add_bone("mixamorig:RightHand")
	rig.set_bone_parent(1,0)
	rig.set_bone_pose_position(0,Vector3(-.3,.1,0))
	rig.set_bone_pose_position(1,Vector3(0,-.3,0))
	rig.force_update_all_bone_transforms()
	var grip = preload("res://carry_grip.gd").new()
	var handle := Vector3(0,.506,0)
	var first: Transform3D = grip.held_transform(avatar,null,handle)
	var expected := rig.to_global(rig.get_bone_global_pose(1).origin)+Vector3.DOWN*.045
	if not (first*handle).is_equal_approx(expected):
		push_error("Suitcase handle must coincide with palm")
		quit(1)
		return
	rig.set_bone_pose_position(1,Vector3(0,-.2,.1))
	rig.force_update_all_bone_transforms()
	var second: Transform3D = grip.held_transform(avatar,null,handle)
	if (first*handle).is_equal_approx(second*handle) or not second.basis.y.is_equal_approx(Vector3.UP):
		push_error("Suitcase must follow animated hand and remain upright")
		quit(1)
		return
	# A rig without finger bones must retain the wrist fallback and never fail.
	grip.pose_hand(avatar,1.0)
	grip.restore_pose()
	if not (grip.held_transform(avatar,null,handle)*handle).is_equal_approx(second*handle):
		push_error("Restoring a grip must preserve the animated hand")
		quit(1)
		return
	print("Carry grip regression: OK")
	quit()
