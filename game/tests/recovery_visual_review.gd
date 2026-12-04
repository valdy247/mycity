extends SceneTree
# Full-map rendered review on an isolated copied save, never a player profile.
const Main = preload("res://main.gd")
var game: ReviewMain
var viewport: SubViewport
var camera: Camera3D
var failures := 0
var pictures: Array[String] = []
class ReviewMain extends Main:
	func _ready() -> void:
		super._ready()
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
	func gameplay_input() -> bool: return true
	func touch_blocked() -> bool: return false
func _initialize() -> void:
	root.hide()
	if not OS.get_user_data_dir().replace("\\","/").ends_with("/MyCityReview/RecoveryIntegration") or DisplayServer.get_name()=="headless":
		printerr("REFUSED: requires isolated RecoveryIntegration and real renderer")
		quit(1)
		return
	set_meta("mycity_adaptation",true)
	_run.call_deferred()
func check(value: bool,label: String) -> void:
	print("REVIEW CHECK | ",label," | ",value)
	if not value: failures += 1
func _view(position: Vector3,target: Vector3) -> void:
	camera.global_position = position
	camera.look_at(target)
	camera.current = true
	game.play_camera = camera
func _picture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var path := "user://integration_views/"+name+".png"
	check(image!=null and not image.is_empty() and image.save_png(path)==OK,"capture "+name)
	pictures.append(ProjectSettings.globalize_path(path))
func _run() -> void:
	DirAccess.make_dir_recursive_absolute("user://integration_views")
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280,720)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	game = ReviewMain.new()
	viewport.add_child(game)
	await process_frame
	var world = game.cuba_world
	var home = game.garage
	if world==null or home==null:
		check(false,"full game setup")
		quit(1)
		return
	game.business.life.state.minutes = 720.0
	home.inside = false
	game._update_visual_lighting(true)
	check(not world.photo_home_plan.is_empty(),"photo house planned on real map")
	check(String(world.garage_home_site.get("building_id",""))==String(world.photo_home_plan.get("id","missing")),"photo facade and interactive entrance share OSM identity")
	check(world.integrated_shops.size()>=5,"named services occupy existing OSM buildings")
	for site in world.integrated_shops.values():
		check(world.editable_buildings.has(String(site.building_id)),"shop footprint retained: "+String(site.name))
		var capsule := CapsuleShape3D.new()
		capsule.radius = .28
		capsule.height = 1.6
		var path_clear := true
		for step in range(13):
			var local := Vector3(0,1.0,lerpf(5.5,1.8,float(step)/12.0))
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = capsule
			query.transform = Transform3D(Basis.IDENTITY,Vector3(site.center)+Basis(site.basis)*local)
			query.collision_mask = 1
			if not game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): path_clear = false
		check(path_clear,"physical doorway/counter approach is clear: "+String(site.name))
	check(home.house_ultra,"Ultra enabled by default")
	check(is_instance_valid(home.rental_fridge) and home.rental_fridge_doors.size()==2,"one Haier fridge with two functional doors")
	check(not home.interior.visible,"elevated interior invisible outside")
	camera = Camera3D.new()
	game.add_child(camera)
	camera.far = 1800.0
	var front: Dictionary = world.photo_home_plan.front
	var n: Vector3 = front.normal
	var mid: Vector3 = front.mid
	game.player.global_position = Vector3(world.garage_home_site.door)+n*2.5+Vector3.UP*.85
	_view(mid+n*10.0+Vector3.UP*3.8,mid+Vector3.UP*3.2)
	await _picture("home_facade")
	game._start_free_flight()
	check(game.free_flight and not home.interior.visible,"flight leaves elevated home hidden")
	_view(mid+n*35.0+Vector3.UP*125.0,mid+Vector3.UP*30.0)
	await _picture("aerial_no_floating_interior")
	game.flight_return_requested = true
	game._finish_free_flight()
	var i := 0
	for site in world.integrated_shops.values():
		if i>=7: break
		var normal: Vector3 = site.face.normal
		var at: Vector3 = site.facade_mid
		_view(at+normal*5.5+Vector3.UP*2.5,at+Vector3.UP*2.1)
		await _picture("shop_"+String(site.id).validate_filename())
		i += 1
	home._enter()
	check(home.inside and home.interior.visible,"entering activates real rental interior")
	game._update_visual_lighting(true)
	_view(home.ROOM+Vector3(-1,1.8,4.8),home.ROOM+Vector3(-4,1.15,-1))
	await _picture("home_interior")
	var fridge_at: Vector3 = home.rental_fridge.global_position
	_view(fridge_at+Vector3(2.4,1.3,.7),fridge_at+Vector3(0,1.0,0))
	await _picture("haier_havana_club")
	var hinge: Node3D = home.rental_fridge_doors.pollo
	var old_angle := hinge.rotation.y
	hinge.rotation.y = old_angle-1.1
	await _picture("haier_door_open")
	hinge.rotation.y = old_angle
	home.inside = false
	game._update_visual_lighting(true)
	_view(mid+n*15.0+Vector3.UP*3.2,mid+Vector3.UP*2.2)
	await process_frame
	await physics_frame
	var reporter = game.capture_reports
	check(is_instance_valid(reporter),"single production capture service exists")
	if is_instance_valid(reporter):
		var before: int = reporter.saved_reports
		reporter._press(Vector2(640,360))
		reporter._release()
		check(reporter.editor_open and paused,"click opens original editor and pauses world")
		await _picture("report_editor")
		reporter._set_reference(ProjectSettings.globalize_path("user://integration_views/haier_havana_club.png"))
		var saved: bool = reporter._submit_comment("QA recovery: facade, object GPS and image reference")
		check(saved and reporter.saved_reports==before+1 and not paused,"one report with comment and reference saves and resumes")
		var selection: Dictionary = reporter.last_report.get("observation",{}).get("selection",{})
		check(selection.get("id","")==world.photo_home_plan.id,"actual camera selects photographed home OSM")
		check(DisplayServer.clipboard_get().contains("QA recovery"),"report information copied to clipboard")
	var output := {"failures":failures,"pictures":pictures,"home_site":str(world.garage_home_site),"shop_count":world.integrated_shops.size()}
	var file := FileAccess.open("user://integration_views/result.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(output,"\t"))
	file.close()
	print("RECOVERY VISUAL REVIEW | ",JSON.stringify(output))
	quit(0 if failures==0 else 1)
