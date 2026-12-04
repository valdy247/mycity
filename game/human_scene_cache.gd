extends RefCounted
# Disposable prepared humanoid scenes. This folder never contains game saves.
# A manifest is published only after a complete, checksummed scene is written.
const Derived = preload("res://city_derived_cache.gd")
const DIRECTORY := "user://human_scene_cache_v1"
const FORMAT_VERSION := 1
const MAX_SCENE_BYTES := 128*1024*1024

static func key_for(source_path: String,texture_cap: int) -> String:
	var digest := FileAccess.get_sha256(source_path)
	if digest.is_empty(): return ""
	return Derived.key_for([FORMAT_VERSION,source_path,digest,Engine.get_version_info().get("string",""),texture_cap])

static func enabled() -> bool:
	return not OS.has_feature("web") and not OS.get_cmdline_user_args().has("--no-human-scene-cache")

static func read(key: String,directory: String = DIRECTORY) -> Dictionary:
	if key.length()!=64 or not key.is_valid_hex_number(): return {}
	var path := directory+"/"+key+".json"
	if not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>64*1024: return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not data is Dictionary or int(data.get("version",0))!=FORMAT_VERSION or String(data.get("key",""))!=key: return {}
	var checksum := String(data.get("scene_digest",""))
	if checksum.length()!=64 or not checksum.is_valid_hex_number(): return {}
	# Construct paths from validated digests, never from manifest file paths.
	var scene_path := directory+"/"+key+"_"+checksum+".scn"
	if not FileAccess.file_exists(scene_path): return {}
	file = FileAccess.open(scene_path,FileAccess.READ)
	if file==null: return {}
	var size := file.get_length()
	file.close()
	if size<=0 or size>MAX_SCENE_BYTES or FileAccess.get_sha256(scene_path)!=checksum: return {}
	var names: Variant = data.get("human_names",{})
	if not names is Dictionary: return {}
	for bone in names:
		if not bone is String or not names[bone] is String: return {}
	var scene := ResourceLoader.load(scene_path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if scene==null or not scene.can_instantiate(): return {}
	return {"scene":scene,"human_names":names}

static func write(key: String,scene: PackedScene,human_names: Dictionary,directory: String = DIRECTORY) -> bool:
	if key.length()!=64 or not key.is_valid_hex_number() or scene==null or not scene.can_instantiate(): return false
	if DirAccess.make_dir_recursive_absolute(directory)!=OK: return false
	var stem := directory+"/"+key+"."+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
	var temporary := stem+".tmp.scn"
	if ResourceSaver.save(scene,temporary,ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)!=OK: return false
	var file := FileAccess.open(temporary,FileAccess.READ)
	if file==null: return false
	var size := file.get_length()
	file.close()
	if size<=0 or size>MAX_SCENE_BYTES:
		DirAccess.remove_absolute(temporary)
		return false
	var checksum := FileAccess.get_sha256(temporary)
	if checksum.is_empty(): return false
	var scene_path := directory+"/"+key+"_"+checksum+".scn"
	if FileAccess.file_exists(scene_path) and FileAccess.get_sha256(scene_path)==checksum:
		DirAccess.remove_absolute(temporary)
	elif DirAccess.rename_absolute(temporary,scene_path)!=OK:
		DirAccess.remove_absolute(temporary)
		return false
	var manifest := stem+".tmp.json"
	file = FileAccess.open(manifest,FileAccess.WRITE)
	if file==null: return false
	file.store_string(JSON.stringify({"version":FORMAT_VERSION,"key":key,"scene_digest":checksum,"human_names":human_names}))
	file.close()
	if DirAccess.rename_absolute(manifest,directory+"/"+key+".json")!=OK:
		DirAccess.remove_absolute(manifest)
		return false
	return true
