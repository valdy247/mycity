extends SceneTree
const Fingerprint = preload("res://city_geometry_fingerprint.gd")

func _initialize() -> void:
	var source := FileAccess.get_file_as_string("res://cuba_world.gd")
	var baseline := Fingerprint.canonical_world(source)
	var changed := source.replace("if OS.get_cmdline_user_args().has(\"--replay-home-arrival\") or get_tree().has_meta(\"mycity_preview_stage\"): return","if false: return")
	if changed==source or Fingerprint.canonical_world(changed)!=baseline:
		push_error("Runtime inventory edit invalidated geometry")
		quit(1)
		return
	var geometry := source.replace("column_shape.radius = .25","column_shape.radius = .27")
	if geometry==source or Fingerprint.canonical_world(geometry)==baseline:
		push_error("Geometry changes must invalidate cache")
		quit(1)
		return
	print("Geometry fingerprint regression: OK")
	quit()
