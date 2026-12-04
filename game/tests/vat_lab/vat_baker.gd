extends RefCounted
# Isolated procedural adapter of GalamilGames' MIT generator and Antz' MIT
# playback shader. Pinned originals and licenses are in third_party/.
# Only call before measurement: baking performs GPU readback and awaits frames.
const VAT_SHADER = preload("res://tests/vat_lab/vat_material.gdshader")
const Human = preload("res://daniel_humanoid.gd")
const Person = preload("res://street_person.gd")

static func _failure(message: String) -> Dictionary:
	push_error("VAT laboratory baker: "+message)
	return {"error":message}

static func _texture_channel(channel: int) -> Vector4:
	match channel:
		0: return Vector4(1,0,0,0)
		1: return Vector4(0,1,0,0)
		2: return Vector4(0,0,1,0)
		3: return Vector4(0,0,0,1)
		4: return Vector4(.3333333333,.3333333333,.3333333333,0)
	return Vector4(1,0,0,0)

static func _vector_stats(values: PackedVector3Array) -> Dictionary:
	var minimum := INF
	var maximum := 0.0
	var short := 0
	var non_finite := 0
	for value in values:
		if not value.is_finite(): non_finite += 1
		var length := value.length()
		minimum = minf(minimum,length)
		maximum = maxf(maximum,length)
		if length<.9: short += 1
	return {"count":values.size(),"min_length":minimum if not values.is_empty() else 0.0,"max_length":maximum,"below_0_9":short,"non_finite":non_finite}

static func _tangent_stats(values: PackedFloat32Array,normals: PackedVector3Array) -> Dictionary:
	var vectors := PackedVector3Array()
	var bad_handedness := 0
	var max_dot := 0.0
	for index in range(values.size()/4):
		var offset := index*4
		var value := Vector3(values[offset],values[offset+1],values[offset+2])
		vectors.append(value)
		if absf(absf(values[offset+3])-1.0)>.001: bad_handedness += 1
		if index<normals.size(): max_dot = maxf(max_dot,absf(value.normalized().dot(normals[index].normalized())))
	var result := _vector_stats(vectors)
	result.bad_handedness = bad_handedness
	result.max_abs_normal_dot = max_dot
	return result

static func _immutable_stats(original: Array,baked: Array) -> Dictionary:
	var source_uv: PackedVector2Array = original[Mesh.ARRAY_TEX_UV]
	var baked_uv: PackedVector2Array = baked[Mesh.ARRAY_TEX_UV]
	var maximum_uv_error := 0.0
	var non_finite_uv := 0
	for index in range(mini(source_uv.size(),baked_uv.size())):
		if not baked_uv[index].is_finite(): non_finite_uv += 1
		maximum_uv_error = maxf(maximum_uv_error,source_uv[index].distance_to(baked_uv[index]))
	var source_colors: PackedColorArray = original[Mesh.ARRAY_COLOR]
	var baked_colors: PackedColorArray = baked[Mesh.ARRAY_COLOR]
	var black_colors := 0
	for value in baked_colors:
		if value.r+value.g+value.b<.01: black_colors += 1
	return {"source_uv_count":source_uv.size(),"baked_uv_count":baked_uv.size(),"max_uv_error":maximum_uv_error,"non_finite_baked_uv":non_finite_uv,"source_color_count":source_colors.size(),"baked_color_count":baked_colors.size(),"baked_black_colors":black_colors,"colors_equal":source_colors==baked_colors,"indices_equal":original[Mesh.ARRAY_INDEX]==baked[Mesh.ARRAY_INDEX]}

