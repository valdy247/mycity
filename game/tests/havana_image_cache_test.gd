extends SceneTree
const Original = preload("res://havana_textures.gd")
const Cached = preload("res://cached_havana_textures.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL texture cache: ",label)

func _initialize() -> void:
	var first := Cached.new()
	first.cache_directory = "user://image_cache_test_"+str(OS.get_process_id())
	var reference := Original.new()
	var kinds := ["plaster","historic_plaster","asphalt","stone","tile","wood","cardboard"]
	var expected: Dictionary = {}
	var cold_ms := 0.0
	var source_ms := 0.0
	for kind in kinds:
		var cold_start := Time.get_ticks_usec()
		var image := first._albedo_image(kind)
		cold_ms += (Time.get_ticks_usec()-cold_start)/1000.0
		expected[kind] = image.get_data()
		var source_start := Time.get_ticks_usec()
		var original := reference._albedo_image(kind)
		source_ms += (Time.get_ticks_usec()-source_start)/1000.0
		check(image.get_data()==original.get_data(),"unchanged original albedo "+kind)
	var surface := first._surface_images("tile")
	var source := reference._surface_images("tile")
	check(surface[0].get_data()==source[0].get_data() and surface[1].get_data()==source[1].get_data(),"normal and roughness remain byte-identical")
	var second := Cached.new()
	second.cache_directory = first.cache_directory
	var warm_start := Time.get_ticks_usec()
	for kind in kinds: check(second._albedo_image(kind).get_data()==expected[kind],"warm cache "+kind)
	var warm_ms := (Time.get_ticks_usec()-warm_start)/1000.0
	check(second.cache_hits==7 and second.cache_misses==0,"all seven albedos loaded from disk")
	var restored := second._surface_images("tile")
	check(restored[0].get_data()==surface[0].get_data() and restored[1].get_data()==surface[1].get_data(),"surface cache roundtrip")
	var key := second._cache_key("tile",false)
	check(key!=second._cache_key("wood",false) and key!=second._cache_key("tile",true),"kind and map role invalidate key")
	var file := FileAccess.open(second.cache_directory+"/"+key+".bin",FileAccess.WRITE)
	file.store_string("incomplete cache")
	file.close()
	check(second._albedo_image("tile").get_data()==expected.tile,"corruption regenerates exact source")
	var disabled := Cached.new()
	disabled.cache_enabled = false
	check(disabled._albedo_image("tile").get_data()==expected.tile and disabled.cache_hits==0,"explicit bypass preserves appearance")
	print("Texture image cache: ","PASS" if failures==0 else "FAIL"," | original_ms=",source_ms," | cold_store_ms=",cold_ms," | warm_ms=",warm_ms," | failures=",failures)
	quit(0 if failures==0 else 1)
