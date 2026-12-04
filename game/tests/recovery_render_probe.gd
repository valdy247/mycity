extends "res://tests/recovery_visual_review.gd"
var samples: Array = []
func _measure(label: String) -> void:
	for i in range(12): await process_frame
	var began := Time.get_ticks_usec()
	for i in range(120): await process_frame
	var elapsed := float(Time.get_ticks_usec()-began)/1000.0
	var result := {"label":label,"mean_ms":elapsed/120.0,"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}
	samples.append(result)
	print("RENDER PROBE ",JSON.stringify(result))
func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1000,562)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	game = ReviewMain.new()
	viewport.add_child(game)
	await process_frame
	game.garage.inside = false
	game.player.global_position = Vector3(-58.951885,.872820,-137.232697)
	game._update_visual_lighting(true)
	camera = Camera3D.new()
	game.add_child(camera)
	camera.position = Vector3(-58.951885,2.37,-137.232697)
	camera.rotation = Vector3(-.123844884,-2.351997137,0)
	camera.far = 550.0
	camera.current = true
	await create_timer(12.0).timeout
	game.cuba_world.set_process(false)
	await _measure("full")
	game.cuba_world.pilar_vegetation.visible = false
	await _measure("without_vegetation")
	game.cuba_world.pilar_vegetation.visible = true
	var details := get_nodes_in_group("city_detail_batches")
	for node in details: node.visible = false
	await _measure("without_cosmetic_details")
	for node in details: node.visible = true
	camera.far = 320.0
	await _measure("far_320")
	camera.far = 550.0
	for child in game.cuba_world.pilar_vegetation.get_children():
		if child is MultiMeshInstance3D:
			var mesh: Mesh = child.multimesh.mesh
			if mesh is CylinderMesh: mesh.rings = 0
	await _measure("cylinders_without_redundant_rings")
	var file := FileAccess.open("user://render_probe.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(samples,"\t"))
	file.close()
	quit()
