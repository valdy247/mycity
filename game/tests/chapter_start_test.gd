extends SceneTree
const Start = preload("res://chapter_start.gd")

func _initialize() -> void:
	if not Start.resume_city(17,true,17,false,false,false):
		quit(1)
		return
	for flags in [[true,false,false],[false,true,false],[false,false,true]]:
		if Start.resume_city(17,true,17,flags[0],flags[1],flags[2]):
			quit(1)
			return
	if Start.resume_city(16,true,17,false,false,false) or Start.resume_city(17,false,17,false,false,false):
		quit(1)
		return
	if Start.requested(PackedStringArray(["--start-from=wash"]))!="wash" or Start.valid("unknown"):
		quit(1)
		return
	for stage in Start.STARTS:
		var data := Start.preview_life(stage)
		var chapter: Dictionary = data.adaptation
		if stage=="arrival":
			if chapter.step!=0 or chapter.dropped!=[false,false]:
				quit(1)
				return
		elif chapter.step!=2 or chapter.dropped!=[true,true] or not chapter.fare_scene_done:
			quit(1)
			return
	print("Chapter start routing: OK")
	quit()