static func _material(source: Material,enabled: bool) -> ShaderMaterial:
	if source!=null and source.has_meta("vat_lab_source_material"): source = source.get_meta("vat_lab_source_material") as Material
	var standard := source as StandardMaterial3D
	if standard==null: return null
	# The controlled worker model has two opaque double-sided PBR materials.
	# Reject unsupported features rather than silently changing its appearance.
	if standard.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or standard.shading_mode!=BaseMaterial3D.SHADING_MODE_PER_PIXEL or standard.cull_mode!=BaseMaterial3D.CULL_DISABLED or standard.emission_enabled or standard.ao_enabled or standard.uv1_triplanar:
		return null
	var material := ShaderMaterial.new()
	material.shader = VAT_SHADER
	material.set_meta("vat_lab_source_material",standard)
	material.set_shader_parameter("vat_enabled",enabled)
	material.set_shader_parameter("surface_albedo",standard.albedo_color)
	material.set_shader_parameter("has_albedo_texture",standard.albedo_texture!=null)
	if standard.albedo_texture!=null: material.set_shader_parameter("surface_albedo_texture",standard.albedo_texture)
	material.set_shader_parameter("has_normal_texture",standard.normal_enabled and standard.normal_texture!=null)
	if standard.normal_texture!=null: material.set_shader_parameter("surface_normal_texture",standard.normal_texture)
	material.set_shader_parameter("surface_normal_scale",standard.normal_scale)
	material.set_shader_parameter("surface_roughness",standard.roughness)
	material.set_shader_parameter("has_roughness_texture",standard.roughness_texture!=null)
	if standard.roughness_texture!=null: material.set_shader_parameter("surface_roughness_texture",standard.roughness_texture)
	material.set_shader_parameter("roughness_channel",_texture_channel(standard.roughness_texture_channel))
	material.set_shader_parameter("surface_metallic",standard.metallic)
	material.set_shader_parameter("has_metallic_texture",standard.metallic_texture!=null)
	if standard.metallic_texture!=null: material.set_shader_parameter("surface_metallic_texture",standard.metallic_texture)
	material.set_shader_parameter("metallic_channel",_texture_channel(standard.metallic_texture_channel))
	material.set_shader_parameter("surface_specular",standard.metallic_specular)
	material.set_shader_parameter("surface_vertex_color",standard.vertex_color_use_as_albedo)
	material.set_shader_parameter("surface_uv_scale",standard.uv1_scale)
	material.set_shader_parameter("surface_uv_offset",standard.uv1_offset)
	material.render_priority = standard.render_priority
	return material

static func apply_reference_materials(human: Human) -> Dictionary:
	var originals: Array = []
	for source: MeshInstance3D in human.sources:
		for index in range(source.mesh.get_surface_count()):
			var original := source.get_active_material(index)
			var material := _material(original,false)
			if material==null: return _failure("reference material has unsupported PBR features")
			originals.append({"source":source,"surface":index,"material":source.get_surface_override_material(index)})
			source.set_surface_override_material(index,material)
	return {"originals":originals}

static func restore_reference_materials(record: Dictionary) -> void:
	for entry in record.get("originals",[]):
		if is_instance_valid(entry.source): entry.source.set_surface_override_material(int(entry.surface),entry.material)

static func _capture_state(human: Human,actor: Person) -> Dictionary:
	var bones: Array = []
	for index in range(human.rig.get_bone_count()):
		bones.append([human.rig.get_bone_pose_position(index),human.rig.get_bone_pose_rotation(index),human.rig.get_bone_pose_scale(index)])
	var pivots: Array = []
	for group in [actor.get("limbs"),actor.get("knees"),actor.get("arms")]:
		for pivot: Node3D in group: pivots.append({"node":pivot,"rotation":pivot.rotation})
	return {"bones":bones,"pivots":pivots,"phase":actor.get("phase"),"idle_phase":actor.get("idle_phase"),"stride_weight":actor.get("stride_weight"),"gait":actor.get("gait"),"human_process":human.is_processing(),"actor_process":actor.is_processing(),"last_angles":human.last_angles.duplicate(),"actor_transform":actor.transform,"mount_transform":human.model_mount.transform,"motion_time":human.motion_time}

