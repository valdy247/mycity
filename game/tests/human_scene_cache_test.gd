extends SceneTree
const Cache = preload("res://human_scene_cache.gd")
const Human = preload("res://daniel_humanoid.gd")
const SOURCE := "res://characters/local/airport_worker.glb"
var failures := 0
var folder := "user://human_scene_cache_test_"+str(OS.get_process_id())

func _check(ok: bool,message: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL human cache: ",message)

func _initialize() -> void:
	_check(Cache.read("../invalid",folder).is_empty(),"reject invalid cache keys")
	_check(Cache.key_for("res://missing-human.glb",1024).is_empty(),"missing source has no usable cache")
	var key := Cache.key_for(SOURCE,1024)
	_check(key.length()==64,"source hash key")
	_check(key!=Cache.key_for(SOURCE,512),"texture-cap invalidation")
	DirAccess.make_dir_recursive_absolute(folder)
	var probe := folder+"/source.dat"
	var file := FileAccess.open(probe,FileAccess.WRITE)
	file.store_string("before")
	file.close()
	var before := Cache.key_for(probe,1024)
	file = FileAccess.open(probe,FileAccess.WRITE)
	file.store_string("after")
	file.close()
	_check(before!=Cache.key_for(probe,1024),"source-content invalidation")
	var adapter := Human.new()
	var invalid_model := Node3D.new()
	_check(not adapter._prepared_model_usable(invalid_model),"unusable cached scene cannot bypass source fallback")
	invalid_model.free()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	_check(doc.append_from_file(ProjectSettings.globalize_path(SOURCE),state)==OK,"source GLB imports")
	var model := doc.generate_scene(state) as Node3D
	_check(model!=null,"source scene exists")
	if model==null:
		adapter.free()
		_cleanup()
		quit(1)
		return
	adapter._read_humanoid(state.json)
	adapter._optimize_airport_textures(model)
	adapter._own_children(model,model)
	var packed := PackedScene.new()
	_check(packed.pack(model)==OK,"prepared model packs")
	_check(Cache.read(key,folder).is_empty(),"cold miss")
	_check(Cache.write(key,packed,adapter.human_names,folder),"atomic scene and manifest write")
	var hit := Cache.read(key,folder)
	_check(not hit.is_empty(),"prepared scene cache hit")
	if not hit.is_empty():
		_check(hit.human_names==adapter.human_names,"VRM bone map preserved")
		var restored := (hit.scene as PackedScene).instantiate() as Node3D
		_check(restored!=null,"cached scene instantiates")
		if restored!=null:
			_check(adapter._prepared_model_usable(restored),"prepared model passes loader validity check")
			_compare(model,restored)
			restored.free()
		# Rewrite a manifest to an existing key, as a failed/old cache retry would.
		_check(Cache.write(key,packed,adapter.human_names,folder),"existing manifest can be replaced")
		var manifest := FileAccess.open(folder+"/"+key+".json",FileAccess.READ)
		var data: Dictionary = JSON.parse_string(manifest.get_as_text())
		manifest.close()
		var cached_scene := folder+"/"+key+"_"+String(data.scene_digest)+".scn"
		file = FileAccess.open(cached_scene,FileAccess.WRITE)
		file.store_string("truncated cached scene")
		file.close()
		_check(Cache.read(key,folder).is_empty(),"corrupt scene fails safely")
	_check(Cache.read(Cache.key_for(SOURCE,512),folder).is_empty(),"other cap cannot reuse scene")
	model.free()
	adapter.free()
	_cleanup()
	if failures==0: print("Human prepared-scene cache: rig/material/texture roundtrip, source/cap invalidation, atomic rewrite and corruption fallback: PASS")
	quit(0 if failures==0 else 1)

func _compare(source: Node3D,restored: Node3D) -> void:
	var source_rigs := source.find_children("*","Skeleton3D",true,false)
	var rigs := restored.find_children("*","Skeleton3D",true,false)
	_check(source_rigs.size()==rigs.size() and not rigs.is_empty(),"skeleton count preserved")
	if not rigs.is_empty(): _check((rigs[0] as Skeleton3D).get_bone_count()==(source_rigs[0] as Skeleton3D).get_bone_count(),"bone count preserved")
	var source_meshes := source.find_children("*","MeshInstance3D",true,false)
	var meshes := restored.find_children("*","MeshInstance3D",true,false)
	_check(source_meshes.size()==meshes.size() and not meshes.is_empty(),"mesh count preserved")
	for i in range(meshes.size()):
		var mesh := meshes[i] as MeshInstance3D
		_check(mesh.skin!=null and mesh.get_node_or_null(mesh.skeleton) is Skeleton3D,"skin remains connected to rig")
		_check(mesh.mesh.get_surface_count()==source_meshes[i].mesh.get_surface_count(),"surface count preserved")
		for j in range(mesh.mesh.get_surface_count()):
			var material := mesh.get_active_material(j) as StandardMaterial3D
			_check(material!=null,"material survives scene serialization")
			if material==null: continue
			for property in ["albedo_texture","normal_texture","roughness_texture","metallic_texture","ao_texture"]:
				var texture: Texture2D = material.get(property)
				if texture!=null: _check(maxi(texture.get_width(),texture.get_height())<=Human.AIRPORT_TEXTURE_CAP,"prepared texture remains capped")

func _cleanup() -> void:
	# Test-owned files only; no recursion and no gameplay-save paths.
	var directory := DirAccess.open(folder)
	if directory==null: return
	for name in directory.get_files(): DirAccess.remove_absolute(folder+"/"+name)
	DirAccess.remove_absolute(folder)
