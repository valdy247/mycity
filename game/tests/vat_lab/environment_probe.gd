extends SceneTree

func _initialize() -> void:
	root.hide()
	var folder := OS.get_user_data_dir().replace("\\","/").trim_suffix("/")
	if not folder.ends_with("/MyCityReview/VATLaboratory") or DisplayServer.get_name()=="headless":
		printerr("VAT ENVIRONMENT REFUSED: isolated VATLaboratory profile and real renderer required")
		quit(1)
		return
	var screen := DisplayServer.window_get_current_screen()
	var size := DisplayServer.screen_get_size(screen)
	var report := {
		"engine":Engine.get_version_info(),
		"display_server":DisplayServer.get_name(),
		"screen":screen,
		"screen_count":DisplayServer.get_screen_count(),
		"screen_pixels":[size.x,size.y],
		"screen_dpi":DisplayServer.screen_get_dpi(screen),
		"screen_scale":DisplayServer.screen_get_scale(screen),
		"video_adapter":RenderingServer.get_video_adapter_name(),
		"video_vendor":RenderingServer.get_video_adapter_vendor(),
		"renderer":RenderingServer.get_current_rendering_method(),
		"profile":OS.get_user_data_dir()
	}
	var output := FileAccess.open("user://vat_environment.json",FileAccess.WRITE)
	if output==null:
		printerr("VAT ENVIRONMENT: failed to write isolated report")
		quit(1)
		return
	output.store_string(JSON.stringify(report,"\t"))
	output.close()
	print("VAT ENVIRONMENT ",JSON.stringify(report))
	quit(0)
