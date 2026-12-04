extends SceneTree
# Native import/cache/control checks. Appearance still needs the real renderer.
const Actor = preload("res://characters/monarca/monarca_actor.gd")
const ActorScene = preload("res://characters/monarca/monarca_actor.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool,message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL Monarca actor: ",message)

func _run() -> void:
	if not FileAccess.file_exists(Actor.MODEL_PATH):
		printerr("MONARCA ACTOR TEST: source asset is not ready")
		quit(2)
		return
	Actor.clear_scene_cache()
	var previous_loads: int = Actor.scene_cache_info().source_load_count
	var first = ActorScene.instantiate()
	first.set_walking(true,1.35)
	root.add_child(first)
	var second = ActorScene.instantiate()
	root.add_child(second)
	_check(first.initialized and second.initialized,"both native actors initialize")
	if not first.initialized or not second.initialized:
		first.free()
		second.free()
		quit(1)
		return
	_check(Actor.scene_cache_info().source_load_count==previous_loads+1,"source GLB prepared once for two actors")
	_check(first.animation_player!=second.animation_player,"AnimationPlayer instances are independent")
	_check(first.animation_player.current_animation==first.walk_clip,"walking request before ready is retained")
	_check(is_equal_approx(first.animation_player.speed_scale,1.35),"pre-ready speed is retained")
	_check(second.animation_player.current_animation==second.idle_clip,"a new actor defaults to idle")
	var first_rigs: Array = first.model.find_children("*","Skeleton3D",true,false)
	var second_rigs: Array = second.model.find_children("*","Skeleton3D",true,false)
	_check(not first_rigs.is_empty() and first_rigs.size()==second_rigs.size(),"matching native skeletons exist")
	for index in range(mini(first_rigs.size(),second_rigs.size())):
		_check(first_rigs[index]!=second_rigs[index],"skeleton node is not shared")
	var first_meshes: Array = first.model.find_children("*","MeshInstance3D",true,false)
	var second_meshes: Array = second.model.find_children("*","MeshInstance3D",true,false)
	var colored_surfaces := 0
	var non_white_color := false
	_check(not first_meshes.is_empty() and first_meshes.size()==second_meshes.size(),"matching visual meshes exist")
	for index in range(mini(first_meshes.size(),second_meshes.size())):
		var a := first_meshes[index] as MeshInstance3D
		var b := second_meshes[index] as MeshInstance3D
		_check(a!=b and a.mesh==b.mesh,"mesh nodes differ while geometry resources are shared")
		for surface in range(a.mesh.get_surface_count()):
			var arrays := a.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
				var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
				if not colors.is_empty(): colored_surfaces += 1
				for color in colors:
					if not color.is_equal_approx(Color.WHITE): non_white_color = true
			_check(a.get_active_material(surface)==b.get_active_material(surface),"material resource is shared")
			var material := a.get_active_material(surface) as StandardMaterial3D
			_check(material!=null,"native material is available")
			if material!=null:
				_check(material.vertex_color_use_as_albedo,"native material applies COLOR_0 as albedo")
				var texture := material.albedo_texture
				_check(texture!=null and texture.get_width()==1024 and texture.get_height()==1024,"local atlas decodes at 1024 square")
	_check(colored_surfaces>0,"native GLB contains imported COLOR_0 arrays")
	_check(non_white_color,"vertex colors contain actual wardrobe/accessory tints")
	first.animation_player.seek(.3,true)
	var first_time: float = first.animation_player.current_animation_position
	var second_time: float = second.animation_player.current_animation_position
	first.set_walking(true,1.1)
	_check(is_equal_approx(first.animation_player.current_animation_position,first_time),"changing walking speed does not restart the clip")
	first.animation_player.advance(.12)
	_check(is_equal_approx(second.animation_player.current_animation_position,second_time),"advancing one player does not advance the other")
	second.set_walking(true,.8)
	first.set_walking(false)
	_check(first.animation_player.current_animation==first.idle_clip and is_equal_approx(first.animation_player.speed_scale,1.0),"idle resumes its normal speed")
	_check(second.animation_player.current_animation==second.walk_clip and is_equal_approx(second.animation_player.speed_scale,.8),"second actor keeps its own movement state")
	for actor in [first,second]:
		_check(actor.is_in_group("mycity_humanoid_visuals"),"actor declares visual authority")
		_check(not actor.has_node("CityHumanStream"),"actor creates no generic human watcher")
		_check(not actor.is_processing(),"actor has no unnecessary frame callback")
		_check(actor.find_children("*","CollisionShape3D",true,false).is_empty(),"visual creates no gameplay collision")
	Actor.clear_scene_cache()
	first.set_walking(true)
	_check(first.animation_player.current_animation==first.walk_clip,"existing actor remains controllable after cache clear")
	first.free()
	second.free()
	print("MONARCA ACTOR TEST | checks=",checks," | failures=",failures," | scope=native ownership/cache/control only")
	quit(0 if failures==0 else 1)
