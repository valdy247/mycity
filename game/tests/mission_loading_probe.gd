extends "res://tests/mission_preview.gd"
func _start() -> void:
	await super._start()
	if failed: return
	game.set_process(false)
	game.set_physics_process(false)
	var valid: bool = game.carlos_mission.rooftop.active and loading_metrics.total_ms>0
	valid = valid and game.cuba_world.havana_textures is CachedTextures
	valid = valid and not has_meta("mycity_warmed_map")
	var repeat := _prepare_city()
	valid = valid and int(repeat.texture_hits)==7 and int(repeat.texture_misses)==0
	print("Loading repeat texture cache | hits=",repeat.texture_hits," | ms=",repeat.texture_ms)
	print("Loading integration: ","PASS" if valid else "FAIL"," | metrics=",JSON.stringify(loading_metrics))
	quit(0 if valid else 1)
