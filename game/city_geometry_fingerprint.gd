extends RefCounted
# Preserve the exact fingerprint of the existing compiled geometry while
# excluding explicitly reviewed runtime-only functions. Any other source
# change still invalidates the cache, including actual geometry changes.
const WORLD := "res://cuba_world.gd"
const IMPORT_LINE := "const GeometryFingerprint = preload(\"res://city_geometry_fingerprint.gd\")\n"
const OLD_DIGEST := "var digest := FileAccess.get_sha256(path)"
const NEW_DIGEST := "var digest := GeometryFingerprint.source_digest(path)"
const RUNTIME_BASELINE := {
	"_load_inventory": "func _load_inventory() -> void:\n\tif OS.get_cmdline_user_args().has(\"--replay-home-arrival\") or get_tree().has_meta(\"mycity_preview_stage\"): return\n\tif not FileAccess.file_exists(inventory_path):\n\t\treturn\n\tvar file := FileAccess.open(inventory_path,FileAccess.READ)\n\tif file==null:\n\t\treturn\n\tvar data: Variant = JSON.parse_string(file.get_as_text())\n\tif data is Dictionary:\n\t\tinventory = data\n",
	"inspect_product": "func inspect_product(camera: Camera3D,player: CharacterBody3D) -> bool:\n\tvar item := aimed_product(camera,player)\n\tif item==null:\n\t\treturn false\n\tif item.has_meta(\"pickup_id\"):\n\t\tvar id := String(item.get_meta(\"pickup_id\"))\n\t\tinventory[id] = String(item.get_meta(\"product\"))\n\t\titem.queue_free()\n\t\tprompt = \"Recogiste: \"+String(inventory[id])+\" | Inventario: \"+str(inventory.size())\n\t\tif not OS.get_cmdline_user_args().has(\"--replay-home-arrival\") and not get_tree().has_meta(\"mycity_preview_stage\"):\n\t\t\tvar file := FileAccess.open(inventory_path,FileAccess.WRITE)\n\t\t\tif file!=null:\n\t\t\t\tfile.store_string(JSON.stringify(inventory))\n\telse:\n\t\tprompt = \"Vendedor: Tengo \"+String(item.get_meta(\"product\"))+\". Compra disponible cuando incorporemos dinero.\"\n\tprompt_time = 4.0\n\treturn true\n"
}

static func canonical_world(source: String) -> String:
	var windows_lines := source.contains("\r\n")
	source = source.replace("\r\n","\n")
	# Undo only the fingerprint wiring, not any geometry code.
	source = source.replace(IMPORT_LINE,"").replace(NEW_DIGEST,OLD_DIGEST)
	var lines := source.split("\n",true)
	var result := PackedStringArray()
	var i := 0
	while i<lines.size():
		var name := ""
		for key in RUNTIME_BASELINE:
			if lines[i].begins_with("func "+String(key)+"("):
				name = String(key)
				break
		if name.is_empty():
			result.append(lines[i])
			i += 1
			continue
		var end := i+1
		while end<lines.size() and (lines[end].is_empty() or lines[end].begins_with("\t") or lines[end].begins_with(" ")):
			end += 1
		# Keep every other function, constant, variable and top-level comment.
		result.append(String(RUNTIME_BASELINE[name]))
		i = end
	var canonical := "\n".join(result)
	return canonical.replace("\n","\r\n") if windows_lines else canonical

static func source_digest(path: String) -> String:
	if path!=WORLD: return FileAccess.get_sha256(path)
	if not FileAccess.file_exists(path): return ""
	var source := FileAccess.get_file_as_string(path)
	if source.is_empty(): return ""
	return canonical_world(source).sha256_text()
