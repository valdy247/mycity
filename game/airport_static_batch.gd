extends RefCounted
# Only immutable opaque boxes. Gameplay props, transparent glass and collision
# bodies stay separate. Small spatial groups retain useful frustum culling.
static func pack_boxes(parent: Node3D,unit_box: Mesh,excluded: Array) -> Dictionary:
	var groups := {}
	var originals: Array[MeshInstance3D] = []
	for child in parent.get_children():
		if not child is MeshInstance3D or child in excluded: continue
		var visual := child as MeshInstance3D
		if visual.mesh!=unit_box or not visual.visible: continue
		var material := visual.material_override as StandardMaterial3D
		if material==null or material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED: continue
		var cell := Vector3i(floori(visual.position.x/32.0),floori(visual.position.y/8.0),floori(visual.position.z/32.0))
		var key := str(cell)+":"+str(material.get_instance_id())
		if not groups.has(key): groups[key] = {"mat":material,"transforms":[],"origin":Vector3(cell.x*32.0,cell.y*8.0,cell.z*32.0)}
		var transform := visual.transform
		transform.origin -= Vector3(groups[key].origin)
		groups[key].transforms.append(transform)
		originals.append(visual)
	for entry in groups.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = unit_box
		multi.instance_count = entry.transforms.size()
		for i in range(multi.instance_count): multi.set_instance_transform(i,entry.transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.name = "AirportStaticBoxes"
		instance.multimesh = multi
		instance.material_override = entry.mat
		instance.position = entry.origin
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
	for visual in originals:
		# Remove only the renderer. Sibling StaticBody3D nodes remain intact.
		visual.hide()
		visual.queue_free()
	return {"boxes":originals.size(),"batches":groups.size()}
