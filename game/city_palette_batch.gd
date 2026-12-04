extends RefCounted
# Equal render state shares one opaque material; authored paint stays per
# vertex/instance. No geometry, collisions or parcel coordinates are changed.
var sources: Dictionary = {}
var shared: Dictionary = {}
func paint(source: StandardMaterial3D) -> Dictionary:
	if source.emission!=Color.BLACK or source.emission_enabled or source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or source.next_pass!=null:
		return {"material":source,"color":Color.WHITE,"kind":""}
	var id := source.get_instance_id()
	if sources.has(id): return sources[id]
	var state: Array = []
	for property in source.get_property_list():
		var key := String(property.name)
		if (int(property.usage)&PROPERTY_USAGE_STORAGE)==0 or key in ["albedo_color","resource_name","resource_path","resource_local_to_scene","script"] or key.begins_with("metadata/"): continue
		var value: Variant = source.get(key)
		state.append([key,value.get_instance_id() if value is Resource else value])
	var signature := var_to_bytes(state).hex_encode().sha256_text()
	var kind := String(source.get_meta("mycity_texture_kind",""))
	if not shared.has(signature):
		var material := source.duplicate() as StandardMaterial3D
		material.albedo_color = Color.WHITE
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.set_meta("mycity_texture_kind",kind)
		shared[signature] = material
	var result := {"material":shared[signature],"color":source.albedo_color,"kind":kind,"key":"palette_"+signature}
	sources[id] = result
	return result