static func _restore_state(human: Human,actor: Person,state: Dictionary) -> void:
	for index in range(state.bones.size()):
		human.rig.set_bone_pose_position(index,state.bones[index][0])
		human.rig.set_bone_pose_rotation(index,state.bones[index][1])
		human.rig.set_bone_pose_scale(index,state.bones[index][2])
	for pivot in state.pivots:
		if is_instance_valid(pivot.node): pivot.node.rotation = pivot.rotation
	for key in ["phase","idle_phase","stride_weight","gait"]: actor.set(key,state[key])
	actor.transform = state.actor_transform
	human.model_mount.transform = state.mount_transform
	human.motion_time = float(state.motion_time)
	human.last_angles = state.last_angles
	human.rig.force_update_all_bone_transforms()
	human.set_process(bool(state.human_process))
	actor.set_process(bool(state.actor_process))

static func bake(human: Human,actor: Person,config: Dictionary = {}) -> Dictionary:
	if DisplayServer.get_name()=="headless": return _failure("a real renderer is required for representative skin readback")
	if not is_instance_valid(human) or not bool(human.get("initialized")) or not is_instance_valid(actor): return _failure("initialized human and actor are required")
	var pose: Callable = config.get("pose_callable",Callable())
	if not pose.is_valid(): return _failure("pose_callable(seconds, clip_name) is required")
	var fps := float(config.get("fps",30.0))
	var duration := float(config.get("duration",2.0))
	var names: Array = config.get("clips",["walk","idle"])
	var frame_count := maxi(2,int(round(fps*duration)))
	var total_frames := frame_count*names.size()
	if fps<=0.0 or duration<=0.0 or names.is_empty() or total_frames>8192: return _failure("invalid sampling configuration")
	var started := Time.get_ticks_usec()
	var state := _capture_state(human,actor)
	human.set_process(false)
	actor.set_process(false)
	var surfaces: Array = []
	var clips: Dictionary = {}
	var total_vertices := 0
	for source: MeshInstance3D in human.sources:
		for index in range(source.mesh.get_surface_count()):
			var arrays := source.mesh.surface_get_arrays(index)
			var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if count==0 or count>=8192:
				_restore_state(human,actor,state)
				return _failure("surface vertex count is outside this controlled adapter's limit")
			var material := _material(source.get_active_material(index),true)
			if material==null:
				_restore_state(human,actor,state)
				return _failure("VAT source material has unsupported PBR features")
			var entry := {"source":source,"source_surface":index,"source_arrays":arrays,"vertex_count":count,"material":material,"transform":Transform3D.IDENTITY,"mesh":null,"first_positions":PackedVector3Array(),"bounds":AABB(),"cast_shadow":source.cast_shadow}
			for key in ["position_image","normal_image","tangent_image"]: entry[key] = Image.create_empty(count,total_frames,false,Image.FORMAT_RGBAF)
			surfaces.append(entry)
			total_vertices += count
	var max_motion := 0.0
	var max_texture_error := 0.0
	for clip_index in range(names.size()):
		var name := String(names[clip_index])
		clips[name] = {"start_frame":clip_index*frame_count,"frame_count":frame_count,"duration":duration}
		for clip_frame in range(frame_count):
			var texture_frame := clip_index*frame_count+clip_frame
			pose.call(float(clip_frame)/fps,name)
			human.rig.force_update_all_bone_transforms()
			# Same synchronization as Galamil's generator. No readback is timed.
			await actor.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var snapshots: Dictionary = {}
			for source: MeshInstance3D in human.sources:
				if source.get_skin_reference()==null:
					_restore_state(human,actor,state)
					return _failure("source skin is not registered")
				var baked := source.bake_mesh_from_current_skeleton_pose()
				if baked==null:
					_restore_state(human,actor,state)
					return _failure("skeleton snapshot failed")
				snapshots[source.get_instance_id()] = baked
			for entry in surfaces:
				var source: MeshInstance3D = entry.source
				var baked: ArrayMesh = snapshots[source.get_instance_id()]
				var arrays := baked.surface_get_arrays(int(entry.source_surface))
				var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				if positions.size()!=int(entry.vertex_count) or normals.size()!=positions.size() or tangents.size()!=positions.size()*4:
					_restore_state(human,actor,state)
					return _failure("baked topology, normals or tangents changed")
				if texture_frame==0:
					entry.diagnostics = {"surface":int(entry.source_surface),"immutable_attributes":_immutable_stats(entry.source_arrays,arrays),"source_normals":_vector_stats(entry.source_arrays[Mesh.ARRAY_NORMAL]),"baked_normals":_vector_stats(normals),"source_tangents":_tangent_stats(entry.source_arrays[Mesh.ARRAY_TANGENT],entry.source_arrays[Mesh.ARRAY_NORMAL]),"baked_tangents":_tangent_stats(tangents,normals),"material_has_albedo":entry.material.get_shader_parameter("has_albedo_texture"),"material_has_normal":entry.material.get_shader_parameter("has_normal_texture"),"material_vertex_color":entry.material.get_shader_parameter("surface_vertex_color"),"material_albedo":str(entry.material.get_shader_parameter("surface_albedo")),"albedo_texture":str(entry.material.get_shader_parameter("surface_albedo_texture"))}
					print("VAT_SURFACE_DIAGNOSTIC ",JSON.stringify(entry.diagnostics))
				var relative := actor.global_transform.affine_inverse()*source.global_transform
				var normal_basis := relative.basis.inverse().transposed()
				var uv2 := PackedVector2Array()
				uv2.resize(positions.size())
				for vertex in range(positions.size()):
					positions[vertex] = relative*positions[vertex]
					normals[vertex] = (normal_basis*normals[vertex]).normalized()
					var offset := vertex*4
					var tangent := (relative.basis*Vector3(tangents[offset],tangents[offset+1],tangents[offset+2])).normalized()
					tangents[offset] = tangent.x
					tangents[offset+1] = tangent.y
					tangents[offset+2] = tangent.z
					var handedness := tangents[offset+3]*(-1.0 if relative.basis.determinant()<0.0 else 1.0)
					tangents[offset+3] = handedness
					var position: Vector3 = positions[vertex]
					var normal: Vector3 = normals[vertex]
					if not position.is_finite() or not normal.is_finite() or not tangent.is_finite():
						_restore_state(human,actor,state)
						return _failure("non-finite deformed data")
					entry.position_image.set_pixel(vertex,texture_frame,Color(position.x,position.y,position.z,1))
					entry.normal_image.set_pixel(vertex,texture_frame,Color(normal.x,normal.y,normal.z,1))
					entry.tangent_image.set_pixel(vertex,texture_frame,Color(tangent.x,tangent.y,tangent.z,handedness))
					var encoded: Color = entry.position_image.get_pixel(vertex,texture_frame)
					max_texture_error = maxf(max_texture_error,position.distance_to(Vector3(encoded.r,encoded.g,encoded.b)))
					if texture_frame==0:
						entry.bounds = AABB(position,Vector3.ZERO) if vertex==0 else entry.bounds.expand(position)
					else:
						entry.bounds = entry.bounds.expand(position)
						max_motion = maxf(max_motion,position.distance_to(entry.first_positions[vertex]))
					uv2[vertex] = Vector2((float(vertex)+.5)/float(positions.size()),0)
				if texture_frame==0:
					entry.first_positions = positions.duplicate()
					# Skin snapshots only supply deformation. Preserve immutable UV,
					# vertex colors and indices from the actual imported source.
					var static_arrays: Array = entry.source_arrays.duplicate(true)
					static_arrays[Mesh.ARRAY_VERTEX] = positions
					static_arrays[Mesh.ARRAY_NORMAL] = normals
					static_arrays[Mesh.ARRAY_TANGENT] = tangents
					static_arrays[Mesh.ARRAY_TEX_UV2] = uv2
					static_arrays[Mesh.ARRAY_BONES] = null
					static_arrays[Mesh.ARRAY_WEIGHTS] = null
					var mesh := ArrayMesh.new()
					mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,static_arrays)
					entry.mesh = mesh
	for entry in surfaces:
		entry.position_texture = ImageTexture.create_from_image(entry.position_image)
		entry.normal_texture = ImageTexture.create_from_image(entry.normal_image)
		entry.tangent_texture = ImageTexture.create_from_image(entry.tangent_image)
		entry.material.set_shader_parameter("vat_positions",entry.position_texture)
		entry.material.set_shader_parameter("vat_normals",entry.normal_texture)
		entry.material.set_shader_parameter("vat_tangents",entry.tangent_texture)
		entry.material.set_shader_parameter("vat_fps",fps)
		entry.material.set_shader_parameter("vat_total_frames",float(total_frames))
		entry.mesh.surface_set_material(0,entry.material)
		entry.mesh.custom_aabb = entry.bounds.grow(.01)
	var validation := await _validate(human,actor,pose,surfaces,clips,fps,max_motion)
	for entry in surfaces:
		entry.erase("source")
		entry.erase("source_arrays")
		entry.erase("first_positions")
	_restore_state(human,actor,state)
	if not bool(validation.get("passed",false)): return _failure("independent VAT keyframe validation failed: "+JSON.stringify(validation))
	return {"surfaces":surfaces,"clips":clips,"fps":fps,"frames":total_frames,"duration":duration,"vertices":total_vertices,"texture_bytes":total_vertices*total_frames*16*3,"texture_format":"RGBA32F positions + normals + tangent/handedness, no mipmaps","max_keyframe_texture_position_error":max_texture_error,"max_motion_from_first_frame":max_motion,"validation":validation,"bake_ms":float(Time.get_ticks_usec()-started)/1000.0,"material_policy":"same opaque PBR shader on rig and VAT; original albedo/normal maps/roughness/specular retained; no atlas, decimation or alpha change"}

