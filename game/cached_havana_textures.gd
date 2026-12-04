extends "res://havana_textures.gd"
# Cache CPU image bytes only. Rendering resources are still made on main.
# The original generator stays unchanged and remains the visual authority.
const Derived = preload("res://city_derived_cache.gd")
const DIRECTORY := "user://havana_image_cache_v1"
var cache_directory := DIRECTORY
var cache_hits := 0
var cache_misses := 0
var cache_enabled := not OS.has_feature("web") and not OS.get_cmdline_user_args().has("--no-texture-image-cache")
var source_digest := ""

func _cache_key(kind: String,surface: bool) -> String:
	if not cache_enabled: return ""
	if source_digest.is_empty(): source_digest = FileAccess.get_sha256("res://havana_textures.gd")
	if source_digest.is_empty(): return ""
	return Derived.key_for([1,source_digest,Engine.get_version_info().get("string",""),kind,surface])

func _read_images(key: String,count: int) -> Array:
	if key.is_empty(): return []
	var data: Dictionary = Derived.read(cache_directory+"/"+key+".bin",key)
	var entries: Variant = data.get("images",[])
	if not entries is Array or entries.size()!=count: return []
	var result: Array = []
	for entry in entries:
		if not entry is PackedByteArray or entry.size()!=256*256*3: return []
		result.append(Image.create_from_data(256,256,false,Image.FORMAT_RGB8,entry))
	cache_hits += 1
	return result

func _store_images(key: String,images: Array) -> void:
	cache_misses += 1
	if key.is_empty() or DirAccess.make_dir_recursive_absolute(cache_directory)!=OK: return
	var entries: Array = []
	for img in images:
		if img.get_format()!=Image.FORMAT_RGB8 or img.has_mipmaps(): return
		entries.append(img.get_data())
	Derived.write(cache_directory+"/"+key+".bin",key,{"images":entries})

func _albedo_image(kind: String) -> Image:
	var key := _cache_key(kind,false)
	var result := _read_images(key,1)
	if not result.is_empty(): return result[0]
	var img := super._albedo_image(kind)
	_store_images(key,[img])
	return img

func _surface_images(kind: String) -> Array:
	var key := _cache_key(kind,true)
	var result := _read_images(key,2)
	if not result.is_empty(): return result
	result = super._surface_images(kind)
	_store_images(key,result)
	return result