static func _validate(human: Human,actor: Person,pose: Callable,surfaces: Array,clips: Dictionary,fps: float,max_motion: float) -> Dictionary:
	var max_position_error := 0.0
	var max_normal_error := 0.0
	var max_tangent_error := 0.0
	var uv_mismatches := 0
	var checked_vertices := 0
	var checked_frames := 0
	var short_normals := 0
	var short_tangents := 0
	# Read the uploaded images independently from ImageTexture, not only the
	# authoring Image, to verify signed float storage and surface addressing.
	var decoded: Array = []
	for entry in surfaces:
		decoded.append([entry.position_texture.get_image(),entry.normal_texture.get_image(),entry.tangent_texture.get_image()])
		var uv2: PackedVector2Array = entry.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		for vertex in range(uv2.size()):
			if int(floor(uv2[vertex].x*float(entry.vertex_count)))!=vertex: uv_mismatches += 1
	for clip_name in clips:
		var clip: Dictionary = clips[clip_name]
		for clip_frame in [0,mini(7,int(clip.frame_count)-1),floori(float(clip.frame_count)*.5),int(clip.frame_count)-1]:
			pose.call(float(clip_frame)/fps,String(clip_name))
			human.rig.force_update_all_bone_transforms()
			await actor.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var snapshots: Dictionary = {}
			for source: MeshInstance3D in human.sources: snapshots[source.get_instance_id()] = source.bake_mesh_from_current_skeleton_pose()
			for surface_index in range(surfaces.size()):
				var entry: Dictionary = surfaces[surface_index]
				var source: MeshInstance3D = entry.source
				var snapshot: ArrayMesh = snapshots[source.get_instance_id()]
				var arrays := snapshot.surface_get_arrays(int(entry.source_surface))
				var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				var relative := actor.global_transform.affine_inverse()*source.global_transform
				var normal_basis := relative.basis.inverse().transposed()
				var texture_frame := int(clip.start_frame)+int(clip_frame)
				for vertex in range(positions.size()):
					var position := relative*positions[vertex]
					var normal := (normal_basis*normals[vertex]).normalized()
					var offset := vertex*4
					var tangent := (relative.basis*Vector3(tangents[offset],tangents[offset+1],tangents[offset+2])).normalized()
					var actual_position: Color = decoded[surface_index][0].get_pixel(vertex,texture_frame)
					var actual_normal: Color = decoded[surface_index][1].get_pixel(vertex,texture_frame)
					var actual_tangent: Color = decoded[surface_index][2].get_pixel(vertex,texture_frame)
					if Vector3(actual_normal.r,actual_normal.g,actual_normal.b).length()<.9: short_normals += 1
					if Vector3(actual_tangent.r,actual_tangent.g,actual_tangent.b).length()<.9: short_tangents += 1
					max_position_error = maxf(max_position_error,position.distance_to(Vector3(actual_position.r,actual_position.g,actual_position.b)))
					max_normal_error = maxf(max_normal_error,normal.distance_to(Vector3(actual_normal.r,actual_normal.g,actual_normal.b)))
					max_tangent_error = maxf(max_tangent_error,tangent.distance_to(Vector3(actual_tangent.r,actual_tangent.g,actual_tangent.b)))
					checked_vertices += 1
			checked_frames += 1
	return {"passed":uv_mismatches==0 and short_normals==0 and short_tangents==0 and max_position_error<=.0001 and max_normal_error<=.001 and max_tangent_error<=.001 and max_motion>.01,"max_position_error_metres":max_position_error,"max_normal_vector_error":max_normal_error,"max_tangent_vector_error":max_tangent_error,"uv_address_mismatches":uv_mismatches,"short_normals":short_normals,"short_tangents":short_tangents,"checked_vertex_frames":checked_vertices,"checked_frames":checked_frames,"max_motion_from_first_frame_metres":max_motion,"scope":"independent reposed skeleton snapshots vs uploaded texture keyframes; does not assert between-frame interpolation equals continuous skeletal deformation"}

static func create_instances(data: Dictionary,parent: Node3D,transforms: Array,clip_names: Array = [],phases: Array = []) -> Array[MultiMeshInstance3D]:
	var nodes: Array[MultiMeshInstance3D] = []
	for entry in data.surfaces:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		# Compatibility must receive an explicit neutral instance color. The
		# worker's head material multiplies vertex COLOR; leaving the instance
		# color buffer disabled rendered that surface black on this Intel GPU.
		multimesh.use_colors = true
		multimesh.mesh = entry.mesh
		multimesh.instance_count = transforms.size()
		for index in range(transforms.size()):
			var clip_name := String(clip_names[index]) if index<clip_names.size() else "walk"
			var clip: Dictionary = data.clips[clip_name]
			var phase := float(phases[index]) if index<phases.size() else 0.0
			multimesh.set_instance_transform(index,transforms[index]*entry.transform)
			multimesh.set_instance_custom_data(index,Color(phase,float(clip.start_frame),float(clip.frame_count),1))
			multimesh.set_instance_color(index,Color.WHITE)
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.cast_shadow = int(entry.cast_shadow)
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		parent.add_child(node)
		nodes.append(node)
	return nodes

static func set_time(data: Dictionary,seconds: float) -> void:
	for entry in data.surfaces: entry.material.set_shader_parameter("lab_time",seconds)

static func release_cpu_images(data: Dictionary) -> void:
	for entry in data.surfaces:
		for key in ["position_image","normal_image","tangent_image"]: entry.erase(key)
