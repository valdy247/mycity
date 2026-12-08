extends "res://city_world.gd"
# Real road centerlines; reconstructed facades and gameplay premises.
const MapData = preload("res://pilar_map.gd")
const MapCache = preload("res://city_map_cache.gd")
const DerivedCache = preload("res://city_derived_cache.gd")
const CompiledCache = preload("res://city_compiled_cache.gd")
const GeometryFingerprint = preload("res://city_geometry_fingerprint.gd")
var compiled_material_ids: Dictionary = {}
var compiled_materials: Array = []
var compiled_visual_chunks: Dictionary = {}
var compiled_stream_clock := 0.0
const COMPILED_VISUAL_RADIUS := 450.0
const COMPILED_VISUAL_HIDE_RADIUS := 540.0
const BUILD_CACHE := "user://mycity_building_plans_v1.bin"
const UTILITY_CACHE := "user://mycity_utility_plan_v1.bin"
var derived_key := ""
var building_cache: Dictionary = {}
var derived_dirty := false
var building_hits := 0
var building_misses := 0
var height_cache_key := ""
const StreetGeometry = preload("res://street_geometry.gd")
const TrafficBypass = preload("res://traffic_bypass.gd")
const HavanaTextures = preload("res://havana_textures.gd")
const RoadWear = preload("res://road_wear.gd")
const RealFacades = preload("res://real_facades.gd")
var real_facades := RealFacades.new()
var palette_batch := preload("res://city_palette_batch.gd").new()
var real_facade_sites: Array = []
const Latino = preload("res://latino_stadium.gd")
const Parks = preload("res://city_parks.gd")
const PilarVegetation = preload("res://pilar_vegetation.gd")
var pilar_vegetation: PilarVegetation
var parks: Parks
var park_sites: Array = []
var park_walkways: Array = []
var stadium: Latino
var stadium_reservation := PackedVector2Array()
var stadium_gates: Array = []
var havana_textures := HavanaTextures.new()
var texture_anchor := Vector3.ZERO
var texture_market := Vector3.ZERO
var texture_kinds: Dictionary = {}
var street_geometry := StreetGeometry.new()
const EDIT_FILE := "user://pilar_atares_edits_v1.json"
var map_edits: Dictionary = {}
var editable_buildings: Dictionary = {}
var original_footprints: Dictionary = {}
var suppressed_infill: Array = []
var home_defaults: Dictionary = {}
var home_building := false
var home_cutaway: Array = []
const INVENTORY_PATH := "user://pilar_atares_inventory.json"
var inventory_path := INVENTORY_PATH
var geography := MapData.new()
var prebuilt_topology := false
var prebuilt_street_surfaces: Dictionary = {}
var home_root: Node3D
var business_frontage: Node3D
var custom_home_enabled := false
var alborada_lot: Dictionary = {}
var old_home_transform: Transform3D = Transform3D.IDENTITY
var old_home_found := false
var paired_landmarks := false
var home_relocated := false
var home_gps_status := ""
var home_spawn := Vector3.ZERO
var van_spawn := Vector3.ZERO
var van_angle := 0.0
var home_edge: Dictionary = {}
var food_factory: Dictionary = {}
var commerce_sites: Array = []
var integrated_shops: Dictionary = {}
var photo_home_plan: Dictionary = {}
var garage_home_site: Dictionary = {}
var parts_sites: Array = []
# Walkable portal centre lines and frontage destinations for Monte life.
var monte_walkways: Array = []
# Only actual rendered door panels may be used for simulated indoor visits.
# -1 preserves deep validation for old, directly populated doorway fixtures.
# Production registration/replacement opts into explicit invalidation.
var npc_doorways_revision := -1
var npc_doorways: Array = []:
	set(value):
		npc_doorways = value
		invalidate_npc_doorways()
var pedestrian_router: Node
var pedestrian_body := CapsuleShape3D.new()
var pedestrian_cells: Dictionary = {}
var pedestrian_cell_frame := -100
var monte_columns: Dictionary = {}
var monte_history_edges: Dictionary = {}
var monte_history_count := 0
var architecture_owner_poly := PackedVector2Array()
var architecture_owner_height := 0.0
var architecture_owner_id := ""
var architecture_rejected := 0
var architecture_audit_key_down := false
var monte_history_enabled := OS.get_cmdline_user_args().has("--monte-architecture-test")
var home_local_door := Vector3(0,0,1.65)
var slots: Array = []
var box_groups: Dictionary = {}
var infrastructure_ready := false
var infrastructure_building := false
var shop_items: Array = []
var inventory: Dictionary = {}
var residents: Array = []
var road_names: Array = []
var lot_cells: Dictionary = {}
var map_surfaces: Dictionary = {}
var map_collision: Dictionary = {}
var street_collision: Dictionary = {}
# Temporary spatial indexes for the non-overlapping rendered surface.
var street_surface_index: Dictionary = {}
var physics_chunks: Dictionary = {}
var static_box_shapes: Dictionary = {}
var detail_batches := 0
# Keep geometry that is required for gameplay resident. Cosmetic batches
# are materialized by 96 m tile and released when far outside view range.
const DETAIL_LOAD_RADIUS := 390.0
const DETAIL_UNLOAD_RADIUS := 510.0
const DETAIL_FRAME_BUDGET_USEC := 2500
var detail_stream_tiles: Dictionary = {}
var detail_stream_pending: Array = []
var detail_stream_clock := 0.0
var detail_stream_quality := 1
var detail_stream_cube: BoxMesh
var detail_stream_enabled := not OS.get_cmdline_user_args().has("--no-detail-streaming")
var npc_update_time := 0.0
var kept_footprints: Array = []
var market_drawn := false
var market_block: PackedVector2Array = PackedVector2Array()
var market_reservation: PackedVector2Array = PackedVector2Array()
var market_topology: Dictionary = {}
var mapped_buildings := 0
var district_quality: Dictionary = {"fronts":0,"blank_fronts":0,"recesses":0,"recess_fallbacks":0,"portal_fallbacks":0,"shops":0,"road_overlap":0,"parcel_overlap":0,"blocked_projections":0,"corner_faces":0,"sidewalk_repairs":0,"portal_blocked_samples":0,"repetitive_runs":0}
var district_quality_examples: Array[String] = []
var district_windows_night := false
var district_window_light: StandardMaterial3D
var plaque_count := 0
var service_count := 0
var public_rooms: Array = []
var incident_services: Dictionary = {}
var geographic_places: Array = []
var geographic_by_building: Dictionary = {}
var geographic_rendered: Dictionary = {}
var current_room := -1
var upstairs := false
var prompt := ""
var prompt_time := 0.0
var travel: Array = []
var cuba_clock := 0.0
const UTILITY_SPACING := 24.0
const UTILITY_CELL := 48.0
var utility_poles: Array = []
var utility_cells: Dictionary = {}
var utility_links: Dictionary = {}
var utility_lamps: Array[OmniLight3D] = []
var utility_lens: StandardMaterial3D
var utility_light_clock := 0.0
var utility_night := false
# Only gameplay-critical fallback services may occupy an unmapped lot.
# Real businesses are imported independently from OSM.
var service_names: Array[String] = ["HOSPITAL • LA DEPENDIENTE","PNR"]
var height_sources := {"height":0,"levels":0,"estimated":0}
const MappedHeight = preload("res://mapped_height.gd")

func load_map() -> bool:
	if OS.has_feature("web"): return geography.load_map()
	var prepared := MapCache.prepare()
	if prepared.is_empty(): return false
	geography = prepared.geography
	street_geometry = prepared.streets
	market_topology = prepared.market
	prebuilt_street_surfaces = prepared.surfaces
	prebuilt_topology = true
	return true

func setup(builder: Builder) -> void:
	var start_ms := Time.get_ticks_msec()
	pedestrian_body.radius = .27
	pedestrian_body.height = 1.55
	grid_builder = builder
	solid_body = StaticBody3D.new()
	solid_body.collision_layer = 1
	solid_body.collision_mask = 0
	add_child(solid_body)
	road_ground = StaticBody3D.new()
	road_ground.collision_layer = 2
	road_ground.collision_mask = 0
	add_child(road_ground)
	_visual_box(road_ground,Vector3(0,-.25,0),Vector3(2520,.50,2520),havana_textures.material(_mat("urban_ground",Color("#8d8c83")),"courtyard_concrete"))
	_shape(road_ground,Vector3(0,-.25,0),Vector3(2520,.50,2520))
	_load_inventory()
	texture_anchor = geography.project(23.12230,-82.36677)
	texture_market = geography.project(23.1234716,-82.3659728)
	for place in geography.poi:
		if String(place.id)=="5233654525":
			texture_anchor = place.position
			break
	# Locate the block before rendering roads so internal dead-end access
	# cannot split the market footprint or remain in the vehicle graph.
	if not prebuilt_topology:
		market_topology = geography.market_street_block(texture_market)
		if not market_topology.is_empty():
			geography.remove_market_spurs(market_topology)
		street_geometry.build(geography)
	else:
		print("MyCity: using prebuilt road topology from airport.")
	var street_ms := Time.get_ticks_msec()
	_begin_building_cache()
	var clip_started := Time.get_ticks_msec()
	_load_map_edits()
	print("MyCity carga (ms): huellas y recortes=",Time.get_ticks_msec()-clip_started)
	_reserve_market_block()
	stadium = Latino.new()
	add_child(stadium)
	stadium_reservation = stadium.reserve(self)
	parks = Parks.new()
	add_child(parks)
	parks.reserve(self)
	real_facades.prepare(self)
	var roads_started := Time.get_ticks_msec()
	_make_osm_streets()
	print("MyCity carga (ms): superficies viales=",Time.get_ticks_msec()-roads_started)
	var buildings_started := Time.get_ticks_msec()
	_make_frontages()
	print("MyCity carga (ms): fachadas y comercios=",Time.get_ticks_msec()-buildings_started)
	_finish_building_cache()
	if not stadium_reservation.is_empty():
		stadium.build(self)
		stadium_gates = stadium.gates
	pilar_vegetation = PilarVegetation.new()
	add_child(pilar_vegetation)
	pilar_vegetation.prepare(self)
	parks.build()
	park_sites = parks.sites
	park_walkways = parks.walkways
	_make_signal_visuals()
	# Finish street infrastructure during the initial city load, before any
	# arrival gameplay. The rental exit must never be a second loading phase.
	_build_infrastructure_now()
	var frontage_ms := Time.get_ticks_msec()
	_flush_city_boxes()
	_flush_monte_columns()
	_flush_footprints()
	# Vegetation queries must see the complete structural collision world.
	pilar_vegetation.build()
	print("MyCity carga (ms): calles=",street_ms-start_ms,", edificios=",frontage_ms-street_ms,", mallas=",Time.get_ticks_msec()-frontage_ms)
	print("Pilar-Atarés: ",slots.size()," generated facade lots, ",service_count," game services, ",residents.size()," citizens; ",mapped_buildings," OSM building footprints; ",plaque_count," corner plaques.")
	# Real-world source attribution is visible in HUD via main.gd.

func _build_infrastructure_now() -> void:
	var wear := RoadWear.new()
	add_child(wear)
	wear.build(geography,street_geometry)
	_make_utility_network()
	_make_corner_plaques()
	infrastructure_ready = true

func _build_late_infrastructure() -> void:
	# Allow the arrival camera and player to render before adding street decoration.
	await get_tree().create_timer(8.0).timeout
	if not is_inside_tree(): return
	var controller = get_parent()
	# Do expensive scene assembly only behind the loading screen, never during live play.
	while not infrastructure_ready and not infrastructure_building and not controller.home_exit_loading:
		await get_tree().create_timer(.5).timeout
		if not is_inside_tree(): return
	await prepare_exit_infrastructure()

func prepare_exit_infrastructure() -> void:
	while infrastructure_building:
		await get_tree().process_frame
		if not is_inside_tree(): return
	if infrastructure_ready: return
	infrastructure_building = true
	var started := Time.get_ticks_msec()
	var wear := RoadWear.new()
	add_child(wear)
	wear.build(geography,street_geometry)
	await get_tree().process_frame
	if not is_inside_tree(): return
	_make_utility_network()
	await get_tree().process_frame
	if not is_inside_tree(): return
	_make_corner_plaques()
	if not is_inside_tree(): return
	_flush_city_boxes()
	var controller = get_parent()
	set_graphics_quality(int(controller.graphics_quality))
	infrastructure_ready = true
	infrastructure_building = false
	print("MyCity carga progresiva (ms): mobiliario urbano=",Time.get_ticks_msec()-started)

# One static body per spatial tile instead of thousands of shapes on a
# single city-wide body. Broad-phase queries can reject distant tiles.
func _chunk_body(tile: Vector2i, layer_id: int) -> StaticBody3D:
	var key := str(tile)+":"+str(layer_id)
	if physics_chunks.has(key):
		return physics_chunks[key] as StaticBody3D
	var body := StaticBody3D.new()
	body.collision_layer = layer_id
	body.collision_mask = 0
	add_child(body)
	body.position = Vector3(float(tile.x)*96.0,0,float(tile.y)*96.0)
	physics_chunks[key] = body
	return body

func _textured(base: StandardMaterial3D,at: Vector3) -> StandardMaterial3D:
	var material_id := base.get_instance_id()
	if texture_kinds.has(material_id):
		var cached: String = texture_kinds[material_id]
		return base if cached.is_empty() else havana_textures.material(base,cached)
	var kind := ""
	for key in mats:
		if mats[key]!=base:
			continue
		var k := String(key)
		if k.begins_with("mapped_wall") or k.begins_with("monte_wall") or k.begins_with("monte_shaded_") or k.begins_with("custom_wall") or k.begins_with("monte_shaded_mapped_wall_monte_phase2_") or k.begins_with("phase2_avenue_bay_") or k.begins_with("plaster") or k in ["home_old","alborada_wall","market_wall"]:
			kind = "plaster"
		elif k in ["asphalt_cuba"]:
			kind = "asphalt"
		elif k in ["home_floor_cuba","public_floor"]:
			kind = "tile"
		elif k in ["home_wood_cuba","old_door","facade_door","alborada_blue","public_wood"] or k.begins_with("district_joinery_") and not k.ends_with("_3") and not k.ends_with("_6"):
			kind = "wood"
		elif k.begins_with("courtyard_") or k.ends_with("_cement") or k=="urban_ground":
			kind = "courtyard_concrete"
		elif k in ["old_sidewalk","old_stone","facade_trim","home_trim","market_trim"]:
			kind = "stone"
		break
	texture_kinds[material_id] = kind
	return base if kind.is_empty() else havana_textures.material(base,kind)

func _palette_paint(material: StandardMaterial3D) -> Dictionary:
	var paint: Dictionary = palette_batch.paint(material)
	if paint.has("key"):
		mats[paint.key] = paint.material
		if not String(paint.kind).is_empty():
			havana_textures.materials[paint.key] = paint.material
			havana_textures.material_kinds[paint.key] = paint.kind
	return paint

func _cube(at: Vector3, size: Vector3, material: StandardMaterial3D, angle: float = 0.0, solid: bool = false, close_detail: bool = false) -> void:
	if not architecture_owner_poly.is_empty() and not solid and at.y>3.0:
		if not _architecture_attached(at,size,angle):
			architecture_rejected += 1
			if architecture_rejected<=20: print("MyCity ARQUITECTURA: pieza sin soporte omitida | edificio=",architecture_owner_id," | centro=",at," | size=",size)
			return
	material = _textured(material,at)
	var paint := _palette_paint(material)
	material = paint.material
	var basis := Basis(Vector3.UP,angle)
	var level := 0
	if home_building:
		if at.y-size.y*.5>6.0:
			level = 2
		elif at.y-size.y*.5>=2.94:
			level = 1
	var tile := Vector2i(floori(at.x/96.0),floori(at.z/96.0))
	var origin := Vector3(float(tile.x)*96.0,0,float(tile.y)*96.0)
	# Thin trim, window bars, wires and weathering are close-range detail.
	# Structural geometry and all collisions remain present.
	var detail := not solid and not home_building and (close_detail or minf(size.x,minf(size.y,size.z))<=.15)
	var key := str(tile)+":"+str(material.get_instance_id())+":"+str(level)+":"+str(detail)
	if not box_groups.has(key):
		box_groups[key] = {"material":material,"transforms":[],"home_level":level,"origin":origin,"detail":detail,"colors":[]}
	box_groups[key].transforms.append(Transform3D(basis.scaled_local(size),at-origin))
	box_groups[key].colors.append(paint.color)
	if solid:
		var col := CollisionShape3D.new()
		# Immutable repeated collision dimensions share one shape resource.
		# Each building still has its own collision transform.
		if not static_box_shapes.has(size):
			var shape := BoxShape3D.new()
			shape.size = size
			static_box_shapes[size] = shape
		col.shape = static_box_shapes[size]
		var body := _chunk_body(tile,1)
		body.add_child(col)
		col.transform = Transform3D(basis,at-body.position)

func _create_city_box_batch(item: Dictionary) -> MultiMeshInstance3D:
	if detail_stream_cube==null:
		detail_stream_cube = BoxMesh.new()
		detail_stream_cube.size = Vector3.ONE
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = detail_stream_cube
	multi.use_colors = item.get("colors",[]).size()==item.transforms.size()
	multi.instance_count = item.transforms.size()
	for i in range(multi.instance_count):
		multi.set_instance_transform(i,item.transforms[i])
		if multi.use_colors: multi.set_instance_color(i,item.colors[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = item.material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.position = item.origin
	if not bool(item.detail): instance.add_to_group("city_shadow_batches")
	if bool(item.detail):
		instance.add_to_group("city_detail_batches")
		instance.visibility_range_end = 105.0 if detail_stream_quality==0 else (190.0 if detail_stream_quality==1 else 240.0)
		instance.visibility_range_end_margin = 12.0
		detail_batches += 1
	if int(item.home_level)>0:
		home_cutaway.append({"node":instance,"level":item.home_level})
	return instance

func _flush_city_boxes() -> void:
	var deferred_count := 0
	for item in box_groups.values():
		if detail_stream_enabled and bool(item.detail) and int(item.home_level)==0:
			var origin: Vector3 = item.origin
			var key := Vector2i(roundi(origin.x/96.0),roundi(origin.z/96.0))
			if not detail_stream_tiles.has(key):
				detail_stream_tiles[key] = {"center":origin+Vector3(48,0,48),"items":[],"nodes":[],"next":0}
			detail_stream_tiles[key].items.append(item)
			deferred_count += 1
		else:
			_create_city_box_batch(item)
	box_groups.clear()
	if deferred_count>0:
		detail_stream_clock = 0.0
		print("MyCity streaming: ",deferred_count," lotes de detalle preparados en ",detail_stream_tiles.size()," zonas.")

func _detail_stream_update(focus: Vector3) -> void:
	detail_stream_pending.clear()
	var candidates: Array = []
	for key in detail_stream_tiles:
		var entry: Dictionary = detail_stream_tiles[key]
		var center: Vector3 = entry.center
		var distance := Vector2(center.x-focus.x,center.z-focus.z).length()
		if distance>DETAIL_UNLOAD_RADIUS and int(entry.next)>0:
			for node in entry.nodes:
				if is_instance_valid(node):
					node.queue_free()
					detail_batches -= 1
			entry.nodes.clear()
			entry.next = 0
		if distance<=DETAIL_LOAD_RADIUS and int(entry.next)<entry.items.size():
			candidates.append({"key":key,"distance":distance})
	candidates.sort_custom(func(a,b): return float(a.distance)<float(b.distance))
	for candidate in candidates:
		detail_stream_pending.append(candidate.key)

func _process(delta: float) -> void:
	if monte_history_enabled:
		var pressed := Input.is_physical_key_pressed(KEY_F12)
		if pressed and not architecture_audit_key_down: _architecture_inspect_view()
		architecture_audit_key_down = pressed
	if not detail_stream_enabled: return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera): return
	var focus := camera.global_position
	compiled_stream_clock -= delta
	if compiled_stream_clock<=0.0:
		compiled_stream_clock = .25
		_compiled_update_visuals(focus)
	if detail_stream_tiles.is_empty(): return
	detail_stream_clock -= delta
	if detail_stream_clock<=0.0:
		detail_stream_clock = .20
		_detail_stream_update(focus)
	var deadline := Time.get_ticks_usec()+DETAIL_FRAME_BUDGET_USEC
	while not detail_stream_pending.is_empty() and Time.get_ticks_usec()<deadline:
		var key: Vector2i = detail_stream_pending[0]
		var entry: Dictionary = detail_stream_tiles[key]
		var center: Vector3 = entry.center
		if Vector2(center.x-focus.x,center.z-focus.z).length()>DETAIL_LOAD_RADIUS or int(entry.next)>=entry.items.size():
			detail_stream_pending.pop_front()
			continue
		var item: Dictionary = entry.items[int(entry.next)]
		entry.nodes.append(_create_city_box_batch(item))
		entry.next = int(entry.next)+1
		if int(entry.next)>=entry.items.size(): detail_stream_pending.pop_front()

func set_detail_quality(low: bool) -> void:
	set_graphics_quality(0 if low else 1)

func set_graphics_quality(quality: int) -> void:
	detail_stream_quality = quality
	# Rendering only: never hide physics or alter navigation.
	havana_textures.set_quality(quality)
	for item in get_tree().get_nodes_in_group("city_detail_batches"):
		if item is MultiMeshInstance3D:
			item.visibility_range_end = 105.0 if quality==0 else (190.0 if quality==1 else 240.0)
	for item in get_tree().get_nodes_in_group("city_shadow_batches"):
		if item is GeometryInstance3D:
			item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if quality==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _line(a: Vector3,b: Vector3,width: float,height: float,y: float,mat: StandardMaterial3D) -> void:
	var v := b-a
	var p := (a+b)*.5+Vector3.UP*y
	_cube(p,Vector3(width,height,v.length()+.15),mat,atan2(v.x,v.z))

# Surface-only sidewalk repairs: preserve walkable height and road layout.
func _district_sidewalk_details() -> void:
	var cement := _mat("district_walk_repair",Color("#b1ab9e"))
	var old := _mat("district_walk_old",Color("#908b80"))
	var iron := _mat("district_drain_cover",Color("#64645e"))
	var seam := _mat("district_walk_seam",Color("#817b70"))
	for edge in geography.roads:
		if not bool(edge.driveable): continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var length := a.distance_to(b)
		if length<12.0: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var count := floori(length/12.0)
		for side in [-1.0,1.0]:
			var out := n*float(side)
			for j in range(count):
				var p := a+t*(float(j)+.5)*length/float(count)+out*(float(edge.width)*.5+.70)
				var shape := street_geometry.rect(p-t*.37,p+t*.37,.66)
				var valid := false
				# The candidate must be entirely inside one mapped sidewalk.
				for walk in street_geometry.near(street_geometry.protected_index,shape):
					var fits := true
					for corner in shape:
						if not Geometry2D.is_point_in_polygon(corner,walk): fits = false
					if fits: valid = true
				if not valid: continue
				var blocked := false
				for road in street_geometry.near(street_geometry.road_index,shape):
					if not Geometry2D.intersect_polygons(shape,road).is_empty(): blocked = true
				for fp in geography.footprints_near(p,2.0):
					if not Geometry2D.intersect_polygons(shape,fp.poly).is_empty(): blocked = true
				if blocked: continue
				var s := posmod((str(edge.a_id)+":"+str(edge.b_id)+":"+str(j)+":"+str(side)).hash(),12)
				var angle := atan2(n.x,n.z)
				if s==0:
					_cube(p+Vector3.UP*.064,Vector3(.35,.006,.30),iron,angle,false,true)
					for k in range(4):
						_cube(p+t*(float(k)-1.5)*.07+Vector3.UP*.069,Vector3(.025,.004,.24),seam,angle,false,true)
				elif s<6:
					_cube(p+Vector3.UP*.064,Vector3(.72,.006,.58),cement if s%2==0 else old,angle,false,true)
					_cube(p+t*.32+Vector3.UP*.069,Vector3(.014,.004,.56),seam,angle,false,true)
				else:
					_cube(p+Vector3.UP*.064,Vector3(.014,.006,.58),seam,angle,false,true)
				district_quality.sidewalk_repairs += 1

func _make_osm_streets() -> void:
	var asphalt := _mat("asphalt_cuba",Color("#555653"))
	var concrete := _mat("old_sidewalk",Color("#93918a"))
	var stripe := _mat("faded_line",Color("#b3a67d"))
	if prebuilt_street_surfaces.has("road") and prebuilt_street_surfaces.has("sidewalk"):
		for poly in prebuilt_street_surfaces.road:
			_draw_street_polygon(poly,.030,asphalt,"road")
		for poly in prebuilt_street_surfaces.sidewalk:
			_draw_street_polygon(poly,.061,concrete,"sidewalk")
		prebuilt_street_surfaces.clear()
	else:
		for poly in street_geometry.roads:
			_draw_unique_street_polygon(poly,.030,asphalt,"road")
		for poly in street_geometry.sidewalks:
			_draw_unique_street_polygon(poly,.061,concrete,"sidewalk")
	street_surface_index.clear()
	_district_sidewalk_details()
	for edge in geography.roads:
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var width: float = float(edge.width)
		var d := (b-a).normalized()
		var right := Vector3(-d.z,0,d.x)
		# Geometry comes from the shared polygon layer, not overlapping strips.
		if int(edge.get("lanes_per_direction",1))!=2 and a.distance_to(b)>8 and (width>=8 or _is_monte_edge(edge)) and bool(edge.driveable):
			for i in range(int(a.distance_to(b)/9.0)):
				var p := a+d*(float(i)*9.0+3.0)
				if street_geometry.point_on_road(p) and street_geometry.point_on_road(p+d*2.5):
					_line(p,p+d*2.5,.09,.006,.034,stripe)
		if int(edge.get("lanes_per_direction",1))==2:
			var white := _mat("lane_white",Color("#d0cfc0"))
			var yellow := _mat("lane_center",Color("#c0aa66"))
			var length := a.distance_to(b)
			var margin := minf(3.5,length*.2)
			if length>margin*2.0+.3:
				for offset in [-.13,.13]:
					_line(a+d*margin+right*float(offset),b-d*margin+right*float(offset),.09,.006,.041,yellow)
				var cursor := margin
				while cursor+1.0<length-margin:
					var finish := minf(cursor+3.0,length-margin)
					for side in [-1.0,1.0]:
						var shift := right*float(side)*width*.25
						_line(a+d*cursor+shift,a+d*finish+shift,.095,.006,.041,white)
					cursor += 8.0

# Utility lines are generated from real road topology, not one free end
# per OSM segment. All cable endpoints are registered physical supports.
func _utility_edge(edge: Dictionary) -> bool:
	return bool(edge.driveable) or (float(edge.width)>=2.5 and String(edge.kind) in ["pedestrian","residential","living_street","service","unclassified","primary","secondary","tertiary","road"])

func _utility_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/UTILITY_CELL),floori(p.z/UTILITY_CELL))

func _utility_near(p: Vector3,radius: float) -> Array:
	var lo := _utility_cell(p-Vector3(radius,0,radius))
	var hi := _utility_cell(p+Vector3(radius,0,radius))
	var out: Array = []
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			out.append_array(utility_cells.get(Vector2i(x,z),[]))
	return out

func _utility_open(p: Vector3) -> bool:
	var q := Vector2(p.x,p.z)
	# Keep poles and overhead lines outside building footprints, including
	# procedural arcades. The curb-side furniture strip remains walkable.
	for lot in _lots_near(p):
		var c: Vector3 = lot.center
		if Vector2(c.x,c.z).distance_squared_to(q)>180.0: continue
		if Geometry2D.is_point_in_polygon(q,_lot_polygon(lot)): return false
	for fp in geography.footprints_near(p,.25):
		var lo: Vector3 = fp.low
		var hi: Vector3 = fp.high
		if p.x<lo.x or p.x>hi.x or p.z<lo.z or p.z>hi.z: continue
		if Geometry2D.is_point_in_polygon(q,fp.poly): return false
	if not market_block.is_empty() and Geometry2D.is_point_in_polygon(q,market_block): return false
	return true

func _utility_pole_clear(p: Vector3,edge: Dictionary,outward: Vector3) -> bool:
	var side := Vector3(outward.z,0,-outward.x)
	for q in [p,p+outward*.12,p-outward*.12,p+side*.12,p-side*.12]:
		if street_geometry.point_on_road(q) or not _utility_open(q): return false
	# At junctions never put a post in the swept area of a crossing.
	return _street_clear(p,.13,edge)

# Full 3D beam, with no distance-based detail cutoff: a wire and its
# supports stay visible together. All beams share the existing batches.
func _utility_beam(a: Vector3,b: Vector3,thickness: float,mat: StandardMaterial3D) -> void:
	var d := b-a
	if d.length_squared()<.00001: return
	var at := (a+b)*.5
	var tile := Vector2i(floori(at.x/96.0),floori(at.z/96.0))
	var origin := Vector3(float(tile.x)*96.0,0,float(tile.y)*96.0)
	var key := "utility:"+str(tile)+":"+str(mat.get_instance_id())
	if not box_groups.has(key):
		box_groups[key] = {"material":mat,"transforms":[],"home_level":0,"origin":origin,"detail":false}
	var up := Vector3.UP if absf(d.normalized().dot(Vector3.UP))<.98 else Vector3.FORWARD
	var basis := Basis.looking_at(-d.normalized(),up).scaled_local(Vector3(thickness,thickness,d.length()+.025))
	box_groups[key].transforms.append(Transform3D(basis,at-origin))

func _utility_register(p: Vector3,outward: Vector3,metal: StandardMaterial3D,prepared: bool = false) -> int:
	if not prepared:
		for id in _utility_near(p,1.3):
			var old: Vector3 = utility_poles[int(id)].p
			if old.distance_to(p)<1.3: return int(id)
	var id := utility_poles.size()
	var head := p-outward*.94+Vector3.UP*6.20
	var contact_a := p+outward*.32+Vector3.UP*6.37
	var contact_b := p-outward*.32+Vector3.UP*6.37
	utility_poles.append({"p":p,"out":outward,"a":contact_a,"b":contact_b,"lamp":head})
	var cell := _utility_cell(p)
	if not utility_cells.has(cell): utility_cells[cell] = []
	utility_cells[cell].append(id)
	# Slim concrete pole; only the post itself has physical collision.
	_cube(p+Vector3.UP*3.27,Vector3(.18,6.42,.18),metal,0,true)
	_utility_beam(p+Vector3.UP*6.26-outward*.48,p+Vector3.UP*6.26+outward*.48,.13,metal)
	for contact in [contact_a,contact_b]:
		_utility_beam(contact-Vector3.UP*.13,contact,.10,metal)
	# Bracket and lamp head face the road, not a house.
	_utility_beam(p+Vector3.UP*5.76,head+Vector3.UP*.10,.10,metal)
	_cube(head+Vector3.UP*.075,Vector3(.30,.15,.38),metal,atan2(outward.x,outward.z))
	# The lens is batched separately and emissive only during the night.
	_utility_beam(head-Vector3.UP*.035-outward*.12,head-Vector3.UP*.035+outward*.12,.19,utility_lens)
	return id

func _utility_span_clear(a: Vector3,b: Vector3) -> bool:
	var length := a.distance_to(b)
	if length>42.0 or length<.5: return false
	# No cable may cut across a facade or a building corner.
	var steps := maxi(1,ceili(length/1.5))
	for i in range(steps+1):
		if not _utility_open(a.lerp(b,float(i)/float(steps))): return false
	return true

func _utility_connect(i: int,j: int,wire: StandardMaterial3D,prepared: bool = false) -> bool:
	if i<0 or j<0 or i==j: return false
	var key := str(mini(i,j))+":"+str(maxi(i,j))
	if utility_links.has(key): return true
	var first: Dictionary = utility_poles[i]
	var second: Dictionary = utility_poles[j]
	var a: Vector3 = first.a
	var b: Vector3 = first.b
	var c: Vector3 = second.a
	var d: Vector3 = second.b
	# Keep the two parallel cables from crossing at orientation changes.
	if a.distance_squared_to(c)+b.distance_squared_to(d)>a.distance_squared_to(d)+b.distance_squared_to(c):
		var swap := c
		c = d
		d = swap
	if not prepared and (not _utility_span_clear(a,c) or not _utility_span_clear(b,d)): return false
	for pair in [[a,c],[b,d]]:
		var start: Vector3 = pair[0]
		var finish: Vector3 = pair[1]
		var sag := minf(.40,start.distance_to(finish)*.012)
		var previous := start
		for k in range(1,5):
			var t := float(k)/4.0
			var p := start.lerp(finish,t)-Vector3.UP*(4.0*t*(1.0-t)*sag)
			_utility_beam(previous,p,.034,wire)
			previous = p
	utility_links[key] = true
	return true

# Walk through degree-two road nodes so short OSM segments don't produce
# a separate pole or a dangling wire. Break at crossings and sharp turns.
func _utility_chain(seed: int,from_id: String,edges: Array,incidents: Dictionary,visited: Dictionary) -> Dictionary:
	var segments: Array = []
	var total := 0.0
	var current := seed
	var start := from_id
	var node := from_id
	while not visited.has(current):
		visited[current] = true
		var edge: Dictionary = edges[current]
		var a: Vector3 = edge.a if String(edge.a_id)==node else edge.b
		var b: Vector3 = edge.b if String(edge.a_id)==node else edge.a
		var next_node := String(edge.b_id) if String(edge.a_id)==node else String(edge.a_id)
		var length := a.distance_to(b)
		var direction := (b-a).normalized()
		segments.append({"edge":edge,"a":a,"b":b,"d":direction,"start":total,"length":length})
		total += length
		node = next_node
		var incident: Array = incidents.get(node,[])
		if incident.size()!=2: break
		var next_index := int(incident[1]) if int(incident[0])==current else int(incident[0])
		if visited.has(next_index): break
		var next_edge: Dictionary = edges[next_index]
		var other: Vector3 = next_edge.b if String(next_edge.a_id)==node else next_edge.a
		if direction.dot((other-b).normalized())<.88: break
		if String(edge.name)!=String(next_edge.name): break
		current = next_index
	return {"segments":segments,"length":total,"start":start,"end":node}

func _utility_station(chain: Dictionary,at: float,side: float) -> Dictionary:
	for seg in chain.segments:
		if at>float(seg.start)+float(seg.length)+.001: continue
		var d: Vector3 = seg.d
		var outward := Vector3(-d.z,0,d.x)*side
		var edge: Dictionary = seg.edge
		var a: Vector3 = seg.a
		var center := a+d*clampf(at-float(seg.start),0.0,float(seg.length))
		for offset in [.26,.42,.60]:
			var p := center+outward*(float(edge.width)*.5+float(offset))
			if _utility_pole_clear(p,edge,outward): return {"p":p,"out":outward}
		break
	return {}

func _utility_chain_poles(chain: Dictionary,metal: StandardMaterial3D,wire: StandardMaterial3D) -> Array:
	var total := float(chain.length)
	if total<.7: return []
	var margin := minf(4.0,total*.26)
	var count := maxi(1,ceili(maxf(0.0,total-margin*2.0)/UTILITY_SPACING)+1)
	if total<10.0: count = 1
	var found: Array = []
	var preferred := 1.0
	for i in range(count):
		var station := total*.5 if count==1 else lerpf(margin,total-margin,float(i)/float(count-1))
		var candidate: Dictionary = {}
		var chosen_side := preferred
		for side in [preferred,-preferred]:
			for shift in [0.0,1.5,-1.5,3.0,-3.0,5.0,-5.0]:
				var at := clampf(station+float(shift),.35,total-.35)
				candidate = _utility_station(chain,at,float(side))
				if not candidate.is_empty():
					chosen_side = float(side)
					break
			if not candidate.is_empty(): break
		if candidate.is_empty(): continue
		var p: Vector3 = candidate.p
		var outward: Vector3 = candidate.out
		var id := _utility_register(p,outward,metal)
		if not found.is_empty():
			if int(found.back())==id: continue
			_utility_connect(int(found.back()),id,wire)
		found.append(id)
		preferred = chosen_side
	return found

# Reuse the validated network only when all curb/footprint/lot constraints
# are identical. Preserve the pole order for the existing light pool.
func _utility_cache_key() -> String:
	if derived_key.is_empty(): return ""
	var lots: Array = []
	for lot in slots: lots.append(_lot_polygon(lot))
	return DerivedCache.key_for([derived_key,geography.footprints,lots,market_block])

func _valid_utility_plan(plan: Dictionary) -> bool:
	if not plan.get("poles") is Array or not plan.get("links") is Array: return false
	if plan.poles.is_empty() or plan.poles.size()>100000 or plan.links.size()>300000: return false
	for pole in plan.poles:
		if not pole is Dictionary or not pole.get("p") is Vector3 or not pole.get("out") is Vector3: return false
		if not pole.p.is_finite() or not pole.out.is_finite() or absf(pole.out.length()-1.0)>.01: return false
	for link in plan.links:
		if not link is Vector2i: return false
		if link.x<0 or link.y<0 or link.x>=plan.poles.size() or link.y>=plan.poles.size() or link.x==link.y: return false
	return true

func _generate_utility_network(metal: StandardMaterial3D,wire: StandardMaterial3D) -> void:
	var edges: Array = []
	var incidents: Dictionary = {}
	for edge in geography.roads:
		if not _utility_edge(edge): continue
		var index := edges.size()
		edges.append(edge)
		for node in [String(edge.a_id),String(edge.b_id)]:
			if not incidents.has(node): incidents[node] = []
			incidents[node].append(index)
	var visited: Dictionary = {}
	var chains: Array = []
	# Start at intersections and road ends; then handle closed loops.
	for node in incidents:
		if incidents[node].size()==2: continue
		for index in incidents[node]:
			if not visited.has(index): chains.append(_utility_chain(int(index),String(node),edges,incidents,visited))
	for index in range(edges.size()):
		if not visited.has(index): chains.append(_utility_chain(index,String(edges[index].a_id),edges,incidents,visited))
	var ends: Dictionary = {}
	var no_support := 0
	for chain in chains:
		var ids := _utility_chain_poles(chain,metal,wire)
		if ids.is_empty():
			no_support += 1
			continue
		for endpoint in [[String(chain.start),int(ids.front())],[String(chain.end),int(ids.back())]]:
			var node: String = endpoint[0]
			if not ends.has(node): ends[node] = []
			if not ends[node].has(endpoint[1]): ends[node].append(endpoint[1])
	# Build a small connected network at each intersection instead of
	# pairing two independent branches of a four-way crossing.
	for node in ends:
		var ids: Array = ends[node]
		var joined: Array = []
		if not ids.is_empty(): joined.append(ids[0])
		while joined.size()<ids.size():
			var pairs: Array = []
			for first in joined:
				var p: Vector3 = utility_poles[int(first)].p
				for second in ids:
					if joined.has(second): continue
					var q: Vector3 = utility_poles[int(second)].p
					pairs.append({"a":int(first),"b":int(second),"distance":p.distance_squared_to(q)})
			pairs.sort_custom(func(a,b): return float(a.distance)<float(b.distance))
			var linked := false
			for pair in pairs:
				if _utility_connect(int(pair.a),int(pair.b),wire):
					joined.append(int(pair.b))
					linked = true
					break
			if not linked: break
	# Some tiny connecting road segments have no usable curb themselves.
	# Connect their neighboring supports across the segment when safe.
	for chain in chains:
		if float(chain.length)>18.0: continue
		var left: Array = ends.get(String(chain.start),[])
		var right: Array = ends.get(String(chain.end),[])
		if left.is_empty() or right.is_empty(): continue
		var pairs: Array = []
		for first in left:
			var p: Vector3 = utility_poles[int(first)].p
			for second in right:
				if first==second: continue
				var q: Vector3 = utility_poles[int(second)].p
				pairs.append({"a":int(first),"b":int(second),"distance":p.distance_squared_to(q)})
		pairs.sort_custom(func(a,b): return float(a.distance)<float(b.distance))
		for pair in pairs:
			if _utility_connect(int(pair.a),int(pair.b),wire): break
	# Single supports on short blocks can join another nearby support only
	# when both actual cables are clear; never render an unsupported end.
	var degrees: Dictionary = {}
	for key in utility_links:
		for id in String(key).split(":"):
			degrees[int(id)] = true
	for id in range(utility_poles.size()):
		if degrees.has(id): continue
		var p: Vector3 = utility_poles[id].p
		var candidates := _utility_near(p,30.0)
		candidates.sort_custom(func(a,b): return p.distance_squared_to(utility_poles[int(a)].p)<p.distance_squared_to(utility_poles[int(b)].p))
		for other in candidates:
			if int(other)==id or p.distance_squared_to(utility_poles[int(other)].p)>900.0: continue
			if _utility_connect(id,int(other),wire): break
	print("Red eléctrica: ",utility_poles.size()," postes / luminarias, ",utility_links.size()," tramos conectados; ",no_support," cadenas sin emplazamiento seguro.")


func _make_utility_network() -> void:
	var metal := _mat("utility_concrete",Color("#77786e"))
	var wire := _mat("utility_wire",Color("#343b3d"))
	utility_lens = _mat("utility_lens",Color("#e9dfc4"))
	utility_lens.emission = Color("#ffda94")
	utility_lens.emission_energy_multiplier = 1.35
	utility_lens.emission_enabled = false
	var key := _utility_cache_key()
	var plan := DerivedCache.read(UTILITY_CACHE,key)
	if _valid_utility_plan(plan):
		for pole in plan.poles:
			_utility_register(pole.p,pole.out,metal,true)
		for link in plan.links:
			var pair: Vector2i = link
			_utility_connect(pair.x,pair.y,wire,true)
		print("MyCity infraestructura cache: HIT · ",utility_poles.size()," postes y ",utility_links.size()," tramos.")
	else:
		_generate_utility_network(metal,wire)
		if not key.is_empty():
			var links: Array = []
			for name_value in utility_links:
				var pair := String(name_value).split(":")
				links.append(Vector2i(int(pair[0]),int(pair[1])))
			DerivedCache.write(UTILITY_CACHE,key,{"poles":utility_poles,"links":links})
		print("MyCity infraestructura cache: MISS.")
	# A small reusable pool, not thousands of active lights at once.
	for i in range(8):
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("#ffdaa2")
		lamp.light_energy = 1.15
		lamp.omni_range = 13.0
		lamp.omni_attenuation = 1.25
		lamp.shadow_enabled = false
		add_child(lamp)
		lamp.hide()
		utility_lamps.append(lamp)

func update_utility_lighting(minutes: float,delta: float) -> void:
	utility_light_clock += delta
	if utility_light_clock<.45: return
	utility_light_clock = 0.0
	if utility_lens==null: return
	var night := minutes>=1140.0 or minutes<360.0
	if night!=utility_night:
		utility_night = night
		utility_lens.emission_enabled = night
	var camera := get_viewport().get_camera_3d()
	if not night or camera==null or camera.global_position.y>35.0:
		for lamp in utility_lamps: lamp.hide()
		return
	var at := camera.global_position
	var nearby := _utility_near(at,45.0)
	nearby.sort_custom(func(a,b): return at.distance_squared_to(utility_poles[int(a)].p)<at.distance_squared_to(utility_poles[int(b)].p))
	for i in range(utility_lamps.size()):
		var lamp := utility_lamps[i]
		if i>=nearby.size() or at.distance_squared_to(utility_poles[int(nearby[i])].p)>2025.0:
			lamp.hide()
			continue
		lamp.global_position = utility_poles[int(nearby[i])].lamp
		lamp.show()

# Partition overlapping planar surfaces into disjoint convex fragments.
# The original OSM polygons remain authoritative for routing and sidewalks.
# Splitting by half planes handles contained triangles without losing holes.
func _street_half_plane(poly: PackedVector2Array,a: Vector2,b: Vector2,orientation: float,inside: bool) -> PackedVector2Array:
	var result := PackedVector2Array()
	if poly.size()<3: return result
	var edge := b-a
	if edge.length_squared()<.00000001: return poly if inside else result
	var sign_value := orientation if inside else -orientation
	var prev := poly[poly.size()-1]
	var prev_distance := edge.cross(prev-a)*sign_value
	for point in poly:
		var distance := edge.cross(point-a)*sign_value
		if (prev_distance>=0.0)!=(distance>=0.0):
			var t := clampf(prev_distance/(prev_distance-distance),0.0,1.0)
			result.append(prev.lerp(point,t))
		if distance>=0.0:
			if result.is_empty() or result[result.size()-1].distance_squared_to(point)>.00000001:
				result.append(point)
		prev = point
		prev_distance = distance
	if result.size()>1 and result[0].distance_squared_to(result[result.size()-1])<.00000001:
		result.remove_at(result.size()-1)
	return result

func _street_subtract_triangle(poly: PackedVector2Array,cut: PackedVector2Array) -> Array:
	var result: Array = []
	var remaining := poly
	var orientation := 1.0 if (cut[1]-cut[0]).cross(cut[2]-cut[0])>0.0 else -1.0
	for i in range(3):
		var a := cut[i]
		var b := cut[(i+1)%3]
		var outside := _street_half_plane(remaining,a,b,orientation,false)
		if outside.size()>=3 and not Geometry2D.triangulate_polygon(outside).is_empty():
			result.append(outside)
		remaining = _street_half_plane(remaining,a,b,orientation,true)
		if remaining.size()<3: break
	return result

func _draw_unique_street_polygon(poly: PackedVector2Array,y: float,mat: StandardMaterial3D,kind: String) -> void:
	if not street_surface_index.has(kind): street_surface_index[kind] = {}
	var index: Dictionary = street_surface_index[kind]
	var tris := Geometry2D.triangulate_polygon(poly)
	for i in range(0,tris.size(),3):
		var triangle := PackedVector2Array([poly[tris[i]],poly[tris[i+1]],poly[tris[i+2]]])
		var parts: Array = [triangle]
		for cut in street_geometry.near(index,triangle):
			var next: Array = []
			for fragment in parts:
				if Geometry2D.intersect_polygons(fragment,cut).is_empty():
					next.append(fragment)
				else:
					next.append_array(_street_subtract_triangle(fragment,cut))
			parts = next
			if parts.is_empty(): break
		for fragment in parts:
			_draw_street_polygon(fragment,y,mat,kind)
		# Register the input triangle, not the fragmented result. This
		# bounds index growth to the original map complexity.
		street_geometry._register(index,triangle)

func _draw_street_polygon(poly: PackedVector2Array,y: float,mat: StandardMaterial3D,kind: String) -> void:
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		return
	var p := poly[0]
	var tile := Vector2i(floori(p.x/96.0),floori(p.y/96.0))
	# One shared tileable material per surface class, including crossings.
	# Mipmaps keep distant streets inexpensive and avoid abrupt texture seams.
	if kind=="road":
		mat = havana_textures.material(mat,"asphalt")
	elif kind=="sidewalk":
		mat = havana_textures.material(mat,"stone")
	else:
		mat = _textured(mat,Vector3(float(tile.x)*96.0+48.0,0,float(tile.y)*96.0+48.0))
	var key := kind+":"+str(tile)
	if not map_surfaces.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		surface.set_material(mat)
		map_surfaces[key] = surface
	var st: SurfaceTool = map_surfaces[key]
	if not street_collision.has(tile):
		street_collision[tile] = []
	for idx in tris:
		var v := poly[idx]
		var vertex := Vector3(v.x,y,v.y)
		st.set_normal(Vector3.UP)
		st.add_vertex(vertex)
		street_collision[tile].append(vertex)

func _street_clear(p: Vector3,padding: float,ignore: Dictionary = {}) -> bool:
	for e in geography.roads_near(p,padding+1.0):
		if not ignore.is_empty() and e.a_id==ignore.a_id and e.b_id==ignore.b_id:
			continue
		var a: Vector3 = e.a
		var b: Vector3 = e.b
		if p.distance_squared_to((a+b)*.5)>pow(a.distance_to(b)*.5+float(e.width)*.5+padding+1.0,2.0):
			continue
		var nearest := Geometry3D.get_closest_point_to_segment(p,a,b)
		if p.distance_to(nearest)<float(e.width)*.5+padding:
			return false
	return true

func _lot_clear(center: Vector3,front: Vector3,edge: Dictionary) -> bool:
	var candidate := _lot_polygon({"center":center,"front":front})
	if _market_reserved(candidate) or real_facades.reserved(candidate): return false
	if not street_geometry.clear(candidate):
		return false
	for existing in _lots_near(center):
		var other: Vector3 = existing.center
		if center.distance_squared_to(other)<210.0 and not Geometry2D.intersect_polygons(candidate,_lot_polygon(existing)).is_empty():
			return false
	return true

func _lots_near(p: Vector3) -> Array:
	var k := Vector2i(floori(p.x/24.0),floori(p.z/24.0))
	var result: Array = []
	for x in range(k.x-1,k.x+2):
		for z in range(k.y-1,k.y+2):
			result.append_array(lot_cells.get(Vector2i(x,z),[]))
	return result

func _add_lot(lot: Dictionary) -> void:
	lot["_cached_polygon"] = _lot_polygon(lot)
	slots.append(lot)
	var p: Vector3 = lot.center
	var k := Vector2i(floori(p.x/24.0),floori(p.z/24.0))
	if not lot_cells.has(k):
		lot_cells[k] = []
	lot_cells[k].append(lot)

func _lot_polygon(lot: Dictionary) -> PackedVector2Array:
	if lot.has("_cached_polygon"): return lot._cached_polygon
	var c: Vector3 = lot.center
	var front: Vector3 = lot.front
	var side := Vector3(front.z,0,-front.x)
	var poly := PackedVector2Array()
	var half_width := float(lot.get("lot_width",8.90))*.5
	var half_depth := float(lot.get("lot_depth",9.0))*.5
	for v in [Vector2(-half_width,-half_depth),Vector2(half_width,-half_depth),Vector2(half_width,half_depth),Vector2(-half_width,half_depth)]:
		var p: Vector3 = c+side*float(v.x)+front*float(v.y)
		poly.append(Vector2(p.x,p.z))
	return poly

func _overlaps_footprint(lot: Dictionary) -> bool:
	var shape := _lot_polygon(lot)
	if _market_reserved(shape): return true
	for fp in geography.footprints_near(lot.center,9.0):
		if not Geometry2D.intersect_polygons(shape,fp.poly).is_empty():
			return true
	for fp in suppressed_infill:
		if not Geometry2D.intersect_polygons(shape,fp.poly).is_empty():
			return true
	return false

func _overlaps_game_lot(fp: Dictionary) -> bool:
	var low: Vector3 = fp.low
	var high: Vector3 = fp.high
	var start := Vector2i(floori((low.x-7.0)/24.0),floori((low.z-7.0)/24.0))
	var finish := Vector2i(floori((high.x+7.0)/24.0),floori((high.z+7.0)/24.0))
	for x in range(start.x,finish.x+1):
		for z in range(start.y,finish.y+1):
			for lot in lot_cells.get(Vector2i(x,z),[]):
				if not Geometry2D.intersect_polygons(_lot_polygon(lot),fp.poly).is_empty():
					return true
	return false

func _home_score(lot: Dictionary,anchor: Vector3) -> float:
	var c: Vector3 = lot.center
	var f: Vector3 = lot.front
	var curb: Vector3 = lot.curb
	var side := Vector3(f.z,0,-f.x)
	var result := c.distance_to(anchor)
	if geography.street_label(String(lot.edge.name))!="MONTE":
		result += 250.0
	if (anchor-curb).dot(-f)<0.0:
		result += 75.0
	if (c-anchor).dot(side)<0.0:
		result += 45.0
	return result

# Facing the facade from the street, +basis.x is the viewer's right.
# Move the fictional home to the old shop position, and reconstruct the
# shop on its immediate right. No real private address is persisted.
func _on_monte_alignment(p: Vector3,direction: Vector3) -> bool:
	for edge in geography.roads_near(p,2.0):
		if geography.street_label(String(edge.name))!="MONTE":
			continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		if absf((b-a).normalized().dot(direction))>.94 and Geometry3D.get_closest_point_to_segment(p,a,b).distance_to(p)<1.15:
			return true
	return false

# Placement is a local game preference, not a change to OSM.
const HOME_PLACEMENT_FILE := "user://pilar_home_placement_v3.json"

# Original shop selection: reproduce the exact algorithm used before
# the home/shop relocation. The sign was drawn at front.mid, NOT at
# the closest point on the edge and NOT at the former home parcel.
var original_shop_front: Dictionary = {}
var original_shop_id := ""

func _alborada_anchor() -> Vector3:
	var anchor := geography.project(23.12230,-82.36677)
	for place in geography.poi:
		if String(place.id)=="5233654525":
			anchor = place.position
			break
	var best := 22.0
	original_shop_front = {}
	original_shop_id = ""
	for fp in geography.footprints_near(anchor,20.0):
		var face := _front_edge(fp.poly)
		if face.is_empty():
			continue
		var q := Geometry3D.get_closest_point_to_segment(anchor,face.a,face.b)
		var distance := q.distance_to(anchor)
		if distance<best:
			best = distance
			original_shop_front = face
			original_shop_id = String(fp.id)
	if not original_shop_front.is_empty():
		var midpoint: Vector3 = original_shop_front.mid
		var normal: Vector3 = original_shop_front.normal
		return midpoint-normal*.25
	return anchor

func _saved_home_anchor() -> Dictionary:
	if not FileAccess.file_exists(HOME_PLACEMENT_FILE):
		return {}
	var file := FileAccess.open(HOME_PLACEMENT_FILE,FileAccess.READ)
	if file==null:
		return {}
	var value: Variant = JSON.parse_string(file.get_as_text())
	if value is Dictionary and value.has("x") and value.has("z"):
		var p := Vector3(float(value.x),0,float(value.z))
		if p.is_finite():
			return {"point":p}
	return {}

func _monte_pair(anchor: Vector3,manual: bool = false) -> Array:
	var best: Array = []
	var best_score := INF
	var best_home: Dictionary = {}
	var best_home_score := INF
	# Find the nearest Monte frontage first. The selected point determines
	# the side of the avenue, and the viewer-facing right is +local X.
	var nearest: Dictionary = {}
	var nearest_distance := INF
	if not manual and not original_shop_front.is_empty():
		nearest = original_shop_front.road
		var original_q := Geometry3D.get_closest_point_to_segment(anchor,nearest.a,nearest.b)
		nearest_distance = original_q.distance_to(anchor)
	for edge in geography.roads_near(anchor,65.0):
		if not manual and not original_shop_front.is_empty():
			break
		if not bool(edge.driveable) or geography.street_label(String(edge.name))!="MONTE":
			continue
		var q := Geometry3D.get_closest_point_to_segment(anchor,edge.a,edge.b)
		if q.distance_to(anchor)<nearest_distance:
			nearest_distance = q.distance_to(anchor)
			nearest = edge
	if nearest.is_empty() or nearest_distance>45.0:
		return []
	var ra: Vector3 = nearest.a
	var rb: Vector3 = nearest.b
	var road_dir := (rb-ra).normalized()
	var reference := Geometry3D.get_closest_point_to_segment(anchor,ra,rb)
	# A mapped segment may end before the shop midpoint. Project onto the
	# frontage line, then check the full protected street geometry.
	if not manual and not original_shop_front.is_empty():
		reference = ra+road_dir*(anchor-ra).dot(road_dir)
	var outward := Vector3(-road_dir.z,0,road_dir.x)
	if outward.dot(anchor-reference)<0.0:
		outward = -outward
	var front := -outward
	if not manual and not original_shop_front.is_empty():
		var normal: Vector3 = original_shop_front.normal
		if normal.dot(front)<0.0:
			outward = -outward
			front = -outward
	var right := Vector3(front.z,0,-front.x)
	# OSM splits one street into many short segments; don't require the
	# two buildings to fit inside a single segment.
	for shift in [0.0,-.5,.5,-1.0,1.0,-2.0,2.0,-3.0,3.0,-4.0,4.0,-5.0,5.0,-6.0,6.0,-8.0,8.0,-10.0,10.0,-12.0,12.0,-15.0,15.0,-18.0,18.0]:
		if manual and absf(float(shift))>4.0:
			continue
		var curb := reference+right*float(shift)
		var shop_curb := curb+right*9.12
		if manual and (not _on_monte_alignment(curb,road_dir) or not _on_monte_alignment(shop_curb,road_dir)):
			continue
		if not manual and original_shop_front.is_empty() and (not _on_monte_alignment(curb,road_dir) or not _on_monte_alignment(shop_curb,road_dir)):
			continue
		for setback in [1.5,1.8,2.1,2.5,3.0,3.5,4.0,4.5,5.0,6.0]:
			var offset := outward*(float(nearest.width)*.5+float(setback)+4.5)
			var home := {"center":curb+offset,"front":front,"edge":nearest,"curb":curb,"outward":outward,"d":road_dir,"portal":true,"landmark":"home"}
			var shop := {"center":shop_curb+offset,"front":front,"edge":nearest,"curb":shop_curb,"outward":outward,"d":road_dir,"portal":true,"landmark":"alborada"}
			var safe := true
			var home_safe := false
			for lot in [home,shop]:
				var poly := _lot_polygon(lot)
				if not street_geometry.clear(poly):
					safe = false
					break
				for fp in geography.footprints_near(lot.center,12.0):
					var tags: Dictionary = fp.tags
					var label_value := geography.normalized(String(tags.get("name","")))
					var extent: Vector3 = fp.high-fp.low
					var protected := label_value.contains("cuatro caminos") or label_value.contains("mercado unico") or extent.x*extent.z>1500.0
					var change: Dictionary = map_edits.get(String(fp.id),{})
					if (protected or not change.is_empty()) and not Geometry2D.intersect_polygons(poly,fp.poly).is_empty():
						safe = false
						break
				if not safe: break
				if String(lot.landmark)=="home":
					home_safe = true
			if not home_safe:
				continue
			var score := absf(float(shift))*100.0+float(setback)*.6
			if not manual and not original_shop_front.is_empty():
				var original_mid: Vector3 = original_shop_front.mid
				var center: Vector3 = home.center
				var facade_mid := center+front*4.5
				score += facade_mid.distance_to(original_mid)*2.0
			if score<best_home_score:
				best_home_score = score
				best_home = home
			if safe and score<best_score:
				best_score = score
				best = [home,shop]
	# The house is the fixed landmark. Never move it several metres just
	# to make the neighboring store fit. Manual placement still requires both.
	if not manual and not best_home.is_empty() and (best.is_empty() or best_score>best_home_score+105.0):
		return [best_home]
	return best

func _pair_at_parked_van(home: Dictionary) -> Array:
	# The viewer looks opposite the facade normal, so their right is
	# -basis.x, not +basis.x (the building's own right).
	var front: Vector3 = home.front
	var right := Vector3(-front.z,0,front.x)
	var center: Vector3 = home.center
	var curb: Vector3 = home.curb
	var result: Array = [home]
	for distance in [8.96,9.12,9.5,10.0,11.0,12.0]:
		for setback in [0.0,.3,.6,1.0,1.5,2.0,3.0]:
			var shop := home.duplicate(true)
			shop.center = center+right*float(distance)-front*float(setback)
			shop.curb = curb+right*float(distance)
			shop.landmark = "alborada"
			var poly := _lot_polygon(shop)
			if not street_geometry.clear(poly):
				continue
			if not Geometry2D.intersect_polygons(_lot_polygon(home),poly).is_empty():
				continue
			var safe := true
			for fp in geography.footprints_near(shop.center,12.0):
				var tags: Dictionary = fp.tags
				var label_value := geography.normalized(String(tags.get("name","")))
				var extent: Vector3 = fp.high-fp.low
				if (label_value.contains("cuatro caminos") or label_value.contains("mercado unico") or extent.x*extent.z>1500.0 or not map_edits.get(String(fp.id),{}).is_empty()) and not Geometry2D.intersect_polygons(poly,fp.poly).is_empty():
					safe = false
					break
			if safe:
				result.append(shop)
				return result
	return result

# Explicit private GPS pin is read only from the player's local save.
# Never publish the real home coordinates in the shared repository.
const HOME_GPS_FILE := "user://pilar_home_gps.json"

func _private_home_pin() -> Dictionary:
	if not FileAccess.file_exists(HOME_GPS_FILE):
		home_gps_status = "GPS casa: sin punto guardado (B > F8)."
		return {}
	var file := FileAccess.open(HOME_GPS_FILE,FileAccess.READ)
	if file==null:
		home_gps_status = "GPS casa: no se pudo leer el archivo local."
		return {"error":home_gps_status}
	var raw := file.get_as_text().strip_edges().trim_prefix("\ufeff")
	file.close()
	var data: Variant = JSON.parse_string(raw)
	if not data is Dictionary or not data.has("lat") or not data.has("lon"):
		home_gps_status = "GPS casa: archivo inválido."
		return {"error":home_gps_status}
	var result := geography.parse_coordinates("%.9f, %.9f" % [float(data.lat),float(data.lon)])
	if result.has("error"):
		home_gps_status = String(result.error)
	else:
		home_gps_status = "GPS casa: punto local leído."
	print(home_gps_status)
	return result

func _is_monte_edge(edge: Dictionary) -> bool:
	if not bool(edge.driveable): return false
	if bool(edge.get("monte_corridor",false)): return true
	if edge.has("_cached_monte"): return bool(edge._cached_monte)
	for name_value in [String(edge.name)]+edge.get("aliases",[]):
		var n := geography.normalized(String(name_value))
		if geography.street_label(String(name_value))=="MONTE" or n.contains("monte") or n.contains("maximo gomez"):
			edge["_cached_monte"] = true
			return true
	edge["_cached_monte"] = false
	return false

func _home_from_gps(pin: Vector3) -> Array:
	# The GPS pin fixes the frontage along Monte, not the middle of a
	# nine-metre-deep building. Keep the exact along-street position
	# and move the footprint only perpendicular to the road as needed.
	var center := Vector3(pin.x,0,pin.z)
	# The approved overhead screenshot shows the avenue running roughly
	# NNE/SSW (34 degrees clockwise from north). A tiny nearby OSM segment
	# previously selected the wrong tangent, turning the entire house.
	# Prefer the actual nearby road matching that visible axis.
	var heading := deg_to_rad(34.0)
	var reference := Vector3(sin(heading),0,-cos(heading))
	var nearest: Dictionary = {}
	var best := INF
	for edge in geography.roads_near(center,40.0):
		if not bool(edge.driveable): continue
		var road_a: Vector3 = edge.a
		var road_b: Vector3 = edge.b
		var tangent := (road_b-road_a).normalized()
		var alignment := absf(tangent.dot(reference))
		if alignment<cos(deg_to_rad(15.0)):
			continue
		var q := Geometry3D.get_closest_point_to_segment(center,road_a,road_b)
		var distance := q.distance_to(center)
		if distance>25.0:
			continue
		var score := distance+(1.0-alignment)*35.0
		if _is_monte_edge(edge):
			score -= 1.0
		if score<best:
			best = score
			nearest = edge
	var matched_axis := not nearest.is_empty()
	if nearest.is_empty():
		nearest = _nearest_street(center)
	if nearest.is_empty():
		home_gps_status = "GPS casa: no existe calle para orientar la fachada."
		return []
	var a: Vector3 = nearest.a
	var b: Vector3 = nearest.b
	var direction := reference
	if matched_axis:
		var tangent := (b-a).normalized()
		direction = tangent if tangent.dot(reference)>0.0 else -tangent
	# Use the actual selected road centreline for parking and determine
	# the facade side from the fixed house point. Do not alter the point.
	var curb := Geometry3D.get_closest_point_to_segment(center,a,b)
	var outward := Vector3(-direction.z,0,direction.x)
	if outward.dot(center-curb)<0.0:
		outward = -outward
	var front := -outward
	var home := {"center":center,"front":front,"edge":nearest,"curb":curb,"outward":outward,"d":direction,"portal":true,"landmark":"home"}
	# The roof, slabs and all portal columns fit inside the full lot.
	# Add a small clearance to avoid edge contact caused by rounding.
	for step in range(251):
		var setback := float(step)*.10
		var candidate := center+outward*setback
		home.center = candidate
		var clearance := home.duplicate()
		clearance.lot_width = 9.10
		clearance.lot_depth = 9.20
		if not street_geometry.clear(_lot_polygon(clearance)):
			continue
		var safe := true
		for fp in geography.footprints_near(candidate,12.0):
			var tags: Dictionary = fp.tags
			var name_value := geography.normalized(String(tags.get("name","")))
			if (name_value.contains("cuatro caminos") or name_value.contains("mercado unico")) and not Geometry2D.intersect_polygons(_lot_polygon(clearance),fp.poly).is_empty():
				safe = false
				break
		if not safe:
			continue
		home_gps_status = "Casa GPS: portal fuera de la acera | ajuste interior %.1f m" % setback
		print(home_gps_status)
		return _gps_home_and_shop(home)
	home_gps_status = "Casa GPS: no cabe la huella sin invadir la calle."
	push_warning(home_gps_status)
	return []

# Fit the shop to its actual available frontage instead of requiring
# another full-size 9x9 house. The house centre and rotation stay fixed.
func _gps_home_and_shop(home: Dictionary) -> Array:
	var front: Vector3 = home.front
	var right := Vector3(-front.z,0,front.x)
	var center: Vector3 = home.center
	var curb: Vector3 = home.curb
	for width_value in [8.9,7.5,6.0,4.5,3.0]:
		var width := float(width_value)
		for depth_value in [9.0,7.0,5.0,3.5]:
			var depth := float(depth_value)
			for setback_value in [0.0,.5,1.0,1.5,2.0,3.0,4.0,5.0,6.0,8.0]:
				var setback := float(setback_value)
				var distance := 4.45+width*.5+.12
				var shop := home.duplicate(true)
				shop.center = center+right*distance-front*(depth*.5-4.5+setback)
				shop.curb = curb+right*distance
				shop.landmark = "alborada"
				shop.lot_width = width
				shop.lot_depth = depth
				if not street_geometry.clear(_lot_polygon(shop)):
					continue
				var safe := true
				for fp in geography.footprints_near(shop.center,12.0):
					var tags: Dictionary = fp.tags
					var label_value := geography.normalized(String(tags.get("name","")))
					var extent: Vector3 = fp.high-fp.low
					if (label_value.contains("cuatro caminos") or label_value.contains("mercado unico") or extent.x*extent.z>1500.0 or not map_edits.get(String(fp.id),{}).is_empty()) and not Geometry2D.intersect_polygons(_lot_polygon(shop),fp.poly).is_empty():
						safe = false
						break
				if safe:
					return [home,shop]
	return [home]

func _make_alborada(lot: Dictionary) -> void:
	if not lot.has("lot_width"):
		_facade(lot,7,"LA ALBORADA")
		return
	var c: Vector3 = lot.center
	var front: Vector3 = lot.front
	var angle := atan2(front.x,front.z)
	var basis := Basis(Vector3.UP,angle)
	var w := float(lot.lot_width)
	var depth := float(lot.lot_depth)
	var z := depth*.5
	var wall := _mat("alborada_wall",Color("#91a9a9"))
	var blue := _mat("alborada_blue",Color("#47677e"))
	var stone := _mat("old_stone",Color("#b3aa96"))
	var dark := _mat("dark_recess",Color("#494d47"))
	var portal_depth := minf(1.7,depth*.28)
	var facade_z := z-portal_depth
	_local_cube(c,basis,Vector3(0,1.55,-portal_depth*.5),Vector3(w-.06,3.1,depth-portal_depth-.04),wall,true)
	_local_cube(c,basis,Vector3(0,.065,z-portal_depth*.5),Vector3(w-.05,.13,portal_depth),stone,true)
	_local_cube(c,basis,Vector3(0,3.2,0),Vector3(w-.03,.25,depth-.03),stone,true)
	_local_cube(c,basis,Vector3(0,4.8,0),Vector3(w-.06,2.95,depth-.05),wall,true)
	_local_cube(c,basis,Vector3(0,6.31,0),Vector3(w-.02,.12,depth-.02),stone,true)
	for side in [-1.0,1.0]:
		var x := float(side)*(w*.5-.24)
		_local_cube(c,basis,Vector3(x,1.55,z-.22),Vector3(.31,3.1,.31),stone,true)
		_local_cube(c,basis,Vector3(float(side)*w*.24,4.75,z-.02),Vector3(minf(w*.32,1.35),1.55,.05),dark)
	_local_cube(c,basis,Vector3(0,1.38,facade_z+.035),Vector3(w*.76,2.25,.06),blue)
	_local_cube(c,basis,Vector3(0,1.55,facade_z+.078),Vector3(w*.62,1.30,.035),dark)
	_local_cube(c,basis,Vector3(0,2.75,facade_z+.08),Vector3(w*.86,.40,.10),blue)
	_label("LA ALBORADA",c+basis*Vector3(0,2.75,facade_z+.16),minf(.010,w*.0016),angle,Color("#fff2cb"))

func request_home_placement(at: Vector3) -> String:
	var pair := _home_from_gps(Vector3(at.x,0,at.z))
	if pair.is_empty():
		return home_gps_status
	var gps := geography.unproject(at)
	var file := FileAccess.open(HOME_GPS_FILE,FileAccess.WRITE)
	if file==null:
		return "No se pudo guardar el punto GPS."
	file.store_string(JSON.stringify({"lat":gps.lat,"lon":gps.lon}))
	file.close()
	return ""

func _make_frontages() -> void:
	var proposals: Array = []
	var public_anchor: Vector3 = _alborada_anchor()
	# The public POI still drives the historic home fallback and shop lookup.
	# It is not the relocation target when the original facade exists.
	var legacy_anchor := geography.project(23.12230,-82.36677)
	for place in geography.poi:
		if String(place.id)=="5233654525":
			legacy_anchor = place.position
			break
	for edge in geography.roads:
		if not bool(edge.driveable) or float(edge.width)<3.5:
			continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var length := a.distance_to(b)
		if length<12.0:
			continue
		var d := (b-a).normalized()
		var right := Vector3(-d.z,0,d.x)
		var count := maxi(1,floori((length-7.0)/9.0))
		for side in [-1.0,1.0]:
			var outward := right*float(side)
			for i in range(count):
				var p := a+d*((length-float(count-1)*9.0)*.5+float(i)*9.0)
				var center := p+outward*(float(edge.width)*.5+1.65+4.5)
				proposals.append({"center":center,"front":-outward,"edge":edge,"curb":p,"outward":outward,"d":d,"portal":bool(edge.portal)})
	# Use a public landmark as a general neighborhood reference. The game
	# residence is fictional; do not encode a private dwelling's address.
	var home_candidates: Array = proposals.duplicate()
	for lot in home_candidates:
		lot["_home_score"] = _home_score(lot,legacy_anchor)
	home_candidates.sort_custom(func(a,b): return float(a._home_score)<float(b._home_score))
	for lot in home_candidates:
		var c: Vector3 = lot.center
		if not bool(lot.portal) or c.distance_to(legacy_anchor)<10.0 or not _lot_clear(c,lot.front,lot.edge):
			continue
		# Do not replace the market or a large mapped complex with a house.
		var huge := false
		for fp in geography.footprints_near(c,10.0):
			var extent: Vector3 = fp.high-fp.low
			var contains_shop := Geometry2D.is_point_in_polygon(Vector2(legacy_anchor.x,legacy_anchor.z),fp.poly)
			if (extent.x*extent.z>380.0 or contains_shop) and not Geometry2D.intersect_polygons(_lot_polygon(lot),fp.poly).is_empty():
				huge = true
				break
		if huge: continue
		var legacy_front: Vector3 = lot.front
		old_home_transform = Transform3D(Basis(Vector3.UP,atan2(legacy_front.x,legacy_front.z)),c)
		old_home_found = true
		break
	var manual := _saved_home_anchor()
	var target: Vector3 = manual.get("point",public_anchor)
	var gps := _private_home_pin()
	var pair: Array = []
	var fixed_gps := FileAccess.file_exists(HOME_GPS_FILE)
	if fixed_gps:
		if gps.has("point"):
			pair = _home_from_gps(gps.point)
		if pair.is_empty():
			push_warning("GPS vivienda: la posición indicada no admite la geometría de la casa sin invadir la calle.")
	else:
		pair = _monte_pair(target,not manual.is_empty())
	# The screenshot identifies the white van's parked frontage. Its spawn
	# is derived from the selected residence lot, not the POI. Pin that
	# lot rather than letting the neighboring shop change its position.
	if not fixed_gps and not pair.is_empty():
		var pinned_home: Dictionary = pair[0]
		pair = _pair_at_parked_van(pinned_home)
	elif not fixed_gps and old_home_found:
		for candidate in home_candidates:
			var c: Vector3 = candidate.center
			if c.distance_to(old_home_transform.origin)<.01:
				pair = _pair_at_parked_van(candidate)
				break
	# Keep the old GPS/layout on disk, but do not reserve or render the
	# custom dwelling or its paired shop. Restore geographic frontages.
	var anchor_lot: Dictionary = {}
	if not pair.is_empty():
		anchor_lot = pair[0] if fixed_gps or pair.size()==1 else pair[1]
	elif old_home_found:
		for lot in home_candidates:
			var center: Vector3 = lot.center
			if center.distance_to(old_home_transform.origin)<.01:
				anchor_lot = lot
				break
	if not anchor_lot.is_empty():
		var c: Vector3 = anchor_lot.center
		var front: Vector3 = anchor_lot.front
		var basis := Basis(Vector3.UP,atan2(front.x,front.z))
		home_edge = anchor_lot.edge
		home_spawn = c+basis*Vector3(0,.96,3.35)
		old_home_transform = Transform3D(basis,c)
		old_home_found = true
	else:
		home_edge = _nearest_street(public_anchor)
		home_spawn = public_anchor+Vector3.UP*.96
	home_gps_status = "Vivienda personalizada retirada · Monte en reconstrucción"
	_prepare_geographic_places()
	real_facades.bind_geographic_places()
	# One authoritative photo-based frontage for rendering, entry and spawn.
	photo_home_plan = _photo_home_target(_photo_reference_pin())
	if not photo_home_plan.is_empty():
		var selected_front: Dictionary = photo_home_plan.front
		var selected_door: Vector3 = photo_home_plan.door
		var selected_normal: Vector3 = selected_front.normal
		home_edge = selected_front.road
		home_spawn = selected_door+selected_normal*1.1+Vector3.UP*.96
		print("MyCity V10 fachada vivienda seleccionada: OSM ",photo_home_plan.id)
	else:
		push_warning("MyCity V10: fachada fotográfica no localizada; no se crea una vivienda ficticia.")
	# Unmatched geographic POIs remain unrendered rather than inventing a building.
	# All fictional gameplay premises now rent a room in a mapped footprint.
	_plan_integrated_shops()
	# OSM footprints are authoritative. Unmapped land stays open: do not
	# invent houses between buildings or fill the avenue with fake blocks.
	_load_or_compile_buildings(legacy_anchor)
	print("Alturas OSM: ",height_sources.height," medidas, ",height_sources.levels," por plantas, ",height_sources.estimated," estimadas.")
	_report_geographic_places()
	_place_temporary_business()
	_link_original_house()

# Extrude the original OSM polygon, not a rectangular approximation.
# Combine the visible meshes and collision by spatial tile for the iGPU.
# Fictional wholesale warehouse, reserved before generic buildings are
# rendered. Its location uses the same local-metre road geometry as taxis.
# Fill missing frontage in short, variable-width lots, leaving real
# mapped footprints and protected street/sidewalk surfaces untouched.
func _fill_monte_frontage_gaps() -> void:
	for edge in geography.roads:
		if not _arcade_edge(edge): continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var d := (b-a).normalized()
		var length := a.distance_to(b)
		if length<6.0: continue
		var right := Vector3(-d.z,0,d.x)
		for side in [-1.0,1.0]:
			var outward := right*float(side)
			var cursor := 2.0
			while cursor<length-3.0:
				var placed := false
				for width_value in [8.8,6.0,4.0,2.8]:
					var w := minf(float(width_value),length-2.0-cursor)
					if w<2.8: continue
					var p := a+d*(cursor+w*.5)
					var c := p+outward*(float(edge.width)*.5+1.47+4.5)
					var lot := {"center":c,"front":-outward,"edge":edge,"curb":p,"outward":outward,"d":d,"portal":true,"lot_width":w,"lot_depth":9.0}
					var poly := _lot_polygon(lot)
					if not street_geometry.clear(poly) or _overlaps_footprint(lot): continue
					if _market_reserved(poly): continue
					var free := true
					for other in _lots_near(c):
						if not Geometry2D.intersect_polygons(poly,_lot_polygon(other)).is_empty():
							free = false
							break
					if not free: continue
					_add_lot(lot)
					_monte_infill(lot,slots.size())
					cursor += w+.025
					placed = true
					break
				if not placed: cursor += .65

func _monte_infill(lot: Dictionary,index: int) -> void:
	var c: Vector3 = lot.center
	var front: Vector3 = lot.front
	var basis := Basis(Vector3.UP,atan2(front.x,front.z))
	var angle := atan2(front.x,front.z)
	var w := float(lot.lot_width)
	var h := float(2+index%2)*3.1
	var paint := _mat("monte_wall"+str(index%7),_monte_color(index))
	var lower := _mat("monte_shaded_infill"+str(index%7),_monte_color(index).darkened(.18))
	var trim := _mat("monte_capital",Color("#d1c8b7"))
	var shade := _mat("monte_portal_shade",Color("#817c71"))
	var door := _mat("monte_joinery"+str(index%3),[Color("#397e8d"),Color("#496b62"),Color("#80604b")][index%3])
	_local_cube(c,basis,Vector3(0,1.55,-1.43),Vector3(w-.015,3.1,6.1),lower,true)
	_local_cube(c,basis,Vector3(0,3.05,0),Vector3(w-.015,.24,9.0),trim,true)
	_local_cube(c,basis,Vector3(0,3.1+(h-3.1)*.5,0),Vector3(w-.015,h-3.1,9.0),paint,true)
	_local_cube(c,basis,Vector3(0,.065,2.98),Vector3(w-.015,.13,3.0),shade,true)
	var count := maxi(1,roundi(w/3.0))
	for i in range(count):
		var x := -w*.5+(float(i)+.5)*w/float(count)
		_monte_column(c+basis*Vector3(x,0,4.12),3.0,paint,angle)
		var opening := minf(w/float(count)*.62,1.45)
		_local_cube(c,basis,Vector3(x,1.38,1.65),Vector3(opening,2.55,.075),door)
		_register_npc_door(c+basis*Vector3(x,0,1.69),front,"home",opening)
		for floor in range(1,roundi(h/3.1)):
			var y := float(floor)*3.1+1.50
			_local_cube(c,basis,Vector3(x,y,4.53),Vector3(1.05,1.85,.08),door)
			_local_cube(c,basis,Vector3(x,y-.96,4.68),Vector3(1.43,.14,.40),trim)
	monte_walkways.append({"a":c+basis*Vector3(-w*.5+.15,0,2.85),"b":c+basis*Vector3(w*.5-.15,0,2.85),"door":c+basis*Vector3(0,0,2.10),"kind":"home"})

# The original GPS fixes the frontage. Link an existing residential
# threshold only; do not reserve a lot, create a facade or move a wall.
func _link_original_house() -> void:
	var pin := _photo_reference_pin()
	# The photo facade explicitly registers its own residential threshold.
	if not photo_home_plan.is_empty():
		var expected: Vector3 = photo_home_plan.door
		var photo_edge: Dictionary = photo_home_plan.front.road
		var best_entry: Dictionary = {}
		var closest := 1.5
		for entry in npc_doorways:
			if String(entry.kind)!="home" or not bool(entry.get("photo_home",false)): continue
			var distance := expected.distance_to(Vector3(entry.threshold))
			if distance<closest:
				closest = distance
				best_entry = entry
		if not best_entry.is_empty():
			var entrance: Vector3 = best_entry.threshold
			var normal: Vector3 = best_entry.normal
			var road_at := Geometry3D.get_closest_point_to_segment(entrance,photo_edge.a,photo_edge.b)
			garage_home_site = {"id":"original_home","name":"Mi casa","building_id":photo_home_plan.id,"center":entrance-normal*2.0,"door":entrance,"basis":Basis(Vector3.UP,atan2(normal.x,normal.z)),"road":road_at,"edge":photo_edge,"door_width":float(best_entry.width)}
			home_gps_status = "Mi casa: fachada fotográfica OSM "+String(photo_home_plan.id)
			print(home_gps_status)
			return
		push_warning("MyCity: no se encontró la puerta de la fachada seleccionada; usando búsqueda anterior.")
	var edge := _nearest_monte_street(pin,Vector3(sin(deg_to_rad(34.0)),0,-cos(deg_to_rad(34.0))))
	if edge.is_empty(): edge = _nearest_street(pin)
	# _nearest_monte_street returns a road dictionary; reject missing road.
	if edge.is_empty() or not edge.has("a"):
		edge = _nearest_street(pin)
	if edge.is_empty():
		garage_home_site = {}
		home_gps_status = "Mi casa: no hay calle junto al GPS."
		return
	var a: Vector3 = edge.a
	var b: Vector3 = edge.b
	var axis := (b-a).normalized()
	var road := Geometry3D.get_closest_point_to_segment(pin,a,b)
	var toward := Vector3(-axis.z,0,axis.x)
	if toward.dot(pin-road)<0.0: toward = -toward
	var chosen: Dictionary = {}
	var best := INF
	for entry in npc_doorways:
		if String(entry.kind)!="home": continue
		var door: Vector3 = entry.threshold
		var normal: Vector3 = entry.normal
		if normal.dot(-toward)<.65 or (door-road).dot(toward)<0.0: continue
		var along := absf((door-pin).dot(axis))
		var across := absf((door-pin).dot(toward))
		if along>6.0 or across>14.0: continue
		var score := along*3.0+across
		if score<best:
			best = score
			chosen = entry
	if chosen.is_empty():
		garage_home_site = {}
		home_gps_status = "Mi casa: no se encontró puerta residencial en la fachada GPS."
		push_warning(home_gps_status)
		return
	var door: Vector3 = chosen.threshold
	var front: Vector3 = chosen.normal
	var basis := Basis(Vector3.UP,atan2(front.x,front.z))
	var nearest := _nearest_street(door)
	if not nearest.is_empty(): edge = nearest
	road = Geometry3D.get_closest_point_to_segment(door,edge.a,edge.b)
	garage_home_site = {"id":"original_home","name":"Mi casa","center":door-front*2.0,"door":door,"basis":basis,"road":road,"edge":edge,"door_width":float(chosen.get("width",1.15))}
	home_gps_status = "Mi casa: acceso interior en la fachada GPS."
	print(home_gps_status)
	if monte_history_enabled: print("MyCity FOTO PUERTA MISION | ",door," | normal=",front)

func _place_temporary_business() -> void:
	var requested := home_spawn
	var chosen: Dictionary = {}
	var best := INF
	for strip in monte_walkways:
		var a: Vector3 = strip.a
		var b: Vector3 = strip.b
		if a.distance_to(b)<2.0: continue
		var p := (a+b)*.5
		var door: Vector3 = strip.door
		var toward := (p-door).normalized()
		if toward.length_squared()<.5: continue
		var score := p.distance_squared_to(requested)
		if score<best:
			best = score
			chosen = {"p":p,"front":toward,"door":door,"a":a,"b":b}
	if chosen.is_empty():
		# Maps without usable portal polygons still have a temporary
		# sidewalk spawn. Do not re-create the removed house.
		if home_edge.is_empty(): home_edge = _nearest_street(requested)
		if home_edge.is_empty(): return
		var ra: Vector3 = home_edge.a
		var rb: Vector3 = home_edge.b
		var d := (rb-ra).normalized()
		var q := Geometry3D.get_closest_point_to_segment(requested,ra,rb)
		var outward := Vector3(-d.z,0,d.x)
		if outward.dot(requested-q)<0.0: outward = -outward
		var sidewalk := q+outward*(float(home_edge.width)*.5+.70)
		chosen = {"p":sidewalk,"front":-outward}
	var front: Vector3 = chosen.front
	var p: Vector3 = chosen.p
	# Invisible interaction reference, not a dwelling or lot reservation.
	business_frontage = Node3D.new()
	business_frontage.name = "Puesto_temporal_Albertico"
	add_child(business_frontage)
	var basis := Basis(Vector3.UP,atan2(front.x,front.z))
	business_frontage.transform = Transform3D(basis,p-basis*Vector3(-2.55,0,2.85))
	home_spawn = p+Vector3.UP*.96+basis.x*.85
	home_edge = _nearest_street(p)
	if not home_edge.is_empty():
		var a: Vector3 = home_edge.a
		var b: Vector3 = home_edge.b
		var d := (b-a).normalized()
		var q := Geometry3D.get_closest_point_to_segment(p,a,b)
		var side := Vector3(-d.z,0,d.x)
		if side.dot(p-q)<0.0:
			side = -side
			d = -d
		van_spawn = q+side*geography.lane_distance(home_edge,2.18,true)+Vector3.UP*.06
		van_angle = atan2(d.x,d.z)

func _reachable_food_nodes(start: String,reverse: bool = false) -> Dictionary:
	var links: Dictionary = geography.graph
	if reverse:
		links = {}
		for id in geography.graph:
			for dest in geography.graph[id]:
				if not links.has(dest): links[dest] = []
				links[dest].append(id)
	var visited: Dictionary = {start:true}
	var pending: Array = [start]
	var cursor := 0
	while cursor<pending.size():
		var id: String = pending[cursor]
		cursor += 1
		for dest in links.get(id,[]):
			if not visited.has(dest):
				visited[dest] = true
				pending.append(dest)
	return visited

# Gameplay businesses are fictional tenants, not surveyed real addresses.
# Select existing unnamed building footprints and carve a genuine room out
# of their ground-floor polygon. Upper floors retain the complete OSM outline.
func _shop_room_candidate(fp: Dictionary,face: Dictionary) -> Dictionary:
	var a: Vector3 = face.a
	var b: Vector3 = face.b
	var n: Vector3 = face.normal
	var length := a.distance_to(b)
	if length<9.5: return {}
	var poly: PackedVector2Array = fp.poly
	# Preserve the historic covered walkway where the parcel supports it.
	# The room and its storefront must sit behind that walkway, not in front.
	var depths: Array[float] = []
	depths.assign([2.35,1.95,0.0] if _arcade_edge(face.road) else [0.0])
	for depth in depths:
		var ground := poly if depth==0.0 else _district_cut(poly,face,depth)
		if ground.is_empty(): continue
		for fraction in [.5,.35,.65,.25,.75]:
			var facade_mid := a.lerp(b,float(fraction))
			if facade_mid.distance_to(a)<4.65 or facade_mid.distance_to(b)<4.65: continue
			var mid := facade_mid-n*depth
			var center := mid-n*4.5
			# Leave actual surrounding masonry on every side, including the rear.
			var room := street_geometry.rect(mid-n*.08,mid-n*9.18,9.08)
			var area := 0.0
			for piece in Geometry2D.intersect_polygons(room,ground): area += Parks.area(piece)
			if area<Parks.area(room)-.035: continue
			var cut := street_geometry.rect(mid+n*.35,mid-n*9.0,8.8)
			var parts := Geometry2D.clip_polygons(ground,cut)
			if parts.size()!=1 or parts[0].size()<3 or Geometry2D.triangulate_polygon(parts[0]).is_empty(): continue
			var approach := street_geometry.rect(mid+n*.04,facade_mid+n*.85,2.8)
			var blocked := false
			for other in geography.footprints_near(facade_mid,15.0):
				if String(other.id)==String(fp.id): continue
				if not Geometry2D.intersect_polygons(cut,other.poly).is_empty() or not Geometry2D.intersect_polygons(approach,other.poly).is_empty():
					blocked = true
					break
			if blocked: continue
			return {"center":center,"face":face,"lower":parts[0],"room":room,"mid":mid,"facade_mid":facade_mid,"portal_depth":depth,"basis":Basis(Vector3.UP,atan2(n.x,n.z))}
	return {}

func _plan_integrated_shops() -> void:
	integrated_shops.clear()
	commerce_sites.clear()
	parts_sites.clear()
	food_factory = {}
	var specs := [
		{"id":"food_factory","name":"MIPYME DE ALIMENTOS","kind":"factory","distance":280.0,"color":Color("#638795")},
		{"id":"parts_taller","name":"TALLER DE ERNESTO","kind":"parts","distance":115.0,"color":Color("#718984")},
		{"id":"parts_yoyi","name":"REPUESTOS YOYI","kind":"parts","distance":205.0,"color":Color("#a59167")},
		{"id":"cafe_mimi","name":"CAFETERÍA MIMI","kind":"cafe","contact":"Maritza","owner":"Rafael","distance":65.0,"color":Color("#ae8a70")},
		{"id":"mayorista_sol","name":"MIPYME EL SOL","kind":"wholesale","contact":"Ernesto","owner":"Ernesto","distance":125.0,"color":Color("#698f85")},
		{"id":"cafe_esquina","name":"CAFETERÍA LA ESQUINA","kind":"cafe","contact":"Yanelis","owner":"Omar","distance":175.0,"color":Color("#7c819c")},
		{"id":"mayorista_union","name":"MIPYME LA UNIÓN","kind":"wholesale","contact":"Lidia","owner":"Lidia","distance":225.0,"color":Color("#9b8063")}
	]
	var home_pin := geography.project(23.1223007,-82.3668138)
	var reachable: Dictionary = {}
	var return_reachable: Dictionary = {}
	if not home_edge.is_empty():
		reachable = _reachable_food_nodes(String(home_edge.a_id))
		return_reachable = _reachable_food_nodes(String(home_edge.a_id),true)
	var photo := photo_home_plan
	var neighbors := _photo_neighbor_targets(photo,String(photo.get("id","")))
	var candidates: Array = []
	for fp in geography.footprints_near(home_spawn,900.0):
		var id := String(fp.id)
		var tags: Dictionary = fp.tags
		var poly: PackedVector2Array = fp.poly
		var c: Vector3 = fp.center
		if c.distance_to(home_pin)<38.0 or c.distance_to(home_spawn)<25.0 or c.distance_to(home_spawn)>850.0: continue
		if _market_reserved(poly) or real_facades.selected.has(id) or real_facades.reserved(poly) or map_edits.has(id) or geographic_by_building.has(id) or neighbors.has(id) or id==String(photo.get("id","")): continue
		if tags.has("name") or tags.has("amenity") or tags.has("shop") or tags.has("office") or tags.has("historic"): continue
		if not String(tags.get("building","yes")) in ["yes","house","residential","apartments","terrace","commercial","retail","industrial","warehouse"]: continue
		var measurement := _building_height(fp)
		var height := float(measurement.metres)
		if height<3.0 or height>19.0: continue
		if Parks.area(poly)<95.0: continue
		var faces := _street_facing_walls(poly)
		for face in faces:
			var edge: Dictionary = face.road
			if not bool(edge.driveable) or float(edge.width)<4.2: continue
			if not reachable.is_empty() and (not reachable.has(String(edge.a_id)) or not reachable.has(String(edge.b_id)) or not return_reachable.has(String(edge.a_id)) or not return_reachable.has(String(edge.b_id))): continue
			var room := _shop_room_candidate(fp,face)
			if room.is_empty(): continue
			room["building_id"] = id
			room["height"] = height
			room["distance"] = home_spawn.distance_to(Vector3(room.center))
			candidates.append(room)
			break
	for spec in specs:
		var best := INF
		var chosen: Dictionary = {}
		for item in candidates:
			if integrated_shops.has(String(item.building_id)): continue
			var distance := float(item.distance)
			var score := absf(distance-float(spec.distance))
			var edge: Dictionary = item.face.road
			if _is_monte_edge(edge): score -= 24.0
			if String(spec.kind)=="factory" and float(edge.width)<5.6: score += 80.0
			var center: Vector3 = item.center
			for other in integrated_shops.values():
				if center.distance_to(Vector3(other.center))<25.0: score += 100.0
			if score<best:
				best = score
				chosen = item
		if chosen.is_empty():
			push_warning("MyCity comercio sin huella compatible: "+String(spec.name))
			continue
		var site: Dictionary = spec.duplicate()
		site.merge(chosen,true)
		var c: Vector3 = site.center
		var basis: Basis = site.basis
		var edge: Dictionary = site.face.road
		var road := Geometry3D.get_closest_point_to_segment(Vector3(site.facade_mid),edge.a,edge.b)
		site.merge({"road":road,"edge":edge,"door":c+basis*Vector3(0,0,4.45),"entrance":c+basis*Vector3(0,.11,4.12)},true)
		integrated_shops[String(site.building_id)] = site
		if String(spec.kind)=="factory":
			site.merge({"counter":c+basis*Vector3(-1.6,.96,2.95),"pickup":c+basis*Vector3(1.55,.96,2.95)},true)
			food_factory = site
		elif String(spec.kind)=="parts":
			parts_sites.append(site)
		else:
			site.merge({"counter":c+basis*Vector3(0,.11,.55),"clerk":c+basis*Vector3(0,.11,-1.25)},true)
			commerce_sites.append(site)
		print("MyCity local integrado: ",site.name," | OSM ",site.building_id," | ",geography.coordinate_text(site.mid))
	service_count = integrated_shops.size()
	print("MyCity comercio integrado: ",service_count,"/",specs.size()," locales asignados a huellas OSM.")

func _render_integrated_shop(fp: Dictionary,site: Dictionary,h: float,height_source: String,tile: Vector2i) -> bool:
	var poly: PackedVector2Array = fp.poly
	var lower: PackedVector2Array = site.lower
	var front: Dictionary = site.face
	var c: Vector3 = site.center
	var basis: Basis = site.basis
	var n: Vector3 = front.normal
	var angle := atan2(n.x,n.z)
	var kind := String(site.kind)
	var id := String(fp.id)
	var idx := posmod(id.hash(),7)
	var seed_value := posmod(("district-architecture:"+id).hash(),997)
	var condition := _district_condition(id)
	var paint_color := _district_condition_paint(_district_palette(seed_value),condition)
	var wall := _mat("mapped_wall_district_"+str(posmod(seed_value,20))+"_"+str(condition),paint_color)
	wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim := _mat("facade_trim",Color("#bcb3a0"))
	var paint := _mat("integrated_shop_joinery_"+String(site.id),site.color)
	var desk := _mat("integrated_shop_counter",Color("#776b57"))
	var floor_mat := _mat("integrated_shop_floor",Color("#aaa498"))
	var glass := _mat("integrated_shop_glass",Color("#344b51"))
	var iron := _mat("integrated_shop_iron",Color("#464b45"))
	var portal_depth := float(site.portal_depth)
	var portal := portal_depth>0.0
	var monte := _arcade_edge(front.road)
	# Match the same ordinary district height policy rather than generating
	# a separate low shop block and placing an unrelated tower on top.
	if height_source=="estimated":
		h = _district_estimated_calzada_height(id) if _district_calzada(front.road) else _district_estimated_side_height(id)
		if _district_calzada(front.road):
			var frontage_length := Vector3(front.a).distance_to(Vector3(front.b))
			if frontage_length>=24.0: h = maxf(h,10.55)
			elif frontage_length>=12.0: h = maxf(h,7.35)
	var ceiling := minf(h-.18,3.65 if portal else 3.10)
	if not _extrude(lower,0.0,ceiling,wall,tile): return false
	if not _extrude(poly,ceiling,h,wall,tile): return false
	# Real room in the ground-floor polygon; the original roof and upper
	# footprint remain continuous. Rebuild only the missing frontage strip
	# with masonry matching the rest of the building.
	_local_cube(c,basis,Vector3(0,.05,0),Vector3(8.65,.10,8.9),floor_mat,true)
	var opening := 3.10 if kind=="parts" or kind=="factory" else 1.65
	var door_height := minf(2.50,ceiling-.38)
	var side_width := (8.8-opening)*.5
	var side_center := (8.8+opening)*.25
	var window_width := minf(1.62,side_width-.50)
	var window_bottom := .88
	var window_top := minf(2.18,door_height-.10)
	for side in [-1.0,1.0]:
		var x := float(side)*side_center
		# Two masonry jambs and a sill/lintel surround a normal display
		# window. No freestanding shop facade, no 9 m open hangar.
		var pier := (side_width-window_width)*.5
		for edge_side in [-1.0,1.0]:
			_local_cube(c,basis,Vector3(x+float(edge_side)*(window_width+pier)*.5,ceiling*.5,4.37),Vector3(pier+.008,ceiling,.26),wall,true)
		_local_cube(c,basis,Vector3(x,window_bottom*.5,4.37),Vector3(window_width,window_bottom,.26),wall,true)
		_local_cube(c,basis,Vector3(x,(ceiling+window_top)*.5,4.37),Vector3(window_width,ceiling-window_top,.26),wall,true)
		_local_cube(c,basis,Vector3(x,(window_top+window_bottom)*.5,4.37),Vector3(window_width,window_top-window_bottom,.075),glass,true)
		for dx in [-window_width*.5,0.0,window_width*.5]:
			_local_cube(c,basis,Vector3(x+float(dx),(window_top+window_bottom)*.5,4.43),Vector3(.055,window_top-window_bottom,.10),paint)
		_local_cube(c,basis,Vector3(x,window_bottom,4.43),Vector3(window_width+.10,.09,.12),trim)
		_local_cube(c,basis,Vector3(x,window_top,4.43),Vector3(window_width+.10,.09,.12),trim)
	# Structural lintel above the open, walkable door.
	_local_cube(c,basis,Vector3(0,(ceiling+door_height)*.5,4.37),Vector3(opening,ceiling-door_height,.26),wall,true)
	for side in [-1.0,1.0]:
		_local_cube(c,basis,Vector3(float(side)*(opening*.5-.045),door_height*.5,4.43),Vector3(.09,door_height,.12),paint)
	_local_cube(c,basis,Vector3(0,door_height-.045,4.43),Vector3(opening,.09,.12),paint)
	if kind=="parts" or kind=="factory":
		# Rolled-up metal shutter remains above the clear opening.
		_local_cube(c,basis,Vector3(0,door_height+.09,4.37),Vector3(opening,.16,.14),iron)
	var sign_width := minf(3.8,opening+.50)
	var sign_y := minf(ceiling-.16,door_height+.22)
	_local_cube(c,basis,Vector3(0,sign_y,4.49),Vector3(sign_width,.27,.045),paint)
	var sign := _label(String(site.name),c+basis*Vector3(0,sign_y,4.525),minf(.007,sign_width/maxf(1.0,float(String(site.name).length())*22.0)),angle,Color("#fff2d8"))
	sign.outline_size = 0
	if kind=="factory":
		_local_cube(c,basis,Vector3(-1.6,.56,1.58),Vector3(2.5,1.02,.78),desk,true)
		_local_cube(c,basis,Vector3(1.55,.43,1.60),Vector3(2.0,.78,.80),paint,true)
	elif kind=="parts":
		_local_cube(c,basis,Vector3(0,.51,.2),Vector3(3.2,1.02,.75),desk,true)
		for x in [-2.8,2.8]:
			for y in [.45,1.0,1.55]:
				_local_cube(c,basis,Vector3(float(x),float(y),-3.95),Vector3(2.0,.065,.40),iron)
	else:
		_local_cube(c,basis,Vector3(0,.52,-.15),Vector3(3.25,1.04,.68),desk,true)
		if kind=="cafe":
			for x in [-2.8,2.8]:
				_local_cube(c,basis,Vector3(float(x),.72,2.0),Vector3(.88,.10,.88),desk,true)
				_local_cube(c,basis,Vector3(float(x),.34,2.0),Vector3(.14,.68,.14),trim,true)
	# Use the ordinary facade renderer for all residential bays and upper
	# floors, skipping ground-floor decoration only in the commercial room.
	var skip := {"mid":site.facade_mid,"half":4.55}
	_detail_front(front,h,idx,portal,false,monte,portal_depth,lower,true,skip)
	if portal: _monte_portal(front,poly,portal_depth,ceiling,idx,paint_color)
	for face in _street_facing_walls(poly):
		if _same_wall(face,front): continue
		_detail_front(face,h,idx,false,false,false,0.0,lower,true)
	_register_npc_door(Vector3(site.mid)+n*.08,n,"shop",opening-.18)
	editable_buildings[id] = {"poly":poly,"center":fp.center,"height":h,"height_source":height_source,"name":String(site.name),"protected":true,"front":front,"gameplay_tenant":true}
	mapped_buildings += 1
	kept_footprints.append(fp)
	height_sources[height_source] = int(height_sources.get(height_source,0))+1
	return true

func _reserve_food_factory(proposals: Array) -> void:
	var home := home_spawn
	var candidates := proposals.duplicate()
	candidates.sort_custom(func(a,b): return absf(home.distance_to(a.center)-280.0)<absf(home.distance_to(b.center)-280.0))
	var reach: Dictionary = {}
	var return_reach: Dictionary = {}
	if not home_edge.is_empty():
		var id := String(home_edge.a_id)
		reach = _reachable_food_nodes(id)
		return_reach = _reachable_food_nodes(id,true)
	var market := geography.project(23.1234716,-82.3659728)
	for pass_index in range(2):
		for lot in candidates:
			var c: Vector3 = lot.center
			var front: Vector3 = lot.front
			var edge: Dictionary = lot.edge
			var dist := c.distance_to(home)
			if dist<90.0 or dist>1000.0 or c.distance_to(market)<75.0: continue
			if float(edge.width)<5.6: continue
			if pass_index==0 and (dist<170.0 or dist>520.0 or not bool(edge.portal)): continue
			if not reach.is_empty():
				var a_id := String(edge.a_id)
				var b_id := String(edge.b_id)
				if not reach.has(a_id) or not reach.has(b_id) or not return_reach.has(a_id) or not return_reach.has(b_id): continue
			if not _lot_clear(c,front,edge) or _overlaps_footprint(lot): continue
			var basis := Basis(Vector3.UP,atan2(front.x,front.z))
			_add_lot(lot)
			food_factory = {"center":c,"basis":basis,"counter":c+basis*Vector3(-1.6,.96,2.95),"pickup":c+basis*Vector3(1.55,.96,2.95),"road":lot.curb,"edge":lot.edge,"name":"MIPYME de alimentos"}
			var wall := _mat("factory_wall",Color("#c8c3ae"))
			var trim := _mat("factory_trim",Color("#638795"))
			var floor_mat := _mat("public_floor",Color("#b9b5a5"))
			var dark := _mat("factory_dark",Color("#454d50"))
			_local_cube(c,basis,Vector3(0,.05,0),Vector3(8.8,.10,9.0),floor_mat,true)
			_local_cube(c,basis,Vector3(0,1.9,-4.30),Vector3(8.7,3.8,.22),wall,true)
			for side in [-1.0,1.0]:
				_local_cube(c,basis,Vector3(float(side)*4.28,1.9,0),Vector3(.22,3.8,8.75),wall,true)
				_local_cube(c,basis,Vector3(float(side)*3.75,1.65,4.25),Vector3(1.0,3.3,.20),trim,true)
			_local_cube(c,basis,Vector3(0,3.70,0),Vector3(8.9,.30,9.0),wall,true)
			_local_cube(c,basis,Vector3(0,3.25,4.28),Vector3(6.3,.55,.18),trim)
			_local_cube(c,basis,Vector3(-1.6,.56,1.58),Vector3(2.5,1.02,.78),dark,true)
			_local_cube(c,basis,Vector3(1.55,.43,1.60),Vector3(2.0,.78,.80),trim,true)
			_label("MIPYME DE ALIMENTOS",c+basis*Vector3(0,3.26,4.40),.010,atan2(front.x,front.z),Color("#fff4d7"))
			return
	push_warning("Misión: no se encontró parcela libre para la fábrica de alimentos.")

# Fictional businesses occupy only free parcels, never mapped buildings.
# Reserve a fictional purchasable residence and parts vendors. The old
# removed personal house remains untouched; the new interior is separate.
func _reserve_garage_sites(proposals: Array) -> void:
	var specs := [
		{"id":"garage_home","name":"CASA EN VENTA","distance":45.0,"paint":Color("#c4b39c")},
		{"id":"parts_taller","name":"TALLER DE ERNESTO","distance":115.0,"paint":Color("#9eaaa8")},
		{"id":"parts_yoyi","name":"REPUESTOS YOYI","distance":205.0,"paint":Color("#c1b48b")}
	]
	var market := geography.project(23.1234716,-82.3659728)
	for lot in proposals:
		lot["_home_distance"] = home_spawn.distance_to(lot.center)
	for spec in specs:
		var candidates := proposals.duplicate()
		candidates.sort_custom(func(a,b): return absf(float(a._home_distance)-float(spec.distance))<absf(float(b._home_distance)-float(spec.distance)))
		for lot in candidates:
			var c: Vector3 = lot.center
			var front: Vector3 = lot.front
			if c.distance_to(home_spawn)<22.0 or c.distance_to(home_spawn)>650.0 or c.distance_to(market)<75.0: continue
			if float(lot.edge.width)<4.2 or not _lot_clear(c,front,lot.edge) or _overlaps_footprint(lot): continue
			var basis := Basis(Vector3.UP,atan2(front.x,front.z))
			_add_lot(lot)
			var site: Dictionary = {"id":spec.id,"name":spec.name,"center":c,"basis":basis,"door":c+basis*Vector3(0,.0,4.45),"road":lot.curb,"edge":lot.edge}
			var wall := _mat("garage_site_"+String(spec.id),spec.paint)
			var trim := _mat("garage_site_trim",Color("#d4c8b4"))
			var door := _mat("garage_site_door",Color("#48686a"))
			var is_home := String(spec.id)=="garage_home"
			if is_home:
				garage_home_site = site
				_local_cube(c,basis,Vector3(0,1.6,0),Vector3(8.8,3.2,8.8),wall,true)
				_local_cube(c,basis,Vector3(0,1.13,4.45),Vector3(1.15,2.25,.12),door)
				_local_cube(c,basis,Vector3(2.35,1.12,4.45),Vector3(2.9,2.22,.14),door)
				for i in range(9):
					_local_cube(c,basis,Vector3(2.35,.15+float(i)*.23,4.53),Vector3(2.85,.025,.035),trim)
				_local_cube(c,basis,Vector3(-2.5,1.65,4.45),Vector3(1.5,1.4,.11),door)
			else:
				parts_sites.append(site)
				_local_cube(c,basis,Vector3(0,.05,0),Vector3(8.8,.10,9),trim,true)
				_local_cube(c,basis,Vector3(0,1.6,-4.3),Vector3(8.7,3.2,.22),wall,true)
				for side in [-1.0,1.0]:
					_local_cube(c,basis,Vector3(float(side)*4.3,1.6,0),Vector3(.20,3.2,8.8),wall,true)
					_local_cube(c,basis,Vector3(float(side)*3.4,1.6,4.2),Vector3(1.7,3.2,.24),wall,true)
				_local_cube(c,basis,Vector3(0,.51,.2),Vector3(3.2,1.02,.75),trim,true)
			_local_cube(c,basis,Vector3(0,3.24,0),Vector3(8.9,.20,9.0),wall,true)
			if not is_home: _label(String(spec.name),c+basis*Vector3(0,2.75,4.5),.008,atan2(front.x,front.z),Color("#f8efd9"))
			break

func _reserve_commerce(proposals: Array) -> void:
	var specs := [
		{"id":"cafe_mimi","name":"CAFETERÍA MIMI","kind":"cafe","contact":"Maritza","owner":"Rafael","distance":65.0,"color":Color("#d2b69a")},
		{"id":"mayorista_sol","name":"MIPYME EL SOL","kind":"wholesale","contact":"Ernesto","owner":"Ernesto","distance":125.0,"color":Color("#9eb8b0")},
		{"id":"cafe_esquina","name":"CAFETERÍA LA ESQUINA","kind":"cafe","contact":"Yanelis","owner":"Omar","distance":175.0,"color":Color("#b6b9d2")},
		{"id":"mayorista_union","name":"MIPYME LA UNIÓN","kind":"wholesale","contact":"Lidia","owner":"Lidia","distance":225.0,"color":Color("#c9b49a")}
	]
	var market := geography.project(23.1234716,-82.3659728)
	for lot in proposals:
		lot["_home_distance"] = home_spawn.distance_to(lot.center)
	for spec in specs:
		var candidates := proposals.duplicate()
		candidates.sort_custom(func(a,b): return absf(float(a._home_distance)-float(spec.distance))+(0.0 if _is_monte_edge(a.edge) else 180.0)<absf(float(b._home_distance)-float(spec.distance))+(0.0 if _is_monte_edge(b.edge) else 180.0))
		for lot in candidates:
			var c: Vector3 = lot.center
			var front: Vector3 = lot.front
			if c.distance_to(home_spawn)<26.0 or c.distance_to(home_spawn)>450.0 or c.distance_to(market)<75.0: continue
			if float(lot.edge.width)<4.2: continue
			if not _lot_clear(c,front,lot.edge) or _overlaps_footprint(lot): continue
			var too_close := false
			for other in commerce_sites:
				if c.distance_to(other.center)<30.0: too_close = true
			if too_close: continue
			var basis := Basis(Vector3.UP,atan2(front.x,front.z))
			_add_lot(lot)
			var site: Dictionary = spec.duplicate()
			site.merge({"center":c,"basis":basis,"entrance":c+basis*Vector3(0,.11,4.12),"counter":c+basis*Vector3(0,.11,.55),"clerk":c+basis*Vector3(0,.11,-1.25),"road":lot.curb})
			commerce_sites.append(site)
			var wall := _mat("commerce_"+String(spec.id),spec.color)
			var trim := _mat("commerce_trim",Color("#e6ddc8"))
			var floor_mat := _mat("commerce_floor",Color("#b8b4a8"))
			var desk := _mat("commerce_counter",Color("#695d50"))
			_local_cube(c,basis,Vector3(0,.05,0),Vector3(8.8,.10,9),floor_mat,true)
			_local_cube(c,basis,Vector3(0,1.75,-4.30),Vector3(8.7,3.5,.24),wall,true)
			for side in [-1.0,1.0]:
				_local_cube(c,basis,Vector3(float(side)*4.28,1.75,0),Vector3(.22,3.5,8.75),wall,true)
				_local_cube(c,basis,Vector3(float(side)*3.30,1.65,4.26),Vector3(1.9,3.3,.23),wall,true)
			_local_cube(c,basis,Vector3(0,3.48,0),Vector3(8.9,.22,9),trim,true)
			_local_cube(c,basis,Vector3(0,3.10,4.30),Vector3(4.7,.55,.20),trim)
			_local_cube(c,basis,Vector3(0,.52,-.15),Vector3(3.25,1.04,.68),desk,true)
			_label(String(spec.name),c+basis*Vector3(0,3.12,4.43),.007,atan2(front.x,front.z),Color("#33404b"))
			break

func _face(a: Vector3,b: Vector3,c: Vector3,normal: Vector3,mat: StandardMaterial3D,tile: Vector2i) -> void:
	mat = _textured(mat,Vector3(float(tile.x)*96.0+48.0,0,float(tile.y)*96.0+48.0))
	var key := str(tile)+":"+str(mat.get_instance_id())
	if not map_surfaces.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(mat)
		map_surfaces[key] = surface
	var st: SurfaceTool = map_surfaces[key]
	for vertex in [a,b,c]:
		st.set_normal(normal)
		st.add_vertex(vertex)
	if not map_collision.has(tile):
		map_collision[tile] = []
	map_collision[tile].append_array([a,b,c])

# Save the actual wall/roof triangle positions and normals as plain data.
# The material and physics resources are rebuilt for the current scene.
func _extrusion_geometry(poly: PackedVector2Array,bottom: float,top: float) -> Dictionary:
	var key := DerivedCache.key_for([poly,bottom,top]) if not derived_key.is_empty() else ""
	if not key.is_empty() and building_cache.extrusion.has(key):
		var cached: Variant = building_cache.extrusion[key]
		if cached is Dictionary and cached.get("vertices") is PackedVector3Array and cached.get("normals") is PackedVector3Array and cached.vertices.size()==cached.normals.size()*3:
			building_hits += 1
			return cached
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var triangles := Geometry2D.triangulate_polygon(poly)
	if not triangles.is_empty():
		for i in range(0,triangles.size(),3):
			var a := poly[triangles[i]]
			var b := poly[triangles[i+1]]
			var c := poly[triangles[i+2]]
			vertices.append_array(PackedVector3Array([Vector3(a.x,top,a.y),Vector3(b.x,top,b.y),Vector3(c.x,top,c.y)]))
			normals.append(Vector3.UP)
			if bottom>0.1:
				vertices.append_array(PackedVector3Array([Vector3(c.x,bottom,c.y),Vector3(b.x,bottom,b.y),Vector3(a.x,bottom,a.y)]))
				normals.append(Vector3.DOWN)
		var clockwise := Geometry2D.is_polygon_clockwise(poly)
		for i in range(poly.size()):
			var a := poly[i]
			var b := poly[(i+1)%poly.size()]
			var av := Vector3(a.x,bottom,a.y)
			var bv := Vector3(b.x,bottom,b.y)
			var at := Vector3(a.x,top,a.y)
			var bt := Vector3(b.x,top,b.y)
			var normal := Vector3(b.y-a.y,0,a.x-b.x).normalized()
			if clockwise: normal = -normal
			vertices.append_array(PackedVector3Array([av,at,bt,av,bt,bv]))
			normals.append(normal)
			normals.append(normal)
	var result := {"vertices":vertices,"normals":normals}
	if not key.is_empty():
		building_cache.extrusion[key] = result
		building_misses += 1
		derived_dirty = true
	return result

func _extrude(poly: PackedVector2Array,bottom: float,top: float,mat: StandardMaterial3D,tile: Vector2i) -> bool:
	var geometry := _extrusion_geometry(poly,bottom,top)
	var vertices: PackedVector3Array = geometry.vertices
	var normals: PackedVector3Array = geometry.normals
	if vertices.is_empty(): return false
	mat = _textured(mat,Vector3(float(tile.x)*96.0+48.0,0,float(tile.y)*96.0+48.0))
	var paint := _palette_paint(mat)
	mat = paint.material
	var key := str(tile)+":"+str(mat.get_instance_id())
	if not map_surfaces.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(mat)
		map_surfaces[key] = surface
	var st: SurfaceTool = map_surfaces[key]
	st.set_color(paint.color)
	# Resolve the shared material and spatial batch once per extrusion,
	# instead of for every triangle. Keep the same vertices and winding.
	for i in range(normals.size()):
		var normal: Vector3 = normals[i]
		for j in range(3):
			st.set_normal(normal)
			st.add_vertex(vertices[i*3+j])
	if not map_collision.has(tile): map_collision[tile] = []
	map_collision[tile].append_array(Array(vertices))
	return true

func _flush_footprints() -> void:
	for key in map_surfaces:
		var surface: SurfaceTool = map_surfaces[key]
		var instance := MeshInstance3D.new()
		instance.mesh = surface.commit()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		# Only vertical/structural mesh batches cast shadows; roads do not.
		if instance.mesh!=null and instance.get_aabb().size.y>.40:
			instance.add_to_group("city_shadow_batches")
	for tile in map_collision:
		var vertices: Array = map_collision[tile]
		var body := _chunk_body(tile,1)
		var local_faces := PackedVector3Array()
		for vertex in vertices:
			local_faces.append(Vector3(vertex)-body.position)
		var collider := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(local_faces)
		collider.shape = shape
		body.add_child(collider)
	for tile in street_collision:
		var vertices: Array = street_collision[tile]
		var body := _chunk_body(tile,2)
		var local_faces := PackedVector3Array()
		for vertex in vertices:
			local_faces.append(Vector3(vertex)-body.position)
		var col := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(local_faces)
		col.shape = shape
		body.add_child(col)
	street_collision.clear()
	map_surfaces.clear()
	map_collision.clear()

func _nearest_street(p: Vector3) -> Dictionary:
	var result: Dictionary = {}
	var best: float = INF
	for road in geography.roads_near(p,25.0):
		if not bool(road.driveable):
			continue
		var a: Vector3 = road.a
		var b: Vector3 = road.b
		var q := Geometry3D.get_closest_point_to_segment(p,a,b)
		var d := q.distance_squared_to(p)
		if d<best:
			best = d
			result = road
	return result

# Match every actual outward-facing wall to a parallel nearby street.
# Sample long OSM walls instead of relying on their single midpoint.
func _arcade_edge(edge: Dictionary) -> bool:
	return bool(edge.get("arcade_corridor",false)) or _is_monte_edge(edge)

func _avenue_edge(edge: Dictionary) -> bool:
	return _arcade_edge(edge) or (bool(edge.driveable) and (float(edge.width)>=10.0 or String(edge.kind) in ["primary","secondary","trunk"]))

func _near_avenue(center: Vector3,extent: Vector3) -> bool:
	var radius := Vector2(extent.x,extent.z).length()*.5
	for road in geography.roads_near(center,radius+18.0):
		if not _avenue_edge(road): continue
		var q: Vector3 = Geometry3D.get_closest_point_to_segment(center,road.a,road.b)
		if center.distance_to(q)<=radius+float(road.width)*.5+8.0: return true
	return false

func _street_facing_walls(poly: PackedVector2Array) -> Array:
	var faces: Array = []
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		var length := a.distance_to(b)
		if length<2.8: continue
		var t := (b-a).normalized()
		var mid := (a+b)*.5
		var n := Vector3(-t.z,0,t.x)
		var test := mid+n*.10
		if Geometry2D.is_point_in_polygon(Vector2(test.x,test.z),poly): n = -n
		var chosen: Dictionary = {}
		var best := INF
		var samples := maxi(1,ceili(length/7.0))
		for j in range(samples):
			var p := a.lerp(b,(float(j)+.5)/float(samples))
			for road in geography.roads_near(p,24.0):
				if not bool(road.driveable): continue
				var ra: Vector3 = road.a
				var rb: Vector3 = road.b
				var axis := (rb-ra).normalized()
				if absf(axis.dot(t))<.78: continue
				var q := Geometry3D.get_closest_point_to_segment(p,ra,rb)
				var distance := p.distance_to(q)
				if distance<.1 or n.dot((q-p)/distance)<.85: continue
				var gap := distance-float(road.width)*.5
				var max_gap := 12.5 if _district_calzada(road) else 7.5
				if gap<-.20 or gap>max_gap: continue
				# A segment endpoint is not a parallel frontage on the
				# adjoining street. Require a point directly across it.
				if absf((q-p).dot(t))>1.8: continue
				var score := gap+(0.0 if _district_calzada(road) else 1.25)
				if score<best:
					best = score
					chosen = road
		if not chosen.is_empty():
			faces.append({"a":a,"b":b,"mid":mid,"normal":n,"road":chosen,"score":best})
	return faces

func _same_wall(a: Dictionary,b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty(): return false
	var first: Vector3 = a.mid
	var second: Vector3 = b.mid
	return first.distance_to(second)<.12

func _wall_has_opening(poly: PackedVector2Array,p: Vector3,n: Vector3) -> bool:
	var inside := p-n*.18
	var outside := p+n*.18
	return Geometry2D.is_point_in_polygon(Vector2(inside.x,inside.z),poly) and not Geometry2D.is_point_in_polygon(Vector2(outside.x,outside.z),poly)

func _arcade_cut(poly: PackedVector2Array,front: Dictionary,depth: float) -> PackedVector2Array:
	var clipped := _clip_inward(poly,front,depth)
	if clipped.size()<3 or Geometry2D.triangulate_polygon(clipped).is_empty(): return PackedVector2Array()
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var n: Vector3 = front.normal
	var valid := 0
	var samples := maxi(3,ceili(a.distance_to(b)/3.0))
	for i in range(samples):
		var p := a.lerp(b,(float(i)+.5)/float(samples))-n*(depth-.07)
		if _wall_has_opening(clipped,p,n): valid += 1
	if float(valid)/float(samples)<.55: return PackedVector2Array()
	return clipped

# Visually break long continuous walls into house-width bays without
# changing the mapped footprint, collision or roof silhouette.
func _avenue_bays(front: Dictionary,h: float,ceiling: float,depth: float,lower: PackedVector2Array,idx: int,paint: Color,portal: bool,local_dressing: bool = false) -> void:
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var n: Vector3 = front.normal
	var t := (b-a).normalized()
	var length := a.distance_to(b)
	if length<11.0: return
	var count := maxi(2,roundi(length/7.5))
	var step := length/float(count)
	var angle := atan2(n.x,n.z)
	var trim := _mat("facade_trim",Color("#bcb3a0"))
	for i in range(count):
		var p := a+t*(float(i)+.5)*step
		var shade := paint.lerp(_monte_color(idx+i),.42)
		var mat := _mat(("phase2_avenue_bay_" if local_dressing else "avenue_bay_")+shade.to_html(false),shade)
		var bottom := ceiling if portal else minf(3.0,h)
		if h-bottom>.18:
			_cube(p+n*.016+Vector3.UP*((h+bottom)*.5),Vector3(step-.10,h-bottom-.06,.025),mat,angle)
		var q := p+n*(-depth+.07 if portal else .045)
		var ground_height := minf(ceiling if portal else h,2.96)
		if ground_height>2.4 and _wall_has_opening(lower,q,n):
			# A full wall tint is safe only when both ends of the bay are
			# supported by the same lower face, not an open arcade corner.
			if _wall_has_opening(lower,q-t*(step*.5-.12),n) and _wall_has_opening(lower,q+t*(step*.5-.12),n):
				_cube(q-n*.025+Vector3.UP*(ground_height*.5),Vector3(step-.10,ground_height-.06,.025),mat,angle)
			for side in [-1.0,1.0]:
				var at := q+t*float(side)*(step*.5-.12)
				if _wall_has_opening(lower,at,n):
					_cube(at+n*.055+Vector3.UP*(ground_height*.5),Vector3(.15,ground_height,.10),trim,angle)

func _front_edge(poly: PackedVector2Array,monte_only: bool = false) -> Dictionary:
	var best: float = INF
	var result: Dictionary = {}
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var j := (i+1)%poly.size()
		var b := Vector3(poly[j].x,0,poly[j].y)
		if a.distance_to(b)<2.8:
			continue
		var m := (a+b)*.5
		var road := _nearest_monte_street(m,(b-a).normalized()) if monte_only else _nearest_street(m)
		if road.is_empty():
			continue
		var ra: Vector3 = road.a
		var rb: Vector3 = road.b
		var nearest := Geometry3D.get_closest_point_to_segment(m,ra,rb)
		var dist := nearest.distance_to(m)
		if dist>23.0 or absf((b-a).normalized().dot((rb-ra).normalized()))<.65:
			continue
		var tangent := (b-a).normalized()
		var normal := Vector3(-tangent.z,0,tangent.x)
		if normal.dot(nearest-m)<0.0:
			normal = -normal
		if dist<best:
			best = dist
			result = {"a":a,"b":b,"mid":m,"normal":normal,"road":road}
	return result

func _clip_inward(poly: PackedVector2Array,front: Dictionary,depth: float) -> PackedVector2Array:
	var output := PackedVector2Array()
	var m: Vector3 = front.mid
	var n: Vector3 = front.normal
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		var da := Vector3(a.x-m.x,0,a.y-m.z).dot(n)+depth
		var db := Vector3(b.x-m.x,0,b.y-m.z).dot(n)+depth
		if da<=0.0:
			output.append(a)
		if (da<=0.0)!=(db<=0.0):
			output.append(a.lerp(b,da/(da-db)))
	return output

func _building_height(fp: Dictionary) -> Dictionary:
	if derived_key.is_empty(): return _calculate_building_height(fp)
	var id := String(fp.id)
	if building_cache.height.has(id):
		building_hits += 1
		return building_cache.height[id].duplicate()
	var result := _calculate_building_height(fp)
	building_cache.height[id] = result.duplicate()
	building_misses += 1
	derived_dirty = true
	return result

func _calculate_building_height(fp: Dictionary) -> Dictionary:
	var tags: Dictionary = fp.tags
	var exact := MappedHeight.resolve(tags)
	if not exact.is_empty(): return exact
	# Estimate only when the map lacks height AND levels. Match nearby
	# buildings of similar use and footprint, not random building IDs.
	var center: Vector3 = fp.center
	var extent: Vector3 = fp.high-fp.low
	var size := maxf(1.0,extent.x*extent.z)
	var kind := String(tags.get("building","yes"))
	var samples: Array[float] = []
	var nearby: Array = geography.footprints_near(center,65.0)
	for other in nearby:
		if String(other.id)==String(fp.id) or center.distance_to(other.center)>65.0: continue
		var other_tags: Dictionary = other.tags
		if not MappedHeight.compatible(kind,String(other_tags.get("building","yes"))): continue
		var span: Vector3 = other.high-other.low
		var ratio := span.x*span.z/size
		if ratio<.40 or ratio>2.5: continue
		var known := MappedHeight.resolve(other_tags)
		if not known.is_empty() and float(known.metres)<=16.0: samples.append(float(known.metres))
	return {"metres":MappedHeight.estimate(kind,samples),"source":"estimated"}

# Reserve the historic block before any fictional services or infill.
# Its boundary is the four street centerlines; the building itself is
# inset beyond the current protected road and sidewalk polygons.
func _stadium_reserved(poly: PackedVector2Array) -> bool:
	return not stadium_reservation.is_empty() and not Geometry2D.intersect_polygons(poly,stadium_reservation).is_empty()

func _market_reserved(poly: PackedVector2Array) -> bool:
	return _stadium_reserved(poly) or (parks!=null and parks.reserved(poly)) or (not market_reservation.is_empty() and not Geometry2D.intersect_polygons(poly,market_reservation).is_empty())

func _market_named(edge: Dictionary,term: String) -> bool:
	var values: Array = [String(edge.name)]
	values.append_array(edge.get("aliases",[]))
	for value in values:
		var label: String = geography.normalized(String(value))
		if label.contains(term): return true
		if term=="monte" and label.contains("maximo gomez"): return true
		if term=="cristina" and label.contains("mexico"): return true
	return false

func _market_corner(first: String,second: String,anchor: Vector3) -> Vector3:
	var best := INF
	var answer := Vector3(INF,0,INF)
	for id in geography.junctions:
		var p: Vector3 = geography.points[id]
		if p.distance_to(anchor)>250.0: continue
		var has_first := false
		var has_second := false
		for edge in geography.junctions[id]:
			if not bool(edge.driveable): continue
			has_first = has_first or _market_named(edge,first)
			has_second = has_second or _market_named(edge,second)
		if has_first and has_second and p.distance_to(anchor)<best:
			best = p.distance_to(anchor)
			answer = p
	return answer

func _market_from_intersections(anchor: Vector3) -> PackedVector2Array:
	var corners: Array[Vector3] = [
		_market_corner("monte","matadero",anchor),
		_market_corner("matadero","cristina",anchor),
		_market_corner("arroyo","cristina",anchor),
		_market_corner("arroyo","monte",anchor)
	]
	var poly := PackedVector2Array()
	for p in corners:
		if not p.is_finite(): return PackedVector2Array()
		poly.append(Vector2(p.x,p.z))
	if Geometry2D.triangulate_polygon(poly).is_empty(): return PackedVector2Array()
	if geography._market_face_distance(poly,Vector2(anchor.x,anchor.z))>35.0: return PackedVector2Array()
	var block_center := Vector3.ZERO
	for corner in corners: block_center += corner
	block_center /= 4.0
	var safe := poly.duplicate()
	var terms := ["matadero","cristina","arroyo","monte"]
	for i in range(4):
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i+1)%4]
		var mid := (a+b)*.5
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		if n.dot(block_center-mid)>0.0: n = -n
		var width := 0.0
		for edge in geography.roads_near(mid,a.distance_to(b)*.5+10.0):
			if not bool(edge.driveable) or not _market_named(edge,String(terms[i])): continue
			var ra: Vector3 = edge.a
			var rb: Vector3 = edge.b
			if absf((rb-ra).normalized().dot(t))<.75: continue
			var q := Geometry3D.get_closest_point_to_segment(mid,ra,rb)
			if mid.distance_to(q)>12.0: continue
			width = maxf(width,float(edge.width))
		if width<=0.0: return PackedVector2Array()
		safe = _clip_inward(safe,{"mid":mid,"normal":n},width*.5+2.10)
		if safe.size()<3: return PackedVector2Array()
	# The additional setback accommodates the cornice and shallow trim.
	# If a curved road intrudes, clip against the actual protected area.
	var pieces: Array = [safe] if street_geometry.clear(safe) else street_geometry.subtract(safe,street_geometry.protected_index)
	var best := 0.0
	var result := PackedVector2Array()
	for piece in pieces:
		var inner: Array[PackedVector2Array] = Geometry2D.offset_polygon(piece,-.35,Geometry2D.JOIN_MITER)
		for candidate in inner:
			if candidate.size()<3 or not street_geometry.clear(candidate): continue
			var area := absf(geography._market_area(candidate))
			if area>best:
				best = area
				result = candidate
	if result.is_empty(): return result
	market_reservation = poly
	return result

func _market_from_topology() -> PackedVector2Array:
	if market_topology.is_empty(): return PackedVector2Array()
	var block: PackedVector2Array = market_topology.poly
	# Setback from the actual road centerlines. The pin is only a locator:
	# it need not be inside the final building (it may mark an entrance).
	var safe := PackedVector2Array()
	var best := 0.0
	var distance := float(market_topology.width)*.5+1.95
	for inset in Geometry2D.offset_polygon(block,-distance,Geometry2D.JOIN_MITER):
		if inset.size()<3: continue
		var parts: Array = [inset] if street_geometry.clear(inset) else street_geometry.subtract(inset,street_geometry.protected_index)
		for part in parts:
			for candidate in Geometry2D.offset_polygon(part,-.35,Geometry2D.JOIN_MITER):
				if candidate.size()<3 or not street_geometry.clear(candidate): continue
				var area := absf(geography._market_area(candidate))
				if area>best:
					best = area
					safe = candidate
	if best<700.0: return PackedVector2Array()
	market_reservation = block
	print("Cuatro Caminos: manzana topológica; área=",market_topology.area," m², edificio=",best," m², calles reconocidas=",market_topology.terms.keys())
	return safe

func _reserve_market_block() -> void:
	var anchor := geography.project(23.1234716,-82.3659728)
	market_block = _market_from_topology()
	if not market_block.is_empty(): return
	market_block = _market_from_intersections(anchor)
	if not market_block.is_empty():
		print("Cuatro Caminos: manzana completa Monte / Matadero / Cristina / Arroyo reservada.")
		return
	# Fallback only to a named original market or a large mapped building
	# containing the historic pin. Never put a guessed building on roads.
	var selected: Dictionary = {}
	for fp in original_footprints.values():
		var tags: Dictionary = fp.tags
		var name_value: String = geography.normalized(String(tags.get("name","")))
		var center: Vector3 = fp.center
		if center.distance_to(anchor)>130.0: continue
		if name_value.contains("cuatro caminos") or name_value.contains("mercado unico"):
			selected = fp
			break
		var extent: Vector3 = fp.high-fp.low
		if extent.x*extent.z>1500.0 and Geometry2D.is_point_in_polygon(Vector2(anchor.x,anchor.z),fp.poly):
			selected = fp
	if selected.is_empty():
		push_warning("Cuatro Caminos: no se pudo verificar el perímetro.")
		return
	var original: PackedVector2Array = selected.poly
	var pieces: Array = [original] if street_geometry.clear(original) else street_geometry.subtract(original,street_geometry.protected_index)
	var best := 0.0
	for piece in pieces:
		for candidate in Geometry2D.offset_polygon(piece,-.35,Geometry2D.JOIN_MITER):
			if not street_geometry.clear(candidate): continue
			var area := street_geometry.bounds(candidate).get_area()
			if area>best:
				best = area
				market_block = candidate
	if not market_block.is_empty():
		market_reservation = original
		print("Cuatro Caminos: perímetro OSM original; faltan cruces verificables para reservar toda la manzana.")

# Cache deterministic geometry inputs, not scene nodes or save-game state.
# Individual entries are keyed by footprint and dimensions; moving a
# building does not invalidate other frontage and extrusion entries.
func _begin_building_cache() -> void:
	if OS.has_feature("web") or OS.get_cmdline_user_args().has("--no-building-cache"): return
	var base := MapCache.fingerprint()
	if base.is_empty(): return
	var inputs: Array = [base,Engine.get_version_info().get("string","")]
	for path in ["res://city_palette_batch.gd","res://cuba_world.gd","res://mapped_height.gd","res://city_derived_cache.gd"]:
		var digest := GeometryFingerprint.source_digest(path)
		if digest.is_empty(): return
		inputs.append(digest)
	derived_key = DerivedCache.key_for(inputs)
	building_cache = DerivedCache.read(BUILD_CACHE,derived_key)
	for section in ["clip","frontage","height","extrusion"]:
		if not building_cache.get(section) is Dictionary: building_cache[section] = {}
	print("MyCity edificios cache: ", "HIT" if not building_cache.frontage.is_empty() else "MISS")

func _finish_building_cache() -> void:
	if derived_key.is_empty(): return
	print("MyCity edificios cache: ",building_hits," reutilizados, ",building_misses," calculados.")
	if derived_dirty:
		# The snapshot contains only values, no active Godot nodes.
		# Serialization is measured separately from generation.
		var started := Time.get_ticks_msec()
		DerivedCache.write(BUILD_CACHE,derived_key,building_cache)
		print("MyCity cache escritura edificios (ms): ",Time.get_ticks_msec()-started)
		derived_dirty = false

func _cached_building_frontage(poly: PackedVector2Array,center: Vector3,extent: Vector3) -> Dictionary:
	var key := DerivedCache.key_for(poly) if not derived_key.is_empty() else ""
	if not key.is_empty() and building_cache.frontage.has(key):
		var cached: Dictionary = building_cache.frontage[key]
		building_hits += 1
		# Consumers may modify their selected front; keep the cache immutable.
		return cached.duplicate(true)
	var front := _front_edge(poly)
	var monte_front := _front_edge(poly,true)
	var faces: Array = _street_facing_walls(poly) if not monte_front.is_empty() or _near_avenue(center,extent) else []
	var result := {"front":front,"monte":monte_front,"faces":faces}
	if not key.is_empty():
		building_cache.frontage[key] = result.duplicate(true)
		building_misses += 1
		derived_dirty = true
	return result

func _load_map_edits() -> void:
	if FileAccess.file_exists(EDIT_FILE):
		var file := FileAccess.open(EDIT_FILE,FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				map_edits = parsed
	# Preserve the geographic source and construct a separate editable layer.
	if not derived_key.is_empty():
		height_cache_key = DerivedCache.key_for(map_edits)
		if String(building_cache.get("height_key",""))!=height_cache_key:
			building_cache.height = {}
			building_cache.height_key = height_cache_key
			derived_dirty = true
	var working: Array = []
	geography.footprint_cells.clear()
	for original in geography.footprints:
		var id := String(original.id)
		original_footprints[id] = original.duplicate(true)
		var changes: Dictionary = map_edits.get(id,{})
		if bool(changes.get("deleted",false)) or absf(float(changes.get("dx",0.0)))>.001 or absf(float(changes.get("dz",0.0)))>.001 or absf(float(changes.get("angle",0.0)))>.001:
			suppressed_infill.append(original)
		if bool(changes.get("deleted",false)):
			continue
		var fp: Dictionary = original.duplicate(true)
		var polygon: PackedVector2Array = fp.poly
		var origin: Vector3 = fp.center
		var dx := float(changes.get("dx",0.0))
		var dz := float(changes.get("dz",0.0))
		var angle := float(changes.get("angle",0.0))
		var clip_key := DerivedCache.key_for([id,dx,dz,angle]) if not derived_key.is_empty() else ""
		var changed := PackedVector2Array()
		if not clip_key.is_empty() and building_cache.clip.has(clip_key):
			changed = building_cache.clip[clip_key]
			building_hits += 1
		else:
			var middle := Vector2(origin.x,origin.z)
			for p in polygon:
				changed.append((p-middle).rotated(-angle)+middle+Vector2(dx,dz))
			if not street_geometry.clear(changed):
				var safe: Array = street_geometry.subtract(changed,street_geometry.protected_index)
				if safe.is_empty():
					changed = PackedVector2Array()
				else:
					var largest: PackedVector2Array = safe[0]
					for piece in safe:
						if street_geometry.bounds(piece).get_area()>street_geometry.bounds(largest).get_area():
							largest = piece
					changed = largest
			if not clip_key.is_empty():
				building_cache.clip[clip_key] = changed
				building_misses += 1
				derived_dirty = true
		if changed.is_empty(): continue
		var rect := street_geometry.bounds(changed)
		fp.poly = changed
		fp.center = Vector3(rect.get_center().x,0,rect.get_center().y)
		fp.low = Vector3(rect.position.x,0,rect.position.y)
		fp.high = Vector3(rect.end.x,0,rect.end.y)
		working.append(fp)
		geography._index(geography.footprint_cells,fp.low,fp.high,fp)
	geography.footprints = working

func save_map_edits() -> bool:
	var file := FileAccess.open(EDIT_FILE,FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(JSON.stringify(map_edits,"\t"))
	file.close()
	return true

func _inside_downloaded_map(p: Vector2) -> bool:
	var expanded: bool = geography.source_path.ends_with("v2.osm")
	var a: Vector3 = geography.project(23.1130,-82.3770) if expanded else geography.project(23.1162,-82.3720)
	var b: Vector3 = geography.project(23.1310,-82.3570) if expanded else geography.project(23.1261,-82.3608)
	return p.x>=minf(a.x,b.x) and p.x<=maxf(a.x,b.x) and p.y>=minf(a.z,b.z) and p.y<=maxf(a.z,b.z)

func build_allowed(poly: PackedVector2Array,ignore_id: String = "") -> String:
	if not street_geometry.clear(poly):
		return "Calle, cruce o acera protegida"
	var rect := street_geometry.bounds(poly)
	for p in poly:
		if not _inside_downloaded_map(p):
			return "Fuera del mapa"
	var center := Vector3(rect.get_center().x,0,rect.get_center().y)
	var radius := rect.size.length()*.5+2.0
	for fp in geography.footprints_near(center,radius):
		if String(fp.id)==ignore_id:
			continue
		if not Geometry2D.intersect_polygons(poly,fp.poly).is_empty():
			return "Edificio cartografiado"
	var low := Vector2i(floori((rect.position.x-7.0)/24.0),floori((rect.position.y-7.0)/24.0))
	var high := Vector2i(floori((rect.end.x+7.0)/24.0),floori((rect.end.y+7.0)/24.0))
	var nearby_lots: Array = []
	for x in range(low.x,high.x+1):
		for z in range(low.y,high.y+1):
			nearby_lots.append_array(lot_cells.get(Vector2i(x,z),[]))
	for lot in nearby_lots:
		if not Geometry2D.intersect_polygons(poly,_lot_polygon(lot)).is_empty():
			return "Parcela ocupada"
	if _market_reserved(poly):
		return "Plaza de Cuatro Caminos protegida"
	return ""

# Public OSM landmarks cross-checked against the geographic directory.
# Way entries require their original building identity; node entries can
# be associated with a containing/nearby frontage, never a distant lot.
const GEOGRAPHIC_CATALOG := [
	["5233654525","node","La Alborada","clothes",23.12230,-82.36677],
	["5249345921","node","MAI ATARE","convenience",23.12219,-82.36641],
	["10186878686","node","Mercadito de Cuatro Caminos","marketplace",23.12311,-82.36673],
	["5238037626","node","Bufete Colectivo Ignacio Agramonte","lawyer",23.12139,-82.36747],
	["362658318","way","4ta Estación PNR Infanta","police",23.12240,-82.37411],
	["360427237","way","La Esmeralda","marketplace",23.12133,-82.37481],
	["391095691","way","Policlínico Girón","clinic",23.12088,-82.37469],
	["437450994","way","Iglesia del Pilar","place_of_worship",23.12075,-82.37016],
	["194910494","way","Museo del Ferrocarril de Cuba","museum",23.12290,-82.36493],
	["290017021","way","Hospital La Dependiente","hospital",23.11411,-82.37001]
]

func _place_kind(tags: Dictionary) -> String:
	for field in ["shop","amenity","office","tourism","healthcare"]:
		var value := String(tags.get(field,""))
		if value in ["yes","no","parking","bench","toilets","place_of_worship","fuel","bus_station","shelter"]: continue
		if not value.is_empty(): return value
	return ""

func _geo_key(value: String) -> String:
	return geography.normalized(value).strip_edges()

func _prepare_geographic_places() -> void:
	geographic_places.clear()
	geographic_by_building.clear()
	geographic_rendered.clear()
	var seen: Dictionary = {}
	for entry in GEOGRAPHIC_CATALOG:
		var id := String(entry[0])
		var p := geography.project(float(entry[4]),float(entry[5]))
		var kind := String(entry[3])
		for poi in geography.poi:
			if String(poi.id)==id and String(entry[1])=="node":
				p = poi.position
				break
		geographic_places.append({"id":id,"type":String(entry[1]),"name":String(entry[2]),"kind":kind,"p":p,"catalog":true})
		seen[_geo_key(String(entry[2]))] = true
		seen["id:"+id] = true
	# Import other named businesses and public venues already present in
	# the local OSM extract. No online calls are required at game startup.
	for poi in geography.poi:
		if geographic_places.size()>=150: break
		var tags: Dictionary = poi.tags
		var name_value := String(tags.get("name","")).strip_edges()
		var kind := _place_kind(tags)
		if name_value.is_empty() or kind.is_empty() or seen.has(_geo_key(name_value)) or seen.has("id:"+String(poi.id)): continue
		if kind=="police" or kind=="hospital": continue
		geographic_places.append({"id":String(poi.id),"type":"node","name":name_value,"kind":kind,"p":poi.position,"catalog":false})
		seen[_geo_key(name_value)] = true
	for fp in geography.footprints:
		if geographic_places.size()>=180: break
		var tags: Dictionary = fp.tags
		var name_value := String(tags.get("name","")).strip_edges()
		var kind := _place_kind(tags)
		if name_value.is_empty() or kind.is_empty() or seen.has(_geo_key(name_value)) or seen.has("id:"+String(fp.id)): continue
		geographic_places.append({"id":String(fp.id),"type":"way","name":name_value,"kind":kind,"p":fp.center,"catalog":false})
		seen[_geo_key(name_value)] = true
	for place in geographic_places:
		var p: Vector3 = place.p
		var chosen: Dictionary = {}
		var score := INF
		var radius := 10.0 if String(place.type)=="node" else 85.0
		for fp in geography.footprints_near(p,radius):
			if _market_reserved(fp.poly): continue
			var exact := String(place.type)=="way" and String(fp.id)==String(place.id)
			var matching := _geo_key(String(fp.tags.get("name","")))==_geo_key(String(place.name))
			if String(place.type)=="way" and not exact and not matching: continue
			var inside := Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),fp.poly)
			var distance := INF
			var poly: PackedVector2Array = fp.poly
			for i in range(poly.size()):
				distance = minf(distance,Vector2(p.x,p.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(p.x,p.z),poly[i],poly[(i+1)%poly.size()])))
			if not exact and not matching and not inside and distance>4.0: continue
			var rank := -1000.0 if exact else (-100.0 if matching else (0.0 if inside else 10.0+distance))
			rank += p.distance_to(fp.center)*.01
			if rank>=score: continue
			chosen = fp
			score = rank
		if not chosen.is_empty():
			var id := String(chosen.id)
			if not geographic_by_building.has(id): geographic_by_building[id] = []
			geographic_by_building[id].append(place)
			place["building"] = id

func _geo_mark(place: Dictionary,at: Vector3) -> void:
	geographic_rendered[String(place.id)] = true
	var kind := String(place.kind)
	if kind=="police" or kind=="hospital":
		incident_services[kind] = at
	elif kind=="clinic" and not incident_services.has("clinic"):
		incident_services["clinic"] = at

func _geographic_service_exists(service: String) -> bool:
	var kind := "police" if service=="PNR" else ("hospital" if service.begins_with("HOSPITAL") else "")
	if kind.is_empty(): return false
	for place in geographic_places:
		if String(place.kind)==kind and place.has("building"): return true
	return false

func _place_geographic_shops(proposals: Array) -> void:
	# Missing node footprints: only build on a verified empty lot within
	# a few metres of the source pin, on the same side of the road.
	var home := geography.project(23.1223007,-82.3668138)
	for place in geographic_places:
		if _geo_key(String(place.name)).contains("alborada"): continue
		if place.has("building") or String(place.type)!="node": continue
		var pin: Vector3 = place.p
		var chosen: Dictionary = {}
		var best := 7.0
		for lot in proposals:
			var center: Vector3 = lot.center
			if center.distance_to(pin)>14.0 or center.distance_to(home)<11.0: continue
			var front: Vector3 = lot.front
			var threshold := center+front*4.4
			var distance := threshold.distance_to(pin)
			if distance>=best or (pin-center).dot(front)<-.3: continue
			if not _lot_clear(center,front,lot.edge) or _overlaps_footprint(lot): continue
			chosen = lot
			best = distance
		if chosen.is_empty(): continue
		_add_lot(chosen)
		_facade(chosen,slots.size(),String(place.name).to_upper())
		var center: Vector3 = chosen.center
		var front: Vector3 = chosen.front
		_geo_mark(place,center+front*4.8)

func _geo_facade(place: Dictionary,front: Dictionary,portal: bool,depth: float,lower: PackedVector2Array,used: Array) -> bool:
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var n: Vector3 = front.normal
	var t := (b-a).normalized()
	var length := a.distance_to(b)
	var count := clampi(roundi(length/2.9),1,48)
	var step := length/float(count)
	var pin: Vector3 = place.p
	var best := INF
	var at := Vector3.ZERO
	for i in range(count):
		var q := a+t*(float(i)+.5)*step+n*(-depth+.07 if portal else .045)
		if not _wall_has_opening(lower,q,n): continue
		var occupied := false
		for old in used:
			if q.distance_to(old)<2.0: occupied = true
		if occupied: continue
		var score := q.distance_squared_to(pin)
		if score<best:
			best = score
			at = q
	if best==INF: return false
	used.append(at)
	var kind := String(place.kind)
	var color := Color("#486b79") if kind=="police" else (Color("#587b72") if kind in ["clinic","hospital","pharmacy"] else Color("#5c7778"))
	var panel := _mat("geo_shop_"+kind,color)
	var angle := atan2(n.x,n.z)
	var width := minf(step*.83,2.7)
	# Surface-mounted shopfront and sign; do not change building mass
	# or create a passage where there is a solid wall.
	_cube(at+n*.09+Vector3.UP*2.82,Vector3(width,.40,.09),panel,angle)
	var words := String(place.name).to_upper()
	var pixels := minf(.009,width/maxf(1.0,float(words.length())*21.0))
	_label(words,at+n*.15+Vector3.UP*2.82,pixels,angle,Color("#fff3df"))
	if kind not in ["police","hospital","clinic","museum"]:
		_cube(at+n*.095+Vector3.UP*1.55,Vector3(minf(width*.88,1.65),1.55,.04),_mat("geo_shop_glass",Color("#344c57")),angle)
		_cube(at+n*.13+Vector3.UP*1.55,Vector3(.055,1.55,.035),panel,angle)
	_geo_mark(place,at+n*(depth+.65 if portal else .65))
	return true

func _report_geographic_places() -> void:
	print("Lugares reales: ",geographic_rendered.size(),"/",geographic_places.size()," integrados en fachadas verificadas.")
	for place in geographic_places:
		if bool(place.catalog) and not geographic_rendered.has(String(place.id)):
			print("Lugar real sin fachada compatible en el mapa local: ",place.name)

# Select the actual residential frontage, then the adjacent building to
# its right as seen from the street. Never move a footprint or collision.
func _corrected_alborada_pair(pin: Vector3) -> Dictionary:
	var home: Dictionary = {}
	var best := INF
	for fp in geography.footprints_near(pin,22.0):
		var front := _front_edge(fp.poly,true)
		if front.is_empty(): front = _front_edge(fp.poly)
		if front.is_empty(): continue
		var q := Geometry3D.get_closest_point_to_segment(pin,front.a,front.b)
		var distance := q.distance_to(pin)
		if distance<best:
			best = distance
			home = {"id":String(fp.id),"front":front}
	if home.is_empty() or best>12.0: return {}
	var face: Dictionary = home.front
	var normal: Vector3 = face.normal
	var right := Vector3(normal.z,0,-normal.x)
	var center: Vector3 = face.mid
	var home_edge := maxf((face.a-center).dot(right),(face.b-center).dot(right))
	var shop: Dictionary = {}
	var shop_score := INF
	for fp in geography.footprints_near(center,30.0):
		if String(fp.id)==String(home.id): continue
		var next := _front_edge(fp.poly,true)
		if next.is_empty(): next = _front_edge(fp.poly)
		if next.is_empty(): continue
		var n: Vector3 = next.normal
		if n.dot(normal)<.85: continue
		var offset: Vector3 = next.mid-center
		if offset.dot(right)<=.5 or absf(offset.dot(normal))>4.0: continue
		var left_edge := minf((next.a-center).dot(right),(next.b-center).dot(right))
		var gap := left_edge-home_edge
		if gap< -2.0 or gap>7.0: continue
		var rank := absf(gap)+absf(offset.dot(normal))*2.0
		if rank<shop_score:
			shop_score = rank
			shop = {"id":String(fp.id),"front":next}
	return {"home":home,"shop":shop}

func _landmark_bay(front: Dictionary,portal: bool,depth: float,lower: PackedVector2Array,pin: Vector3) -> Dictionary:
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var n: Vector3 = front.normal
	var t := (b-a).normalized()
	var count := clampi(roundi(a.distance_to(b)/2.9),1,48)
	var step := a.distance_to(b)/float(count)
	var best := INF
	var found: Dictionary = {}
	for i in range(count):
		var q := a+t*(float(i)+.5)*step+n*(-depth+.07 if portal else .045)
		if not _wall_has_opening(lower,q,n): continue
		var rank := q.distance_squared_to(pin)
		if rank<best:
			best = rank
			found = {"p":q,"width":minf(step*.58,1.5),"step":step}
	return found

func _residential_gate(at: Vector3,normal: Vector3,width: float) -> void:
	var angle := atan2(normal.x,normal.z)
	var basis := Basis(Vector3.UP,angle)
	var black := _mat("home_gate_black",Color("#202326"))
	var glass := _mat("home_gate_gray_glass",Color("#81898e"))
	var metal := _mat("home_gate_handle",Color("#b9bfc3"))
	var w := minf(width,1.20)
	# Overlay the existing door only; opaque grey glass avoids transparency cost.
	_local_cube(at,basis,Vector3(0,1.17,.09),Vector3(w,2.16,.055),black)
	_local_cube(at,basis,Vector3(0,1.17,.124),Vector3(w-.10,2.04,.026),glass)
	for x in [-1.0,0.0,1.0]:
		_local_cube(at,basis,Vector3(float(x)*(w*.5-.045),1.17,.145),Vector3(.045,2.12,.035),black)
	for y in [.12,.80,1.58,2.22]:
		_local_cube(at,basis,Vector3(0,float(y),.145),Vector3(w,.055,.035),black)
	_local_cube(at,basis,Vector3(w*.34,1.10,.173),Vector3(.10,.035,.045),metal)

func _corrected_shop_sign(at: Vector3,normal: Vector3,width: float) -> void:
	var angle := atan2(normal.x,normal.z)
	var w := clampf(width,1.45,3.10)
	var p := at+normal*.12+Vector3.UP*2.84
	_cube(p,Vector3(w,.37,.07),_mat("alborada_sign_board",Color("#203b58")),angle)
	var text := _label("ALBORADA",p+normal*.047,minf(.008,w/235.0),angle,Color("#f1eee6"))
	text.outline_size = 0

# Cache only the static mapped-building phase. The procedural mission
# premises and the private residence lookup still execute every time.
func _compiled_key() -> String:
	if derived_key.is_empty() or OS.get_cmdline_user_args().has("--no-compiled-cache"): return ""
	var inputs: Array = ["havana-natural-storefronts-v10",derived_key,geography.footprints,map_edits,market_block,market_reservation,stadium_reservation,parks.areas if parks!=null else [],real_facades.selected,geographic_by_building,geographic_rendered,incident_services,detail_stream_enabled]
	for lot in slots: inputs.append(_lot_polygon(lot))
	inputs.append(integrated_shops)
	inputs.append(photo_home_plan)
	inputs.append(OS.get_cmdline_user_args().has("--monte-pila-pilot"))
	for path in ["res://city_palette_batch.gd","res://cuba_world.gd","res://tejas_facade_plan.gd","res://tejas_opposite_facade.gd","res://monte_pila_matadero_facades.gd","res://data/monte_pila_matadero_profiles.json","res://real_facades.gd","res://city_parks.gd","res://latino_stadium.gd","res://havana_textures.gd","res://city_world.gd","res://city_compiled_cache.gd"]:
		var digest := GeometryFingerprint.source_digest(path)
		if digest.is_empty(): return ""
		inputs.append(digest)
	return DerivedCache.key_for(inputs)

func _compiled_material_table() -> void:
	compiled_material_ids.clear()
	compiled_materials.clear()
	var base_names: Dictionary = {}
	for name_value in mats:
		var base: StandardMaterial3D = mats[name_value]
		base_names[str(base.get_instance_id())] = String(name_value)
		_compiled_record_material(base,String(name_value),String(base.get_meta("mycity_texture_kind","")))
	for key in havana_textures.materials:
		var material: StandardMaterial3D = havana_textures.materials[key]
		var base_id := String(key).get_slice(":",0)
		_compiled_record_material(material,String(base_names.get(base_id,"")),String(havana_textures.material_kinds[key]))

func _compiled_record_material(material: StandardMaterial3D,base_key: String,kind: String) -> int:
	if material==null: return -1
	var id := material.get_instance_id()
	if compiled_material_ids.has(id): return int(compiled_material_ids[id])
	var index := compiled_materials.size()
	compiled_material_ids[id] = index
	compiled_materials.append({"key":base_key,"kind":kind,"color":material.albedo_color,"cull":int(material.cull_mode),"roughness":material.roughness,"metallic":material.metallic,"vertex_color":material.vertex_color_use_as_albedo,"vertex_color_srgb":material.vertex_color_is_srgb})
	return index

func _compiled_id(material: Material) -> int:
	if material==null: return -1
	if not material is StandardMaterial3D: return -2
	return int(compiled_material_ids.get(material.get_instance_id(),-2))

func _compiled_restore_materials(descriptors: Array) -> Array:
	var result: Array = []
	for desc in descriptors:
		var name_value := String(desc.key)
		var kind := String(desc.kind)
		var base := _mat(name_value,desc.color) if not name_value.is_empty() else StandardMaterial3D.new()
		base.vertex_color_use_as_albedo = bool(desc.get("vertex_color",false))
		base.vertex_color_is_srgb = bool(desc.get("vertex_color_srgb",false))
		if kind.is_empty():
			base.albedo_color = desc.color
			base.cull_mode = int(desc.cull)
			base.roughness = float(desc.roughness)
			base.metallic = float(desc.metallic)
			result.append(base)
		else:
			var textured := havana_textures.material(base,kind)
			textured.cull_mode = int(desc.cull)
			textured.vertex_color_use_as_albedo = bool(desc.get("vertex_color",false))
			textured.vertex_color_is_srgb = bool(desc.get("vertex_color_srgb",false))
			result.append(textured)
	return result

func _compiled_assign_owners(node: Node,owner_node: Node) -> void:
	node.owner = owner_node
	for child in node.get_children(): _compiled_assign_owners(child,owner_node)

func _compiled_tile(node: Node3D) -> Vector2i:
	var at := node.position
	if node is MeshInstance3D and node.mesh is ArrayMesh:
		at += node.get_aabb().get_center()
	return Vector2i(floori(at.x/96.0),floori(at.z/96.0))

# Copy only static supported node types, not scripts or live gameplay nodes.
# Mesh resources are already assembled. Strip materials from the copy and
# restore shared live materials on load, so quality changes still work.
func _compiled_copy_node(source: Node3D) -> Node3D:
	if not (source is StaticBody3D or source is MeshInstance3D or source is MultiMeshInstance3D or source is Label3D): return null
	var node := source.duplicate(Node.DUPLICATE_GROUPS) as Node3D
	if node==null: return null
	# Runtime groups are not saved by PackedScene unless persistent.
	for group_name in ["city_shadow_batches","city_detail_batches"]:
		if source.is_in_group(group_name):
			if node.is_in_group(group_name): node.remove_from_group(group_name)
			node.add_to_group(group_name,true)
	if source is MeshInstance3D:
		var override_id := _compiled_id(source.material_override)
		if override_id< -1:
			node.free()
			return null
		node.set_meta("compiled_override",override_id)
		(node as MeshInstance3D).material_override = null
		if source.mesh is ArrayMesh:
			var mesh := source.mesh.duplicate() as ArrayMesh
			var ids := PackedInt32Array()
			for i in range(mesh.get_surface_count()):
				var id := _compiled_id(source.mesh.surface_get_material(i))
				if id< -1:
					node.free()
					return null
				ids.append(id)
				mesh.surface_set_material(i,null)
			(node as MeshInstance3D).mesh = mesh
			node.set_meta("compiled_surfaces",ids)
	elif source is MultiMeshInstance3D:
		var id := _compiled_id(source.material_override)
		if id< -1:
			node.free()
			return null
		node.set_meta("compiled_override",id)
		(node as MultiMeshInstance3D).material_override = null
	return node

func _compiled_pack(nodes: Array) -> PackedScene:
	var root := Node3D.new()
	root.name = "CompiledBuildings"
	var tiles: Dictionary = {}
	for source in nodes:
		if not source is Node3D:
			root.free()
			return null
		var copy := _compiled_copy_node(source)
		if copy==null:
			root.free()
			return null
		var tile := _compiled_tile(source)
		if not tiles.has(tile):
			var chunk := Node3D.new()
			chunk.name = "Tile_%d_%d" % [tile.x,tile.y]
			root.add_child(chunk)
			chunk.owner = root
			chunk.set_meta("compiled_tile",tile)
			tiles[tile] = chunk
		var chunk: Node3D = tiles[tile]
		chunk.add_child(copy)
		_compiled_assign_owners(copy,root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	return packed if err==OK else null

func _compiled_details_snapshot(tiles: Dictionary) -> Array:
	var result: Array = []
	for key in tiles:
		for item in tiles[key].items:
			var id := _compiled_id(item.material)
			if id<0: return []
			result.append({"tile":key,"origin":item.origin,"material":id,"transforms":item.transforms,"colors":item.get("colors",[]),"home_level":item.home_level,"detail":true})
	return result

func _compiled_merge_details(tiles: Dictionary) -> void:
	for key in tiles:
		var entry: Dictionary = tiles[key]
		if not detail_stream_tiles.has(key):
			detail_stream_tiles[key] = entry
		else:
			detail_stream_tiles[key].items.append_array(entry.items)
	detail_stream_clock = 0.0

func _compiled_scene_valid(root: Node3D,material_count: int) -> bool:
	for chunk in root.get_children():
		if not chunk is Node3D or not chunk.get_meta("compiled_tile",null) is Vector2i: return false
		for node in chunk.get_children():
			if not (node is StaticBody3D or node is MeshInstance3D or node is MultiMeshInstance3D or node is Label3D): return false
			var id := int(node.get_meta("compiled_override",-1))
			if id< -1 or id>=material_count: return false
			var surface_ids: Variant = node.get_meta("compiled_surfaces",PackedInt32Array())
			if not surface_ids is PackedInt32Array: return false
			if node is MeshInstance3D and node.mesh is ArrayMesh and surface_ids.size()!=node.mesh.get_surface_count(): return false
			for surface_id in surface_ids:
				if surface_id< -1 or surface_id>=material_count: return false
	return root.get_child_count()>0

# PackedScene ownership refers to its temporary root. Clear it recursively
# before moving runtime nodes into the city, including collision children.
func _compiled_clear_owners(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_compiled_clear_owners(child)

func _compiled_restore(snapshot: Dictionary) -> bool:
	if snapshot.is_empty(): return false
	var data: Dictionary = snapshot.data
	for field in ["materials","details","npc_doors","walkways","kept","landmark_sites"]:
		if not data.get(field) is Array: return false
	for field in ["editable","rendered","services","heights"]:
		if not data.get(field) is Dictionary: return false
	if int(data.get("mapped",0))<=0: return false
	for desc in data.materials:
		if not desc is Dictionary or not desc.get("color") is Color: return false
		for field in ["key","kind","cull","roughness","metallic"]:
			if not desc.has(field): return false
	var ids: Dictionary = {}
	for fp in geography.footprints: ids[String(fp.id)] = fp
	var kept: Array = []
	for id in data.kept:
		if not ids.has(id): return false
		kept.append(ids[id])
	for item in data.details:
		if not item is Dictionary or not item.get("tile") is Vector2i or not item.get("transforms") is Array: return false
		if int(item.get("material",-1))<0 or int(item.material)>=data.materials.size(): return false
	var packed: PackedScene = snapshot.scene
	var root := packed.instantiate() as Node3D
	if root==null: return false
	if not _compiled_scene_valid(root,data.materials.size()):
		root.free()
		return false
	var materials := _compiled_restore_materials(data.materials)
	# Add structural nodes and physics immediately; streaming remains visual.
	# Reparent direct children back to the world for legacy node consumers.
	for chunk in root.get_children():
		var tile: Vector2i = chunk.get_meta("compiled_tile")
		for node in chunk.get_children():
			if node is MeshInstance3D or node is MultiMeshInstance3D:
				var id := int(node.get_meta("compiled_override",-1))
				if id>=0: node.material_override = materials[id]
				if node is MeshInstance3D and node.mesh is ArrayMesh:
					var surface_ids: PackedInt32Array = node.get_meta("compiled_surfaces",PackedInt32Array())
					for i in range(surface_ids.size()):
						if surface_ids[i]>=0: node.mesh.surface_set_material(i,materials[surface_ids[i]])
			_compiled_clear_owners(node)
			chunk.remove_child(node)
			add_child(node)
			if node is GeometryInstance3D and not node is Label3D:
				if node.is_in_group("city_detail_batches"): detail_batches += 1
				else: _compiled_track_visual(tile,node)
	root.free()
	for raw in data.details:
		var key: Vector2i = raw.tile
		if not detail_stream_tiles.has(key): detail_stream_tiles[key] = {"center":Vector3(float(key.x)*96.0+48.0,0,float(key.y)*96.0+48.0),"items":[],"nodes":[],"next":0}
		var item: Dictionary = raw.duplicate()
		item.material = materials[int(raw.material)]
		detail_stream_tiles[key].items.append(item)
	editable_buildings = data.editable
	geographic_rendered = data.rendered
	incident_services = data.services
	height_sources = data.heights
	var cached_qa: Dictionary = data.get("district_quality",{})
	var sidewalk_count: int = district_quality.sidewalk_repairs
	district_quality.merge(cached_qa,true)
	district_quality.sidewalk_repairs = sidewalk_count
	print("MyCity QA arquitectura (caché): ",district_quality)
	npc_doorways = data.npc_doors
	monte_walkways = data.walkways
	kept_footprints = kept
	real_facade_sites = data.landmark_sites
	mapped_buildings = int(data.mapped)
	market_drawn = bool(data.get("market_drawn",false))
	monte_history_count = int(data.get("history_count",0))
	architecture_rejected = int(data.get("architecture_rejected",0))
	real_facades.monte_block.restore_report(data.get("monte_block",{}))
	detail_stream_clock = 0.0
	return true

func _compiled_track_visual(tile: Vector2i,node: GeometryInstance3D) -> void:
	if not detail_stream_enabled: return
	# Long meshes may cross their nominal tile; retain a generous range.
	if not compiled_visual_chunks.has(tile): compiled_visual_chunks[tile] = []
	var bounds := node.get_aabb()
	var margin := Vector2(bounds.size.x,bounds.size.z).length()*.5
	compiled_visual_chunks[tile].append({"node":node,"margin":margin})

func _compiled_update_visuals(focus: Vector3) -> void:
	# Extend structural visibility for aerial inspection without loading every
	# small decorative prop. Horizontal distances keep high-altitude tiles visible.
	var controller = get_parent()
	var flying: bool = controller!=null and controller.get("free_flight")==true
	var show_radius := 1450.0 if flying else COMPILED_VISUAL_RADIUS
	var hide_radius := 1600.0 if flying else COMPILED_VISUAL_HIDE_RADIUS
	for tile in compiled_visual_chunks:
		var center := Vector3(float(tile.x)*96.0+48.0,0,float(tile.y)*96.0+48.0)
		var distance := Vector2(center.x-focus.x,center.z-focus.z).length()
		# Keep large/cross-tile meshes safe, including landmark roof lines.
		for entry in compiled_visual_chunks[tile]:
			var node: GeometryInstance3D = entry.node
			if not is_instance_valid(node): continue
			var margin: float = entry.margin
			if distance>hide_radius+margin and node.visible: node.hide()
			elif distance<show_radius+margin and not node.visible: node.show()

func _load_or_compile_buildings(public_anchor: Vector3) -> void:
	var key := _compiled_key()
	if key.is_empty():
		_make_mapped_buildings(public_anchor)
		return
	var started := Time.get_ticks_msec()
	if _compiled_restore(CompiledCache.read(key)):
		if monte_history_enabled: print("MyCity MONTE HISTORICO cache | edificios nuevos=",monte_history_count," | piezas sin soporte omitidas=",architecture_rejected)
		print("MyCity edificios compilados: HIT · ",mapped_buildings," edificios · ",Time.get_ticks_msec()-started," ms")
		return
	print("MyCity edificios compilados: MISS")
	# Separate earlier roads/gameplay structures from the mapped phase.
	_flush_city_boxes()
	_flush_monte_columns()
	_flush_footprints()
	var earlier_details := detail_stream_tiles
	detail_stream_tiles = {}
	# Separate collision bodies so the packed scene owns only the new shapes.
	var earlier_physics := physics_chunks
	physics_chunks = {}
	var first_child := get_child_count()
	_make_mapped_buildings(public_anchor)
	_flush_city_boxes()
	_flush_monte_columns()
	_flush_footprints()
	var captured: Array = []
	for i in range(first_child,get_child_count()): captured.append(get_child(i))
	for node in captured:
		if node is GeometryInstance3D and not node is Label3D and not node.is_in_group("city_detail_batches"):
			_compiled_track_visual(_compiled_tile(node),node)
	var new_details := detail_stream_tiles
	detail_stream_tiles = earlier_details
	_compiled_merge_details(new_details)
	earlier_physics.merge(physics_chunks,true)
	physics_chunks = earlier_physics
	_compiled_material_table()
	var details := _compiled_details_snapshot(new_details)
	if details.is_empty() and not new_details.is_empty(): return
	var packed := _compiled_pack(captured)
	if packed==null:
		push_warning("MyCity: geometría no compatible con caché compilada; generación normal conservada.")
		return
	var kept: Array = []
	for fp in kept_footprints: kept.append(String(fp.id))
	var data := {"materials":compiled_materials,"details":details,"editable":editable_buildings,"rendered":geographic_rendered,"services":incident_services,"heights":height_sources,"npc_doors":npc_doorways,"walkways":monte_walkways,"kept":kept,"landmark_sites":real_facade_sites,"mapped":mapped_buildings,"market_drawn":market_drawn,"district_quality":district_quality,"monte_block":real_facades.monte_block.report()}
	var save_started := Time.get_ticks_msec()
	var written := CompiledCache.write(key,packed,data)
	print("MyCity caché escena compilada: ", "guardada" if written else "no disponible"," · ",Time.get_ticks_msec()-save_started," ms")

# District V2 only replaces unedited ordinary OSM footprints. The old path
# remains authoritative for named landmarks, mission sites and manual edits.
func _district_profile(id: String) -> String:
	var bucket := posmod(("district-portal-v2:"+id).hash(),100)
	if bucket<10: return "special"
	if bucket<85: return "columns"
	# Keep about one third of the previously assigned ruins, restoring
	# the remaining two thirds as ordinary covered arcades.
	if bucket<95:
		return "ruin" if posmod(("ruin-retain-v3:"+id).hash(),3)==0 else "columns"
	return "open"

func _district_calzada(road: Dictionary) -> bool:
	if _arcade_edge(road): return true
	for name_value in [String(road.get("name",""))]+road.get("aliases",[]):
		if geography.is_calzada(String(name_value)): return true
	return false

func _district_home_reserved(poly: PackedVector2Array,points: Array) -> bool:
	for point in points:
		var p := Vector2(point.x,point.z)
		if Geometry2D.is_point_in_polygon(p,poly): return true
		for i in range(poly.size()):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()]))<3.0: return true
	return false

func _district_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()):
		area += poly[i].cross(poly[(i+1)%poly.size()])
	return absf(area)*.5

func _district_cut(poly: PackedVector2Array,front: Dictionary,depth: float) -> PackedVector2Array:
	# Intersect with a true finite half-plane covering the parcel. This
	# supports concave lots when the rear remains one connected polygon.
	var mid: Vector3 = front.mid
	var n3: Vector3 = front.normal
	var n := Vector2(n3.x,n3.z)
	var t := Vector2(-n.y,n.x)
	var origin := Vector2(mid.x,mid.z)-n*depth
	var reach := depth+10.0
	for p in poly: reach = maxf(reach,p.distance_to(origin)+10.0)
	var half_plane := PackedVector2Array([origin-t*reach,origin+t*reach,origin+t*reach-n*reach,origin-t*reach-n*reach])
	var pieces := Geometry2D.intersect_polygons(poly,half_plane)
	if pieces.size()!=1: return PackedVector2Array()
	var cut: PackedVector2Array = pieces[0]
	if cut.size()<3 or Geometry2D.triangulate_polygon(cut).is_empty() or _district_area(cut)<maxf(5.0,_district_area(poly)*.32): return PackedVector2Array()
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var samples := maxi(3,ceili(a.distance_to(b)/2.0))
	var valid := 0
	for i in range(samples):
		var p := a.lerp(b,(float(i)+.5)/float(samples))-n3*(depth-.045)
		if _wall_has_opening(cut,p,n3): valid += 1
	if float(valid)/float(samples)<.50: return PackedVector2Array()
	return cut

func _district_condition(id: String) -> int:
	var bucket := posmod(("condition-v5:"+id).hash(),100)
	return 0 if bucket<12 else (1 if bucket<38 else (2 if bucket<80 else 3))

func _district_condition_paint(paint: Color,condition: int) -> Color:
	match condition:
		0: return paint.lightened(.08)
		1: return paint
		2: return paint.lerp(Color("#b4ab97"),.13)
		_: return paint.lerp(Color("#9e9281"),.30)

func _district_palette(seed_value: int) -> Color:
	# Reference photographs and Calzada video: warm chalk, cement, washed
	# colonial blues, mint, ochre and old rose. Dark saturated colors are accents.
	var colors := ["#d8d3c5","#d2c6ad","#c7bba4","#e0d9ca","#c8c6bc","#d9cdb8","#e2e0d5","#a5a49c","#b9b5ab","#aaa69c","#c1bfb6","#82a8c7","#8dbbc3","#a8c8d0","#a4bba5","#99c585","#d1b77d","#bca16b","#c49c91","#c1a8a0"]
	return Color(colors[posmod(seed_value,colors.size())])

func _district_inside(poly: PackedVector2Array,p: Vector3,t: Vector3,n: Vector3,half_width: float,half_depth: float) -> bool:
	for x in [-1.0,1.0]:
		for z in [-1.0,1.0]:
			var q := p+t*float(x)*half_width+n*float(z)*half_depth
			if not Geometry2D.is_point_in_polygon(Vector2(q.x,q.z),poly): return false
	return true

func _district_step(q: Vector3,n: Vector3,width: float,angle: float,steps: int,id: String) -> float:
	if steps<=0: return 0.0
	var reach := .27*float(steps)
	var first := q+n*.04
	var last := first+n*reach
	var shape := street_geometry.rect(first,last,width+.12)
	# Keep a clear metre to the carriageway, even at an oblique junction.
	var safety := street_geometry.rect(first,last+n*1.0,width+.18)
	for road_poly in street_geometry.near(street_geometry.road_index,safety):
		if not Geometry2D.intersect_polygons(safety,road_poly).is_empty(): return 0.0
	for other in geography.footprints_near(q,3.0):
		if String(other.id)!=id and not Geometry2D.intersect_polygons(shape,other.poly).is_empty(): return 0.0
	if _market_reserved(shape) or real_facades.reserved(shape): return 0.0
	for lot in _lots_near(q):
		if not Geometry2D.intersect_polygons(shape,_lot_polygon(lot)).is_empty(): return 0.0
	var concrete := _mat("old_stone",Color("#a5a095"))
	# Visual threshold steps; do not obstruct existing pedestrian physics.
	_cube(first+n*reach*.5+Vector3.UP*.075,Vector3(width+.12,.15,reach),concrete,angle)
	if steps==2:
		_cube(first+n*.135+Vector3.UP*.225,Vector3(width+.12,.15,.27),concrete,angle)
	return .15*float(steps)

# Find the actual wall at each bay after a polygon setback. A stepped
# frontage must not lose all its ground-floor doors just because its
# rear wall is not at the same depth as the first street-facing edge.
func _district_wall_point(poly: PackedVector2Array,p: Vector3,t: Vector3,n: Vector3,half_width: float,expected: float) -> Dictionary:
	var q := p+n*(expected+.045)
	if _wall_has_opening(poly,q,n) and _wall_has_opening(poly,q-t*half_width,n) and _wall_has_opening(poly,q+t*half_width,n):
		return {"p":q}
	var origin := Vector2(p.x,p.z)
	var normal2 := Vector2(n.x,n.z)
	var best := INF
	var result: Dictionary = {}
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		var axis := (b-a).normalized()
		if absf(axis.dot(Vector2(t.x,t.z)))<.96: continue
		var hit: Variant = Geometry2D.segment_intersects_segment(origin+normal2*.16,origin-normal2*3.2,a,b)
		if hit==null: continue
		var at := Vector3(hit.x,0,hit.y)+n*.045
		if not _wall_has_opening(poly,at,n) or not _wall_has_opening(poly,at-t*half_width,n) or not _wall_has_opening(poly,at+t*half_width,n): continue
		var distance := p.distance_squared_to(at)
		if distance<best:
			best = distance
			result = {"p":at}
	return result

# Stable family selection per footprint, independent of portal and ruin mix.
func _district_family(id: String,avenue: bool) -> String:
	var bucket := posmod(("architecture-family-v4:"+id).hash(),100)
	if avenue:
		if bucket<22: return "colonial"
		if bucket<55: return "republican"
		if bucket<70: return "deco"
		if bucket<85: return "modern"
		return "commercial"
	if bucket<40: return "popular"
	if bucket<63: return "colonial"
	if bucket<82: return "republican"
	if bucket<90: return "deco"
	return "modern"

func _district_projection_clear(p: Vector3,n: Vector3,width: float,depth: float) -> bool:
	var shape := street_geometry.rect(p+n*.02,p+n*depth,width)
	for road_poly in street_geometry.near(street_geometry.road_index,shape):
		if not Geometry2D.intersect_polygons(shape,road_poly).is_empty():
			district_quality.blocked_projections += 1
			return false
	for other in geography.footprints_near(p,width+depth+1.0):
		if not Geometry2D.intersect_polygons(shape,other.poly).is_empty():
			district_quality.blocked_projections += 1
			return false
	return true

func _district_lit_glass() -> StandardMaterial3D:
	if district_window_light==null:
		district_window_light = _mat("district_lit_window",Color("#596663"))
		district_window_light.roughness = .40
		district_window_light.metallic = .07
		district_window_light.emission = Color("#edc38b")
		district_window_light.emission_energy_multiplier = .62
		district_window_light.emission_enabled = district_windows_night
	return district_window_light

func update_district_windows(minutes: float) -> void:
	var night := minutes>=1140.0 or minutes<360.0
	district_windows_night = night
	# Restored compiled batches reference the same base material in mats.
	if mats.has("district_lit_window"):
		var glass: StandardMaterial3D = _district_lit_glass()
		glass.emission_enabled = night

func _district_joinery(q: Vector3,t: Vector3,n: Vector3,y: float,w: float,h: float,s: int,family: String,join: StandardMaterial3D,stone: StandardMaterial3D,iron: StandardMaterial3D,window: bool) -> void:
	var angle := atan2(n.x,n.z)
	var ornate := family in ["colonial","republican","deco"]
	var edge := .11 if ornate else .065
	var material := stone if ornate else join
	for side in [-1.0,1.0]:
		_cube(q+t*float(side)*(w*.5-edge*.5)+n*.065+Vector3.UP*y,Vector3(edge,h,.105),material,angle)
	_cube(q+n*.07+Vector3.UP*(y+h*.5-edge*.5),Vector3(w,edge,.12),material,angle)
	if not window: return
	_cube(q+n*.08+Vector3.UP*(y-h*.5+edge*.5),Vector3(w,edge,.13),material,angle)
	var glass := _district_lit_glass() if posmod(s,5)==0 else _mat("district_window_glass",Color("#41565a"))
	var board := _mat("district_window_board",Color("#8a7964"))
	match posmod(s,7):
		0,1:
			# Wooden or painted shutters with narrow slats.
			for side in [-1.0,1.0]:
				var p := q+t*float(side)*w*.24+n*.08
				_cube(p+Vector3.UP*y,Vector3(w*.40,h*.84,.045),join,angle)
				for k in range(5):
					_cube(p+n*.025+Vector3.UP*(y+h*(float(k)/5.0-.32)),Vector3(w*.34,.028,.025),iron,angle,false,true)
		2:
			# A closed leaf next to a dark opening suggests an open window.
			_cube(q-t*w*.23+n*.075+Vector3.UP*y,Vector3(w*.43,h*.85,.05),join,angle)
		3:
			_cube(q+n*.055+Vector3.UP*y,Vector3(w*.82,h*.82,.045),glass,angle)
			_cube(q+n*.09+Vector3.UP*y,Vector3(w*.82,.045,.045),join,angle)
		4:
			for k in range(5):
				_cube(q+t*(float(k)/4.0-.5)*w*.80+n*.12+Vector3.UP*y,Vector3(.033,h*.83,.035),iron,angle,false,true)
			_cube(q+n*.13+Vector3.UP*y,Vector3(w*.80,.035,.04),iron,angle,false,true)
		5:
			# Occasional boarded lower section, not a random solid window.
			_cube(q+n*.068+Vector3.UP*(y-h*.20),Vector3(w*.80,h*.38,.035),board,angle)
		_:
			_cube(q+n*.068+Vector3.UP*y,Vector3(.05,h*.84,.05),join,angle)
	if ornate:
		_cube(q+n*.08+Vector3.UP*(y+h*.5+.035),Vector3(w+.12,.075,.17),stone,angle)

func _district_balcony(q: Vector3,t: Vector3,n: Vector3,y: float,w: float,s: int,family: String,stone: StandardMaterial3D,iron: StandardMaterial3D) -> void:
	var angle := atan2(n.x,n.z)
	var width := w+.30
	_cube(q+n*.23+Vector3.UP*y,Vector3(width,.18,.46),stone,angle)
	# Some owners have enclosed the original balcony with light aluminum
	# frames and mismatched panels. Everything sits on its existing slab.
	if posmod(s,11)==0:
		var aluminum := _mat("district_enclosure_frame",Color("#a9aaa1"))
		var glass := _mat("district_enclosure_glass",Color("#667b7e"))
		var panel := _mat("district_enclosure_panel",Color("#b6bcad"))
		var height := 1.75
		_cube(q+n*.43+Vector3.UP*(y+.38),Vector3(width,.58,.06),panel,angle)
		for j in range(3):
			var p := q+t*(float(j)-1.0)*width/3.0+n*.43
			_cube(p+Vector3.UP*(y+1.13),Vector3(width/3.0-.045,.90,.04),glass,angle)
			_cube(p-t*width/6.0+Vector3.UP*(y+height*.5),Vector3(.055,height,.08),aluminum,angle)
		_cube(q+n*.40+Vector3.UP*(y+height),Vector3(width,.08,.15),aluminum,angle)
		for side in [-1.0,1.0]:
			_cube(q+t*float(side)*width*.48+n*.22+Vector3.UP*(y+.90),Vector3(.055,1.68,.42),glass,angle)
		return
	_cube(q+n*.45+Vector3.UP*(y+.86),Vector3(width,.065,.06),iron,angle)
	for k in range(7):
		var p := q+t*(float(k)/6.0-.5)*width*.94+n*.45
		_cube(p+Vector3.UP*(y+.48),Vector3(.035,.75,.035),iron,angle,false,true)
		if family in ["colonial","republican"] and k%2==1:
			_cube(p+Vector3.UP*(y+.53),Vector3(.11,.13,.035),iron,angle,false,true)
	for side in [-1.0,1.0]:
		var p := q+t*float(side)*width*.47+n*.25
		_cube(p+Vector3.UP*(y+.86),Vector3(.05,.06,.39),iron,angle)
		_cube(p+Vector3.UP*(y-.18),Vector3(.15,.24,.30),stone,angle,false,true)
	if posmod(s,5)==0:
		var cloth := _mat("district_laundry_"+str(posmod(s,3)),[Color("#d6cfc0"),Color("#9db4bd"),Color("#b3867a")][posmod(s,3)])
		_cube(q+t*w*.20+n*.455+Vector3.UP*(y+.58),Vector3(.39,.50,.025),cloth,angle,false,true)
	elif posmod(s,5)==1:
		var pot := _mat("district_pot",Color("#98604a"))
		var leaves := _mat("district_leaves",Color("#526943"))
		_cube(q+t*w*.25+n*.23+Vector3.UP*(y+.20),Vector3(.22,.22,.20),pot,angle,false,true)
		_cube(q+t*w*.25+n*.23+Vector3.UP*(y+.39),Vector3(.28,.22,.25),leaves,angle,false,true)

func _district_awning(q: Vector3,t: Vector3,n: Vector3,w: float,y: float,s: int) -> void:
	var angle := atan2(n.x,n.z)
	var cloth := _mat("district_awning_"+str(posmod(s,3)),[Color("#50736e"),Color("#507d92"),Color("#9e6f51")][posmod(s,3)])
	var ivory := _mat("district_awning_ivory",Color("#c8c3b0"))
	# Short canvas canopy seated into the wall, above walking clearance.
	for k in range(7):
		var p := q+t*((float(k)+.5)/7.0-.5)*w
		var mat := cloth if k%2==0 else ivory
		_cube(p+n*.21+Vector3.UP*y,Vector3(w/7.0+.006,.09,.42),mat,angle)
		_cube(p+n*.42+Vector3.UP*(y-.08),Vector3(w/7.0+.006,.15,.045),mat,angle)

func _district_ac(q: Vector3,n: Vector3,y: float,angle: float) -> void:
	var housing := _mat("district_ac",Color("#b3b5ae"))
	var vent := _mat("district_ac_vent",Color("#747b77"))
	_cube(q+n*.12+Vector3.UP*y,Vector3(.48,.32,.25),housing,angle,false,true)
	for k in range(4):
		_cube(q+n*.255+Vector3.UP*(y-.09+float(k)*.055),Vector3(.36,.023,.025),vent,angle,false,true)

func _district_weather(poly: PackedVector2Array,q: Vector3,t: Vector3,n: Vector3,y: float,w: float,bay: float,s: int,seed_value: int,condition: int) -> void:
	if condition==0 or posmod(s,6)>(1+condition): return
	var angle := atan2(n.x,n.z)
	var paint := _district_palette(seed_value)
	var grime_color := paint.lerp(Color("#70695d"),.12+float(condition)*.10)
	var repair := _mat("district_damp_"+grime_color.to_html(false),grime_color)
	var spot := q+t*minf(bay*.38,w*.5+.22)
	if not _wall_has_opening(poly,spot,n): return
	# Narrow water runs follow gravity; no repeated high-contrast mottling.
	for k in range(2):
		var p := spot+t*(float(k)*.055-.025)
		if not _wall_has_opening(poly,p,n): continue
		var height := .20+float(posmod(s+k*7,5))*.10*float(condition)
		_cube(p-n*.025+Vector3.UP*(y-height*.5),Vector3(.04,height,.04),repair,angle,false,true)
	if condition>=2 and posmod(s,4)==0:
		var cement := _mat("district_exposed_plaster",Color("#a59a87"))
		var brick := _mat("district_exposed_brick",Color("#99745d"))
		for k in range(3):
			var patch := spot+t*(float(k)-1.0)*.065
			if not _wall_has_opening(poly,patch,n): continue
			var ph := .10+float(posmod(s+k*3,4))*.055
			_cube(patch-n*.032+Vector3.UP*(y-.10-float(k)*.035),Vector3(.12,ph,.025),cement,angle,false,true)
			if condition==3:
				_cube(patch-n*.016+Vector3.UP*(y-.13-float(k)*.035),Vector3(.07,.045,.015),brick,angle,false,true)

func _district_roof_details(poly: PackedVector2Array,center: Vector3,h: float,seed_value: int,family: String) -> void:
	if h<2.8 or h>16.0: return
	var parapet := _mat("district_parapet_"+str(posmod(seed_value,20)),_district_palette(seed_value).darkened(.08))
	for e in range(poly.size()):
		var a := Vector3(poly[e].x,h,poly[e].y)
		var b := Vector3(poly[(e+1)%poly.size()].x,h,poly[(e+1)%poly.size()].y)
		var length := a.distance_to(b)
		if length<1.2: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var mid := (a+b)*.5
		var probe := mid+n*.10
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		var p := mid-n*.16
		if not _district_inside(poly,p,t,n,(length-.42)*.5,.10): continue
		var rise := .42 if family=="modern" else (.68 if family=="republican" else .50)
		_cube(p+Vector3.UP*rise*.5,Vector3(length-.42,rise,.20),parapet,atan2(n.x,n.z))
	var p := Vector3(center.x,h,center.z)
	if not _district_inside(poly,p,Vector3.RIGHT,Vector3.BACK,1.1,1.1): return
	if seed_value%7==0 and _district_inside(poly,p,Vector3.RIGHT,Vector3.BACK,1.35,1.10):
		var wall := _mat("mapped_wall_roof_annex_"+str(posmod(seed_value,20)),_district_palette(seed_value).darkened(.09))
		var lid := _mat("district_roof_annex_lid",Color("#98958a"))
		_cube(p+Vector3.UP*1.06,Vector3(2.40,2.12,1.90),wall,0.0,false,true)
		_cube(p+Vector3.UP*2.14,Vector3(2.62,.16,2.12),lid,0.0,false,true)
		_cube(p+Vector3(0,1.02,.965),Vector3(.66,1.86,.035),_mat("district_roof_door",Color("#54554b")),0.0,false,true)
		return
	if seed_value%3==0:
		_havana_roof_cistern(poly,center,h)
	elif seed_value%3==1:
		var tank := _mat("district_roof_blue",Color("#365e91"))
		var stand := _mat("district_roof_stand",Color("#99968c"))
		_cube(p+Vector3.UP*.12,Vector3(1.10,.24,.90),stand,0.0,false,true)
		_cube(p+Vector3.UP*.62,Vector3(.82,.76,.72),tank,0.0,false,true)
		_cube(p+Vector3.UP*1.03,Vector3(.86,.08,.76),tank,0.0,false,true)
	if seed_value%4==0:
		var aerial := _mat("district_aerial",Color("#666a66"))
		var at := p+Vector3(.55,0,.55)
		_cube(at+Vector3.UP*.75,Vector3(.05,1.5,.05),aerial,0.0,false,true)
		_cube(at+Vector3.UP*1.42,Vector3(.90,.045,.045),aerial,0.0,false,true)
		for k in range(3):
			_cube(at+Vector3((float(k)-1.0)*.30,1.42,0),Vector3(.045,.045,.48),aerial,0.0,false,true)

# Real shallow wall cavities: a decorative recess is not an accessible
# interior. Keep the canonical collision surface for closed dwellings.
func _district_shop_display(q: Vector3,t: Vector3,n: Vector3,w: float,lift: float,_h: float,s: int) -> void:
	var angle := atan2(n.x,n.z)
	var timber := _mat("district_shop_counter",Color("#8b7560"))
	var shelf := _mat("district_shop_shelf",Color("#b9ae97"))
	var goods := _mat("district_shop_goods_"+str(posmod(s,3)),[Color("#b69b60"),Color("#82977e"),Color("#a27c68")][posmod(s,3)])
	_cube(q+n*.22+Vector3.UP*(lift+.47),Vector3(w*.76,.90,.22),timber,angle)
	for k in range(2):
		var y := lift+1.30+float(k)*.38
		_cube(q+n*.10+Vector3.UP*y,Vector3(w*.82,.065,.16),shelf,angle)
		for j in range(3):
			_cube(q+t*(float(j)-1.0)*w*.22+n*.13+Vector3.UP*(y+.12),Vector3(w*.13,.17,.12),goods,angle,false,true)
	district_quality.shops += 1

func _district_recess(poly: PackedVector2Array,q: Vector3,t: Vector3,n: Vector3,w: float,y0: float,y1: float,depth: float,holes: Array) -> Vector3:
	var wall_at := q-n*.045
	if w<.55 or y1-y0<.6:
		return q
	for side in [-.5,0.0,.5]:
		var inside := wall_at+t*w*float(side)-n*(depth+.035)
		if not Geometry2D.is_point_in_polygon(Vector2(inside.x,inside.z),poly):
			district_quality.recess_fallbacks += 1
			return q
	# Locate a single supporting edge; openings never cross a corner.
	for e in range(poly.size()):
		var a := Vector3(poly[e].x,0,poly[e].y)
		var b := Vector3(poly[(e+1)%poly.size()].x,0,poly[(e+1)%poly.size()].y)
		var axis := (b-a).normalized()
		if absf(axis.dot(t))<.995: continue
		var u := (wall_at-a).dot(axis)
		if (a+axis*u).distance_to(wall_at)>.065 or u-w*.5<.04 or u+w*.5>a.distance_to(b)-.04: continue
		var rect := Rect2(u-w*.5,y0,w,y1-y0)
		for old in holes:
			if int(old.edge)==e and rect.intersects(old.rect):
				district_quality.recess_fallbacks += 1
				return q
		holes.append({"edge":e,"rect":rect,"depth":depth,"normal":n})
		district_quality.recesses += 1
		return q-n*depth
	district_quality.recess_fallbacks += 1
	return q

func _district_quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3) -> void:
	for p in [a,b,c,a,c,d]:
		st.set_normal(n)
		st.add_vertex(p)

func _district_recess_extrude(poly: PackedVector2Array,bottom: float,top: float,mat: StandardMaterial3D,tile: Vector2i,holes: Array) -> bool:
	if holes.is_empty(): return _extrude(poly,bottom,top,mat,tile)
	var geometry := _extrusion_geometry(poly,bottom,top)
	var vertices: PackedVector3Array = geometry.vertices
	var normals: PackedVector3Array = geometry.normals
	if vertices.is_empty(): return false
	mat = _textured(mat,Vector3(float(tile.x)*96.0+48.0,0,float(tile.y)*96.0+48.0))
	var paint := _palette_paint(mat)
	mat = paint.material
	var key := str(tile)+":"+str(mat.get_instance_id())
	if not map_surfaces.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(mat)
		map_surfaces[key] = surface
	var st: SurfaceTool = map_surfaces[key]
	st.set_color(paint.color)
	var roof_count := normals.size()-poly.size()*2
	for i in range(roof_count):
		for j in range(3):
			st.set_normal(normals[i])
			st.add_vertex(vertices[i*3+j])
	for e in range(poly.size()):
		var a := Vector3(poly[e].x,0,poly[e].y)
		var b := Vector3(poly[(e+1)%poly.size()].x,0,poly[(e+1)%poly.size()].y)
		var t := (b-a).normalized()
		var length := a.distance_to(b)
		var n: Vector3 = normals[roof_count+e*2]
		var cuts: Array = []
		var xs: Array[float] = [0.0,length]
		for hole in holes:
			if int(hole.edge)!=e: continue
			var rect: Rect2 = hole.rect
			if rect.position.y<bottom-.001 or rect.end.y>top+.001: continue
			cuts.append(hole)
			xs.append(rect.position.x)
			xs.append(rect.end.x)
		xs.sort()
		for i in range(xs.size()-1):
			var left := xs[i]
			var right := xs[i+1]
			if right-left<.0001: continue
			var ys: Array[float] = [bottom,top]
			var active: Array = []
			for hole in cuts:
				var rect: Rect2 = hole.rect
				if (left+right)*.5>rect.position.x and (left+right)*.5<rect.end.x:
					ys.append(rect.position.y)
					ys.append(rect.end.y)
					active.append(rect)
			ys.sort()
			for j in range(ys.size()-1):
				var low := ys[j]
				var high := ys[j+1]
				if high-low<.0001: continue
				var skip := false
				for rect in active:
					if (low+high)*.5>rect.position.y and (low+high)*.5<rect.end.y: skip = true
				if skip: continue
				_district_quad(st,a+t*left+Vector3.UP*low,a+t*left+Vector3.UP*high,a+t*right+Vector3.UP*high,a+t*right+Vector3.UP*low,n)
		for hole in cuts:
			var rect: Rect2 = hole.rect
			var inward: Vector3 = -Vector3(hole.normal)*float(hole.depth)
			var p0 := a+t*rect.position.x+Vector3.UP*rect.position.y
			var p1 := a+t*rect.end.x+Vector3.UP*rect.position.y
			var p2 := a+t*rect.end.x+Vector3.UP*rect.end.y
			var p3 := a+t*rect.position.x+Vector3.UP*rect.end.y
			_district_quad(st,p0,p0+inward,p3+inward,p3,t)
			_district_quad(st,p1,p2,p2+inward,p1+inward,-t)
			_district_quad(st,p0,p1,p1+inward,p0+inward,Vector3.UP)
			_district_quad(st,p3,p3+inward,p2+inward,p2,Vector3.DOWN)
			_district_quad(st,p0+inward,p3+inward,p2+inward,p1+inward,Vector3(hole.normal))
	# Full solid collision: these are visual niches, not enterable buildings.
	if not map_collision.has(tile): map_collision[tile] = []
	map_collision[tile].append_array(Array(vertices))
	return true

func _district_front(face: Dictionary,ground: PackedVector2Array,upper: PackedVector2Array,h: float,ground_offset: float,upper_offset: float,ceiling: float,seed_value: int,id: String,covered: bool,family: String,ground_holes: Array,upper_holes: Array,condition: int) -> void:
	var a: Vector3 = face.a
	var b: Vector3 = face.b
	var n: Vector3 = face.normal
	var t := (b-a).normalized()
	var length := a.distance_to(b)
	if length<1.55: return
	var angle := atan2(n.x,n.z)
	var rhythm := 2.65 if family=="popular" else (3.65 if family=="modern" or family=="commercial" else 3.15)
	var count := maxi(1,roundi(length/(rhythm+float(posmod(seed_value,4))*.12)))
	var step := length/float(count)
	var stone := _mat("facade_trim",Color("#c5baa5"))
	var iron := _mat("facade_iron",Color("#393d3a"))
	var dark := _mat("facade_shadow",Color("#414b4a"))
	var joinery := ["#466759","#70483a","#416875","#a5a29a","#557278","#493d36","#8e9694","#80534a"]
	var visible_bays := 0
	var interior := bool(face.get("interior",false))
	var nearby: Array = geography.footprints_near(Vector3(face.mid),length*.5+13.0) if interior else []
	district_quality.fronts += 1
	for i in range(count):
		var s := posmod(seed_value+i*17,997)
		var p := a+t*(float(i)+.5)*step
		var gap := _havana_gap(p,n,id,nearby) if interior else {"width":12.0,"id":""}
		if interior and float(gap.width)<1.15: continue
		if interior: s = posmod(s+hash(Vector3(face.mid)),997)
		var q := p+n*(ground_offset+.045)
		var w := minf(step*(.68 if family in ["modern","commercial"] else .52),2.15 if family in ["modern","commercial"] else 1.48)
		var door_h := minf(2.85 if family in ["colonial","republican","deco"] else 2.45,ceiling-.25)
		var kind := posmod(s,joinery.size())
		var join := _mat("district_joinery_"+str(kind),Color(joinery[kind]))
		var window_only := i>0 and posmod(s,4)==0 and not bool(face.get("corner",false))
		var ground_bay := _district_wall_point(ground,p,t,n,w*.5,ground_offset)
		if ground_bay.is_empty() and w>.75:
			w *= .70
			ground_bay = _district_wall_point(ground,p,t,n,w*.5,ground_offset)
		if not ground_bay.is_empty(): q = ground_bay.p
		if door_h>1.85 and not ground_bay.is_empty():
			visible_bays += 1
			var exterior := q
			if window_only:
				q = _district_recess(ground,q,t,n,w,1.075,2.225,.19,ground_holes)
				_cube(q+Vector3.UP*1.65,Vector3(w,1.15,.08),dark,angle)
				_cube(q+n*.07+Vector3.UP*1.65,Vector3(.07,1.15,.07),join,angle)
				for bar in [-.30,0.0,.30]:
					_cube(q+t*w*float(bar)+n*.12+Vector3.UP*1.65,Vector3(.035,1.18,.04),iron,angle)
				_cube(q+n*.09+Vector3.UP*1.04,Vector3(w+.16,.12,.18),stone,angle)
				_district_joinery(q,t,n,1.65,w,1.15,s,family,join,stone,iron,true)
				q = exterior
			else:
				var garage := not interior and step>3.2 and (posmod(s,6)==0 or (family=="commercial" and posmod(s,3)==0))
				# Garages have wider steel shutters, but only where the bay fits.
				if garage:
					var wider := minf(step*.72,2.45)
					if _wall_has_opening(ground,q-t*wider*.5,n) and _wall_has_opening(ground,q+t*wider*.5,n): w = wider
				var lift := 0.0
				if not interior and not covered and not garage and posmod(s,5)<3:
					lift = _district_step(q,n,w,angle,1+posmod(s,2),id)
				door_h = minf(door_h,ceiling-.20-lift)
				var display_shop := family=="commercial" and not garage and posmod(s,5)==0 and door_h>2.15
				q = _district_recess(ground,q,t,n,w,lift,lift+door_h,.55 if display_shop else .18,ground_holes)
				var recessed_shop := display_shop and q.distance_to(exterior)>.35
				_cube(q+Vector3.UP*(lift+door_h*.5),Vector3(w,door_h,.075),dark if recessed_shop else join,angle)
				_register_npc_door(exterior+n*.07,n,"shop" if family=="commercial" else "home",w)
				if recessed_shop:
					_district_shop_display(q,t,n,w,lift,door_h,s)
				elif garage:
					for k in range(7):
						_cube(q+n*.05+Vector3.UP*(.28+float(k)*.25),Vector3(w*.94,.035,.035),iron,angle)
				elif absf(door_h-2.45)<.12 and lift==0.0:
					_havana_door_detail(q,t,n,w,angle,kind,i,join,iron)
				else:
					_cube(q+n*.055+Vector3.UP*(lift+door_h*.56),Vector3(w*.72,door_h*.27,.028),dark,angle)
				_cube(q+n*.06+Vector3.UP*(lift+door_h+.08),Vector3(w+.18,.13,.15),stone,angle)
				_district_joinery(q,t,n,lift+door_h*.5,w,door_h,s,family,join,stone,iron,false)
				q = exterior
				if family=="commercial" and not covered and posmod(s,4)==0 and ceiling>=3.05 and w+.18<step and _district_projection_clear(q,n,w+.18,.45):
					_district_awning(q,t,n,w+.15,ceiling-.14,s)
				if not garage and posmod(s,4)==0:
					var number_at := q+t*(w*.5+.15)
					if _wall_has_opening(ground,number_at,n):
						_cube(number_at+n*.034+Vector3.UP*1.68,Vector3(.16,.11,.035),iron,angle,false,true)
						_cube(number_at+n*.056+Vector3.UP*1.68,Vector3(.085,.025,.012),stone,angle,false,true)
			# Repairs sit next to, not across, the opening.
			var patch_pos := q+t*minf(step*.36,w*.5+.28)
			if condition>=2 and posmod(s,3)!=0 and _wall_has_opening(ground,patch_pos,n):
				var repair := _mat("plaster_repair_"+str(posmod(s,4)),[Color("#968d7b"),Color("#b7a898"),Color("#c6c0b2"),Color("#a89b83")][posmod(s,4)])
				_cube(patch_pos+n*.012+Vector3.UP*(.45+float(posmod(s,3))*.28),Vector3(minf(.26,step*.12),.22+float(posmod(s,4))*.12,.025),repair,angle, false,true)
		if interior: _havana_gap_life(p,t,n,step,gap,s,id)
		var remaining := h-ceiling
		var floors := clampi(roundi(remaining/3.1),0,24)
		if remaining<2.25 or floors==0: continue
		var fh := remaining/float(floors)
		var upper_bay := _district_wall_point(upper,p,t,n,w*.5,upper_offset)
		if upper_bay.is_empty() and w>.75:
			w *= .70
			upper_bay = _district_wall_point(upper,p,t,n,w*.5,upper_offset)
		if upper_bay.is_empty(): continue
		var top_q: Vector3 = upper_bay.p
		for level in range(floors):
			var y := ceiling+(float(level)+.5)*fh
			var wh := minf(2.45 if family in ["colonial","republican","deco"] else 1.85,fh*.72 if family in ["colonial","republican"] else fh*.60)
			visible_bays += 1
			var inset := _district_recess(upper,top_q,t,n,w,y-wh*.5,y+wh*.5,.21,upper_holes)
			_cube(inset+Vector3.UP*y,Vector3(w,wh,.08),_district_lit_glass() if posmod(s+level,13)==0 else dark,angle)
			_cube(inset+n*.065+Vector3.UP*y,Vector3(.055,wh,.075),join,angle)
			_district_joinery(inset,t,n,y,w,wh,s+level,family,join,stone,iron,true)
			var balcony := (not interior or float(gap.width)>=2.6) and (bool(face.get("corner",false)) or posmod(s+level,3)==0 or (covered and posmod(s+level,5)<3)) and level<4
			if balcony and w+.35<step and _district_projection_clear(top_q,n,w+.30,.52):
				_district_balcony(top_q,t,n,y-wh*.5,w,s+level,family,stone,iron)
			elif posmod(s+level,9)==0 and level<4:
				var unit_at := top_q+t*(w*.5+.28)
				if _wall_has_opening(upper,unit_at,n) and _wall_has_opening(upper,unit_at+t*.25,n) and _district_projection_clear(unit_at,n,.50,.29):
					_district_ac(unit_at,n,y-wh*.38,angle)
			_district_weather(upper,top_q,t,n,y-wh*.5,w,step,s+level,seed_value,condition)
	if visible_bays==0 and length>=5.0:
		district_quality.blank_fronts += 1
		if district_quality_examples.size()<40: district_quality_examples.append(id+" | fachada "+str(snappedf(length,.1))+" m sin vanos")
	# Keep cornices short of shared corners; no detached roofs or billboard walls.
	# Per-bay cornices follow stepped boundaries, not a detached straight beam.
	for i in range(count):
		var p := a+t*(float(i)+.5)*step
		if interior and float(_havana_gap(p,n,id,nearby).width)<1.15: continue
		var span := step-.16
		if span<.50: continue
		var hit := _district_wall_point(upper,p,t,n,span*.5,upper_offset)
		if hit.is_empty(): continue
		var at: Vector3 = hit.p
		var ornate := family in ["colonial","republican","deco"]
		_cube(at+n*.045+Vector3.UP*(h-.13),Vector3(span,.22,.20),stone,angle)
		if ornate:
			_cube(at+n*.11+Vector3.UP*(h-.31),Vector3(span,.09,.24),stone,angle)
			_cube(at+n*.04+Vector3.UP*(h-.46),Vector3(span,.11,.16),stone,angle)
		var floors := clampi(roundi((h-ceiling)/3.1),0,24)
		if floors>0 and h-ceiling>=2.25 and family!="popular":
			for level in range(floors):
				var line_y := ceiling+float(level)*(h-ceiling)/float(floors)
				_cube(at+n*.045+Vector3.UP*(line_y+.10),Vector3(span,.14,.18),stone,angle)
		if ornate and posmod(seed_value+i,3)!=0:
			var pilaster := at+t*(span*.5-.12)
			if _wall_has_opening(upper,pilaster,n) and h-ceiling>2.25:
				_cube(pilaster+n*.035+Vector3.UP*((h+ceiling)*.5),Vector3(.15,h-ceiling-.45,.14),stone,angle)


func _district_round_band(p: Vector3,mat: StandardMaterial3D) -> void:
	var tile := Vector2i(floori(p.x/96.0),floori(p.z/96.0))
	var origin := Vector3(float(tile.x)*96.0,0,float(tile.y)*96.0)
	var key := str(tile)+":"+str(mat.get_instance_id())
	if not monte_columns.has(key):
		monte_columns[key] = {"origin":origin,"material":mat,"transforms":[]}
	monte_columns[key].transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(.356,.94,.356)),p+Vector3.UP*.80-origin))

# High-rise classification is city-wide and never based on street name.
# Explicit levels take precedence; an unknown height cannot invent a tower.
func _district_tower_levels(tags: Dictionary,h: float,source: String) -> int:
	var raw := String(tags.get("building:levels","")).strip_edges()
	if raw.is_valid_float():
		var count := float(raw)
		if is_finite(count) and count>=1.0 and count<=90.0: return roundi(count)
	if source=="height": return clampi(roundi(h/3.25),1,90)
	return 0

# A separate family of apartment towers inspired by Torres de Tejas.
# Preserve the footprint and measured height; detail every exterior edge,
# including rear and side walls that do not qualify as street frontages.
func _district_tower(fp: Dictionary,tile: Vector2i,h: float,source: String,levels: int,front: Dictionary) -> bool:
	var poly: PackedVector2Array = fp.poly
	if levels<=10 or h<=0.0 or Geometry2D.triangulate_polygon(poly).is_empty(): return false
	var id := String(fp.id)
	var variant := posmod(("tower-style:"+id).hash(),3)
	var palette := [Color("#c6c5b9"),Color("#b1b9b4"),Color("#c8bca8")]
	var concrete := _mat("mapped_wall_tower_"+str(variant),palette[variant])
	var band := _mat("tower_band_"+str(variant),palette[variant].darkened(.13))
	var glass := _mat("tower_glass",Color("#435054"))
	var glass_alt := _mat("tower_glass_alt",Color("#58676a"))
	var base_mat := _mat("tower_base_"+str(variant),palette[variant].darkened(.24))
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED
	base_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var step := h/float(levels)
	# Keep a real walkable arcade when the site already fronts a calzada.
	var lower := poly
	var portal_depth := 0.0
	if not front.is_empty() and _district_calzada(front.road) and step>=2.75:
		for d in [2.55,2.15,1.65]:
			var cut := _district_cut(poly,front,float(d))
			if cut.is_empty(): continue
			lower = cut
			portal_depth = float(d)
			break
	if not _extrude(lower,0.0,step,base_mat,tile): return false
	if not _extrude(poly,step,h,concrete,tile): return false
	for e in range(poly.size()):
		var a := Vector3(poly[e].x,0,poly[e].y)
		var b := Vector3(poly[(e+1)%poly.size()].x,0,poly[(e+1)%poly.size()].y)
		var width := a.distance_to(b)
		if width<.80: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var mid := (a+b)*.5
		var probe := mid+n*.10
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		var angle := atan2(n.x,n.z)
		var bay_count := maxi(1,ceili(width/4.2))
		var bay := width/float(bay_count)
		for floor in range(1,levels):
			var y := (float(floor)+.55)*step
			# Horizontal window ribbons are the dominant Tejas motif.
			for j in range(bay_count):
				var p := a+t*(float(j)+.5)*bay
				var w := bay*(.85 if variant!=2 else .69)
				var hit := _district_wall_point(poly,p,t,n,w*.5,0.0)
				if hit.is_empty(): continue
				var at: Vector3 = hit.p
				_cube(at+n*.055+Vector3.UP*y,Vector3(w,step*.39,.13),glass_alt if posmod(floor+j,7)==0 else glass,angle)
				if w>1.35:
					_cube(at+n*.13+Vector3.UP*y,Vector3(.075,step*.39,.08),band,angle)
			if width>=2.0:
				_cube(mid+n*.10+Vector3.UP*(float(floor)*step+.13),Vector3(width-.10,.22,.20),band,angle)
		# Separate ground-floor entrances from apartment window ribbons.
		for j in range(bay_count):
			var p := a+t*(float(j)+.5)*bay
			var w := minf(bay*.68,2.4)
			var hit := _district_wall_point(lower,p,t,n,w*.5,0.0)
			if hit.is_empty(): continue
			var at: Vector3 = hit.p
			_cube(at+n*.04+Vector3.UP*(step*.48),Vector3(w,step*.70,.10),glass,angle)
			_cube(at+n*.10+Vector3.UP*(step*.48),Vector3(.09,step*.70,.08),band,angle)
	if portal_depth>0.0:
		var a: Vector3 = front.a
		var b: Vector3 = front.b
		var n: Vector3 = front.normal
		var t := (b-a).normalized()
		var length := a.distance_to(b)
		var columns := maxi(2,roundi(length/3.7)+1)
		for j in range(columns):
			var p := a+t*(.45+(length-.90)*float(j)/float(columns-1))-n*.40
			if _district_inside(poly,p,t,n,.28,.28):
				_cube(p+Vector3.UP*step*.5,Vector3(.48,step,.48),concrete,atan2(n.x,n.z),true)
		var strip := street_geometry.rect(a-n*portal_depth*.5,b-n*portal_depth*.5,portal_depth-.04)
		for piece in Geometry2D.intersect_polygons(strip,poly):
			_draw_street_polygon(piece,.072,band,"tower_portal")
	var known: Array = geographic_by_building.get(id,[])
	if not front.is_empty():
		var used: Array = []
		for place in known:
			_geo_facade(place,front,portal_depth>0.0,portal_depth,lower,used)
	mapped_buildings += 1
	height_sources[source] = int(height_sources.get(source,0))+1
	kept_footprints.append(fp)
	editable_buildings[id] = {"poly":poly,"center":fp.center,"height":h,"height_source":source,"name":String(fp.tags.get("name","Edificio")),"protected":not known.is_empty(),"front":front,"district_profile":"tower","tower_levels":levels}
	return true

func _district_estimated_side_height(id: String) -> float:
	var bucket := posmod(("side-levels-v3:"+id).hash(),100)
	return 3.35 if bucket<35 else (6.55 if bucket<75 else 9.75)

func _district_estimated_calzada_height(id: String) -> float:
	var bucket := posmod(("calzada-levels:"+id).hash(),100)
	return 4.05 if bucket<7 else (7.35 if bucket<58 else (10.55 if bucket<96 else 13.75))

# Ruins are masonry shells, not a shortened solid extrusion. Real openings
# reveal the empty interior; every surviving upper pier rests on a lower pier.
func _district_ruin_shell(poly: PackedVector2Array,h: float,seed_value: int) -> void:
	var tones := ["#ad9878","#a7a095","#c5b798","#9c8978","#b2a38e"]
	var tone_index := posmod(seed_value,tones.size())
	var masonry := _mat("mapped_wall_ruin_"+str(tone_index),Color(tones[tone_index]))
	var trim := _mat("ruin_cornice",Color("#8f8577"))
	var exposed := _mat("ruin_exposed_brick",Color("#9b6951"))
	var iron := _mat("ruin_iron",Color("#514a43"))
	var stone := _mat("ruin_rubble",Color("#a9a094"))
	var floors := clampi(roundi(h/3.35),2,4)
	var floor_height := clampf(h/float(floors),2.65,3.65)
	for e in range(poly.size()):
		var a := Vector3(poly[e].x,0,poly[e].y)
		var b := Vector3(poly[(e+1)%poly.size()].x,0,poly[(e+1)%poly.size()].y)
		var length := a.distance_to(b)
		if length<.65: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var mid := (a+b)*.5
		var check := mid+n*.12
		if Geometry2D.is_point_in_polygon(Vector2(check.x,check.z),poly): n = -n
		var angle := atan2(n.x,n.z)
		var bays := maxi(1,ceili(length/3.15))
		var bay_width := length/float(bays)
		for j in range(bays):
			var s := posmod(seed_value+e*31+j*17,997)
			var p := a+t*(float(j)+.5)*bay_width-n*.22
			var width := bay_width-.07
			if width<.50 or not _district_inside(poly,p,t,n,width*.5,.15): continue
			var surviving := floors
			if posmod(s,7)<2: surviving = maxi(1,floors-1)
			if posmod(s,13)==0: surviving = 1
			var pier := minf(.55,width*.26)
			var opening := width-2.0*pier
			if opening<.48:
				_cube(p+Vector3.UP*(floor_height*.5),Vector3(width,floor_height,.30),masonry,angle,true)
				continue
			for level in range(surviving):
				var base_y := float(level)*floor_height
				for side in [-1.0,1.0]:
					var post := p+t*float(side)*(width-pier)*.5
					_cube(post+Vector3.UP*(base_y+floor_height*.5),Vector3(pier,floor_height,.30),masonry,angle,true)
				# Ground floor has door voids and occasional low window sills.
				var sill := .10 if level==0 else .72
				if level==0 and posmod(s,4)==0: sill = .70
				var head := .48 if level==0 else .55
				_cube(p+Vector3.UP*(base_y+sill*.5),Vector3(opening+.02,sill,.30),masonry,angle,true)
				_cube(p+Vector3.UP*(base_y+floor_height-head*.5),Vector3(opening+.02,head,.30),masonry,angle,true)
				if level>0:
					_cube(p+Vector3.UP*(base_y+.63),Vector3(opening+.12,.15,.38),trim,angle)
					if posmod(s+level,4)==0:
						var rail := p+n*.13
						for k in range(3):
							_cube(rail+t*(float(k)-1.0)*opening*.29+Vector3.UP*(base_y+1.04),Vector3(.035,.61,.04),iron,angle)
						_cube(rail+Vector3.UP*(base_y+1.34),Vector3(opening*.82,.045,.05),iron,angle)
				if posmod(s+level,3)==0:
					var scar := p+t*(width-pier)*.5+n*.155
					_cube(scar+Vector3.UP*(base_y+floor_height*.62),Vector3(pier*.60,.48,.022),exposed,angle,false,true)
			# Broken parapet on top of standing masonry, never unsupported blocks.
			if posmod(s,3)!=0:
				var rise := .20+float(posmod(s,5))*.13
				var crest := p+t*(width-pier)*.5
				_cube(crest+Vector3.UP*(float(surviving)*floor_height+rise*.5),Vector3(pier*.88,rise,.28),exposed,angle,true)
			# Rubble behind the original facade. Keep fragments small and
			# ensure the rotated pieces remain within the original parcel.
			for k in range(3):
				var q := p-n*(.60+float(k)*.38)+t*(float(posmod(s+k*7,5))-2.0)*width*.10
				if not _district_inside(poly,q,t,n,.42,.42): continue
				var rh := .12+float(posmod(s+k*11,4))*.09
				_cube(q+Vector3.UP*(rh*.5),Vector3(.38+float(k)*.08,rh,.33),stone if k!=1 else exposed,angle+float(posmod(s+k,7))*.18)
	# No continuous roof is placed on a collapsed shell.

# Add adjacent, aligned street-facing pieces missed by road sampling.
# Do not invent a wall or decorate an enclosed party wall.
func _district_complete_faces(poly: PackedVector2Array,faces: Array) -> Array:
	var result := faces.duplicate()
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		if a.distance_to(b)<1.55: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var mid := (a+b)*.5
		var probe := mid+n*.10
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		var candidate := {"a":a,"b":b,"mid":mid,"normal":n}
		var exists := false
		for old in result:
			if _same_wall(candidate,old): exists = true
		if exists: continue
		for old in faces:
			var on: Vector3 = old.normal
			var om: Vector3 = old.mid
			var oa: Vector3 = old.a
			var ob: Vector3 = old.b
			if n.dot(on)<.94 or absf((mid-om).dot(n))>1.5: continue
			if minf(minf(a.distance_to(oa),a.distance_to(ob)),minf(b.distance_to(oa),b.distance_to(ob)))>2.0: continue
			if not _wall_has_opening(poly,mid+n*.045,n): continue
			candidate["road"] = old.road
			candidate["score"] = float(old.get("score",12.0))+1.0
			result.append(candidate)
			break
		if not exists and not result.has(candidate):
			# Chamfered or curved corners are represented by actual short
			# polygon edges connecting two different street fronts.
			var neighbours: Array = []
			for old in faces:
				var oa: Vector3 = old.a
				var ob: Vector3 = old.b
				var distance := minf(minf(a.distance_to(oa),a.distance_to(ob)),minf(b.distance_to(oa),b.distance_to(ob)))
				if distance<.24: neighbours.append(old)
			if neighbours.size()>=2:
				var f0: Dictionary = neighbours[0]
				var f1: Dictionary = neighbours[1]
				var n0: Vector3 = f0.normal
				var n1: Vector3 = f1.normal
				if absf(n0.dot(n1))<.85 and n.dot(n0)>.15 and n.dot(n1)>.15 and _wall_has_opening(poly,mid+n*.045,n):
					candidate["road"] = f0.road
					candidate["score"] = maxf(float(f0.get("score",12.0)),float(f1.get("score",12.0)))+2.0
					candidate["corner"] = true
					result.append(candidate)
					district_quality.corner_faces += 1
	return result

func _district_audit_rhythm() -> void:
	var groups: Dictionary = {}
	for id in editable_buildings:
		var record: Dictionary = editable_buildings[id]
		if record.get("district_profile","")!="residential": continue
		var front: Dictionary = record.get("front",{})
		if front.is_empty() or not front.has("road"): continue
		var road: Dictionary = front.road
		if not road.has("a_id") or not road.has("b_id"): continue
		var ra: Vector3 = road.a
		var rb: Vector3 = road.b
		var axis := (rb-ra).normalized()
		var mid: Vector3 = front.mid
		var side := signf((mid-ra).dot(Vector3(-axis.z,0,axis.x)))
		var key := String(road.a_id)+":"+String(road.b_id)+":"+str(side)
		if not groups.has(key): groups[key] = []
		groups[key].append({"id":String(id),"pos":(mid-ra).dot(axis),"levels":roundi(float(record.height)/3.25)})
	for group in groups.values():
		group.sort_custom(func(a,b): return float(a.pos)<float(b.pos))
		var run := 1
		for i in range(1,group.size()):
			if int(group[i].levels)==int(group[i-1].levels) and float(group[i].pos)-float(group[i-1].pos)<22.0:
				run += 1
				if run==4:
					district_quality.repetitive_runs += 1
					if district_quality_examples.size()<40: district_quality_examples.append(String(group[i].id)+" | cuatro alturas iguales seguidas")
			else: run = 1

func _district_audit_footprint(fp: Dictionary) -> void:
	var poly: PackedVector2Array = fp.poly
	var id := String(fp.id)
	var center: Vector3 = fp.center
	var bounds := street_geometry.bounds(poly)
	for road in street_geometry.near(street_geometry.road_index,poly):
		var overlap := 0.0
		for piece in Geometry2D.intersect_polygons(poly,road):
			overlap += _district_area(piece)
		if overlap>.60:
			district_quality.road_overlap += 1
			if district_quality_examples.size()<40: district_quality_examples.append(id+" | huella OSM sobre calzada")
			break
	for other in geography.footprints_near(center,bounds.size.length()*.65+4.0):
		if String(other.id)<=id: continue
		var overlap := 0.0
		for piece in Geometry2D.intersect_polygons(poly,other.poly):
			overlap += _district_area(piece)
		if overlap>.60:
			district_quality.parcel_overlap += 1
			if district_quality_examples.size()<40: district_quality_examples.append(id+" / "+String(other.id)+" | huellas OSM superpuestas")
			break

# Havana V6: expose actual non-street walls, with clearance sampled against
# original mapped footprints. A party wall is not a residential frontage.
func _havana_inner_faces(poly: PackedVector2Array,existing: Array) -> Array:
	var out: Array = []
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		if a.distance_to(b)<1.55: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var mid := (a+b)*.5
		var probe := mid+n*.10
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		var face := {"a":a,"b":b,"mid":mid,"normal":n,"interior":true}
		var exists := false
		for old in existing:
			if _same_wall(face,old):
				exists = true
				break
		if not exists: out.append(face)
	return out

func _havana_gap(p: Vector3,n: Vector3,id: String,nearby: Array) -> Dictionary:
	var start := Vector2(p.x,p.z)
	var direction := Vector2(n.x,n.z)
	var finish := start+direction*12.0
	var distance := 12.0
	var neighbour := ""
	for fp in nearby:
		if String(fp.id)==id: continue
		var poly: PackedVector2Array = fp.poly
		if Geometry2D.is_point_in_polygon(start+direction*.06,poly):
			return {"width":0.0,"id":String(fp.id)}
		for j in range(poly.size()):
			var hit: Variant = Geometry2D.segment_intersects_segment(start+direction*.025,finish,poly[j],poly[(j+1)%poly.size()])
			if hit==null: continue
			var at: Vector2 = hit
			var d := start.distance_to(at)
			if d<distance:
				distance = d
				neighbour = String(fp.id)
	return {"width":distance,"id":neighbour}

func _havana_gap_clear(shape: PackedVector2Array,p: Vector3,radius: float) -> bool:
	if not street_geometry.clear(shape) or _market_reserved(shape) or real_facades.reserved(shape): return false
	for fp in geography.footprints_near(p,radius):
		if not Geometry2D.intersect_polygons(shape,fp.poly).is_empty(): return false
	for lot in _lots_near(p):
		if not Geometry2D.intersect_polygons(shape,_lot_polygon(lot)).is_empty(): return false
	return true

# Each occupied bay contributes a small, independently seeded patch of life.
# Keep the centre of the passage open; wider courts get more domestic objects.
func _havana_gap_life(p: Vector3,t: Vector3,n: Vector3,step: float,gap: Dictionary,s: int,id: String) -> void:
	var width := float(gap.width)
	if width<1.65 or step<1.75: return
	var depth := minf(width*.38,1.15)
	var floor_shape := street_geometry.rect(p+n*.12,p+n*depth,step*.88)
	if not _havana_gap_clear(floor_shape,p,step+depth+2.0): return
	# Use the whole space where its opposing edge is clear; otherwise keep
	# the safe wall strip. One uniform floor height preserves pedestrian access.
	var full_floor := street_geometry.rect(p+n*.12,p+n*(width-.12),step*.90)
	if not String(gap.id).is_empty() and id.naturalnocasecmp_to(String(gap.id))<0 and _havana_gap_clear(full_floor,p,step+width+2.0): floor_shape = full_floor
	var kind := "pasillo" if width<2.6 else ("pasaje" if width<5.0 else "solar")
	var cement := _mat("havana_"+kind+"_cement",Color("#93918a") if kind=="pasillo" else Color("#8c8b82"))
	_draw_street_polygon(floor_shape,.024 if id.naturalnocasecmp_to(String(gap.id))<0 else .026,cement,"havana_gap_"+kind)
	var angle := atan2(n.x,n.z)
	var damp := _mat("havana_gap_damp",Color("#77776b"))
	var metal := _mat("havana_gap_pipe",Color("#65685f"))
	var plastic := _mat("havana_gap_water",Color("#4a6265"))
	var rim := _mat("havana_gap_rim",Color("#394c50"))
	var fabric_colors := [Color("#d2c9b6"),Color("#a27e77"),Color("#7d9895"),Color("#a8a38c")]
	var side := -1.0 if s%2==0 else 1.0
	var edge := p+t*side*step*.35
	_cube(edge+n*.035+Vector3.UP*.36,Vector3(minf(.28,step*.13),.66,.04),damp,angle,false,true)
	if s%3==0:
		_cube(edge+n*.08+Vector3.UP*1.10,Vector3(.065,2.15,.07),metal,angle,false,true)
		_cube(edge+n*.13+Vector3.UP*.14,Vector3(.18,.07,.12),metal,angle,false,true)
	var at := edge+n*minf(depth*.65,.65)
	if width>=2.25 and step>=2.2 and s%4==0:
		_cube(at+Vector3.UP*.42,Vector3(.50,.84,.50),plastic,angle,true)
		_cube(at+Vector3.UP*.85,Vector3(.54,.06,.54),rim,angle)
	elif s%3==1:
		_cube(at+Vector3.UP*.12,Vector3(.23,.24,.23),plastic,angle,false,true)
		_cube(at+t*.19+Vector3.UP*.035,Vector3(.14,.07,.18),damp,angle,false,true)
	elif s%3==2:
		_cube(at+Vector3.UP*.045,Vector3(.19,.09,.12),damp,angle,false,true)
	if width>=2.6 and step>=2.7 and s%3==0:
		var line_center := p+n*minf(depth*.72,.70)
		var span := minf(step*.65,2.4)
		_cube(line_center+Vector3.UP*2.56,Vector3(span,.025,.025),metal,angle,false,true)
		for sign_value in [-1.0,1.0]:
			_cube(p+n*minf(depth*.72,.70)*.5+t*span*.5*float(sign_value)+Vector3.UP*2.56,Vector3(.035,.035,minf(depth*.72,.70)),metal,angle,false,true)
		for j in range(3):
			var cloth := _mat("havana_gap_cloth_"+str(posmod(s+j,4)),fabric_colors[posmod(s+j,4)])
			_cube(line_center+t*(float(j)-1.0)*span*.29+Vector3.UP*(2.30-float(posmod(s+j,3))*.05),Vector3(span*.23,.50+float(posmod(s+j,3))*.10,.035),cloth,angle,false,true)

# Join only selected, already very close ordinary buildings. The small
# ground-floor infill touches both walls; it never consumes a walkable solar.
# Larger spaces cannot rely on the 12 m opposing-wall ray. Sample
# actual residential boundaries for wider paved yards and keep a generous
# unobstructed strip in front of existing doors and routes to the street.
func _havana_courtyard_details() -> int:
	var occupied: Dictionary = {}
	var count := 0
	var concrete := _mat("courtyard_repair",Color("#85847b"))
	var darker := _mat("courtyard_damp_repair",Color("#686c63"))
	var iron := _mat("yard_drain_iron",Color("#4c514b"))
	var plaster := _mat("mapped_wall_yard_partition",Color("#979184"))
	var roof := _mat("yard_corrugated",Color("#747a75"))
	var door := _mat("yard_wood_door",Color("#6c5346"))
	var water := _mat("yard_water_tank",Color("#435e64"))
	var rim := _mat("yard_tank_rim",Color("#35454a"))
	var pot := _mat("yard_planter",Color("#8c6e55"))
	var leaf := _mat("yard_leaves",Color("#526b43"))
	var trash := _mat("yard_small_debris",Color("#a8a293"))
	for key in editable_buildings:
		var id := String(key)
		var record: Dictionary = editable_buildings[key]
		if bool(record.get("protected",false)) or map_edits.has(id): continue
		if String(record.get("district_profile","")) in ["ruin","tower"]: continue
		var poly: PackedVector2Array = record.poly
		var faces := _havana_inner_faces(poly,_street_facing_walls(poly))
		for face in faces:
			var a: Vector3 = face.a
			var b: Vector3 = face.b
			var n: Vector3 = face.normal
			var length := a.distance_to(b)
			if length<4.0: continue
			var t := (b-a).normalized()
			var bays := clampi(floori(length/5.0),1,12)
			for j in range(bays):
				var p := a+t*(float(j)+.5)*length/float(bays)
				var near: Array = geography.footprints_near(p,16.0)
				var gap := _havana_gap(p,n,id,near)
				if float(gap.width)<5.5: continue
				var at := p+n*minf(float(gap.width)*.48,5.2)
				var cell := Vector2i(floori(at.x/4.0),floori(at.z/4.0))
				if occupied.has(cell): continue
				var shape := street_geometry.rect(at-n*1.55,at+n*1.55,3.1)
				if not _havana_gap_clear(shape,at,12.0): continue
				# Also reject yards directly against a street or sidewalk.
				var entrance_clearance := street_geometry.rect(at-n*2.2,at+n*2.2,4.4)
				if not _havana_gap_clear(entrance_clearance,at,12.0): continue
				var seed_value := posmod(hash(id+":"+str(cell)),997)
				var angle := atan2(n.x,n.z)
				occupied[cell] = true
				count += 1
				# Thin, visual-only slabs and irregular repairs: no new steps
				# in walking routes and no collision above the existing ground.
				_cube(at+Vector3.UP*.008,Vector3(2.70,.016,2.15),concrete,angle)
				_cube(at+t*.46-n*.31+Vector3.UP*.019,Vector3(.85,.008,.48),darker,angle+.11,false,true)
				var drain := at-t*.62+n*.54
				if seed_value%3==0:
					_cube(drain+Vector3.UP*.024,Vector3(.34,.018,.40),iron,angle,false,true)
					for k in range(5):
						_cube(drain+t*(float(k)-2.0)*.057+Vector3.UP*.036,Vector3(.022,.009,.36),darker,angle,false,true)
				# Keep the central route open. Domestic clusters occupy only
				# one edge of the accepted patch, away from existing doorways.
				var edge := at+t*(.88 if seed_value%2==0 else -.88)
				if seed_value%4==0:
					_cube(edge+Vector3.UP*.41,Vector3(.54,.82,.54),water,angle,true)
					_cube(edge+Vector3.UP*.83,Vector3(.58,.06,.58),rim,angle)
				elif seed_value%4==1:
					_cube(edge+Vector3.UP*.17,Vector3(.36,.34,.36),pot,angle)
					_cube(edge+Vector3.UP*.39,Vector3(.52,.32,.44),leaf,angle,false,true)
				elif seed_value%4==2:
					_cube(edge+Vector3.UP*.22,Vector3(.70,.13,.31),door,angle)
					for side in [-1.0,1.0]:
						_cube(edge+t*.25*float(side)+Vector3.UP*.09,Vector3(.10,.18,.27),iron,angle)
				for k in range(3):
					var litter := edge+t*(float(k)-1.0)*.20+n*.48
					_cube(litter+Vector3.UP*.028,Vector3(.09+float(k)*.025,.028,.12),trash,angle+float(k)*.37,false,true)
				# A few very wide courts have an improvised utility room.
				# Require a separate oversized clearance envelope and leave
				# at least 2 m to the parent facade. Never fill a narrow passage.
				if float(gap.width)<10.0 or length<8.0 or seed_value%7!=0: continue
				var hut := p+n*6.0+t*1.9
				var hut_cell := Vector2i(floori(hut.x/4.0),floori(hut.z/4.0))
				if occupied.has(hut_cell): continue
				var safe := street_geometry.rect(hut-n*2.7,hut+n*2.7,5.4)
				if not _havana_gap_clear(safe,hut,12.0): continue
				# Keep any earlier cluster or secondary room outside its envelope.
				var conflict := false
				for dx in range(-1,2):
					for dz in range(-1,2):
						var check_cell := hut_cell+Vector2i(dx,dz)
						if occupied.has(check_cell) and check_cell!=cell: conflict = true
				if conflict or hut.distance_to(edge)<2.0: continue
				occupied[hut_cell] = true
				_cube(hut+Vector3.UP*1.12,Vector3(2.0,2.24,1.65),plaster,angle,true)
				_cube(hut+Vector3.UP*2.29,Vector3(2.18,.10,1.83),roof,angle)
				_cube(hut-n*.84+Vector3.UP*.97,Vector3(.70,1.94,.045),door,angle)
				_cube(hut-n*.87+t*.24+Vector3.UP*.94,Vector3(.045,.07,.045),iron,angle)
	return count

func _havana_join_close_buildings() -> int:
	var joined := 0
	var pairs: Dictionary = {}
	for key in editable_buildings:
		var id := String(key)
		var record: Dictionary = editable_buildings[key]
		if record.get("district_profile","")!="residential" or float(record.height)>11.0: continue
		if record.get("protected",false) or map_edits.has(id): continue
		var poly: PackedVector2Array = record.poly
		for face in _havana_inner_faces(poly,[record.front] if not record.front.is_empty() else []):
			var a: Vector3 = face.a
			var b: Vector3 = face.b
			var n: Vector3 = face.normal
			var mid: Vector3 = face.mid
			var length := a.distance_to(b)
			if length<3.0 or length>20.0: continue
			var near: Array = geography.footprints_near(mid,length*.5+3.0)
			var gap := _havana_gap(mid,n,id,near)
			var other_id := String(gap.id)
			var width := float(gap.width)
			if width<.12 or width>1.05 or other_id.is_empty() or not editable_buildings.has(other_id): continue
			var other: Dictionary = editable_buildings[other_id]
			if other.get("district_profile","")!="residential" or float(other.height)>11.0 or other.get("protected",false) or map_edits.has(other_id): continue
			var pair := id+":"+other_id if id.naturalnocasecmp_to(other_id)<0 else other_id+":"+id
			if pairs.has(pair) or posmod(pair.hash(),4)==0: continue
			var t := (b-a).normalized()
			var left := a+t*.15
			var right := b-t*.15
			var gl := _havana_gap(left,n,id,near)
			var gr := _havana_gap(right,n,id,near)
			if String(gl.id)!=other_id or String(gr.id)!=other_id: continue
			if absf(float(gl.width)-width)>.15 or absf(float(gr.width)-width)>.15: continue
			var shape := PackedVector2Array([Vector2(left.x,left.z),Vector2(right.x,right.z),Vector2(right.x+n.x*float(gr.width),right.z+n.z*float(gr.width)),Vector2(left.x+n.x*float(gl.width),left.z+n.z*float(gl.width))])
			if not street_geometry.clear(shape) or _market_reserved(shape) or real_facades.reserved(shape): continue
			var blocked := false
			for fp in near:
				if String(fp.id)==id or String(fp.id)==other_id: continue
				if not Geometry2D.intersect_polygons(shape,fp.poly).is_empty():
					blocked = true
					break
			for lot in _lots_near(mid):
				if not Geometry2D.intersect_polygons(shape,_lot_polygon(lot)).is_empty(): blocked = true
			if blocked: continue
			var tile := Vector2i(floori(mid.x/96.0),floori(mid.z/96.0))
			var mat := _mat("havana_join_"+str(posmod(pair.hash(),4)),[Color("#a9a497"),Color("#b6a18a"),Color("#8d9d9a"),Color("#b6aca0")][posmod(pair.hash(),4)])
			if _extrude(shape,0.0,minf(3.05,minf(float(record.height),float(other.height))),mat,tile):
				pairs[pair] = true
				joined += 1
	return joined

func _district_build(fp: Dictionary,tile: Vector2i,h: float,height_source: String,faces: Array,manual_levels: int = 0) -> bool:
	var id := String(fp.id)
	var poly: PackedVector2Array = fp.poly
	if poly.size()<3 or Geometry2D.triangulate_polygon(poly).is_empty(): return false
	var seed_value := posmod(("district-architecture:"+id).hash(),997)
	_district_audit_footprint(fp)
	var condition := _district_condition(id)
	var paint := _district_condition_paint(_district_palette(seed_value),condition)
	var wall := _mat("mapped_wall_district_"+str(posmod(seed_value,20))+"_"+str(condition),paint)
	wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	faces = _district_complete_faces(poly,faces)
	var main: Dictionary = {}
	for face in faces:
		if not _district_calzada(face.road): continue
		if main.is_empty() or float(face.get("score",12.0))<float(main.get("score",12.0)): main = face
	var style := "residential" if main.is_empty() else _district_profile(id)
	var family := _district_family(id,not main.is_empty())
	# Missing height tags were producing long rows of one-storey houses.
	# Keep measured heights/levels; estimated Calzada buildings follow its
	# historic 2–3 floor rhythm, including tall ground-floor arcades.
	if not main.is_empty() and height_source=="estimated":
		h = _district_estimated_calzada_height(id)
		var frontage_length := Vector3(main.a).distance_to(Vector3(main.b))
		# Long apartment blocks on Monte should not become low blank walls.
		if frontage_length>=24.0: h = maxf(h,10.55)
		elif frontage_length>=12.0: h = maxf(h,7.35)
	if main.is_empty() and height_source=="estimated":
		h = _district_estimated_side_height(id)
	if manual_levels>0:
		h = 3.8+float(manual_levels-1)*3.25
		height_source = "manual"
		if not main.is_empty(): style = "columns"
	var lower := poly
	var upper := poly
	var depth := 0.0
	var ceiling := minf(3.6 if not main.is_empty() else 3.1,h)
	var covered := false
	if not main.is_empty():
		var front_length := Vector3(main.a).distance_to(Vector3(main.b))
		var safe_open := PackedVector2Array()
		var safe_open_depth := 0.0
		if front_length>=2.8 and h>=2.8:
			for candidate_depth in [2.75,2.35,1.95,1.65,1.40]:
				var candidate := _district_cut(poly,main,float(candidate_depth))
				if candidate.is_empty(): continue
				if safe_open.is_empty():
					safe_open = candidate
					safe_open_depth = float(candidate_depth)
				var feasible := true
				if style in ["special","columns"]:
					var t := (Vector3(main.b)-Vector3(main.a)).normalized()
					var n: Vector3 = main.normal
					var count := maxi(1,roundi((front_length-1.1)/3.0))
					var supports := 0
					for j in range(count+1):
						var p := Vector3(main.a)+t*(.55+(front_length-1.1)*float(j)/float(count))-n*.43
						if _district_inside(poly,p,t,n,.32,.32): supports += 1
					feasible = supports>=2 or (supports==1 and front_length<4.0)
					feasible = feasible and float(supports)/float(count+1)>=.67
				if not feasible: continue
				lower = candidate
				depth = float(candidate_depth)
				break
		if depth==0.0 and not safe_open.is_empty():
			# Prefer an open portal over an unbuildable covered arcade.
			lower = safe_open
			depth = safe_open_depth
			style = "open"
		if depth==0.0:
			# Only an impossible setback retains the actual solid outline.
			style = "direct"
			district_quality.portal_fallbacks += 1
		elif style in ["special","columns"]:
			covered = true
			ceiling = minf(3.8,h-.32)
		elif style=="open":
			upper = lower
		elif style=="ruin":
			upper = lower
			h = clampf(h,6.7,10.95)
			ceiling = minf(3.6,h)
	var ground_holes: Array = []
	var upper_holes: Array = []
	if style=="ruin":
		_district_ruin_shell(upper,h,seed_value)
	if depth>0.0:
		var a: Vector3 = main.a
		var b: Vector3 = main.b
		var n: Vector3 = main.normal
		var t := (b-a).normalized()
		var length := a.distance_to(b)
		var angle := atan2(n.x,n.z)
		var floor_mat := _mat("old_stone",Color("#a5a095"))
		var strip := street_geometry.rect(a-n*depth*.5,b-n*depth*.5,depth-.04)
		for piece in Geometry2D.intersect_polygons(strip,poly):
			_draw_street_polygon(piece,.072,floor_mat,"district_portal_floor")
		var count := maxi(1,roundi((length-1.1)/3.0))
		if covered:
			var trim := _mat("monte_capital",Color("#d1c8b7"))
			var column := _mat("district_column_"+str(posmod(seed_value,20)),paint.lightened(.06))
			var base_colors := ["#27608b","#284e70","#944a3b","#8f7553","#557b69","#a67a1e","#777770"]
			var accent_index := posmod(seed_value,base_colors.size())
			var base_paint := _mat("district_column_base_"+str(accent_index),Color(base_colors[accent_index]))
			for j in range(count+1):
				var p := a+t*(.55+(length-1.1)*float(j)/float(count))-n*.43
				if not _district_inside(poly,p,t,n,.32,.32): continue
				if style=="special" or family in ["deco","modern","commercial"] or seed_value%3==0:
					var column_width := .51 if family=="modern" else .42
					_cube(p+Vector3.UP*ceiling*.5,Vector3(column_width,ceiling,.45),column,angle,true)
					_cube(p+Vector3.UP*.12,Vector3(.62,.24,.62),trim,angle)
					_cube(p+Vector3.UP*(ceiling-.13),Vector3(.62,.26,.62),trim,angle)
					if seed_value%5!=0:
						_cube(p+Vector3.UP*.63,Vector3(column_width+.012,1.04,.462),base_paint,angle)
				else:
					_monte_column(p,ceiling,column,angle)
					# The base remains round: no square sleeves on round columns.
					if seed_value%5!=0:
						_district_round_band(p,base_paint)
			# Open arcade remains clear, with a continuous roof rather than floating pieces.
			var beam_center: Vector3 = main.mid-n*.43
			if _district_inside(poly,beam_center,t,n,(length-1.0)*.5,.24):
				_cube(beam_center+Vector3.UP*(ceiling-.09),Vector3(length-1.0,.18,.48),trim,angle)
			if style=="special" and ceiling>=2.80:
				# Stepped segmental arches, attached to the roof beam. Nothing
				# crosses the pavement below the minimum pedestrian clearance.
				var spacing := (length-1.1)/float(count)
				var arch_width := spacing-.45
				if arch_width>=.8:
					for j in range(count):
						var center := a+t*(.55+(float(j)+.5)*spacing)-n*.43
						if not _district_inside(poly,center,t,n,arch_width*.5,.24): continue
						for k in range(9):
							var u := (float(k)+.5)/9.0*2.0-1.0
							var thickness := .13+.43*u*u
							_cube(center+t*(u*arch_width*.5)+Vector3.UP*(ceiling-thickness*.5),Vector3(arch_width/9.0+.018,thickness,.46),column,angle)
		if style!="ruin":
			for j in range(count):
				var p := a+t*(float(j)+.5)*length/float(count)
				var door := p-n*(depth-.15)
				var run_a := a+t*(float(j)*length/float(count)+.55)-n*(depth*.53)
				var run_b := a+t*(float(j+1)*length/float(count)-.55)-n*(depth*.53)
				var walk_at := p-n*depth*.53
				var clear_walk := _district_inside(poly,walk_at,t,n,.25,.25) and not Geometry2D.is_point_in_polygon(Vector2(walk_at.x,walk_at.z),lower) and not street_geometry.point_on_road(walk_at)
				if clear_walk:
					monte_walkways.append({"a":run_a,"b":run_b,"door":door,"kind":"home"})
				else:
					district_quality.portal_blocked_samples += 1
					if district_quality_examples.size()<40: district_quality_examples.append(id+" | muestra de portal sin paso libre")
		else:
			# A few surviving portal supports, not a continuous blank wall.
			var remnant_mat := _mat("ruin_portal_remnant",Color("#a59a86"))
			for j in range(count+1):
				if posmod(seed_value+j*7,5)!=0: continue
				var p := a+t*(.55+(length-1.1)*float(j)/float(count))-n*.43
				if not _district_inside(poly,p,t,n,.30,.30): continue
				var rh := .55+float(posmod(seed_value+j,4))*.42
				_cube(p+Vector3.UP*(rh*.5),Vector3(.38,rh,.38),remnant_mat,angle,true)
	if style!="ruin":
		for face in faces:
			var primary := _same_wall(face,main)
			var ground_offset := -depth if primary else 0.0
			var upper_offset := -depth if primary and style=="open" else 0.0
			# Same-plane polygon fragments use the same setback and arcade.
			var shared_arcade := primary
			if not primary and depth>0.0 and not main.is_empty():
				var fn: Vector3 = face.normal
				var mn: Vector3 = main.normal
				var fm: Vector3 = face.mid
				var mm: Vector3 = main.mid
				if fn.dot(mn)>.96 and absf((fm-mm).dot(mn))<.25:
					shared_arcade = true
					ground_offset = -depth
					if style=="open": upper_offset = -depth
					if covered:
						var fa: Vector3 = face.a
						var fb: Vector3 = face.b
						var ft := (fb-fa).normalized()
						var fl := fa.distance_to(fb)
						var cols := maxi(1,roundi(fl/3.25))
						for j in range(cols):
							var p := fa+ft*(float(j)+.5)*fl/float(cols)-fn*.43
							if _district_inside(poly,p,ft,fn,.30,.30) and not Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),lower):
								_monte_column(p,ceiling,_mat("district_column_"+str(posmod(seed_value,20)),paint.lightened(.06)),atan2(fn.x,fn.z))
			_district_front(face,lower,upper,h,ground_offset,upper_offset,ceiling,seed_value,id,covered and shared_arcade,family,ground_holes,upper_holes,condition)
		for inner in _havana_inner_faces(poly,faces):
			_district_front(inner,lower,upper,h,0.0,0.0,ceiling,seed_value,id,false,"popular",ground_holes,upper_holes,condition)
		var ground_mat := wall
		if covered:
			ground_mat = _mat("mapped_wall_district_shade_"+str(posmod(seed_value,20))+"_"+str(condition),paint.darkened(.18))
			ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if not _district_recess_extrude(lower,0.0,ceiling,ground_mat,tile,ground_holes): return false
		if h-ceiling>.01:
			if not _district_recess_extrude(upper,ceiling,h,wall,tile,upper_holes): return false
		_district_roof_details(upper,fp.center,h,seed_value,family)
	mapped_buildings += 1
	height_sources[height_source] = int(height_sources.get(height_source,0))+1
	kept_footprints.append(fp)
	editable_buildings[id] = {"poly":poly,"center":fp.center,"height":h,"height_source":height_source,"name":String(fp.tags.get("name","Edificio")),"protected":false,"front":main if not main.is_empty() else (faces[0] if not faces.is_empty() else {}),"district_profile":style,"architecture_family":family,"condition":4 if style=="ruin" else condition}
	return true

func _make_mapped_buildings(public_anchor: Vector3) -> void:
	var palette: Array[Color] = [Color("#d8d3c5"),Color("#b9b5ab"),Color("#82a8c7"),Color("#a4bba5"),Color("#d1b77d"),Color("#c49c91"),Color("#c8c6bc")]
	var market_pos: Vector3 = geography.project(23.1234716,-82.3659728)
	var market_poly_id := ""
	var home_pin := _photo_reference_pin()
	var district_home_points: Array = [home_pin]
	for saved in [_private_home_pin(),_saved_home_anchor()]:
		if saved.has("point"): district_home_points.append(saved.point)
	var corrected := _corrected_alborada_pair(home_pin)
	var house_id := String(corrected.get("home",{}).get("id",""))
	var alborada_poly_id := String(corrected.get("shop",{}).get("id",""))
	var photo_target := photo_home_plan
	if not photo_target.is_empty(): house_id = String(photo_target.id)
	var photo_neighbors := _photo_neighbor_targets(photo_target,house_id)
	for neighbor_id in photo_neighbors:
		if int(photo_neighbors[neighbor_id].kind)==0: alborada_poly_id = String(neighbor_id)
	if not market_block.is_empty():
		_make_market_landmark(market_block,market_pos)
	else:
		# Preserve existing mapped buildings if no usable block was found.
		for fp in geography.footprints_near(market_pos,80.0):
			var tags: Dictionary = fp.tags
			var n: String = geography.normalized(String(tags.get("name","")))
			if n.contains("cuatro caminos") or n.contains("mercado unico"):
				market_poly_id = String(fp.id)
				break
	for fp in geography.footprints:
		if _overlaps_game_lot(fp):
			continue
		var poly: PackedVector2Array = fp.poly
		if _stadium_reserved(poly) or (market_drawn and not market_reservation.is_empty() and not Geometry2D.intersect_polygons(poly,market_reservation).is_empty()):
			continue
		if parks!=null and parks.suppress_building(fp):
			continue
		var center: Vector3 = fp.center
		var tile := Vector2i(floori(center.x/96.0),floori(center.z/96.0))
		var tags: Dictionary = fp.tags
		var idx: int = abs(String(fp.id).hash())%7
		var market: bool = String(fp.id)==market_poly_id
		var measurement := _building_height(fp)
		var h: float = measurement.metres
		var height_source := String(measurement.source)
		if market and height_source=="estimated":
			h = 10.0
		var edit: Dictionary = map_edits.get(String(fp.id),{})
		if integrated_shops.has(String(fp.id)):
			if _render_integrated_shop(fp,integrated_shops[String(fp.id)],h,height_source,tile): continue
		var photo_home := not photo_target.is_empty() and String(fp.id)==house_id and not market
		var photo_neighbor: Dictionary = photo_neighbors.get(String(fp.id),{}) if not photo_home and not market and edit.is_empty() else {}
		if not photo_neighbor.is_empty(): poly = photo_neighbor.poly
		var photo_special := photo_home or not photo_neighbor.is_empty()
		if not photo_special and edit.is_empty() and not market and real_facades.build(fp,tile):
			mapped_buildings += 1
			kept_footprints.append(fp)
			continue
		var extent: Vector3 = fp.high-fp.low
		var prepared := _cached_building_frontage(poly,center,extent)
		var front: Dictionary = prepared.front
		var monte_front: Dictionary = prepared.monte
		var faces: Array = prepared.faces
		var avenue_faces: Array = []
		for face in faces:
			if _avenue_edge(face.road): avenue_faces.append(face)
		avenue_faces.sort_custom(func(a,b): return (0.0 if _arcade_edge(a.road) else 10.0)+float(a.score)<(0.0 if _arcade_edge(b.road) else 10.0)+float(b.score))
		# Keep the previously selected wall on the original house/landmark
		# intact. Only improve surrounding fronts and previously bare sides.
		var home_wall := monte_front if not monte_front.is_empty() else front
		var preserve_home := false
		if not home_wall.is_empty():
			var home_at: Vector3 = Geometry3D.get_closest_point_to_segment(home_pin,home_wall.a,home_wall.b)
			preserve_home = home_at.distance_to(home_pin)<9.0
		if not monte_front.is_empty() and not market: front = monte_front
		if not market and not preserve_home and not avenue_faces.is_empty(): front = avenue_faces[0]
		if front.is_empty() and not faces.is_empty(): front = faces[0]
		if photo_home: front = photo_target.front
		if not photo_neighbor.is_empty(): front = photo_neighbor.front
		if photo_special: preserve_home = true
		var monte := not front.is_empty() and _arcade_edge(front.road) and not market
		var base_color: Color = _monte_color(idx) if monte else (palette[idx] if not market else Color("#ded4bc"))
		var paint := String(edit.get("paint",""))
		if Color.html_is_valid(paint):
			base_color = Color(paint)
		# Phase 2: dress only ordinary, unedited residential footprints near the playable district.
		var residential_kind := String(tags.get("building","yes"))
		var tower_levels := _district_tower_levels(tags,h,height_source)
		if tower_levels>10 and not market and not preserve_home and edit.is_empty() and String(fp.id)!=house_id and String(fp.id)!=alborada_poly_id and not real_facades.selected.has(String(fp.id)) and not _district_home_reserved(poly,district_home_points):
			if _district_tower(fp,tile,h,height_source,tower_levels,front): continue
		var local_dressing := not market and not preserve_home and edit.is_empty() and String(fp.id)!=house_id and String(fp.id)!=alborada_poly_id and not geographic_by_building.has(String(fp.id)) and not tags.has("name") and not tags.has("amenity") and not tags.has("shop") and not tags.has("office") and residential_kind in ["yes","house","residential","apartments","terrace"] and _havana_detail_near(center)
		var manual_levels := clampi(int(edit.get("architecture_levels",0)),0,12)
		var other_edits := edit.duplicate()
		other_edits.erase("architecture_levels")
		var ordinary := not market and not preserve_home and other_edits.is_empty() and String(fp.id)!=house_id and String(fp.id)!=alborada_poly_id and not real_facades.selected.has(String(fp.id)) and not geographic_by_building.has(String(fp.id)) and not tags.has("name") and not tags.has("amenity") and not tags.has("shop") and not tags.has("office") and residential_kind in ["yes","house","residential","apartments","terrace","detached","semidetached_house","commercial","retail"]
		if ordinary and not _district_home_reserved(poly,district_home_points):
			var district_faces: Array = faces if not faces.is_empty() else _street_facing_walls(poly)
			if not monte_front.is_empty():
				var already_found := false
				for face in district_faces:
					if _same_wall(face,monte_front): already_found = true
				var mp: Vector3 = monte_front.mid
				var mn: Vector3 = monte_front.normal
				if not already_found and _wall_has_opening(poly,mp+mn*.045,mn):
					var candidate_face := monte_front.duplicate()
					candidate_face["score"] = 12.0
					district_faces.append(candidate_face)
			if district_faces.is_empty() and not front.is_empty():
				var fp_mid: Vector3 = front.mid
				var fn: Vector3 = front.normal
				if _wall_has_opening(poly,fp_mid+fn*.045,fn):
					var fallback := front.duplicate()
					fallback["score"] = 15.0
					district_faces.append(fallback)
			if _district_build(fp,tile,h,height_source,district_faces,manual_levels):
				continue
		# Ordinary mapped shops retain their signs and service logic, but
		# unknown heights on the main avenue follow the same rhythm.
		if not market and not preserve_home and edit.is_empty() and not _district_home_reserved(poly,district_home_points) and not real_facades.selected.has(String(fp.id)) and height_source=="estimated" and not front.is_empty() and _district_calzada(front.road) and residential_kind in ["yes","house","residential","apartments","terrace","commercial","retail"]:
			h = _district_estimated_calzada_height(String(fp.id))
			var frontage_length := Vector3(front.a).distance_to(Vector3(front.b))
			if frontage_length>=24.0: h = maxf(h,10.55)
			elif frontage_length>=12.0: h = maxf(h,7.35)
		# Explicit editor correction applies only to non-landmark footprints;
		# preserve all their other recorded paint and placement edits.
		if manual_levels>0 and not market and not preserve_home and String(fp.id)!=house_id and String(fp.id)!=alborada_poly_id and not real_facades.selected.has(String(fp.id)) and not _district_home_reserved(poly,district_home_points):
			h = 3.8+float(manual_levels-1)*3.25
			height_source = "manual"
		if photo_home:
			h = maxf(h,5.48)
			base_color = Color("#8b8c84")
		elif not photo_neighbor.is_empty():
			if height_source=="estimated": h = float([9.4,9.9,9.6,8.9][int(photo_neighbor.kind)])
			base_color = _photo_neighbor_paint(int(photo_neighbor.kind),String(fp.id))
		var wall_key := ("monte_wall" if monte else "mapped_wall")+str(idx)
		if local_dressing and monte: wall_key = "mapped_wall_monte_phase2_"+str(idx)
		if not paint.is_empty() or market: wall_key = "custom_wall_"+String(fp.id)
		if photo_home: wall_key = "mapped_wall_historic_photo_home"
		elif not photo_neighbor.is_empty(): wall_key = "mapped_wall_historic_photo_neighbor_"+str(photo_neighbor.kind)
		var wall := _mat(wall_key,base_color)
		wall.cull_mode = BaseMaterial3D.CULL_DISABLED
		var portal := false
		var portal_depth := 2.85 if monte else 2.25
		var portal_ceiling := minf(3.4,h-.26) if monte else 3.4
		if photo_home:
			portal_depth = float(photo_target.depth)
			portal_ceiling = 4.68
		elif not photo_neighbor.is_empty(): portal_ceiling = minf(6.55 if int(photo_neighbor.kind)==0 else 4.35,h-2.5)
		var lower := poly
		var extra: Array = []
		if not front.is_empty() and (not photo_home or portal_depth>0.0) and (photo_special or bool(edit.get("portal",front.road.portal or monte))) and h>(3.10 if monte else 3.8):
			var clipped := _arcade_cut(poly,front,portal_depth) if photo_special else (_clip_inward(poly,front,portal_depth) if preserve_home or avenue_faces.is_empty() else _arcade_cut(poly,front,portal_depth))
			# Narrow historic lots can still support a shallower walkable arcade.
			if monte and not preserve_home and not avenue_faces.is_empty() and clipped.is_empty():
				for depth in [2.35,1.95]:
					var candidate := _arcade_cut(poly,front,float(depth))
					if not candidate.is_empty():
						clipped = candidate
						portal_depth = float(depth)
						break
			if clipped.size()>=3 and not Geometry2D.triangulate_polygon(clipped).is_empty():
				lower = clipped
				portal = true
		if photo_special and not portal and (not photo_home or portal_depth>0.0):
			for candidate_depth in [2.25,1.95,1.65]:
				var candidate := _arcade_cut(poly,front,float(candidate_depth))
				if candidate.is_empty(): continue
				lower = candidate
				portal = true
				portal_depth = float(candidate_depth)
				break
		# A corner block may face Monte and an intersecting street. Add
		# the second arcade only when its cut is valid and preserves the
		# original home frontage. Side streets get direct wall detail.
		if not photo_special and not market and not avenue_faces.is_empty():
			for face in faces:
				if _same_wall(face,front): continue
				var face_arcade := _arcade_edge(face.road)
				var recessed := false
				var face_depth := 2.85
				if not preserve_home and face_arcade and h>3.10 and bool(edit.get("portal",true)):
					for depth in [2.85,2.35,1.95]:
						var candidate := _arcade_cut(lower,face,float(depth))
						if not candidate.is_empty():
							lower = candidate
							portal_ceiling = minf(3.4,h-.26)
							face_depth = float(depth)
							recessed = true
							break
				extra.append({"face":face,"portal":recessed,"arcade":face_arcade,"depth":face_depth})
		var has_arcade := portal
		for entry in extra:
			if bool(entry.portal): has_arcade = true
		var back_ground_holes: Array = []
		var back_upper_holes: Array = []
		var back_ceiling := portal_ceiling if has_arcade else minf(3.10,h)
		if not market and not preserve_home and String(fp.id)!=house_id and String(fp.id)!=alborada_poly_id:
			var dressed: Array = [front] if not front.is_empty() else []
			for entry in extra: dressed.append(entry.face)
			for inner in _havana_inner_faces(poly,dressed):
				_district_front(inner,lower,poly,h,0.0,0.0,back_ceiling,posmod(String(fp.id).hash(),997),String(fp.id),false,"popular",back_ground_holes,back_upper_holes,_district_condition(String(fp.id)))
		var lower_wall := _mat("monte_shaded_"+wall_key,base_color.darkened(.18)) if monte and has_arcade else wall
		if not photo_neighbor.is_empty(): lower_wall = _mat("mapped_wall_historic_photo_neighbor_lower_"+str(photo_neighbor.kind),Color("#66999e") if int(photo_neighbor.kind)<=1 else _photo_neighbor_paint(int(photo_neighbor.kind),String(fp.id)).darkened(.12))
		lower_wall.cull_mode = BaseMaterial3D.CULL_DISABLED
		var ok := _district_recess_extrude(lower,0.0,back_ceiling,lower_wall,tile,back_ground_holes)
		if h>back_ceiling+.01:
			ok = _district_recess_extrude(poly,back_ceiling,h,wall,tile,back_upper_holes) and ok
		if not ok:
			continue
		mapped_buildings += 1
		height_sources[height_source] = int(height_sources.get(height_source,0))+1
		kept_footprints.append(fp)
		editable_buildings[String(fp.id)] = {"poly":poly,"center":center,"height":h,"height_source":height_source,"name":String(tags.get("name","Edificio")),"protected":photo_special or market or String(fp.id)==alborada_poly_id or geographic_by_building.has(String(fp.id)),"front":front}
		if local_dressing and h>=3.0 and h<=15.0 and posmod(String(fp.id).hash(),5)==0:
			_havana_roof_cistern(poly,center,h)
		if not front.is_empty():
			if photo_home:
				_photo_home_front(front,h,minf(portal_ceiling,h-.26),portal_depth if portal else 0.0,lower,Vector3(photo_target.door))
				print("MyCity V10 fachada fotográfica dibujada: OSM ",fp.id," | portal ",portal)
			elif not photo_neighbor.is_empty():
				_photo_neighbor_front(front,h,portal_ceiling,portal_depth,lower,portal,int(photo_neighbor.kind),String(fp.id))
			else:
				_detail_front(front,h,idx,portal,market,monte,portal_depth,PackedVector2Array() if preserve_home or market or avenue_faces.is_empty() else lower,local_dressing)
				if monte and portal: _monte_portal(front,poly,portal_depth,portal_ceiling,idx,base_color)
			if photo_special and portal:
				var pn: Vector3 = front.normal
				var pa: Vector3 = front.a
				var pb: Vector3 = front.b
				var strip := street_geometry.rect(pa-pn*portal_depth*.5,pb-pn*portal_depth*.5,portal_depth-.04)
				for piece in Geometry2D.intersect_polygons(strip,poly):
					_draw_street_polygon(piece,.072,_mat("old_stone",Color("#a5a095")),"district_portal_floor")
			if not preserve_home and not market and _avenue_edge(front.road):
				_avenue_bays(front,h,portal_ceiling,portal_depth,lower,idx,base_color,portal,local_dressing)
			for entry in extra:
				var side_front: Dictionary = entry.face
				var side_portal := bool(entry.portal)
				var side_arcade := bool(entry.arcade)
				var side_depth := float(entry.depth)
				_detail_front(side_front,h,idx,side_portal,false,side_arcade,side_depth,lower,local_dressing)
				if side_portal:
					_monte_portal(side_front,poly,side_depth,portal_ceiling,idx,base_color)
				if _avenue_edge(side_front.road): _avenue_bays(side_front,h,portal_ceiling,side_depth,lower,idx,base_color,side_portal,local_dressing)
			if market:
				_market_side_details(poly,front,h)
			var known: Array = geographic_by_building.get(String(fp.id),[])
			var used: Array = []
			for place in known:
				if _geo_key(String(place.name)).contains("alborada"): continue
				var choices: Array = [{"face":front,"portal":portal,"depth":portal_depth}]
				for entry in extra: choices.append(entry)
				var pin: Vector3 = place.p
				choices.sort_custom(func(a,b): return pin.distance_squared_to(a.face.mid)<pin.distance_squared_to(b.face.mid))
				for entry in choices:
					if _geo_facade(place,entry.face,bool(entry.portal),float(entry.depth),lower,used): break
			var name_value := String(tags.get("name",""))
			if not known.is_empty(): name_value = ""
			if market:
				name_value = "PLAZA DE CUATRO CAMINOS"
				market_drawn = true
			if geography.normalized(name_value).contains("alborada"): name_value = ""
			if String(fp.id)==house_id:
				var gate := _landmark_bay(front,portal,portal_depth,lower,home_pin)
				if not gate.is_empty() and not photo_home: _residential_gate(gate.p,front.normal,float(gate.width))
			if String(fp.id)==alborada_poly_id:
				var shop := _landmark_bay(front,portal,portal_depth,lower,front.mid)
				if not shop.is_empty():
					_corrected_shop_sign(shop.p,front.normal,float(shop.step)*.90)
					geographic_rendered["5233654525"] = true
			if not name_value.is_empty() and (market or String(fp.id)==alborada_poly_id or tags.has("amenity") or tags.has("shop")):
				var m: Vector3 = front.mid
				var n: Vector3 = front.normal
				var z: float = -portal_depth+.07 if portal else .08
				_label(name_value.to_upper(),m+n*z+Vector3.UP*2.85,.010,atan2(n.x,n.z),Color("#f5ead0"))
	var joined := _havana_join_close_buildings()
	var courtyards := _havana_courtyard_details()
	print("MyCity V7: medianeras nuevas: ",joined," | zonas de patio ambientadas: ",courtyards)
	var district_counts: Dictionary = {}
	for record in editable_buildings.values():
		if record.has("district_profile"):
			var key := String(record.district_profile)
			district_counts[key] = int(district_counts.get(key,0))+1
	_district_audit_rhythm()
	print("MyCity fachadas V7 (solares y patios): ",district_counts)
	print("MyCity QA arquitectura: ",district_quality)
	for warning_text in district_quality_examples: print("MyCity QA: ",warning_text)
	if not market_drawn:
		print("Cuatro Caminos: no verified market footprint or four safe corners in this OSM extract.")
	if not geographic_rendered.has("5233654525"):
		push_warning("Alborada: no se verificó la fachada derecha; no se coloca un cartel en la vivienda.")

# Cuatro Caminos: repeated bays, pilasters and upper windows on each
# long street-facing edge. Keep all decoration inside the legal footprint.
# Monumental two-storey market, not a collection of domestic facades.
# Use shared materials/box batches and one structural mesh per tile.
func _market_arch(p: Vector3,n: Vector3,t: Vector3,w: float,h: float,mat: StandardMaterial3D) -> void:
	var tile := Vector2i(floori(p.x/96.0),floori(p.z/96.0))
	var key := "market_arch:"+str(tile)+":"+str(mat.get_instance_id())
	if not map_surfaces.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		surface.set_material(mat)
		map_surfaces[key] = surface
	var st: SurfaceTool = map_surfaces[key]
	var vertices: Array[Vector2] = [
		Vector2(-w*.5,0),Vector2(w*.5,0),Vector2(w*.5,h*.76),
		Vector2(w*.36,h*.90),Vector2(0,h),Vector2(-w*.36,h*.90),Vector2(-w*.5,h*.76)
	]
	for i in range(1,vertices.size()-1):
		for v in [vertices[0],vertices[i],vertices[i+1]]:
			st.set_normal(n)
			st.add_vertex(p+t*v.x+Vector3.UP*v.y)

func _market_roof_band(outer: PackedVector2Array,inner: PackedVector2Array,bottom: float,top: float,mat: StandardMaterial3D,tile: Vector2i) -> void:
	for i in range(outer.size()):
		var j := (i+1)%outer.size()
		var a := Vector3(outer[i].x,bottom,outer[i].y)
		var b := Vector3(outer[j].x,bottom,outer[j].y)
		var c := Vector3(inner[j].x,top,inner[j].y)
		var d := Vector3(inner[i].x,top,inner[i].y)
		var normal := (b-a).cross(d-a).normalized()
		if normal.y<0.0: normal = -normal
		_face(a,b,c,normal,mat,tile)
		_face(a,c,d,normal,mat,tile)

func _market_scaled(poly: PackedVector2Array,center: Vector2,factor: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly: out.append(center+(p-center)*factor)
	return out

# The market is a special landmark: its two long historic street
# fronts have a real recessed ground floor, not painted arch silhouettes.
func _market_frontages(poly: PackedVector2Array) -> Array:
	var result: Array = []
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		var length := a.distance_to(b)
		if length<1.0: continue
		var t := (b-a).normalized()
		var mid := (a+b)*.5
		var n := Vector3(-t.z,0,t.x)
		if Geometry2D.is_point_in_polygon(Vector2(mid.x+n.x*.12,mid.z+n.z*.12),poly): n = -n
		var term := ""
		var best := INF
		for fraction in [.18,.5,.82]:
			var p := a.lerp(b,float(fraction))
			for edge in geography.roads_near(p,32.0):
				if not bool(edge.driveable): continue
				var ra: Vector3 = edge.a
				var rb: Vector3 = edge.b
				if absf((rb-ra).normalized().dot(t))<.80: continue
				var q := Geometry3D.get_closest_point_to_segment(p,ra,rb)
				var distance := p.distance_to(q)
				if distance<.1 or distance>32.0 or n.dot((q-p)/distance)<.87: continue
				if absf((q-p).dot(t))>3.5: continue
				var score := distance-float(edge.width)*.5
				if score>=best: continue
				best = score
				term = geography._market_street_term(edge)
				if term.is_empty() and _is_monte_edge(edge): term = "monte"
		result.append({"a":a,"b":b,"mid":mid,"normal":n,"term":term,"length":length,"depth":0.0})
	# Some extracts omit the alternate street name. Only infer the
	# opposite facade when it is unnamed and faces the opposite direction.
	for expected in ["monte","cristina"]:
		var found := false
		var other: Dictionary = {}
		for face in result:
			if String(face.term)==expected: found = true
			if String(face.term)==("cristina" if expected=="monte" else "monte"):
				if other.is_empty() or float(face.length)>float(other.length): other = face
		if found or other.is_empty(): continue
		var best_length := 0.0
		var candidate: Dictionary = {}
		var opposite: Vector3 = other.normal
		for face in result:
			var normal: Vector3 = face.normal
			if not String(face.term).is_empty() or normal.dot(opposite)>-.85: continue
			if float(face.length)>best_length:
				best_length = float(face.length)
				candidate = face
		if not candidate.is_empty(): candidate.term = expected
	return result

func _market_arcade_lower(poly: PackedVector2Array,fronts: Array) -> PackedVector2Array:
	var lower := poly.duplicate()
	for face in fronts:
		if String(face.term) not in ["monte","cristina"] or float(face.length)<3.0: continue
		for value in [3.15,2.75,2.35]:
			var depth := float(value)
			var cut := _clip_inward(lower,face,depth)
			if cut.size()<3 or Geometry2D.triangulate_polygon(cut).is_empty(): continue
			var old_area := absf(geography._market_area(lower))
			if absf(geography._market_area(cut))<old_area*.55: continue
			lower = cut
			face.depth = depth
			break
	return lower

# Segmental masonry arch: build only the material ABOVE the opening,
# leaving the lower space physically empty and collision-free.
func _market_portal_arch(center: Vector3,t: Vector3,n: Vector3,width: float,ceiling: float,mat: StandardMaterial3D,tile: Vector2i) -> void:
	var spring := 3.58
	var rise := .63
	for i in range(8):
		var u := -1.0+float(i)*.25
		var v := u+.25
		var x := u*width*.5
		var y := v*width*.5
		var h0 := spring+rise*(1.0-u*u)
		var h1 := spring+rise*(1.0-v*v)
		var a := center+t*x+Vector3.UP*h0
		var b := center+t*y+Vector3.UP*h1
		var c := center+t*y+Vector3.UP*ceiling
		var d := center+t*x+Vector3.UP*ceiling
		_face(a,b,c,n,mat,tile)
		_face(a,c,d,n,mat,tile)
		var inset := n*.48
		_face(a-inset,c-inset,b-inset,-n,mat,tile)
		_face(a-inset,d-inset,c-inset,-n,mat,tile)
		_face(a,b,b-inset,Vector3.DOWN,mat,tile)
		_face(a,b-inset,a-inset,Vector3.DOWN,mat,tile)

func _market_portal_column(p: Vector3,angle: float,ceiling: float,mat: StandardMaterial3D,trim: StandardMaterial3D) -> void:
	_cube(p+Vector3.UP*.15,Vector3(.88,.30,.86),trim,angle,true)
	_cube(p+Vector3.UP*.37,Vector3(.72,.17,.70),trim,angle)
	_cube(p+Vector3.UP*(ceiling*.5),Vector3(.62,ceiling-.56,.63),mat,angle,true)
	_cube(p+Vector3.UP*3.43,Vector3(.75,.21,.74),trim,angle)
	_cube(p+Vector3.UP*(ceiling-.16),Vector3(.83,.30,.80),trim,angle)

func _market_portal_floor(face: Dictionary,poly: PackedVector2Array,depth: float,mat: StandardMaterial3D) -> void:
	var a: Vector3 = face.a
	var b: Vector3 = face.b
	var n: Vector3 = face.normal
	var t := (b-a).normalized()
	var strip := street_geometry.rect(a-t*.1-n*depth*.5,b+t*.1-n*depth*.5,depth-.04)
	for piece in Geometry2D.intersect_polygons(strip,poly):
		_draw_street_polygon(piece,.072,mat,"market_portal_floor")

# Ground moulding must follow the actual lower wall, not the upper
# footprint. At a portal corner the first metres of the side facade
# have no ground-floor wall; an uncut band becomes a floating white bar.
func _market_ground_trim(face: Dictionary,lower: PackedVector2Array,mat: StandardMaterial3D) -> void:
	var a: Vector3 = face.a
	var b: Vector3 = face.b
	var n: Vector3 = face.normal
	var t := (b-a).normalized()
	var length := a.distance_to(b)
	var angle := atan2(n.x,n.z)
	for i in range(lower.size()):
		var p := Vector3(lower[i].x,0,lower[i].y)
		var q := Vector3(lower[(i+1)%lower.size()].x,0,lower[(i+1)%lower.size()].y)
		if absf((p-a).dot(n))>.08 or absf((q-a).dot(n))>.08: continue
		var first := clampf(minf((p-a).dot(t),(q-a).dot(t)),0.0,length)
		var last := clampf(maxf((p-a).dot(t),(q-a).dot(t)),0.0,length)
		if last-first<.15: continue
		var center := a+t*((first+last)*.5)
		if not _wall_has_opening(lower,center+n*.045,n): continue
		_cube(center+n*.09+Vector3.UP*.40,Vector3(last-first,.32,.30),mat,angle)

func _market_unique_column(p: Vector3,angle: float,ceiling: float,mat: StandardMaterial3D,trim: StandardMaterial3D,placed: Array) -> void:
	for old in placed:
		if p.distance_to(old)<.96: return
	placed.append(p)
	_market_portal_column(p,angle,ceiling,mat,trim)

func _make_market_landmark(poly: PackedVector2Array,anchor: Vector3) -> void:
	var tile := Vector2i(floori(anchor.x/96.0),floori(anchor.z/96.0))
	var wall := _mat("cuatro_caminos_ivory",Color("#e2dfd5"))
	var trim := _mat("cuatro_caminos_stone",Color("#f0eee6"))
	var shadow := _mat("cuatro_caminos_recess",Color("#343c43"))
	var glass := _mat("cuatro_caminos_glass",Color("#586874"))
	var roof := _mat("cuatro_caminos_roof",Color("#929ba6"))
	var cap := _mat("cuatro_caminos_roof_cap",Color("#858b93"))
	for material in [wall,trim,shadow,glass,roof,cap]:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var h := 10.8
	var ceiling := 5.08
	var fronts := _market_frontages(poly)
	var lower := _market_arcade_lower(poly,fronts)
	var portal_count := 0
	for face in fronts:
		if float(face.depth)>0.0: portal_count += 1
	# The original footprint stays unchanged above the portales. Only
	# the ground-floor walls move inward, including their collision mesh.
	if portal_count>0:
		if not _extrude(lower,0.0,ceiling,wall,tile): return
		if not _extrude(poly,ceiling,h,wall,tile): return
	else:
		if not _extrude(poly,0.0,h,wall,tile): return
	var floor_mat := _mat("cuatro_caminos_portal_floor",Color("#aaa79d"))
	var inner_trim := _mat("cuatro_caminos_inner_stone",Color("#c8c4b7"))
	var middle := Vector2.ZERO
	for p in poly: middle += p
	middle /= float(poly.size())
	var hull := Geometry2D.convex_hull(poly)
	if hull.size()>1 and hull[0].is_equal_approx(hull[hull.size()-1]): hull.remove_at(hull.size()-1)
	# The reference has a broad hipped roof and a raised central monitor.
	# Use a flat cap only on an irregular, nonconvex clipped source.
	if hull.size()==poly.size():
		var inner := _market_scaled(poly,middle,.81)
		var monitor := _market_scaled(poly,middle,.68)
		var monitor_top := _market_scaled(poly,middle,.61)
		_market_roof_band(poly,inner,h,13.1,roof,tile)
		_extrude(inner,13.05,13.15,roof,tile)
		_extrude(monitor,13.1,14.0,cap,tile)
		_market_roof_band(monitor,monitor_top,14.0,14.85,roof,tile)
		_extrude(monitor_top,14.80,14.90,cap,tile)
	else:
		_extrude(poly,h,h+.28,roof,tile)
	var primary := _front_edge(poly,true)
	if primary.is_empty(): primary = _front_edge(poly)
	var placed_columns: Array = []
	var placed_upper_corners: Array = []
	for face in fronts:
		var a: Vector3 = face.a
		var b: Vector3 = face.b
		var length := float(face.length)
		var t := (b-a).normalized()
		var mid: Vector3 = face.mid
		var n: Vector3 = face.normal
		var angle := atan2(n.x,n.z)
		var depth := float(face.depth)
		var arcade := depth>0.0
		if arcade:
			_market_portal_floor(face,poly,depth,floor_mat)
			print("Cuatro Caminos: portal real ",face.term," longitud=",length," profundidad=",depth)
		if not arcade: _market_ground_trim(face,lower,trim)
		for band in [[5.18,.32],[5.66,.24],[9.92,.26],[10.62,.36]]:
			_cube(mid+n*.09+Vector3.UP*float(band[0]),Vector3(length,float(band[1]),.30),trim,angle)
		if length<3.0: continue
		var count := maxi(1,roundi(length/3.65))
		var step := length/float(count)
		var opening := minf(step*.66,2.45)
		var main_side := not primary.is_empty() and mid.distance_to(primary.mid)<.3
		var entrance := floori(float(count)/2.0)
		for k in range(count):
			var p := a+t*(float(k)+.5)*step
			var central := main_side and k==entrance
			var door_height := 4.15 if central else 3.82
			var back := p-n*(depth-.04) if arcade else p
			if _wall_has_opening(lower,back+n*.045,n):
				_market_arch(back+n*.10+Vector3.UP*.32,n,t,opening+.28,door_height+.24,inner_trim if arcade else trim)
				_market_arch(back+n*.18+Vector3.UP*.39,n,t,opening,door_height,shadow)
			if arcade:
				# Square masonry pillars stand on the outer line; the
				# segmental arch spans the clear opening between them.
				var arch_center := p-n*.10
				_market_portal_arch(arch_center,t,n,step,ceiling,wall,tile)
				var pier := a+t*(float(k)*step+.48 if k==0 else float(k)*step)-n*.45
				if Geometry2D.is_point_in_polygon(Vector2(pier.x,pier.z),poly):
					_market_unique_column(pier,angle,ceiling,wall,trim,placed_columns)
				if k==count-1:
					var last := b-t*.48-n*.45
					if Geometry2D.is_point_in_polygon(Vector2(last.x,last.z),poly):
						_market_unique_column(last,angle,ceiling,wall,trim,placed_columns)
				var walk_a := a+t*float(k)*step-n*depth*.56
				var walk_b := a+t*float(k+1)*step-n*depth*.56
				var door := p-n*(depth-.55)
				if Geometry2D.is_point_in_polygon(Vector2(door.x,door.z),poly):
					monte_walkways.append({"a":walk_a,"b":walk_b,"door":door,"kind":"shop"})
			_cube(p+n*.10+Vector3.UP*7.62,Vector3(opening+.20,2.62,.22),trim,angle)
			_cube(p+n*.23+Vector3.UP*7.62,Vector3(opening,2.38,.20),glass,angle)
			# Glazing above, horizontal metal louvers below, as on the
			# restored market's facade.
			for bar in range(1,5):
				_cube(p+n*.34+Vector3.UP*(6.65+float(bar)*.18),Vector3(opening,.035,.055),shadow,angle)
			for bar in [-1.0,0.0,1.0]:
				_cube(p+t*float(bar)*opening*.25+n*.34+Vector3.UP*8.02,Vector3(.045,1.50,.055),trim,angle)
			_cube(p+n*.28+Vector3.UP*8.78,Vector3(opening+.27,.22,.31),trim,angle)
			_cube(p+n*.28+Vector3.UP*6.42,Vector3(opening+.27,.22,.31),trim,angle)
			if k>0:
				var pier := a+t*float(k)*step
				if not arcade and _wall_has_opening(lower,pier+n*.045,n):
					_cube(pier+n*.10+Vector3.UP*2.68,Vector3(.38,4.65,.34),trim,angle)
				_cube(pier+n*.12+Vector3.UP*7.92,Vector3(.40,3.95,.35),trim,angle)
				_cube(pier+n*.15+Vector3.UP*9.76,Vector3(.63,.34,.42),trim,angle)
		for corner in [a,b]:
			var duplicate := false
			for old in placed_upper_corners:
				if corner.distance_to(old)<.25: duplicate = true
			if duplicate: continue
			placed_upper_corners.append(corner)
			_cube(corner+Vector3.UP*((h+ceiling)*.5),Vector3(.55,h-ceiling,.55),trim,angle)
		if main_side:
			var p := a+t*(float(entrance)+.5)*step
			var gable := minf(step*1.20,4.6)
			var left := p-t*gable*.5+n*.18+Vector3.UP*10.6
			var right := p+t*gable*.5+n*.18+Vector3.UP*10.6
			var peak := p+n*.18+Vector3.UP*12.65
			_face(left,right,peak,n,trim,tile)
			_market_arch(p+n*.33+Vector3.UP*9.02,n,t,opening*.84,2.4,glass)
			_label("MERCADO DE CUATRO CAMINOS",p+n*.37+Vector3.UP*4.85,.011,angle,Color("#464c51"))
	market_drawn = true
	mapped_buildings += 1
	editable_buildings["landmark_cuatro_caminos"] = {"poly":poly,"center":Vector3(middle.x,0,middle.y),"height":14.9,"name":"Mercado de Cuatro Caminos","protected":true,"front":primary}
	print("Cuatro Caminos: mercado monumental generado, ",poly.size()," frentes; ",portal_count," frentes con portal real.")
	if portal_count<2: push_warning("Cuatro Caminos: revisar identificación de Monte y Cristina en el OSM local.")

func _market_side_details(poly: PackedVector2Array,primary: Dictionary,h: float) -> void:
	var stone := _mat("market_trim",Color("#c0b39b"))
	for i in range(poly.size()):
		var j := (i+1)%poly.size()
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[j].x,0,poly[j].y)
		var length := a.distance_to(b)
		if length<9.0:
			continue
		var mid := (a+b)*.5
		var tangent := (b-a).normalized()
		var n := Vector3(-tangent.z,0,tangent.x)
		var sample := mid+n*.25
		if Geometry2D.is_point_in_polygon(Vector2(sample.x,sample.z),poly):
			n = -n
		var road := _nearest_street(mid)
		if road.is_empty():
			continue
		var road_a: Vector3 = road.a
		var road_b: Vector3 = road.b
		var nearest := Geometry3D.get_closest_point_to_segment(mid,road_a,road_b)
		if nearest.distance_to(mid)>22.0 or n.dot(nearest-mid)<0.0:
			continue
		var count := clampi(roundi(length/4.2),2,32)
		var angle := atan2(n.x,n.z)
		for k in range(count+1):
			var p := a.lerp(b,float(k)/float(count))
			_cube(p-n*.04+Vector3.UP*(h*.48),Vector3(.24,h*.88,.12),stone,angle)
		if mid.distance_to(primary.mid)>1.0:
			_detail_front({"a":a,"b":b,"normal":n,"mid":mid,"road":road},h,0,false,true)

# A checked movement step for scripted NPCs. The capsule stays above
# shallow pavement and detects the whole person rather than a single ray.
# Lightweight shared pedestrian occupancy. Rebuild the grid at most
# once every six physics frames; check live positions in nearby cells.
func _pedestrian_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/2.5),floori(p.z/2.5))

func _refresh_pedestrian_cells() -> void:
	var frame := Engine.get_physics_frames()
	if frame-pedestrian_cell_frame<6: return
	pedestrian_cell_frame = frame
	pedestrian_cells.clear()
	var seen: Dictionary = {}
	for group in ["social_people","pedestrian_spacing"]:
		for node in get_tree().get_nodes_in_group(group):
			if not node is Node3D or not node.is_visible_in_tree() or node.is_queued_for_deletion(): continue
			var id: int = node.get_instance_id()
			if seen.has(id): continue
			seen[id] = true
			var key := _pedestrian_cell(node.global_position)
			if not pedestrian_cells.has(key): pedestrian_cells[key] = []
			pedestrian_cells[key].append(node)

func pedestrian_space_clear(actor: Node3D,at: Vector3,minimum: float = .65,allow_escape: bool = true) -> bool:
	_refresh_pedestrian_cells()
	var cell := _pedestrian_cell(at)
	for x in range(cell.x-1,cell.x+2):
		for z in range(cell.y-1,cell.y+2):
			for node in pedestrian_cells.get(Vector2i(x,z),[]):
				if not is_instance_valid(node) or node==actor or not node.is_visible_in_tree() or node.is_queued_for_deletion(): continue
				var other: Vector3 = node.global_position
				if absf(other.y-at.y)>1.0: continue
				var end := other
				if String(node.get_meta("incident_role",""))=="herido":
					end += node.global_transform.basis.y*1.75
					end.y = other.y
				var flat := Vector3(at.x,other.y,at.z)
				var nearest := Geometry3D.get_closest_point_to_segment(flat,other,end) if other.distance_squared_to(end)>.001 else other
				var distance := flat.distance_squared_to(nearest)
				if distance>=minimum*minimum: continue
				if allow_escape and is_instance_valid(actor):
					var current := Vector3(actor.global_position.x,other.y,actor.global_position.z)
					var previous := Geometry3D.get_closest_point_to_segment(current,other,end) if other.distance_squared_to(end)>.001 else other
					if distance>current.distance_squared_to(previous)+.0001: continue
				return false
	return true

func pedestrian_segment_clear(a: Vector3,b: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = pedestrian_body
	query.collision_mask = 1|4|8|16
	query.transform = Transform3D(Basis.IDENTITY,a+Vector3.UP*.95)
	if not space.intersect_shape(query,1).is_empty(): return false
	query.transform = Transform3D(Basis.IDENTITY,b+Vector3.UP*.95)
	if not space.intersect_shape(query,1).is_empty(): return false
	if a.distance_squared_to(b)<.0001: return true
	query.transform = Transform3D(Basis.IDENTITY,a+Vector3.UP*.95)
	query.motion = b-a
	var fraction := space.cast_motion(query)
	if fraction.size()<2 or fraction[0]<.999: return false
	for height in [.25,1.65]:
		var lift := Vector3.UP*float(height)
		var ray := PhysicsRayQueryParameters3D.create(a+lift,b+lift,1|4|8|16)
		ray.hit_from_inside = true
		if not space.intersect_ray(ray).is_empty(): return false
	return true

func get_npc_doorways_revision() -> int:
	return npc_doorways_revision

# Call after changing a doorway dictionary in place; array replacement and
# normal facade registration already invalidate dependent spatial indexes.
func invalidate_npc_doorways() -> void:
	npc_doorways_revision = maxi(0,npc_doorways_revision)+1

func _register_npc_door(threshold: Vector3,normal: Vector3,kind: String,width: float) -> void:
	if width<.72: return
	npc_doorways.append({"threshold":threshold,"normal":normal.normalized(),"kind":kind,"width":width})
	invalidate_npc_doorways()

func _monte_color(index: int) -> Color:
	var palette: Array[Color] = [Color("#d8d3c5"),Color("#c49c91"),Color("#82a8c7"),Color("#d1b77d"),Color("#8dbbc3"),Color("#a4bba5"),Color("#c8c6bc")]
	return palette[posmod(index,palette.size())]

func _nearest_monte_street(p: Vector3,tangent: Vector3) -> Dictionary:
	var best := 15.0
	var result: Dictionary = {}
	for edge in geography.roads_near(p,18.0):
		if not _is_monte_edge(edge): continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		if absf((b-a).normalized().dot(tangent))<.82: continue
		var q := Geometry3D.get_closest_point_to_segment(p,a,b)
		var dist := p.distance_to(q)
		if dist<best and dist>=float(edge.width)*.5:
			best = dist
			result = edge
	return result

func _monte_column(p: Vector3,h: float,paint: StandardMaterial3D,angle: float,history_seed: int = -1) -> void:
	var stone := _mat("monte_stone",Color("#a29d91"))
	var trim := _mat("monte_capital",Color("#d1c8b7"))
	_cube(p+Vector3.UP*.12,Vector3(.54,.24,.54),stone,angle,true)
	_cube(p+Vector3.UP*.30,Vector3(.43,.16,.43),stone,angle)
	_cube(p+Vector3.UP*(h-.11),Vector3(.56,.22,.56),trim,angle)
	_cube(p+Vector3.UP*(h-.30),Vector3(.44,.15,.44),trim,angle)
	var tile := Vector2i(floori(p.x/96.0),floori(p.z/96.0))
	var origin := Vector3(float(tile.x)*96.0,0,float(tile.y)*96.0)
	var key := str(tile)+":"+str(paint.get_instance_id())
	if history_seed<0:
		if not monte_columns.has(key):
			monte_columns[key] = {"origin":origin,"material":paint,"transforms":[]}
		monte_columns[key].transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(.35,h-.51,.35)),p+Vector3.UP*(h*.5+.025)-origin))
	else:
		var upper := _mat("historic_column_cream",Color("#d3cbb8"))
		var colors: Array[Color] = [Color("#456e81"),Color("#497b8e"),Color("#874d38"),Color("#557663"),Color("#bd8052"),Color("#78877d"),Color("#9f8a6d")]
		var lower_index := history_seed%colors.size()
		var lower := _mat("historic_column_base_"+str(lower_index),colors[lower_index])
		var split := minf(h-.46,1.12+float(history_seed%4)*.12)
		var low_y := .28
		var high_y := h-.23
		var width := .35+float(history_seed%3)*.025
		if history_seed%4==0:
			_cube(p+Vector3.UP*((low_y+split)*.5),Vector3(width,split-low_y,width),lower,angle)
			_cube(p+Vector3.UP*((split+high_y)*.5),Vector3(width,high_y-split,width),upper,angle)
		else:
			for band in [{"mat":lower,"lo":low_y,"hi":split},{"mat":upper,"lo":split,"hi":high_y}]:
				var material: StandardMaterial3D = band.mat
				var band_key := str(tile)+":"+str(material.get_instance_id())
				if not monte_columns.has(band_key): monte_columns[band_key] = {"origin":origin,"material":material,"transforms":[]}
				var bottom: float = band.lo
				var top: float = band.hi
				monte_columns[band_key].transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(width,top-bottom,width)),p+Vector3.UP*((top+bottom)*.5)-origin))
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = .18
	shape.height = h-.30
	collider.shape = shape
	var body := _chunk_body(tile,1)
	body.add_child(collider)
	collider.position = p+Vector3.UP*(h*.5)-body.position

func _flush_monte_columns() -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = .5
	cylinder.bottom_radius = .5
	cylinder.height = 1.0
	cylinder.radial_segments = 12
	for entry in monte_columns.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = cylinder
		multi.instance_count = entry.transforms.size()
		for i in range(multi.instance_count):
			multi.set_instance_transform(i,entry.transforms[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = entry.material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		node.add_to_group("city_shadow_batches")
		node.position = entry.origin
	monte_columns.clear()

func _monte_portal(front: Dictionary,poly: PackedVector2Array,depth: float,ceiling: float,idx: int,paint: Color,history_seed: int = -1,photo_home: bool = false) -> void:
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var n: Vector3 = front.normal
	var t := (b-a).normalized()
	var length := a.distance_to(b)
	var angle := atan2(n.x,n.z)
	var count := maxi(1,roundi(length/3.05))
	var step := length/float(count)
	var mat := _mat("monte_column"+str(idx),paint.lightened(.07))
	var trim := _mat("monte_capital",Color("#d1c8b7"))
	var floor_mat := _mat("monte_portal_shade",Color("#817c71"))
	# Clip the floor to the real mapped footprint, never extend into road.
	var strip := street_geometry.rect(a-n*depth*.5,b-n*depth*.5,depth-.07)
	for piece in Geometry2D.intersect_polygons(strip,poly):
		_draw_street_polygon(piece,.072,floor_mat,"monte_portal")
	for i in range(count):
		var p := a+t*(float(i)+.17)*step-n*.26
		if not photo_home and Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),poly):
			_monte_column(p,ceiling,mat,angle,history_seed)
		var door := a+t*(float(i)+.5)*step-n*(depth-.40)
		var walk_depth := minf(1.37,depth*.53)
		var run_a := a+t*float(i)*step-n*walk_depth
		var run_b := a+t*float(i+1)*step-n*walk_depth
		if Geometry2D.is_point_in_polygon(Vector2(door.x,door.z),poly):
			monte_walkways.append({"a":run_a,"b":run_b,"door":door,"kind":"shop" if (idx+i)%3==0 else "home"})
	if not photo_home:
		_cube((a+b)*.5-n*.07+Vector3.UP*(ceiling-.03),Vector3(length,.22,.27),trim,angle)
		_cube((a+b)*.5-n*.07+Vector3.UP*(ceiling+.18),Vector3(length,.14,.21),trim,angle)

func _detail_front(front: Dictionary,h: float,idx: int,portal: bool,market: bool,monte: bool = false,portal_depth: float = 2.25,lower: PackedVector2Array = PackedVector2Array(),local_dressing: bool = false, skip_ground: Dictionary = {}) -> void:
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var n: Vector3 = front.normal
	var t := (b-a).normalized()
	var length := a.distance_to(b)
	var angle := atan2(n.x,n.z)
	var stone := _mat("facade_trim",Color("#bcb3a0"))
	var door_mat := _mat("monte_joinery"+str(idx%3),[Color("#397e8d"),Color("#496b62"),Color("#80604b")][idx%3]) if monte else _mat("facade_door",Color("#627873"))
	var dark := _mat("facade_shadow",Color("#4a514c"))
	var iron := _mat("facade_iron",Color("#393d3a"))
	var patch := _mat("facade_wear",Color("#938a77"))
	var count := clampi(roundi(length/(4.2 if market else 2.9)),1,48)
	var step := length/float(count)
	var offset: float = -portal_depth+.07 if portal else .045
	for i in range(count):
		var p := a+t*(float(i)+.5)*step
		var q := p+n*offset
		var door_width := minf(step*.58,1.5)
		var ground_visible := lower.is_empty() or _wall_has_opening(lower,q,n)
		if not ground_visible and skip_ground.is_empty(): continue
		if not skip_ground.is_empty() and absf((p-Vector3(skip_ground.mid)).dot(t))<float(skip_ground.half)+step*.38:
			ground_visible = false
		if ground_visible:
			_cube(q+Vector3.UP*1.38,Vector3(door_width,2.50,.065),door_mat,angle)
			if not market:
				_register_npc_door(q+n*.04,n,"home",door_width)
			_cube(q+Vector3.UP*2.71,Vector3(minf(step*.74,1.85),.17,.12),stone,angle)
			if local_dressing and h>=2.90 and door_width>=.85:
				# Keep the original door and NPC entry. Add only thin decorative panels.
				_havana_door_detail(q,t,n,door_width,angle,idx,i,door_mat,iron)
			if monte:
				var opening := minf(step*.58,1.5)
				for side in [-1.0,1.0]:
					_cube(q+t*float(side)*(opening*.5+.065)+n*.07+Vector3.UP*1.37,Vector3(.13,2.55,.14),stone,angle)
				_cube(q+n*.07+Vector3.UP*.15,Vector3(opening+.20,.16,.16),stone,angle)
			if portal and not monte:
				var col := a+t*(float(i)+.12)*step+n*.04
				_cube(col+Vector3.UP*1.65,Vector3(.34,3.30,.34),stone,angle,true)
				_cube(col+Vector3.UP*.17,Vector3(.52,.32,.52),stone,angle)
				_cube(col+Vector3.UP*3.20,Vector3(.52,.22,.52),stone,angle)
		var floors := clampi(roundi(h/3.25),1,32)
		var floor_height := h/float(floors)
		for level in range(1,floors):
			var y := (float(level)+.5)*floor_height
			if y+1.07>h-.12: continue
			if level>=8:
				_cube(p+n*.045+Vector3.UP*y,Vector3(minf(step*.54,1.35),minf(1.72,floor_height*.60),.10),dark,angle)
				continue
			var w := minf(step*.54,1.35)
			_cube(p+n*.05+Vector3.UP*y,Vector3(w,1.88,.08),dark,angle)
			_cube(p+n*.10+Vector3.UP*y,Vector3(.065,1.86,.10),door_mat,angle)
			_cube(p+n*.11+Vector3.UP*(y+.99),Vector3(w+.25,.13,.19),stone,angle)
			_cube(p+n*.11+Vector3.UP*(y-.99),Vector3(w+.25,.13,.19),stone,angle)
			if local_dressing and level<=3 and w>=.72 and posmod(idx+i+level,4)==0:
				# A horizontal transom creates older tall wooden window proportions.
				_cube(p+n*.105+Vector3.UP*(y+.50),Vector3(w,.055,.09),door_mat,angle)
			if market or idx%3!=0:
				_cube(p+n*.24+Vector3.UP*(y-.98),Vector3(w+.50,.15,.65),stone,angle)
				if local_dressing and level<=3:
					_havana_balcony_rail(p,t,n,y,w,angle,idx,stone,iron)
				else:
					_cube(p+n*.56+Vector3.UP*(y-.45),Vector3(w+.46,.045,.07),iron,angle)
					for k in range(5):
						var pos := p+t*(float(k)/4.0-.5)*(w+.4)+n*.56
						_cube(pos+Vector3.UP*(y-.70),Vector3(.04,.50,.04),iron,angle)
				# Small, sparse laundry on existing upper-floor railings, never the market.
				if not market and level<=2 and posmod(idx*7+i*3+level,7)==0 and _havana_detail_near(p):
					_balcony_laundry(p,t,n,y,w,angle,idx+i+level)
				if not market and level<=2 and posmod(idx*5+i+level,9)==0 and _havana_detail_near(p):
					_balcony_planter(p,t,n,y,w,angle)
			if not market and posmod(idx+i*3+level,5)==0 and _havana_detail_near(p):
				_window_shutters(p,t,n,y,w,angle,door_mat)
			elif local_dressing and idx%3==0 and level<=2 and w>=.75 and posmod(idx+i+level,3)==0:
				# A sparse iron grille on windows without balconies or shutters.
				for bar in [-.28,0.0,.28]:
					_cube(p+t*w*float(bar)+n*.16+Vector3.UP*y,Vector3(.035,1.70,.045),iron,angle)
				_cube(p+n*.17+Vector3.UP*y,Vector3(w*.82,.045,.05),iron,angle)
		if not market and ground_visible:
			var wear_seed := posmod(idx*13+i*7,11)
			var wear_x := minf(step*.22,.62)*(1.0 if wear_seed%2==0 else -1.0)
			var worn := q+t*wear_x+Vector3.UP*(.32+float(wear_seed%4)*.32)
			var patch_width := minf(step*.32,.28+float(wear_seed%5)*.11)
			if lower.is_empty() or _wall_has_opening(lower,worn,n):
				_cube(worn+n*.01,Vector3(patch_width,.18+float(wear_seed%3)*.11,.012),patch,angle)
	_cube((a+b)*.5+n*.08+Vector3.UP*(h-.16),Vector3(length,.24,.19),stone,angle)

# Residential dressing shares the existing spatial MultiMesh batches and
# detail distance; no collision, individual NPC, texture download or physics.
func _havana_detail_near(p: Vector3) -> bool:
	return p.distance_squared_to(texture_anchor)<=62500.0 or p.distance_squared_to(texture_market)<=32400.0

func _havana_door_detail(q: Vector3,t: Vector3,n: Vector3,w: float,angle: float,idx: int,bay: int,wood: StandardMaterial3D,iron: StandardMaterial3D) -> void:
	var style := posmod(idx+bay,3)
	var trim := _mat("havana_door_inset_"+str(idx%3),[Color("#37534d"),Color("#4d5b53"),Color("#605043")][idx%3])
	if style==0:
		# Double wooden leaf with a recessed panel on each side.
		for side in [-1.0,1.0]:
			var p := q+t*w*.24*float(side)+n*.043
			_cube(p+Vector3.UP*.76,Vector3(w*.34,.76,.025),trim,angle)
			_cube(p+Vector3.UP*1.85,Vector3(w*.34,.84,.025),trim,angle)
		_cube(q+n*.056+Vector3.UP*1.38,Vector3(.045,2.42,.045),wood,angle)
	elif style==1:
		# Glazed upper door with metal divisions, no transparent materials.
		var glass := _mat("havana_door_glass",Color("#435551"))
		_cube(q+n*.043+Vector3.UP*1.94,Vector3(w*.66,.78,.026),glass,angle)
		_cube(q+n*.062+Vector3.UP*1.94,Vector3(.04,.78,.035),iron,angle)
		_cube(q+n*.062+Vector3.UP*1.94,Vector3(w*.66,.045,.035),iron,angle)
	else:
		# Narrow wooden slats across the upper half.
		for k in range(5):
			_cube(q+n*.048+Vector3.UP*(1.52+float(k)*.16),Vector3(w*.70,.035,.032),trim,angle)
	_cube(q+t*w*.30+n*.062+Vector3.UP*1.14,Vector3(.06,.11,.045),iron,angle)

func _havana_balcony_rail(p: Vector3,t: Vector3,n: Vector3,y: float,w: float,angle: float,idx: int,stone: StandardMaterial3D,iron: StandardMaterial3D) -> void:
	# Three silhouettes, identical balcony footprint and railing height.
	# Same spatial batches and no collisions; the detailed pieces use the existing LOD.
	var style := posmod(idx,3)
	var top := stone if style==1 else iron
	_cube(p+n*.56+Vector3.UP*(y-.45),Vector3(w+.46,.07 if style==1 else .045,.10 if style==1 else .07),top,angle)
	for k in range(5):
		var at := p+t*(float(k)/4.0-.5)*(w+.4)+n*.56
		if style==1:
			_cube(at+Vector3.UP*(y-.70),Vector3(.09,.50,.10),stone,angle)
			_cube(at+Vector3.UP*(y-.69),Vector3(.14,.20,.14),stone,angle)
		else:
			_cube(at+Vector3.UP*(y-.70),Vector3(.04,.50,.04),iron,angle)
			if style==2 and k>0 and k<4:
				# Stylized square ornaments with no separate mesh nodes.
				_cube(at+Vector3.UP*(y-.70),Vector3(.10,.10,.04),iron,angle)
	# Short side returns close the ends without expanding past the existing slab.
	for side in [-1.0,1.0]:
		var at := p+t*float(side)*(w+.4)*.5+n*.32
		_cube(at+Vector3.UP*(y-.45),Vector3(.05,.045,.48),top,angle)
		_cube(at+Vector3.UP*(y-.70),Vector3(.04,.50,.04),top,angle)

func _havana_roof_cistern(poly: PackedVector2Array,center: Vector3,h: float) -> void:
	# Rectangular rooftop water storage. Refuse narrow or concave edges;
	# a conservative radius covers every corner and keeps it inside the lot.
	var point := Vector2(center.x,center.z)
	if not Geometry2D.is_point_in_polygon(point,poly): return
	for i in range(poly.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(point,poly[i],poly[(i+1)%poly.size()])
		if point.distance_to(nearest)<1.25: return
	var base := _mat("havana_cistern_base",Color("#96938b"))
	var tank := _mat("havana_cistern_dark",Color("#454b48"))
	var lid := _mat("havana_cistern_lid",Color("#656b65"))
	var p := Vector3(center.x,h,center.z)
	# Shared sector MultiMeshes, close-range only; no new physics or shadows.
	_cube(p+Vector3.UP*.10,Vector3(1.36,.20,1.06),base,0.0,false,true)
	_cube(p+Vector3.UP*.59,Vector3(1.13,.78,.86),tank,0.0,false,true)
	_cube(p+Vector3.UP*1.01,Vector3(1.18,.06,.91),lid,0.0,false,true)

func _balcony_planter(p: Vector3,t: Vector3,n: Vector3,y: float,w: float,angle: float) -> void:
	var center := p+t*w*.26+n*.38+Vector3.UP*(y-.80)
	var terracotta := _mat("havana_planter",Color("#9f684b"))
	var leaf := _mat("havana_plant",Color("#557b43"))
	_cube(center,Vector3(.22,.16,.20),terracotta,angle)
	_cube(center+Vector3.UP*.17,Vector3(.23,.19,.13),leaf,angle)
	_cube(center+Vector3.UP*.24,Vector3(.11,.16,.11),leaf,angle+.55)

func _window_shutters(p: Vector3,t: Vector3,n: Vector3,y: float,w: float,angle: float,material: StandardMaterial3D) -> void:
	# Thin panels stay inside each window bay and never occupy the walkway.
	var width := w*.31
	for side in [-1.0,1.0]:
		var q := p+t*float(side)*w*.32+n*.13+Vector3.UP*y
		_cube(q,Vector3(width,1.72,.045),material,angle+float(side)*.12)

func _balcony_laundry(p: Vector3,t: Vector3,n: Vector3,y: float,w: float,angle: float,seed_value: int) -> void:
	var colors: Array[Color] = [Color("#e0d9ca"),Color("#39699a"),Color("#9c3d49"),Color("#7a8c80"),Color("#ccad63")]
	for i in range(2):
		var index := posmod(seed_value+i*2,colors.size())
		var cloth := _mat("havana_laundry_"+str(index),colors[index])
		var width := minf(.34,w*.30)
		var height := .29+float(posmod(seed_value+i,3))*.075
		var center := p+t*(float(i)-.5)*w*.45+n*.61+Vector3.UP*(y-.45-height*.5)
		_cube(center,Vector3(width,height,.025),cloth,angle)

# Beveled Cuban enamel plate: eight corners, dark outline, white center.
func _plaque_layer(p: Vector3,normal: Vector3,width: float,height: float,material: StandardMaterial3D) -> void:
	var tangent := Vector3(normal.z,0,-normal.x)
	var cut := minf(height*.19,width*.09)
	var vertices := [
		Vector2(-width*.5+cut,-height*.5),Vector2(width*.5-cut,-height*.5),
		Vector2(width*.5,-height*.5+cut),Vector2(width*.5,height*.5-cut),
		Vector2(width*.5-cut,height*.5),Vector2(-width*.5+cut,height*.5),
		Vector2(-width*.5,height*.5-cut),Vector2(-width*.5,-height*.5+cut)
	]
	var tile := Vector2i(floori(p.x/96.0),floori(p.z/96.0))
	var key := "plaque:"+str(tile)+":"+str(material.get_instance_id())
	if not map_surfaces.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		surface.set_material(material)
		map_surfaces[key] = surface
	var st: SurfaceTool = map_surfaces[key]
	for i in range(1,vertices.size()-1):
		for v in [vertices[0],vertices[i],vertices[i+1]]:
			st.set_normal(normal)
			st.add_vertex(p+tangent*float(v.x)+Vector3.UP*float(v.y))

func _make_corner_plaques() -> void:
	var white := _mat("street_plaque_white",Color("#e8e9e5"))
	var black := _mat("street_plaque_border",Color("#151f2b"))
	var concrete := _mat("street_plaque_post",Color("#797c72"))
	var placed: Dictionary = {}
	for node_id in geography.junctions:
		var incident: Array = geography.junctions[node_id]
		var unique: Dictionary = {}
		for road in incident:
			if bool(road.driveable) and String(road.name)!="Calle sin nombre":
				unique[geography.street_label(String(road.name))] = true
		if unique.size()<2:
			continue
		var corner: Vector3 = geography.points[node_id]
		var done: Dictionary = {}
		for road in incident:
			if not bool(road.driveable) or String(road.name)=="Calle sin nombre":
				continue
			var label: String = geography.street_label(String(road.name))
			var other: Vector3 = road.b if road.a_id==node_id else road.a
			var d := (other-corner).normalized()
			var right := Vector3(-d.z,0,d.x)
			var run := minf(9.0,corner.distance_to(other)*.55)
			for sign_side in [-1.0,1.0]:
				var outward := right*float(sign_side)
				var p := corner+d*run+outward*(float(road.width)*.5+1.0)
				if not _street_clear(p,.10):
					continue
				# Mapped footprints do not guarantee a rendered wall at 2.5m
				# (portals and recessed storefronts are common). Use a real
				# freestanding support on the verified sidewalk instead.
				var pos := p
				var normal := -outward
				var width := clampf(float(label.length())*.105+.27,.68,2.15)
				var found := false
				for shift in [0.0,1.1,-1.1,2.2,-2.2,3.3,-3.3]:
					var candidate: Vector3 = p+d*float(shift)
					if not _street_clear(candidate,.10) or not _utility_open(candidate): continue
					var q := Vector2(candidate.x,candidate.z)
					var tiny := PackedVector2Array([q-Vector2(.08,.08),q+Vector2(.08,-.08),q+Vector2(.08,.08),q+Vector2(-.08,.08)])
					var sidewalk := false
					for poly in street_geometry.near(street_geometry.protected_index,tiny):
						if Geometry2D.is_point_in_polygon(q,poly):
							sidewalk = true
							break
					if not sidewalk: continue
					var clear := true
					for id in _utility_near(candidate,2.5):
						var pole: Vector3 = utility_poles[int(id)].p
						if candidate.distance_to(pole)<width*.5+.32: clear = false
					var cell := Vector2i(floori(candidate.x/2.0),floori(candidate.z/2.0))
					for ix in range(-1,2):
						for iz in range(-1,2):
							for old in placed.get(cell+Vector2i(ix,iz),[]):
								if candidate.distance_to(Vector3(old))<1.65: clear = false
					if not clear: continue
					pos = candidate
					if not placed.has(cell): placed[cell] = []
					placed[cell].append(pos)
					found = true
					break
				if not found: continue
				var key := label+":"+str(Vector2i(roundi(pos.x/2.0),roundi(pos.z/2.0)))
				if done.has(key): continue
				done[key] = true
				var angle := atan2(normal.x,normal.z)
				var y := 2.48
				# Opaque solid-backed sign, with the support ending under the plate.
				_cube(pos+Vector3.UP*1.17,Vector3(.09,2.34,.09),concrete,angle)
				_cube(pos+Vector3.UP*y,Vector3(width,.31,.085),black,angle)
				for side in [-1.0,1.0]:
					var facing := normal*float(side)
					_cube(pos+Vector3.UP*y+facing*.047,Vector3(width-.085,.235,.014),white,angle)
					var plate := _label(label,pos+Vector3.UP*y+facing*.060,minf(.0038,(width-.13)/(float(label.length())*29.0)),atan2(facing.x,facing.z),Color("#151d28"))
					plate.outline_size = 0
					plate.double_sided = false
					plate.no_depth_test = false
					plate.alpha_cut = Label3D.ALPHA_CUT_DISCARD
				plaque_count += 1

func _local_cube(c: Vector3,basis: Basis,p: Vector3,size: Vector3,material: StandardMaterial3D,solid: bool = false) -> void:
	_cube(c+basis*p,size,material,atan2(basis.z.x,basis.z.z),solid)

func _label(words: String,at: Vector3,pixel: float,angle: float,color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font_size = 48
	label.pixel_size = pixel
	label.outline_size = 3
	label.modulate = color
	label.visibility_range_end = 85.0
	label.visibility_range_end_margin = 5.0
	add_child(label)
	label.position = at
	label.rotation.y = angle
	return label

func _facade(lot: Dictionary,index: int,service: String) -> void:
	var c: Vector3 = lot.center
	var front: Vector3 = lot.front
	if service.begins_with("HOSPITAL") or service=="PNR":
		incident_services["hospital" if service.begins_with("HOSPITAL") else "police"] = c+front*4.8
	var angle := atan2(front.x,front.z)
	var basis := Basis(Vector3.UP,angle)
	var palette: Array[Color] = [Color("#d8d3c5"),Color("#d2c6ad"),Color("#82a8c7"),Color("#c49c91"),Color("#d1b77d"),Color("#b9b5ab"),Color("#a4bba5")]
	var monte := _arcade_edge(lot.edge)
	var plaster := _mat("monte_wall"+str(index%7),_monte_color(index)) if monte else _mat("plaster"+str(index%7),palette[index%7])
	var weathered := _mat("weathered",Color("#8d8574"))
	var stone := _mat("old_stone",Color("#b3aa96"))
	var doors := _mat("old_door",Color("#5e7773"))
	var recess := _mat("dark_recess",Color("#494d47"))
	var iron := _mat("iron",Color("#43433d"))
	var upper := 1+index%3
	var h: float = float(upper)*3.1
	if service=="LA ALBORADA":
		plaster = _mat("alborada_wall",Color("#91a9a9"))
		doors = _mat("alborada_blue",Color("#47677e"))
	var portal: bool = bool(lot.get("portal",false)) or monte
	var face_z: float = 1.52 if portal else 4.43
	# Deep covered portal, facade behind columns, upper floors above walkway.
	if portal or service in ["BODEGA","HOSPITAL • LA DEPENDIENTE"]:
		_local_cube(c,basis,Vector3(0,.065,2.8),Vector3(8.8,.13,3.3),stone,true)
	if service in ["BODEGA","HOSPITAL • LA DEPENDIENTE"]:
		face_z = 1.52
		_public_room(c,basis,plaster,service)
	else:
		var lower_wall := _mat("monte_shaded_infill"+str(index%7),_monte_color(index).darkened(.18)) if monte and portal else plaster
		_local_cube(c,basis,Vector3(0,1.55,-1.45 if portal else 0.0),Vector3(8.8,3.1,5.9 if portal else 8.8),lower_wall,true)
	_local_cube(c,basis,Vector3(0,3.05,0),Vector3(8.8,.24,9.0),stone,true)
	if upper>1:
		_local_cube(c,basis,Vector3(0,3.1+(h-3.1)*.5,0),Vector3(8.8,h-3.1,8.8),plaster,true)
	_local_cube(c,basis,Vector3(0,h+.07,0),Vector3(8.95,.14,9.0),stone)
	for x in ([-4.15,-1.4,1.4,4.15] if portal else []):
		if monte:
			_monte_column(c+basis*Vector3(float(x),0,4.10),3.0,plaster,angle)
		else:
			_local_cube(c,basis,Vector3(float(x),1.58,4.10),Vector3(.36,3.0,.36),stone,true)
			_local_cube(c,basis,Vector3(float(x),.18,4.10),Vector3(.52,.31,.52),weathered)
			_local_cube(c,basis,Vector3(float(x),2.96,4.10),Vector3(.50,.21,.50),stone)
	if monte and portal:
		monte_walkways.append({"a":c+basis*Vector3(-4.15,0,2.7),"b":c+basis*Vector3(4.15,0,2.7),"door":c+basis*Vector3(0,0,2.05),"kind":"shop" if not service.is_empty() else "home"})
		var shade := _mat("monte_portal_shade",Color("#817c71"))
		_local_cube(c,basis,Vector3(0,.139,2.77),Vector3(8.72,.012,3.06),shade)
	for x in [-2.7,0.0,2.7]:
		if service not in ["BODEGA","HOSPITAL • LA DEPENDIENTE"] or float(x)!=0.0:
			_local_cube(c,basis,Vector3(float(x),1.35,face_z),Vector3(1.12,2.55,.06),doors)
			if service.is_empty():
				_register_npc_door(c+basis*Vector3(float(x),0,face_z+.04),front,"home",1.12)
		_local_cube(c,basis,Vector3(float(x),2.77,face_z+.04),Vector3(1.34,.16,.12),stone)
		for floor in range(1,upper):
			var y := float(floor)*3.1+1.5
			_local_cube(c,basis,Vector3(float(x),y,4.43),Vector3(1.0,1.85,.07),recess)
			_local_cube(c,basis,Vector3(float(x),y,4.49),Vector3(.05,1.8,.07),doors)
			if index%3!=0:
				_local_cube(c,basis,Vector3(float(x),y-.94,4.63),Vector3(1.65,.15,.55),stone)
				_local_cube(c,basis,Vector3(float(x),y-.43,4.90),Vector3(1.65,.05,.07),iron)
				for k in range(5):
					_local_cube(c,basis,Vector3(float(x)-.7+float(k)*.35,y-.68,4.90),Vector3(.045,.48,.045),iron)
				if service.is_empty() and floor<=2 and posmod(index+floor+roundi(float(x)),7)==0 and _havana_detail_near(c):
					_balcony_laundry(c+basis*Vector3(float(x),0,4.34),basis.x,front,y+.02,1.0,angle,index+floor)
	# Irregular weathering patches; graphics deliberately lightweight.
	for k in range(4):
		var px := -3.85+fmod(float(index*17+k*13)*.37,7.7)
		var py := .40+fmod(float(index+k*3)*.73,2.2)
		_local_cube(c,basis,Vector3(px,py,face_z+.006),Vector3(.48+float(k)*.12,.30,.008),weathered)
	if service=="LA ALBORADA":
		# Recognizable shopfront, not a surveyed reproduction.
		_local_cube(c,basis,Vector3(0,1.36,face_z+.07),Vector3(5.8,2.28,.075),doors)
		for x in [-1.94,0.0,1.94]:
			_local_cube(c,basis,Vector3(float(x),1.56,face_z+.12),Vector3(1.65,1.48,.055),recess)
			_local_cube(c,basis,Vector3(float(x),.68,face_z+.15),Vector3(1.65,.12,.11),stone)
	if not service.is_empty():
		_local_cube(c,basis,Vector3(0,2.65,face_z+.10),Vector3(5.2,.48,.10),doors)
		_label(service,c+basis*Vector3(0,2.66,face_z+.17),.010,angle,Color("#fff2cb"))
	elif portal and not monte and index%13==0 and residents.size()<45:
		_vendor(lot,index)
	elif portal and not monte and index%5==0 and residents.size()<65:
		_citizen(lot,index,false)

func _public_room(c: Vector3,basis: Basis,wall: StandardMaterial3D,service: String) -> void:
	var floor_mat := _mat("public_floor",Color("#b9b5a5"))
	var wood := _mat("public_wood",Color("#8e785f"))
	var metal := _mat("public_metal",Color("#b7bdb8"))
	_local_cube(c,basis,Vector3(0,.045,-1.45),Vector3(8.8,.09,5.9),floor_mat,true)
	_local_cube(c,basis,Vector3(0,1.55,-4.28),Vector3(8.8,3.10,.18),wall,true)
	for side in [-1.0,1.0]:
		var v: float = float(side)
		_local_cube(c,basis,Vector3(v*4.3,1.55,-1.45),Vector3(.18,3.1,5.9),wall,true)
		_local_cube(c,basis,Vector3(v*2.65,1.55,1.48),Vector3(3.3,3.1,.15),wall,true)
	# Use the central doorway to enter and leave; keep other premises closed.
	_local_cube(c,basis,Vector3(0,1.2,1.48),Vector3(1.95,2.4,.13),wood,true)
	_local_cube(c,basis,Vector3(0,2.8,1.48),Vector3(1.95,.7,.13),wall,true)
	_local_cube(c,basis,Vector3(0,.60,-2.4),Vector3(3.1,1.0,.85),wood,true)
	if service=="BODEGA":
		for y in [.55,1.05,1.55]:
			_local_cube(c,basis,Vector3(-3.6,float(y),-1.65),Vector3(.85,.09,3.6),wood,true)
			for k in range(5):
				_local_cube(c,basis,Vector3(-3.6,float(y)+.15,-3.0+float(k)*.64),Vector3(.34,.24,.25),_mat("food_package",Color("#c5a773")))
	else:
		for x in [-3.1,3.1]:
			_local_cube(c,basis,Vector3(float(x),.50,-1.0),Vector3(1.1,.15,2.1),metal,true)
			_local_cube(c,basis,Vector3(float(x),.66,-1.0),Vector3(1.02,.18,2.0),_mat("hospital_linen",Color("#e3e5dc")))
		_local_cube(c,basis,Vector3(0,2.35,-4.10),Vector3(.25,.85,.05),_mat("hospital_cross",Color("#9f4941")))
		_local_cube(c,basis,Vector3(0,2.35,-4.10),Vector3(.85,.25,.05),_mat("hospital_cross",Color("#9f4941")))
	public_rooms.append({"name":service,"center":c,"basis":basis})

func _citizen(lot: Dictionary,index: int,sitting: bool) -> Node3D:
	var c: Vector3 = lot.center
	var f: Vector3 = lot.front
	var basis := Basis(Vector3.UP,atan2(f.x,f.z))
	var p := c+basis*Vector3(-2.1,0,2.55)
	# Use the shared invisible motion rig and realistic streamed avatar,
	# not a separate block-built human. A vendor stands beside the stool.
	var npc: Node3D = load("res://street_person.gd").new()
	add_child(npc)
	npc.call("setup",2000+index,false,true)
	if sitting: p -= basis.x*.65
	npc.position = p
	npc.rotation.y = atan2(f.x,f.z)
	npc.set("social_context","worker" if sitting else "street")
	residents.append({"id":"citizen_"+str(index),"node":npc,"role":"vendedor" if sitting else "vecino","home":str(lot.edge.name),"origin":p,"direction":basis.x,"sitting":sitting,"phase":float(index)*.87})
	return npc

func _vendor(lot: Dictionary,index: int) -> void:
	var c: Vector3 = lot.center
	var front: Vector3 = lot.front
	var basis := Basis(Vector3.UP,atan2(front.x,front.z))
	var angle := atan2(front.x,front.z)
	var wood := _mat("vendor_wood",Color("#92724e"))
	_local_cube(c,basis,Vector3(-2.1,.25,2.55),Vector3(.55,.5,.55),wood,true)
	_citizen(lot,index,true)
	_local_cube(c,basis,Vector3(-.95,.55,2.9),Vector3(1.55,.8,.76),wood,true)
	var products: Array[String] = ["Picadillo","Pollo","Cuchillos","Gafas","Frutas","Pan"]
	var name_value: String = products[index%products.size()]
	_label("SE VENDE "+name_value.to_upper(),c+basis*Vector3(-.95,1.38,2.92),.006,angle,Color("#fff4cc"))
	for i in range(3):
		var p := c+basis*Vector3(-1.4+float(i)*.42,1.02,2.9)
		_cube(p,Vector3(.27,.12,.22),_mat("goods"+str(index%3),[Color("#9d6551"),Color("#d4c59f"),Color("#6e795d")][index%3]),angle)
	# Physical selectable sample on table. No purchase is simulated yet.
	var item := StaticBody3D.new()
	item.collision_layer = 16
	item.collision_mask = 0
	add_child(item)
	item.position = c+basis*Vector3(-.95,1.03,3.05)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(.45,.35,.35)
	col.shape = shape
	item.add_child(col)
	item.set_meta("product",name_value)
	shop_items.append(item)

# Sample the rendered road, not just the centreline from the chosen
# frontage. A full van footprint must fit the road without touching a lot.
func _repark_home_van() -> void:
	var center := home_root.position
	var front := home_root.transform.basis.z.normalized()
	var along := home_root.transform.basis.x.normalized()
	var best := INF
	var found := false
	for edge in geography.roads_near(center,65.0):
		if not bool(edge.driveable): continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var d := (b-a).normalized()
		if absf(d.dot(along))<.75:
			continue
		var q := Geometry3D.get_closest_point_to_segment(center,a,b)
		if q.distance_to(center)>45.0: continue
		var side := Vector3(-d.z,0,d.x)
		if side.dot(center-q)<0.0: side = -side
		for offset_value in [0.0,2.5,-2.5,5.0,-5.0,8.0,-8.0,12.0,-12.0]:
			var offset := float(offset_value)
			var base := Geometry3D.get_closest_point_to_segment(q+d*offset,a,b)
			for lateral in [maxf(0.0,float(edge.width)*.5-1.35),0.0]:
				var p := base+side*float(lateral)
				if (p-center).dot(front)<0.0: continue
				var footprint := street_geometry.rect(p-d*2.65,p+d*2.65,2.30)
				var safe := true
				for v in footprint:
					if not street_geometry.point_on_road(Vector3(v.x,0,v.y)):
						safe = false
						break
				if not safe or not street_geometry.point_on_road(p): continue
				for lot in _lots_near(p):
					if not Geometry2D.intersect_polygons(footprint,_lot_polygon(lot)).is_empty():
						safe = false
						break
				if not safe: continue
				var score := p.distance_squared_to(center)+(1.0-absf(d.dot(along)))*100.0
				if score<best:
					best = score
					found = true
					van_spawn = p+Vector3.UP*.06
					van_angle = atan2(d.x,d.z)
	if not found:
		push_warning("No se encontró estacionamiento completo sobre el asfalto cerca de la vivienda.")

func _make_humble_home(lot: Dictionary) -> void:
	home_building = true
	var c: Vector3 = lot.center
	var front: Vector3 = lot.front
	var basis := Basis(Vector3.UP,atan2(front.x,front.z))
	var angle := atan2(front.x,front.z)
	home_root = Node3D.new()
	add_child(home_root)
	home_root.transform = Transform3D(basis,c)
	home_edge = lot.edge
	home_spawn = home_root.to_global(Vector3(0,.96,3.35))
	van_spawn = lot.curb+lot.outward*(float(lot.edge.width)*.5-1.25)+Vector3.UP*.06
	var d: Vector3 = lot.d
	van_angle = atan2(d.x,d.z)
	var wall := _mat("home_old",Color("#b4b29a"))
	var trim := _mat("home_trim",Color("#777c66"))
	var wood := _mat("home_wood_cuba",Color("#795b44"))
	var floor_mat := _mat("home_floor_cuba",Color("#b4a89a"))
	var dark := _mat("home_dark_cuba",Color("#504d45"))
	var cloth := _mat("home_cloth",Color("#aaa9a0"))
	_local_cube(c,basis,Vector3(0,.05,0),Vector3(8.8,.10,9),floor_mat,true)
	for level in [0,1]:
		var y := 1.55+float(level)*3.10
		for x in [-4.3,4.3]:
			_local_cube(c,basis,Vector3(float(x),y,-1.45),Vector3(.18,3.10,5.9),wall,true)
		_local_cube(c,basis,Vector3(0,y,-4.4),Vector3(8.6,3.10,.18),wall,true)
	for x in [-2.6,2.6]:
		_local_cube(c,basis,Vector3(float(x),1.55,1.55),Vector3(3.5,3.1,.16),wall,true)
	_local_cube(c,basis,Vector3(0,2.76,1.55),Vector3(1.7,.68,.16),wall,true)
	_local_cube(c,basis,Vector3(0,1.16,1.55),Vector3(1.5,2.30,.12),wood,true)
	_local_cube(c,basis,Vector3(0,4.65,1.55),Vector3(8.6,3.1,.18),wall,true)
	_local_cube(c,basis,Vector3(0,6.24,0),Vector3(8.9,.22,9.0),wall,true)
	for x in [-4.1,0.0,4.1]:
		_local_cube(c,basis,Vector3(float(x),1.55,4.0),Vector3(.36,3.1,.36),trim,true)
	# Humble colonial facade: cornice, tall shutters, and iron balcony.
	_local_cube(c,basis,Vector3(0,3.23,1.73),Vector3(8.55,.22,.34),trim)
	_local_cube(c,basis,Vector3(0,6.10,1.73),Vector3(8.55,.25,.30),trim)
	for x in [-2.5,2.5]:
		var xx: float = float(x)
		_local_cube(c,basis,Vector3(xx,4.66,1.66),Vector3(1.45,2.20,.06),dark)
		_local_cube(c,basis,Vector3(xx,4.66,1.72),Vector3(1.35,2.07,.065),wood)
		for k in range(7):
			_local_cube(c,basis,Vector3(xx,3.82+float(k)*.26,1.77),Vector3(1.24,.055,.035),trim)
		_local_cube(c,basis,Vector3(xx,3.60,1.95),Vector3(1.85,.15,.68),trim)
		_local_cube(c,basis,Vector3(xx,4.31,2.24),Vector3(1.85,.065,.06),dark)
		for k in range(7):
			_local_cube(c,basis,Vector3(xx-.84+float(k)*.28,3.99,2.24),Vector3(.045,.66,.045),dark)
	# Upper floor, leaving a staircase opening along the east wall.
	_local_cube(c,basis,Vector3(-1.16,3.10,-1.45),Vector3(6.1,.20,5.9),floor_mat,true)
	_local_cube(c,basis,Vector3(3.15,3.10,-3.90),Vector3(2.3,.20,1.05),floor_mat,true)
	_local_cube(c,basis,Vector3(0,3.10,3.0),Vector3(8.8,.20,2.9),wall,true)
	for i in range(16):
		var step_h := float(i+1)*.20
		_local_cube(c,basis,Vector3(3.15,step_h*.5,.95-float(i)*.27),Vector3(1.45,step_h,.28),wood,true)
	# Two upstairs bedrooms, accessible from east corridor.
	for z in [-2.9,.05]:
		var zz: float = float(z)
		_home_default("home_bed_"+str(int(zz*100)),"Cama",Vector3(-2.75,3.2,zz),PI/2.0,"#aaa9a0")
		_local_cube(c,basis,Vector3(-.65,3.55,zz-.55),Vector3(.60,.70,.58),wood,true)
	_home_default("home_bed_wall_a","Pared",Vector3(-2.72,3.2,-1.35),0.0,"#b4b29a")
	_home_default("home_bed_wall_b","Pared",Vector3(.30,3.2,-1.35),0.0,"#b4b29a")
	# Modest ground-floor living room, kitchen and bathroom corner.
	_local_cube(c,basis,Vector3(-2.7,.46,.30),Vector3(1.0,.72,1.9),trim,true)
	_local_cube(c,basis,Vector3(-3.14,.91,.30),Vector3(.18,.68,1.9),trim)
	_local_cube(c,basis,Vector3(-.8,.42,.25),Vector3(.8,.65,.65),wood,true)
	_local_cube(c,basis,Vector3(-.8,.92,.25),Vector3(.55,.37,.24),dark)
	_local_cube(c,basis,Vector3(-2.7,.54,-3.85),Vector3(2.5,.9,.75),wood,true)
	_local_cube(c,basis,Vector3(-2.7,1.03,-3.85),Vector3(2.5,.08,.75),floor_mat)
	_local_cube(c,basis,Vector3(-3.0,1.09,-3.85),Vector3(.52,.08,.45),dark)
	_local_cube(c,basis,Vector3(-.9,.98,-3.9),Vector3(.7,1.8,.75),cloth,true)
	_home_default("home_bath_wall","Pared",Vector3(.65,0,-2.92),PI/2.0,"#b4b29a")
	_home_default("home_toilet","Inodoro",Vector3(1.55,0,-3.90),PI,"#d8d9d4")
	for y in [1.0,4.2]:
		_local_cube(c,basis,Vector3(-2.5,float(y)+.55,1.66),Vector3(1.3,1.1,.05),dark)
		for x in range(5):
			_local_cube(c,basis,Vector3(-3.05+float(x)*.27,float(y)+.55,1.71),Vector3(.035,1.1,.04),trim)
	home_building = false
	_label("MI CASA",home_root.to_global(Vector3(0,2.64,1.67)),.010,angle,Color("#f1e2c4"))
	_pickup("llaves_casa","Llaves",home_root.to_global(Vector3(-2.0,1.16,-3.8)),Vector3(.16,.07,.10),_mat("keys",Color("#b3a47b")))
	_pickup("libreta_casa","Libreta",home_root.to_global(Vector3(-1.5,1.16,-3.8)),Vector3(.22,.05,.31),_mat("notebook",Color("#596c86")))

func _home_default(id: String,kind: String,local: Vector3,rotation: float,paint: String) -> void:
	var p := home_root.to_global(local)
	home_defaults[id] = {"kind":kind,"x":p.x,"y":local.y,"z":p.z,"angle":home_root.rotation.y+rotation,"paint":paint}

func set_home_cutaway(enabled: bool,level: float = 0.0) -> void:
	for item in home_cutaway:
		var n: Node3D = item.node
		n.visible = not enabled or (int(item.level)==1 and level>1.0)

func interaction_text(at: Vector3) -> String:
	for i in range(public_rooms.size()):
		var room: Dictionary = public_rooms[i]
		var c: Vector3 = room.center
		var basis: Basis = room.basis
		var local: Vector3 = basis.inverse()*(at-c)
		if absf(local.x)<1.3 and absf(local.z-1.48)<1.55 and local.y<2.5:
			return "[E] Salir de "+String(room.name) if current_room==i else "[E] Entrar a "+String(room.name)
	if home_root!=null:
		var p := home_root.to_local(at)
		if inside_home and p.x>2.0 and not upstairs and p.z>-.3 and p.y<2.2:
			return "[E] Subir al segundo piso"
		if inside_home and upstairs and p.x>1.0 and p.z< -2.7 and p.y>3.4:
			return "[E] Bajar al primer piso"
		if absf(p.x)<1.4 and absf(p.z-1.55)<1.65 and p.y<2.6:
			return "[E] Salir de casa" if inside_home else "[E] Entrar a mi casa"
	return ""

func interact(player: CharacterBody3D,avatar: Node3D,legs: Array,arms: Array) -> bool:
	var action := interaction_text(player.global_position)
	if action.is_empty():
		return false
	for i in range(public_rooms.size()):
		var room: Dictionary = public_rooms[i]
		if not action.ends_with(String(room.name)):
			continue
		var c: Vector3 = room.center
		var basis: Basis = room.basis
		current_room = -1 if current_room==i else i
		player.global_position = c+basis*Vector3(0,.95,2.55 if current_room<0 else .52)
		player.velocity = Vector3.ZERO
		return true
	if action.contains("segundo piso"):
		upstairs = true
		player.global_position = home_root.to_global(Vector3(1.30,4.16,-3.85))
		player.velocity = Vector3.ZERO
		return true
	if action.contains("primer piso"):
		upstairs = false
		player.global_position = home_root.to_global(Vector3(2.4,.95,1.0))
		player.velocity = Vector3.ZERO
		return true
	inside_home = not inside_home
	player.global_position = home_root.to_global(Vector3(0,.96,.62 if inside_home else 2.60))
	player.velocity = Vector3.ZERO
	return true

func reset_interaction(avatar: Node3D,legs: Array) -> void:
	inside_home = false
	current_room = -1
	upstairs = false
	seated = false
	avatar.position.y = 0.0

func _load_inventory() -> void:
	if OS.get_cmdline_user_args().has("--replay-home-arrival") or get_tree().has_meta("mycity_preview_stage"): return
	if not FileAccess.file_exists(inventory_path):
		return
	var file := FileAccess.open(inventory_path,FileAccess.READ)
	if file==null:
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	if data is Dictionary:
		inventory = data

func _pickup(id: String,title_value: String,at: Vector3,size: Vector3,material: StandardMaterial3D) -> void:
	if inventory.has(id):
		return
	var body := StaticBody3D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	add_child(body)
	body.position = at
	_visual_box(body,Vector3.ZERO,size,material)
	_shape(body,Vector3.ZERO,size+Vector3(.10,.15,.10))
	body.set_meta("product",title_value)
	body.set_meta("pickup_id",id)

func aimed_product(camera: Camera3D,player: CharacterBody3D) -> Node:
	if camera==null or player==null:
		return null
	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z
	var ray := PhysicsRayQueryParameters3D.create(origin,origin+direction*7.0,1|16)
	ray.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return null
	var obj := hit.collider as Node3D
	if obj == null:
		return null
	if obj.has_meta("product") and player.global_position.distance_to(obj.global_position)<3.0:
		return obj
	return null

func aimed_text(camera: Camera3D,player: CharacterBody3D) -> String:
	var item := aimed_product(camera,player)
	if item==null:
		return ""
	return ("[E] Recoger " if item.has_meta("pickup_id") else "[E] Consultar ")+String(item.get_meta("product"))

func inspect_product(camera: Camera3D,player: CharacterBody3D) -> bool:
	var item := aimed_product(camera,player)
	if item==null:
		return false
	if item.has_meta("pickup_id"):
		var id := String(item.get_meta("pickup_id"))
		inventory[id] = String(item.get_meta("product"))
		item.queue_free()
		prompt = "Recogiste: "+String(inventory[id])+" | Inventario: "+str(inventory.size())
		if not OS.get_cmdline_user_args().has("--replay-home-arrival") and not get_tree().has_meta("mycity_preview_stage"):
			var file := FileAccess.open(inventory_path,FileAccess.WRITE)
			if file!=null:
				file.store_string(JSON.stringify(inventory))
	else:
		prompt = "Vendedor: Tengo "+String(item.get_meta("product"))+". Compra disponible cuando incorporemos dinero."
	prompt_time = 4.0
	return true

func add_school_bus(original: Node3D) -> void:
	var route := geography.bus_loop(String(home_edge.get("a_id","")),String(home_edge.get("b_id","")))
	if route.size()<4:
		push_warning("Pilar-Atarés: no safe bus loop found; original bus parked.")
	var bus := CharacterBody3D.new()
	bus.name = "SchoolBus_Original"
	bus.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	bus.collision_layer = 1
	bus.collision_mask = 1|4|8|32
	add_child(bus)
	original.reparent(bus,true)
	original.position = Vector3.ZERO
	var low := _lowest_mesh_y(original,bus)
	if is_finite(low):
		original.position.y -= low
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.35,2.9,7.65)
	col.shape = shape
	bus.add_child(col)
	col.position.y = 1.48
	if route.size()>=4:
		bus.position = route[0].lerp(route[1],.4)+Vector3.UP*.055
		var d := (route[1]-route[0]).normalized()
		bus.rotation.y = atan2(d.x,d.z)
		bus.add_to_group("autonomous_traffic")
		travel.append({"node":bus,"route":route,"next":1,"speed":0.0,"stop":0.0})
	else:
		var edge: Dictionary = geography.roads[0]
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		bus.position = a.lerp(b,.5)+Vector3.UP*.055
		bus.rotation.y = atan2((b-a).x,(b-a).z)
	print("Pilar-Atarés: original bus loop, ",route.size()," road graph nodes.")

func tick(delta: float) -> void:
	cuba_clock += delta
	street_geometry.signal_clock += delta
	_update_signal_visuals(delta)
	prompt_time = maxf(0.0,prompt_time-delta)
	for entry in travel:
		var car: CharacterBody3D = entry.node
		var route: Array = entry.route
		var next: int = int(entry.next)
		var watch_index := int(entry.get("resume",next)) if not entry.get("detour",[]).is_empty() else next
		var restored := TrafficBypass.watchdog(entry,car,street_geometry,route,watch_index,2.35,7.65,2.8,delta)
		if restored>=0:
			entry.next = restored
			entry.detour = []
			entry.detour_index = 0
			continue
		var detour: Array = entry.get("detour",[])
		var active := not detour.is_empty()
		var detour_index := int(entry.get("detour_index",0))
		var target: Vector3 = detour[detour_index].p if active else route[next]
		target.y = car.position.y
		var diff := target-car.position
		var distance := diff.length()
		if distance<.28:
			if active:
				entry.detour_index = detour_index+1
				if int(entry.detour_index)>=detour.size():
					entry.detour = []
					entry.next = int(entry.resume)
			else:
				entry.next = (next+1)%route.size()
				entry.stop = 0.0
			continue
		entry.stop = maxf(0.0,float(entry.stop)-delta)
		var d := diff.normalized()
		var speed := minf(3.0 if active else 5.0,maxf(1.2,distance*1.5))
		if float(entry.stop)>0.0: speed = 0.0
		var reach := minf(9.0,distance+.7)
		var free := TrafficBypass.clear_distance(car,d,reach,2.35,7.65,2.8)
		var blocked := free<reach-.05
		var stalled := TrafficBypass.stalled(entry,car,delta)
		var junction_limit := TrafficBypass.junction_gate(entry,car,street_geometry,detour if active else route,detour_index if active else next,not active,2.35,7.65,2.8,delta,route if active else [],int(entry.get("resume",0)))
		speed = TrafficBypass.junction_speed(speed,junction_limit,6.0)
		if TrafficBypass.cooperate(entry,car,street_geometry,2.35,7.65,2.8,delta,stalled,target): continue
		if bool(entry.get("cooperative_rejoin",false)):
			entry.cooperative_rejoin = false
			if active: entry.next = int(entry.resume)
			entry.detour = []
			continue
		entry.cooldown = maxf(0.0,float(entry.get("cooldown",0.0))-delta)
		if blocked: speed = minf(speed,sqrt(12.0*maxf(0.0,free-.7)))
		if not bool(car.get_meta("junction_guard",false)) and float(entry.get("retreat_remaining",0.0))<=0.0 and (stalled>1.0 or (not active and TrafficBypass.early_lane_pass(car,street_geometry,blocked,free))) and float(entry.stop)<=0.0 and float(entry.cooldown)<=0.0:
			entry.cooldown = 1.8
			if active:
				entry.detour = []
				entry.next = int(entry.resume)
				continue
			var ordered: Array = []
			for i in range(route.size()):
				ordered.append({"p":route[(next+i)%route.size()]})
			var choice := TrafficBypass.recover(car,ordered,0,street_geometry,2.35,7.65,geography.signal_nodes,2.8)
			if not choice.is_empty():
				entry.detour = choice.path
				entry.detour_index = 0
				entry.resume = (next+int(choice.resume))%route.size()
				entry.traffic_stall = 0.0
				continue
		if not active and TrafficBypass.retreat(entry,car,street_geometry,2.35,7.65,delta,stalled>3.5 and float(entry.speed)<.12):
			entry.speed = 0.0
			continue
		if stalled<.1: entry.backed_up = 0.0
		entry.speed = move_toward(float(entry.speed),speed,delta*5.0)
		var angle := lerp_angle(car.rotation.y,atan2(d.x,d.z),minf(delta*4.0,1.0))
		var advance := TrafficBypass.junction_advance(minf(float(entry.speed)*delta,distance),junction_limit)
		if blocked: advance = minf(advance,maxf(0.0,free-.7))
		if advance<.0001:
			if junction_limit<0.0: TrafficBypass.align_if_clear(car,angle)
			car.velocity = Vector3.ZERO
			entry.speed = 0.0
		elif not TrafficBypass.safe_step(car,d,advance,angle,delta): entry.speed = 0.0
	npc_update_time += delta
	if npc_update_time < .10:
		return
	npc_update_time = 0.0
	var cam := get_viewport().get_camera_3d()
	for resident in residents:
		var person: Node3D = resident.node
		if person.has_meta("incident_role"): continue
		var near := cam == null or person.global_position.distance_squared_to(cam.global_position)<14400.0
		person.visible = near
		if not near: continue
		if bool(resident.sitting) or Time.get_ticks_msec()<int(person.get_meta("conversation_until",0)):
			person.call("animate",.10,false)
			continue
		var npc: Node3D = resident.node
		var base: Vector3 = resident.origin
		var direction: Vector3 = resident.direction
		var phase: float = cuba_clock*.32+float(resident.phase)
		var target := base+direction*sin(phase)*1.2
		var next := npc.position.move_toward(target,.15)
		if pedestrian_segment_clear(npc.position,next) and pedestrian_space_clear(npc,next):
			var moving := npc.position.distance_squared_to(next)>.0001
			npc.position = next
			var d: Vector3 = direction if cos(phase)>0.0 else -direction
			npc.rotation.y = atan2(d.x,d.z)
			npc.call("animate",.10,moving,1.5)
		else: npc.call("animate",.10,false)

# Small unlit signal lenses; no dynamic lights, shadows or physics bodies.
var signal_visuals: Array = []
var signal_refresh := 0.0
var signal_mesh := BoxMesh.new()
var signal_materials: Array[StandardMaterial3D] = []

func _signal_part(root: Node3D,p: Vector3,size: Vector3,color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = signal_mesh
	mesh.scale = size
	mesh.material_override = _mat("signal_"+color.to_html(),color)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)
	mesh.position = p
	mesh.visibility_range_end = 140.0
	return mesh

func _make_signal_visuals() -> void:
	for color in [Color("#eb3634"),Color("#f4b72e"),Color("#42d96b")]:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		signal_materials.append(material)
	for junction in street_geometry.signal_sites:
		var center: Vector3 = junction.p
		for approach in junction.approaches:
			var direction: Vector3 = approach.d
			var right := Vector3(-direction.z,0,direction.x)
			var position := center+direction*(float(junction.radius)+1.8)-right*(float(approach.width)*.5+.28)
			if street_geometry.point_on_road(position): continue
			var root := Node3D.new()
			add_child(root)
			root.position = position
			root.rotation.y = atan2(direction.x,direction.z)
			_signal_part(root,Vector3(0,1.45,0),Vector3(.085,2.9,.085),Color("#545b5c"))
			_signal_part(root,Vector3(0,3.03,0),Vector3(.25,.68,.22),Color("#24282a"))
			var lenses: Array[MeshInstance3D] = []
			for i in range(3):
				lenses.append(_signal_part(root,Vector3(0,3.25-float(i)*.22,.121),Vector3(.15,.15,.035),Color("#33383a")))
			signal_visuals.append({"junction":junction,"direction":direction,"lenses":lenses,"last":-1,"root":root})
	# Remove only the post selected in the editor screenshot, not the
	# intersection's remaining signals or its traffic-control logic.
	var unwanted := geography.project(23.1223870,-82.3669249)
	var best_index := -1
	var best_distance := 8.0
	for i in range(signal_visuals.size()):
		var root: Node3D = signal_visuals[i].root
		var distance := root.global_position.distance_to(unwanted)
		if distance<best_distance:
			best_distance = distance
			best_index = i
	if best_index>=0:
		var root: Node3D = signal_visuals[best_index].root
		root.hide()
		root.queue_free()
		signal_visuals.remove_at(best_index)
		print("MyCity: removed selected traffic signal post near rental house.")
	_update_signal_visuals(1.0)

func _update_signal_visuals(delta: float) -> void:
	signal_refresh += delta
	if signal_refresh<.25: return
	signal_refresh = 0.0
	for entry in signal_visuals:
		var color := street_geometry.signal_color(entry.junction,entry.direction)
		if color==int(entry.last): continue
		entry.last = color
		for i in range(3):
			entry.lenses[i].material_override = signal_materials[i] if i==color else _mat("signal_dark",Color("#33383a"))

func _photo_home_front(front: Dictionary,h: float,ceiling: float,depth: float,lower: PackedVector2Array,pin: Vector3) -> void:
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var n: Vector3 = front.normal
	var right := Vector3(n.z,0,-n.x)
	var length := a.distance_to(b)
	var mid := (a+b)*.5
	var angle := atan2(n.x,n.z)
	var basis := Basis(Vector3.UP,angle)
	var count := clampi(roundi(length/2.9),1,48)
	var step := length/float(count)
	var gray := _mat("mapped_wall_historic_photo_cornice",Color("#535e60"))
	var stone := _mat("mapped_wall_historic_photo_stone",Color("#898781"))
	var dark := _mat("photo_home_dark",Color("#171e20"))
	var yellow := _mat("photo_home_ochre",Color("#b98b14"))
	var rose := _mat("photo_home_rose",Color("#936761"))
	var blue := _mat("mapped_wall_historic_photo_blue",Color("#1e3d69"))
	var iron := _mat("photo_home_iron",Color("#303633"))
	var white := _mat("photo_home_gate",Color("#aeb1a4"))
	var exposed := _mat("photo_home_exposed",Color("#6d6558"))
	var gate := _landmark_bay(front,depth>0.0,depth,lower,pin)
	var gate_x := 0.0
	if not gate.is_empty(): gate_x = (Vector3(gate.p)-mid).dot(right)
	var rng := RandomNumberGenerator.new()
	rng.seed = 74123
	# Tall round columns: grey/rose at the left; ochre at the shop.
	# Both endpoints stay inside the original facade span.
	var columns := maxi(2,count+1)
	for i in range(columns if depth>0.0 else 0):
		var x := lerpf(-length*.5+.32,length*.5-.32,float(i)/float(columns-1))
		var p := mid+right*x-n*.36
		var material := yellow if x>gate_x else gray
		var foot := rose if x<=gate_x else yellow
		_cube(p+Vector3.UP*.12,Vector3(.64,.24,.64),foot,angle,true)
		_photo_home_shaft(p,.24,.31,.57,foot)
		_photo_home_shaft(p,.31,.39,.49,foot)
		_photo_home_shaft(p,.39,1.55,.47,foot)
		_photo_home_shaft(p,1.55,ceiling-.45,.47,material)
		_photo_home_shaft(p,ceiling-.45,ceiling-.36,.51,material)
		_photo_home_shaft(p,ceiling-.36,ceiling-.28,.57,material)
		_photo_home_shaft(p,ceiling-.28,ceiling-.18,.62,material)
		_cube(p+Vector3.UP*(ceiling-.09),Vector3(.68,.18,.66),material,angle)
		# The visual shaft is batched; the old base-only collider allowed
		# both the player and the spring arm to intersect the column.
		var column_shape := CylinderShape3D.new()
		column_shape.radius = .25
		column_shape.height = ceiling-.24
		var column_collision := CollisionShape3D.new()
		column_collision.shape = column_shape
		var column_tile := Vector2i(floori(p.x/96.0),floori(p.z/96.0))
		var column_body := _chunk_body(column_tile,1)
		column_body.add_child(column_collision)
		column_collision.position = p+Vector3.UP*(.24+column_shape.height*.5)-column_body.position
		# Small worn spots on the visible face of each column.
		for k in range(4):
			var y := rng.randf_range(.40,1.45 if x<=gate_x else 2.5)
			var dx := rng.randf_range(-.10,.10)
			var face := sqrt(maxf(.0,.235*.235-dx*dx))
			_cube(p+n*(face+.002)+right*dx+Vector3.UP*y,Vector3(rng.randf_range(.025,.07),rng.randf_range(.045,.12),.006),stone,angle,false,true)
	# Recessed wall: blue residential bay and yellow grilled shop bay.
	for i in range(count):
		var x := -length*.5+(float(i)+.5)*step
		var q := mid+right*x+n*(-depth+.07 if depth>0.0 else .045)
		if not _wall_has_opening(lower,q,n): continue
		var w := minf(step*.58,1.5)
		var is_gate := absf(x-gate_x)<step*.48
		_register_npc_door(q+n*.04,n,"home",w)
		if is_gate and w>=.72: npc_doorways[-1]["photo_home"] = true
		var is_shop := x>gate_x+step*.48 and x<gate_x+step*1.55
		var paint := yellow if is_shop else (blue if is_gate else gray)
		_cube(q+n*.011+Vector3.UP*1.76,Vector3(step-.055,3.55,.035),paint,angle)
		var opening := minf(step*.78,2.25) if is_shop else w
		_cube(q+n*.038+Vector3.UP*1.53,Vector3(opening,2.90,.055),dark,angle)
		if is_shop:
			_cube(q+n*.076+Vector3.UP*1.55,Vector3(opening-.13,2.72,.025),dark,angle)
			# Solid lower door panels and display counter behind the grille.
			_cube(q+n*.094+right*opening*.19+Vector3.UP*.60,Vector3(opening*.47,.90,.024),gray,angle)
			_cube(q+n*.091+right*opening*.18+Vector3.UP*1.14,Vector3(opening*.43,.12,.035),white,angle)
			for k in range(9):
				_cube(q+n*.11+right*(float(k)/8.0-.5)*(opening-.10)+Vector3.UP*1.55,Vector3(.034,2.72,.045),white,angle)
			for y in [.23,1.05,2.25,2.90]:
				_cube(q+n*.11+Vector3.UP*float(y),Vector3(opening,.045,.045),white,angle)
			_cube(q+n*.065+Vector3.UP*3.13,Vector3(opening,.36,.055),yellow,angle)
			var sign := _label("KING KONG",q+n*.11+Vector3.UP*3.23,minf(.006,opening/310.0),angle,Color("#2c2419"))
			sign.outline_size = 0
			var motto := _label("PALANTE Y PALANTE",q+n*.11+Vector3.UP*3.07,minf(.0035,opening/475.0),angle,Color("#2c2419"))
			motto.outline_size = 0
		elif is_gate:
			# Maintain the actual residential entry at its original threshold.
			_cube(q+n*.075+Vector3.UP*1.53,Vector3(w-.09,2.82,.026),dark,angle)
			# Camera-only obstacle: do not alter the existing door trigger,
			# pedestrian access or building footprint.
			var gate_at := q+n*.09+Vector3.UP*1.55
			var gate_shape := BoxShape3D.new()
			gate_shape.size = Vector3(w,2.90,.08)
			var gate_collision := CollisionShape3D.new()
			gate_collision.shape = gate_shape
			var gate_tile := Vector2i(floori(gate_at.x/96.0),floori(gate_at.z/96.0))
			var gate_body := _chunk_body(gate_tile,256)
			gate_body.add_child(gate_collision)
			gate_collision.transform = Transform3D(basis,gate_at-gate_body.position)
			for k in range(5):
				_cube(q+n*.105+right*(float(k)/4.0-.5)*(w-.09)+Vector3.UP*1.55,Vector3(.036,2.81,.04),iron,angle)
			for y in [.19,.90,1.63,2.30,2.91]:
				_cube(q+n*.11+Vector3.UP*float(y),Vector3(w,.04,.04),iron,angle)
		else:
			_cube(q+n*.07+Vector3.UP*1.53,Vector3(w-.08,2.80,.04),gray,angle)
		# Narrow metallic shutter beside the residence, kept out of its threshold.
		if is_gate and step>=2.5:
			var sw := minf(.51,step*.18)
			var sx := w*.5+sw*.5+.10
			if sx+sw*.5<step*.49:
				_cube(q+right*sx+n*.075+Vector3.UP*1.35,Vector3(sw,2.48,.045),white,angle)
				for slat in range(12):
					_cube(q+right*sx+n*.103+Vector3.UP*(.18+float(slat)*.20),Vector3(sw-.03,.026,.025),gray,angle)
		# Deep dark high transoms shown in the reference.
		_cube(q+n*.06+Vector3.UP*(ceiling-.70),Vector3(minf(step*.59,1.65),.73,.065),dark,angle)
		for k in range(5):
			var xx := rng.randf_range(-step*.43,step*.43)
			_cube(q+n*.045+right*xx+Vector3.UP*rng.randf_range(.20,.57),Vector3(rng.randf_range(.09,.24),rng.randf_range(.08,.21),.015),exposed,angle,false,true)
	# Heavy layered entablature, rounded upper opening corners.
	for band in [[ceiling-.06,.18,.32],[ceiling+.10,.16,.38],[ceiling+.29,.20,.27],[ceiling+.51,.17,.44],[ceiling+.67,.14,.26]]:
		_cube(mid-n*.07+Vector3.UP*float(band[0]),Vector3(length,float(band[1]),float(band[2])),gray if float(band[0])<ceiling+.3 else stone,angle)
	for i in range(columns-1 if depth>0.0 else 0):
		var x := lerpf(-length*.5+.32,length*.5-.32,float(i)/float(columns-1))
		var next_x := lerpf(-length*.5+.32,length*.5-.32,float(i+1)/float(columns-1))
		var arch_center := mid+right*(x+next_x)*.5-n*.09
		_photo_home_arch(arch_center,right,n,next_x-x-.40,ceiling,gray)
	# Rooftop balustrade with stepped masonry piers, anchored to the slab.
	var roof := h
	var pier_count := maxi(2,mini(columns,6))
	_cube(mid-n*.24+Vector3.UP*(roof+.10),Vector3(length-.16,.20,.36),stone,angle)
	for i in range(pier_count):
		var x := lerpf(-length*.5+.35,length*.5-.35,float(i)/float(pier_count-1))
		var p := mid+right*x-n*.24
		_cube(p+Vector3.UP*(roof+.58),Vector3(.49,.96,.46),stone,angle)
		_cube(p+Vector3.UP*(roof+1.03),Vector3(.64,.17,.53),gray,angle)
		_cube(p+Vector3.UP*(roof+1.16),Vector3(.47,.12,.41),stone,angle)
		_cube(p+Vector3.UP*(roof+1.25),Vector3(.31,.08,.29),gray,angle)
	for i in range(pier_count-1):
		var x1 := lerpf(-length*.5+.35,length*.5-.35,float(i)/float(pier_count-1))+.28
		var x2 := lerpf(-length*.5+.35,length*.5-.35,float(i+1)/float(pier_count-1))-.28
		if x2<=x1: continue
		var p := mid+right*(x1+x2)*.5-n*.22
		for y in [.25,.84]:
			_cube(p+Vector3.UP*(roof+float(y)),Vector3(x2-x1,.045,.055),iron,angle)
		var bars := maxi(2,ceili((x2-x1)/.20))
		for k in range(bars+1):
			_cube(mid+right*lerpf(x1,x2,float(k)/float(bars))-n*.22+Vector3.UP*(roof+.55),Vector3(.025,.60,.025),iron,angle)
	# Weathered cornice streaks rather than high-frequency mottling.
	for i in range(24):
		var x := rng.randf_range(-length*.47,length*.47)
		_cube(mid+right*x+n*.105+Vector3.UP*(ceiling+.37),Vector3(rng.randf_range(.08,.35),rng.randf_range(.025,.09),.012),exposed,angle,false,true)


func _photo_home_shaft(p: Vector3,bottom: float,top: float,width: float,mat: StandardMaterial3D) -> void:
	var tile := Vector2i(floori(p.x/96.0),floori(p.z/96.0))
	var origin := Vector3(float(tile.x)*96.0,0,float(tile.y)*96.0)
	var material := _textured(mat,p)
	var key := str(tile)+":"+str(material.get_instance_id())
	if not monte_columns.has(key): monte_columns[key] = {"origin":origin,"material":material,"transforms":[]}
	monte_columns[key].transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(width,top-bottom,width)),p+Vector3.UP*((top+bottom)*.5)-origin))


# Choose the photo building using the same threshold scoring as the
# arrival entrance, not just the distance to an arbitrary facade edge.

func _photo_reference_pin() -> Vector3:
	var pin := geography.project(23.1223007,-82.3668138)
	var saved := _private_home_pin()
	if saved.has("point") and pin.distance_to(Vector3(saved.point))<1.5: pin = saved.point
	return pin

func _photo_home_target(pin: Vector3) -> Dictionary:
	var edge := _nearest_monte_street(pin,Vector3(sin(deg_to_rad(34.0)),0,-cos(deg_to_rad(34.0))))
	if edge.is_empty(): edge = _nearest_street(pin)
	if edge.is_empty(): return {}
	var ra: Vector3 = edge.a
	var rb: Vector3 = edge.b
	var axis := (rb-ra).normalized()
	var road := Geometry3D.get_closest_point_to_segment(pin,ra,rb)
	var toward := Vector3(-axis.z,0,axis.x)
	if toward.dot(pin-road)<0.0: toward = -toward
	var chosen: Dictionary = {}
	var best := INF
	for fp in geography.footprints_near(pin,22.0):
		if _overlaps_game_lot(fp) or _stadium_reserved(fp.poly): continue
		if parks!=null and parks.suppress_building(fp): continue
		if market_drawn and not market_reservation.is_empty() and not Geometry2D.intersect_polygons(fp.poly,market_reservation).is_empty(): continue
		var poly: PackedVector2Array = fp.poly
		var front := _front_edge(poly,true)
		if front.is_empty(): front = _front_edge(poly)
		if front.is_empty(): continue
		var n: Vector3 = front.normal
		if n.dot(-toward)<.65: continue
		var a: Vector3 = front.a
		var b: Vector3 = front.b
		var length := a.distance_to(b)
		var count := clampi(roundi(length/2.9),1,48)
		var step := length/float(count)
		if minf(step*.58,1.5)<.72: continue
		var depths: Array[float] = []
		depths.assign([2.85,2.25,1.95,1.65] if _arcade_edge(front.road) else [2.25,1.95,1.65])
		var depth := 0.0
		var lower := PackedVector2Array()
		for d in depths:
			lower = _arcade_cut(poly,front,d)
			if not lower.is_empty():
				depth = d
				break
		if depth<=0.0:
			# A shallow parcel still receives the photo facade, without inventing a portal.
			lower = poly
		for i in range(count):
			var q := a.lerp(b,(float(i)+.5)/float(count))+n*(-depth+.07 if depth>0.0 else .045)
			if not _wall_has_opening(lower,q,n): continue
			var door := q+n*.04
			if (door-road).dot(toward)<0.0: continue
			var along := absf((door-pin).dot(axis))
			var across := absf((door-pin).dot(toward))
			if along>6.0 or across>14.0: continue
			var score := along*3.0+across+(1.2 if depth<=0.0 else 0.0)
			if score<best:
				best = score
				chosen = {"id":String(fp.id),"front":front,"depth":depth,"door":door}
	return chosen


# Segment the curved soffit into a small shared mesh, rather than stair
# step blocks. Its top joins the existing solid roof and its ends sit
# over the column capitals. No additional gameplay colliders.

func _photo_home_arch(center: Vector3,t: Vector3,n: Vector3,width: float,ceiling: float,mat: StandardMaterial3D) -> void:
	if width<.60: return
	var tile := Vector2i(floori(center.x/96.0),floori(center.z/96.0))
	var key := "photo_arch:"+str(tile)+":"+str(mat.get_instance_id())
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not map_surfaces.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(mat)
		map_surfaces[key] = surface
	var st: SurfaceTool = map_surfaces[key]
	var radius := minf(.35,width*.22)
	var half := width*.5
	var span := 20
	var inset := n*.45
	for i in range(span):
		var x0 := lerpf(-half,half,float(i)/float(span))
		var x1 := lerpf(-half,half,float(i+1)/float(span))
		var h0 := ceiling-.13-radius+sqrt(maxf(0.0,radius*radius-pow(maxf(0.0,absf(x0)-half+radius),2.0)))
		var h1 := ceiling-.13-radius+sqrt(maxf(0.0,radius*radius-pow(maxf(0.0,absf(x1)-half+radius),2.0)))
		var a := center+t*x0+Vector3.UP*h0
		var b := center+t*x1+Vector3.UP*h1
		var c := center+t*x1+Vector3.UP*(ceiling+.04)
		var d := center+t*x0+Vector3.UP*(ceiling+.04)
		for v in [a,b,c,a,c,d]:
			st.set_normal(n)
			st.add_vertex(v)
		for v in [a-inset,c-inset,b-inset,a-inset,d-inset,c-inset]:
			st.set_normal(-n)
			st.add_vertex(v)
		for v in [a,b,b-inset,a,b-inset,a-inset]:
			st.set_normal(Vector3.DOWN)
			st.add_vertex(v)

# Photo reference: contiguous same-side frontage, never the residence.

func _photo_neighbor_targets(home: Dictionary,house_id: String) -> Dictionary:
	var result := {}
	if home.is_empty(): return result
	var face: Dictionary = home.front
	var n: Vector3 = face.normal
	var right := Vector3(n.z,0,-n.x)
	var origin: Vector3 = face.mid
	var end := maxf((Vector3(face.a)-origin).dot(right),(Vector3(face.b)-origin).dot(right))
	var candidates: Array = []
	for fp in geography.footprints_near(origin,100.0):
		if String(fp.id)==house_id or _overlaps_game_lot(fp) or _stadium_reserved(fp.poly): continue
		if parks!=null and parks.suppress_building(fp): continue
		var poly: PackedVector2Array = fp.poly
		var best := INF
		var chosen: Dictionary = {}
		for i in range(poly.size()):
			var a := Vector3(poly[i].x,0,poly[i].y)
			var j := (i+1)%poly.size()
			var b := Vector3(poly[j].x,0,poly[j].y)
			if a.distance_to(b)<2.8: continue
			var m := (a+b)*.5
			var axis := (b-a).normalized()
			if absf(axis.dot(right))<.85: continue
			var normal := Vector3(-axis.z,0,axis.x)
			var center: Vector3 = fp.center
			if normal.dot(m-center)<0: normal = -normal
			if normal.dot(n)<.80: continue
			var across := absf((m-origin).dot(n))
			if across>12.0: continue
			var left := minf((a-origin).dot(right),(b-origin).dot(right))
			var far := maxf((a-origin).dot(right),(b-origin).dot(right))
			if far<=end+1.0 or left<end-8.0: continue
			var score := across+maxf(0.0,end-left)*.5
			if score<best:
				best = score
				chosen = {"id":String(fp.id),"front":{"a":a,"b":b,"mid":m,"normal":normal,"road":face.road},"left":left,"far":far}
		if not chosen.is_empty(): candidates.append(chosen)
	candidates.sort_custom(func(a,b): return float(a.left)<float(b.left))
	for c in candidates:
		if result.size()>=4: break
		if float(c.far)<=end+1.0: continue
		if float(c.left)-end>18.0: break
		var shape := _photo_neighbor_shape(String(c.id),c.front)
		result[c.id] = {"front":shape.front,"poly":shape.poly,"kind":result.size()}
		print("MyCity FOTO VECINO | id=",c.id," | tipo=",result[c.id].kind," | ancho=",Vector3(shape.front.a).distance_to(Vector3(shape.front.b)))
		end = float(c.far)
	print("MyCity FOTO VECINOS | total=",result.size())
	return result

# Flatten only the shallow sidewalk notches of these four unedited lots.
# Starting with the already clipped polygon guarantees a subset of the safe
# footprint. No street, sidewalk, saved edit or residence is displaced.

func _photo_neighbor_shape(id: String,selected: Dictionary) -> Dictionary:
	var current: Dictionary = {}
	for fp in geography.footprints_near(selected.mid,40.0):
		if String(fp.id)==id:
			current = fp
			break
	if current.is_empty(): return {"front":selected,"poly":PackedVector2Array()}
	var poly: PackedVector2Array = current.poly
	var unchanged := {"front":selected,"poly":poly}
	if not map_edits.get(id,{}).is_empty(): return unchanged
	var original: Dictionary = original_footprints.get(id,current)
	var raw: PackedVector2Array = original.poly
	var source: Dictionary = {}
	var longest := 0.0
	var reference_n: Vector3 = selected.normal
	for i in range(raw.size()):
		var a := Vector3(raw[i].x,0,raw[i].y)
		var b := Vector3(raw[(i+1)%raw.size()].x,0,raw[(i+1)%raw.size()].y)
		var width := a.distance_to(b)
		if width<2.8: continue
		var mid := (a+b)*.5
		var axis := (b-a).normalized()
		var n := Vector3(-axis.z,0,axis.x)
		if n.dot(mid-Vector3(original.center))<0.0: n = -n
		if n.dot(reference_n)<.98 or absf((mid-Vector3(selected.mid)).dot(n))>1.8: continue
		if width>longest:
			longest = width
			source = {"a":a,"b":b,"mid":mid,"normal":n,"road":selected.road}
	if source.is_empty(): return unchanged
	var n: Vector3 = source.normal
	var t := Vector3(n.z,0,-n.x)
	var origin: Vector3 = source.mid
	var inset := 0.0
	for v in poly:
		var delta := Vector3(v.x,0,v.y)-origin
		var across := delta.dot(n)
		if across>=-1.8 and across<=.10 and absf(delta.dot(t))<=longest*.5+.20:
			inset = maxf(inset,-across)
	inset += .08
	var safe := _clip_inward(poly,source,inset)
	if safe.size()<3 or Geometry2D.triangulate_polygon(safe).is_empty(): return unchanged
	var chosen: Dictionary = {}
	var width := 0.0
	for i in range(safe.size()):
		var a := Vector3(safe[i].x,0,safe[i].y)
		var b := Vector3(safe[(i+1)%safe.size()].x,0,safe[(i+1)%safe.size()].y)
		if absf((a-origin).dot(n)+inset)>.01 or absf((b-origin).dot(n)+inset)>.01: continue
		if a.distance_to(b)>width:
			width = a.distance_to(b)
			chosen = {"a":a,"b":b,"mid":(a+b)*.5,"normal":n,"road":source.road}
	if chosen.is_empty() or width<Vector3(selected.a).distance_to(selected.b): return unchanged
	print("MyCity FOTO RETRANQUEO | id=",id," | metros=",inset," | ancho continuo=",width)
	return {"front":chosen,"poly":safe}

# Palette sampled by eye from the supplied street photograph. All materials
# are shared by tile; bars, shutters and reliefs use the existing detail LOD.

func _photo_neighbor_paint(kind: int,profile_id: String="") -> Color:
	var fallback: Color = [Color("#c7b77d"),Color("#91b8bc"),Color("#c9c3aa"),Color("#bdb38c")][clampi(kind,0,3)]
	return real_facades.monte_block.legacy_color(profile_id,"wall_color",fallback)


func _photo_neighbor_shutter(at: Vector3,n: Vector3,width: float,height: float,y: float,angle: float,metal: StandardMaterial3D,ribs: StandardMaterial3D) -> void:
	_cube(at+n*.075+Vector3.UP*y,Vector3(width,height,.09),metal,angle)
	var count := maxi(4,ceili(height/.22))
	for i in range(count):
		# Keep grooves clearly in front of the panel at grazing street views.
		_cube(at+n*.18+Vector3.UP*(y-height*.5+(float(i)+.5)*height/float(count)),Vector3(width-.04,.035,.035),ribs,angle)

# Low-poly elliptical stucco arch with real projecting edges, pooled in the
# tile/material mesh. No textures of the photo and no per-window scene nodes.

func _photo_neighbor_relief(center: Vector3,t: Vector3,n: Vector3,width: float,material: StandardMaterial3D) -> void:
	var tile := Vector2i(floori(center.x/96.0),floori(center.z/96.0))
	var mat := _textured(material,center)
	var key := "photo_relief:"+str(tile)+":"+str(mat.get_instance_id())
	if not map_surfaces.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(mat)
		map_surfaces[key] = surface
	var st: SurfaceTool = map_surfaces[key]
	var radius := width*.5
	for i in range(12):
		var theta0 := PI*float(i)/12.0
		var theta1 := PI*float(i+1)/12.0
		var a := center+t*cos(theta0)*radius+Vector3.UP*sin(theta0)*.36+n*.24
		var b := center+t*cos(theta1)*radius+Vector3.UP*sin(theta1)*.36+n*.24
		var c := center+t*cos(theta1)*(radius-.10)+Vector3.UP*sin(theta1)*.25+n*.24
		var d := center+t*cos(theta0)*(radius-.10)+Vector3.UP*sin(theta0)*.25+n*.24
		for v in [a,b,c,a,c,d]:
			st.set_normal(n)
			st.add_vertex(v)
		for edge in [[a,b],[c,d]]:
			var p: Vector3 = edge[0]
			var q: Vector3 = edge[1]
			var normal := (q-p).cross(n).normalized()
			for v in [p,p-n*.16,q,p-n*.16,q-n*.16,q]:
				st.set_normal(normal)
				st.add_vertex(v)

func _photo_neighbor_front(front: Dictionary,h: float,ceiling: float,depth: float,lower: PackedVector2Array,portal: bool,kind: int,profile_id: String="") -> void:
	var n: Vector3 = front.normal
	var t := Vector3(n.z,0,-n.x)
	var mid: Vector3 = front.mid
	var length := Vector3(front.a).distance_to(front.b)
	var angle := atan2(n.x,n.z)
	var count := clampi(roundi(length/(4.5 if kind==0 else 2.55)),1,14)
	var step := length/float(count)
	var blue := _mat("mapped_wall_historic_neighbor_blue",Color("#71a6ad"))
	var trim := _mat("mapped_wall_historic_neighbor_limestone",Color("#d0c9b0"))
	blue = real_facades.monte_block.legacy_material(profile_id,"base_color",blue)
	trim = real_facades.monte_block.legacy_material(profile_id,"trim_color",trim)
	var ochre := _mat("mapped_wall_historic_neighbor_yellow",_photo_neighbor_paint(0,profile_id))
	var dark := _mat("photo_neighbor_recess",Color("#29383a"))
	var shutter := _mat("photo_neighbor_shutter_silver",Color("#92968d"))
	var ribs := _mat("photo_neighbor_shutter_ribs",Color("#555d59"))
	var iron := _mat("photo_neighbor_aged_iron",Color("#39392f"))
	var rust := _mat("photo_neighbor_iron_rust",Color("#69563f"))
	var wood := _mat("historic_joinery_neighbor_teal",Color("#455f5b"))
	var rose := _mat("historic_joinery_neighbor_rose",Color("#806052"))
	wood = real_facades.monte_block.legacy_material(profile_id,"joinery_color",wood)
	rose = real_facades.monte_block.legacy_material(profile_id,"joinery_color",rose)
	var pier := blue if kind<=1 else trim
	var back := -depth+.07 if portal else .07
	# Rectangular load-bearing piers, kept inside the mapped frontage.
	if portal:
		for i in range(count+1):
			var x := lerpf(-length*.5+.28,length*.5-.28,float(i)/float(count))
			var p := mid+t*x-n*.35
			var width := .56 if kind==0 else .44
			_cube(p+Vector3.UP*(ceiling*.5),Vector3(width,ceiling,.56),pier,angle,true)
			if kind>0:
				_cube(p+Vector3.UP*.15,Vector3(width+.12,.30,.66),pier,angle)
				_cube(p+Vector3.UP*(ceiling-.14),Vector3(width+.20,.28,.70),trim,angle)
	for i in range(count):
		var p := mid+t*((float(i)+.5)*step-length*.5)
		var q := p+n*back
		var w := step-.62
		if _wall_has_opening(lower,q,n):
			if kind==0:
				# The shop has two rows of broad rolling shutters behind a
				# tall shaded portico, not colonial windows on a blank box.
				_photo_neighbor_shutter(q,n,w,2.65,1.43,angle,shutter,ribs)
				_photo_neighbor_shutter(q,n,w,1.65,4.72,angle,shutter,ribs)
				_cube(q+n*.03+Vector3.UP*3.18,Vector3(step-.02,.42,.22),blue,angle)
			else:
				var door_w := minf(w,1.55)
				_cube(q+n*.04+Vector3.UP*1.88,Vector3(door_w,3.52,.09),dark,angle)
				_cube(q+n*.10+Vector3.UP*1.83,Vector3(door_w-.12,3.34,.07),wood if kind==1 else rose,angle)
				_cube(q+n*.15+Vector3.UP*1.83,Vector3(.055,3.32,.04),trim,angle)
				for y in [.65,1.9,3.15]:
					_cube(q+n*.16+Vector3.UP*float(y),Vector3(door_w-.20,.055,.035),trim,angle)
				_cube(q+n*.08+Vector3.UP*3.87,Vector3(door_w+.20,.30,.16),dark,angle)
			_register_npc_door(q+n*.16,n,"shop" if kind==0 else "home",minf(w,1.5))
		if kind==0: continue
		# Full-height balcony doors with raised jambs and a small pediment.
		var floor_y := ceiling+.12
		var top := h-.98
		var wh := top-floor_y
		var ww := minf(step*.57,1.40)
		var y := floor_y+wh*.5
		_cube(p+n*.055+Vector3.UP*y,Vector3(ww,wh,.08),dark,angle)
		_cube(p+n*.11+Vector3.UP*y,Vector3(ww-.12,wh-.10,.06),wood if (i+kind)%3!=0 else rose,angle)
		_cube(p+n*.155+Vector3.UP*y,Vector3(.045,wh-.12,.035),trim,angle)
		for side in [-1.0,1.0]:
			_cube(p+t*float(side)*(ww*.5+.08)+n*.13+Vector3.UP*y,Vector3(.14,wh+.20,.20),trim,angle)
		_cube(p+n*.13+Vector3.UP*(top+.08),Vector3(ww+.38,.17,.27),trim,angle)
		_photo_neighbor_relief(p+Vector3.UP*(top+.18),t,n,ww+.30,trim)
		for k in range(6):
			_cube(p+n*.155+Vector3.UP*(top-.24-float(k)*.13),Vector3(ww-.18,.025,.035),dark,angle)
		# Shallow cross/diamond relief reads as stucco ornament at street
		# distance without meshes, decals or one node per decorative piece.
		_cube(p+n*.15+Vector3.UP*(top+.39),Vector3(.24,.10,.12),trim,angle)
		_cube(p+n*.15+Vector3.UP*(top+.39),Vector3(.09,.25,.13),trim,angle)
	if kind==0:
		# Broad ochre fascia and continuous narrow clerestory, as photographed.
		var y := h-.82
		_cube(mid+n*.05+Vector3.UP*y,Vector3(length-.30,.58,.09),dark,angle)
		for k in range(1,maxi(2,ceili(length/.85))):
			var x := -length*.5+float(k)*length/float(maxi(2,ceili(length/.85)))
			_cube(mid+t*x+n*.11+Vector3.UP*y,Vector3(.045,.58,.045),shutter,angle)
		_cube(mid+n*.11+Vector3.UP*(y-.34),Vector3(length,.12,.20),ochre,angle)
		_cube(mid-n*(depth*.5)+Vector3.UP*(ceiling-.10),Vector3(length,.20,depth),blue,angle)
		for i in range(count+1):
			var x := lerpf(-length*.5+.30,length*.5-.30,float(i)/float(count))
			_cube(mid+t*x-n*(depth*.5)+Vector3.UP*(ceiling-.23),Vector3(.16,.24,depth),ribs,angle)
	else:
		# One continuous iron balcony, not isolated window railings.
		var floor_y := ceiling+.12
		var width := length-.18
		_cube(mid+n*.31+Vector3.UP*floor_y,Vector3(width,.18,.79),trim,angle)
		_cube(mid+n*.34+Vector3.UP*(floor_y-.16),Vector3(width,.15,.66),rust,angle)
		var rail_n := .68
		for y in [.17,1.05]:
			_cube(mid+n*rail_n+Vector3.UP*(floor_y+float(y)),Vector3(width,.055,.055),iron,angle)
		var bars := clampi(ceili(width/.24),8,96)
		for i in range(bars+1):
			var x := (float(i)/float(bars)-.5)*width
			_cube(mid+t*x+n*rail_n+Vector3.UP*(floor_y+.60),Vector3(.026,.91,.035),iron,angle)
			if i%2==1:
				_cube(mid+t*x+n*rail_n+Vector3.UP*(floor_y+.57),Vector3(.14,.035,.04),rust,angle)
		# Return rails and regularly spaced corbels attach the balcony.
		for side in [-1.0,1.0]:
			_cube(mid+t*float(side)*width*.5+n*.35+Vector3.UP*(floor_y+1.05),Vector3(.05,.055,.68),iron,angle)
		for i in range(count+1):
			var x := lerpf(-width*.5+.12,width*.5-.12,float(i)/float(count))
			_cube(mid+t*x+n*.29+Vector3.UP*(floor_y-.31),Vector3(.20,.32,.52),trim,angle)
	# Layered cornice, weathered parapet and small roofline posts.
	_cube(mid+n*.09+Vector3.UP*(h-.42),Vector3(length,.16,.30),trim if kind>0 else ochre,angle)
	_cube(mid+n*.12+Vector3.UP*(h-.22),Vector3(length,.20,.40),trim if kind>0 else ochre,angle)
	_cube(mid+n*.12+Vector3.UP*(h-.08),Vector3(length,.10,.46),trim,angle)
	if kind>0:
		for i in range(count+1):
			var x := lerpf(-length*.5+.18,length*.5-.18,float(i)/float(count))
			_cube(mid+t*x+Vector3.UP*(h+.14),Vector3(.21,.36,.27),trim,angle)
	# A handful of placed chips/damp streaks replaces dense noisy plaster.
	var stain := _mat("photo_neighbor_damp",Color("#79786a"))
	for i in range(count):
		var p := mid+t*((float(i)+.23)*step-length*.5)+n*.025
		_cube(p+Vector3.UP*(h-.63),Vector3(minf(.26,step*.12),.30,.025),stain,angle)

func _historic_edge_key(edge: Dictionary) -> String:
	var a := String(edge.get("a_id",""))
	var b := String(edge.get("b_id",""))
	return a+":"+b if a<b else b+":"+a


func _historic_monte_edge(edge: Dictionary) -> bool:
	return monte_history_edges.has(_historic_edge_key(edge))


func _historic_calzada(edge: Dictionary) -> bool:
	return bool(edge.get("driveable",false)) and (_is_monte_edge(edge) or geography._named_edge(edge,"cerro") or geography._named_edge(edge,"monte"))


func _historic_crossing(id: String,term: String) -> bool:
	for edge in geography.junctions.get(id,[]):
		if not bool(edge.driveable): continue
		if _market_named(edge,term) or (term=="belascoain" and _market_named(edge,"padre varela")): return true
	return false


func _historic_crossing_near(id: String,term: String) -> bool:
	if _historic_crossing(id,term): return true
	var p: Vector3 = geography.points[id]
	for edge in geography.roads_near(p,15.0):
		if not bool(edge.driveable): continue
		if not (_market_named(edge,term) or (term=="belascoain" and _market_named(edge,"padre varela"))): continue
		var nearest := Geometry3D.get_closest_point_to_segment(p,edge.a,edge.b)
		if nearest.distance_to(p)<=12.0: return true
	return false


func _historic_monte_scope() -> void:
	monte_history_edges.clear()
	# One continuous road graph, regardless of the historical street name.
	var graph := AStar3D.new()
	var ids: Dictionary = {}
	var reverse: Dictionary = {}
	var candidate_edges: Array = []
	for edge in geography.roads:
		if not _historic_calzada(edge): continue
		var a := String(edge.a_id)
		var b := String(edge.b_id)
		if a==b or not geography.points.has(a) or not geography.points.has(b): continue
		for id in [a,b]:
			if not ids.has(id):
				var serial := ids.size()+1
				ids[id] = serial
				reverse[serial] = id
				graph.add_point(serial,geography.points[id])
		graph.connect_points(int(ids[a]),int(ids[b]),true)
		candidate_edges.append(edge)
	var starts: Array[String] = []
	var ends: Array[String] = []
	for id in ids:
		var node_id := String(id)
		if _historic_crossing(node_id,"castillo"): starts.append(node_id)
		if _historic_crossing(node_id,"belascoain"): ends.append(node_id)
	var exact_starts := not starts.is_empty()
	var exact_ends := not ends.is_empty()
	if not exact_starts or not exact_ends:
		for id in ids:
			var node_id := String(id)
			if not exact_starts and _historic_crossing_near(node_id,"castillo"): starts.append(node_id)
			if not exact_ends and _historic_crossing_near(node_id,"belascoain"): ends.append(node_id)
	var best := INF
	var chosen := PackedInt64Array()
	var chosen_has_matadero := false
	for first in starts:
		for last in ends:
			var path := graph.get_id_path(int(ids[first]),int(ids[last]))
			if path.size()<2: continue
			var total := 0.0
			var path_has_matadero := false
			for i in range(path.size()):
				if _historic_crossing_near(String(reverse[path[i]]),"matadero"): path_has_matadero = true
				if i+1<path.size(): total += graph.get_point_position(path[i]).distance_to(graph.get_point_position(path[i+1]))
			if (path_has_matadero and not chosen_has_matadero) or (path_has_matadero==chosen_has_matadero and total<best):
				best = total
				chosen = path
				chosen_has_matadero = path_has_matadero
	if chosen.size()<2:
		push_warning("MyCity Monte historico: no hay ruta Castillo-Belascoain; candidatos Castillo=%d Belascoain=%d" % [starts.size(),ends.size()])
		return
	var path_segments: Array = []
	var crosses_matadero := false
	for i in range(chosen.size()):
		var id := String(reverse[chosen[i]])
		if _historic_crossing_near(id,"matadero"): crosses_matadero = true
		if i+1>=chosen.size(): continue
		var next := String(reverse[chosen[i+1]])
		monte_history_edges[_historic_edge_key({"a_id":id,"b_id":next})] = true
		path_segments.append({"a":graph.get_point_position(chosen[i]),"b":graph.get_point_position(chosen[i+1])})
	# Include a second mapped carriageway, if it runs alongside this route.
	# Require both endpoints to be near the chosen segment chain.
	for edge in candidate_edges:
		if _historic_monte_edge(edge): continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var axis := (b-a).normalized()
		var near_a := false
		var near_b := false
		for segment in path_segments:
			var ra: Vector3 = segment.a
			var rb: Vector3 = segment.b
			if absf(axis.dot((rb-ra).normalized()))<.85: continue
			near_a = near_a or Geometry3D.get_closest_point_to_segment(a,ra,rb).distance_to(a)<=9.0
			near_b = near_b or Geometry3D.get_closest_point_to_segment(b,ra,rb).distance_to(b)<=9.0
			if near_a and near_b:
				monte_history_edges[_historic_edge_key(edge)] = true
				break
	print("MyCity CORREDOR Castillo-Belascoain | metros=",roundi(best)," | segmentos=",monte_history_edges.size()," | Matadero=",crosses_matadero)
	if not crosses_matadero: push_warning("MyCity Monte historico: Matadero no pudo confirmarse en la ruta del mapa local.")


func _historic_paint(seed_value: int) -> Color:
	var colors: Array[Color] = [Color("#c5c5b6"),Color("#a9b9b1"),Color("#d4c1a1"),Color("#8caab5"),Color("#bdafa0"),Color("#d1c6ad"),Color("#afc0c0"),Color("#b59b87"),Color("#a5a79d"),Color("#cdcfc6"),Color("#bb9b98"),Color("#b0b2a1"),Color("#c4bb97"),Color("#9caeb4"),Color("#c9b3a0"),Color("#c1c8bb")]
	return colors[seed_value%colors.size()]


func _historic_front(front: Dictionary,h: float,ceiling: float,seed_value: int,portal: bool,depth: float,lower: PackedVector2Array) -> void:
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var n: Vector3 = front.normal
	var t := (b-a).normalized()
	var length := a.distance_to(b)
	var angle := atan2(n.x,n.z)
	# Same bay centres and registered thresholds as the existing generator.
	var count := clampi(roundi(length/2.9),1,48)
	var step := length/float(count)
	var offset := -depth+.07 if portal else .045
	var ground := minf(h,ceiling if portal else (3.8+float(seed_value%4)*.12))
	var styles: Array[Color] = [Color("#744839"),Color("#4c6860"),Color("#476f7c"),Color("#7f6c52"),Color("#525c50"),Color("#968670"),Color("#b2aaa0"),Color("#5e5150")]
	var door := _mat("historic_joinery_"+str(seed_value%styles.size()),styles[seed_value%styles.size()])
	var trim := _mat("facade_trim",Color("#bcb3a0"))
	var iron := _mat("facade_iron",Color("#393d3a"))
	var dark := _mat("historic_recess",Color("#454a45"))
	var worn := _mat("historic_exposed_mortar",Color("#82786a"))
	var brick := _mat("historic_exposed_brick",Color("#956d53"))
	var style := seed_value%5
	var floors := clampi(roundi((h-ground)/3.25),0,12)
	var story_height := (h-ground)/float(maxi(1,floors))
	var continuous := style==0 or style==3
	if continuous:
		for level in range(floors):
			var slab_y := ground+float(level)*story_height+.10
			_cube((a+b)*.5+n*.24+Vector3.UP*slab_y,Vector3(length-.12,.18,.64),trim,angle)
			_cube((a+b)*.5+n*.56+Vector3.UP*(slab_y+.94),Vector3(length-.12,.065,.08),iron,angle)
			var bars := maxi(3,roundi(length/.25))
			for k in range(bars):
				var q := a+t*(.12+float(k)/float(bars-1)*(length-.24))+n*.56
				_cube(q+Vector3.UP*(slab_y+.52),Vector3(.045,.84,.045),iron,angle)
	for i in range(count):
		var p := a+t*(float(i)+.5)*step
		var q := p+n*offset
		var w := minf(step*.58,1.5)
		var window_bay := count>=3 and i>0 and i<count-1 and posmod(seed_value+i*7,5)==0 and ground>=2.65 and step>=1.65
		if (lower.is_empty() or _wall_has_opening(lower,q,n)) and window_bay:
			_historic_window(q,t,n,1.65,minf(step*.66,1.68),minf(1.35,ground-.95),angle,seed_value+i*13,door,trim,iron,dark,true)
		elif lower.is_empty() or _wall_has_opening(lower,q,n):
			# Most ground-floor bays remain tall residential doors.
			var dh := minf(ground-.22,2.85+float(seed_value%5)*.12)
			var cy := .13+dh*.5
			_cube(q+Vector3.UP*cy,Vector3(w,dh,.065),door,angle)
			_register_npc_door(q+n*.04,n,"home",w)
			for side in [-1.0,1.0]:
				var x := float(side)*(w*.5+.055)
				_cube(q+t*x+n*.07+Vector3.UP*cy,Vector3(.11,dh,.115),trim,angle)
				_cube(q+t*float(side)*w*.24+n*.05+Vector3.UP*(dh*.28),Vector3(w*.34,dh*.36,.025),door,angle)
			_cube(q+n*.07+Vector3.UP*(dh+.19),Vector3(w+.24,.14,.16),trim,angle)
			_cube(q+n*.06+Vector3.UP*(dh*.80),Vector3(w*.76,.05,.045),iron,angle)
			_cube(q+n*.065+Vector3.UP*cy,Vector3(.04,dh-.06,.045),dark,angle)
			_cube(q+t*w*.15+n*.08+Vector3.UP*1.12,Vector3(.06,.10,.05),iron,angle)
			# A separate narrow window beside some doors on wider bays.
			if step>=3.85 and ground>=2.65 and posmod(seed_value+i,4)==1:
				var side_window := q+t*(step*.35)
				if lower.is_empty() or _wall_has_opening(lower,side_window,n):
					_historic_window(side_window,t,n,1.72,minf(.68,step*.19),1.22,angle,seed_value+i,door,trim,iron,dark,true)
		for level in range(floors):
			var y0 := ground+float(level)*story_height
			var dh := minf(2.5,story_height-.40)
			if dh<1.3: continue
			var y := y0+.17+dh*.5
			var uw := minf(step*.59,1.54)
			var upper_window := posmod(seed_value+i*7+level*3,5)<2
			if upper_window:
				var wh := minf(1.62,story_height-.60)
				if wh>=.85:
					_historic_window(p,t,n,y0+story_height*.55,uw,wh,angle,seed_value+i*17+level*11,door,trim,iron,dark,false)
				if not continuous: continue
			else:
				# Tall French doors with old shutters opening onto balconies.
				_cube(p+n*.05+Vector3.UP*y,Vector3(uw,dh,.075),dark,angle)
				for side in [-1.0,1.0]:
					_cube(p+t*float(side)*uw*.27+n*.097+Vector3.UP*y,Vector3(uw*.40,dh-.10,.045),door,angle)
				_cube(p+n*.12+Vector3.UP*(y+dh*.5+.06),Vector3(uw+.26,.12,.18),trim,angle)
				if style==1 or style==3:
					for side in [-1.0,1.0]:
						_cube(p+t*float(side)*(uw*.5+.07)+n*.10+Vector3.UP*y,Vector3(.11,dh,.16),trim,angle)
			var balcony := style!=4 or (i+level)%2==0
			if balcony and not continuous:
				var bw := minf(step-.10,uw+.55)
				var slab_y := y0+.10
				_cube(p+n*.24+Vector3.UP*slab_y,Vector3(bw,.17,.64),trim,angle)
				_cube(p+n*.56+Vector3.UP*(slab_y+.94),Vector3(bw,.06,.08),iron,angle)
				for k in range(7):
					var rail := p+t*(float(k)/6.0-.5)*(bw-.10)+n*.56
					_cube(rail+Vector3.UP*(slab_y+.52),Vector3(.045,.84,.045),iron,angle)
					if style==2 and k%2==1: _cube(rail+Vector3.UP*(slab_y+.53),Vector3(.13,.13,.045),iron,angle+.0)
				for side in [-1.0,1.0]:
					_cube(p+t*float(side)*(bw-.08)*.5+n*.30+Vector3.UP*(slab_y+.94),Vector3(.05,.05,.51),iron,angle)
				if level==0 and posmod(seed_value+i*7,5)==0:
					_balcony_laundry(p,t,n,slab_y+1.39,uw,angle,seed_value+i)
			elif not balcony:
				_cube(p+n*.11+Vector3.UP*(y-dh*.5),Vector3(uw+.16,.12,.18),trim,angle)
			elif level==0 and posmod(seed_value+i*7,5)==0:
				_balcony_laundry(p,t,n,y0+1.49,uw,angle,seed_value+i)
		# Localised eroded render, not noise covering the entire building.
		if posmod(seed_value+i*17,4)==0:
			var wear_at := q+t*(step*.32)+n*.07+Vector3.UP*.60
			if lower.is_empty() or _wall_has_opening(lower,wear_at,n):
				for k in range(4):
					var shift := float(k%2)*.10
					_cube(wear_at+t*shift+Vector3.UP*(float(k)*.16),Vector3(.18+float(posmod(seed_value+k,3))*.08,.12,.018),brick if k%2==0 else worn,angle)
	# Different cornice profiles and floor bands give each address a silhouette.
	for level in range(floors+1):
		var y := ground+float(level)*story_height
		if y>=h-.20: continue
		_cube((a+b)*.5+n*.06+Vector3.UP*y,Vector3(length,.14 if style%2==0 else .22,.14),trim,angle)
	_cube((a+b)*.5+n*.08+Vector3.UP*(h-.16),Vector3(length,.24,.20),trim,angle)
	if style==0 or style==3:
		_cube((a+b)*.5+n*.045+Vector3.UP*(h-.40),Vector3(length,.11,.14),trim,angle)
	# Fictional weather damage on some upper corner bays, without moving
	# buildings, blocking a portal or representing a verified collapse.
	if seed_value%13==0 and h>7.0:
		# A damaged roof parapet has an actual missing upper section. Keep
		# every piece above the roof and inside the building perimeter.
		var segments := maxi(3,roundi(length/1.15))
		var run := length/float(segments)
		for k in range(segments):
			if k==1: continue
			var ph := .19 if k==0 or k==2 else .48
			var at := a+t*(float(k)+.5)*run-n*.09
			_cube(at+Vector3.UP*(h+ph*.5),Vector3(run-.035,ph,.17),worn if ph<.25 else trim,angle)
		var p := a.lerp(b,.12)+n*.11+Vector3.UP*(h-.77)
		for k in range(5):
			_cube(p+t*float(k%3)*.17-Vector3.UP*float(k)*.11,Vector3(.25,.14,.022),brick if k%2==0 else worn,angle)


# Shallow, wall-mounted window assemblies using shared city materials.
# These are exterior visuals; the existing building shell stays solid.

func _historic_window(p: Vector3,t: Vector3,n: Vector3,y: float,w: float,h: float,angle: float,seed_value: int,wood: StandardMaterial3D,trim: StandardMaterial3D,iron: StandardMaterial3D,dark: StandardMaterial3D,ground_floor: bool) -> void:
	if w<.45 or h<.65: return
	var center := p+Vector3.UP*y
	var style := posmod(seed_value,5)
	var glass := _mat("historic_window_glass_"+str(style%3),[Color("#52696a"),Color("#788b88"),Color("#46595e")][style%3])
	_cube(center+n*.035,Vector3(w,h,.085),dark,angle)
	# Frame and masonry sill, overlapping the wall so no panel floats.
	for side in [-1.0,1.0]:
		_cube(center+t*float(side)*(w*.5-.035)+n*.085,Vector3(.07,h,.095),wood,angle)
		_cube(center+Vector3.UP*(float(side)*(h*.5-.035))+n*.085,Vector3(w,.07,.095),wood,angle)
	_cube(center-Vector3.UP*(h*.5+.045)+n*.075,Vector3(w+.16,.105,.22),trim,angle)
	if style==0 or style==1:
		# Cuban wooden louver shutters, closed or half open.
		for side in [-1.0,1.0]:
			var x := float(side)*w*.24
			var leaf := w*.43
			if style==1 and side>0:
				_cube(center+t*x+n*.085,Vector3(leaf,h-.14,.035),glass,angle)
				continue
			_cube(center+t*x+n*.065,Vector3(leaf,h-.14,.055),wood,angle)
			var slats := clampi(roundi(h/.17),4,12)
			for k in range(slats):
				var sy := (float(k)+.5)/float(slats)*(h-.19)-(h-.19)*.5
				_cube(center+t*x+Vector3.UP*sy+n*.105,Vector3(leaf-.035,.035,.055),wood,angle)
	else:
		# Glazed casements with simple wooden muntins.
		_cube(center+n*.081,Vector3(w-.14,h-.14,.035),glass,angle)
		_cube(center+n*.112,Vector3(.055,h-.10,.045),wood,angle)
		_cube(center+n*.112,Vector3(w-.10,.055,.045),wood,angle)
	# Protective iron grilles on selected ground-floor windows.
	if (ground_floor and style!=1) or style==4:
		var bars := clampi(roundi(w/.22),3,8)
		for k in range(bars):
			var x := (float(k)/float(bars-1)-.5)*(w-.14)
			_cube(center+t*x+n*.155,Vector3(.032,h-.09,.034),iron,angle)
		for v in [-.29,.29]:
			_cube(center+Vector3.UP*(float(v)*h)+n*.155,Vector3(w-.08,.038,.035),iron,angle)

# Conservative envelope check for ordinary facade pieces. The centre
# must be on/near the source footprint, and long ornaments must remain
# attached along their span. Allow normal balcony projections and parapets.

func _architecture_attached(at: Vector3,size: Vector3,angle: float) -> bool:
	if not at.is_finite() or not size.is_finite(): return false
	if at.y+size.y*.5>architecture_owner_height+1.65: return false
	var basis := Basis(Vector3.UP,angle)
	for x in [-.43,0.0,.43]:
		var p := at+basis.x*size.x*float(x)
		var flat := Vector2(p.x,p.z)
		if Geometry2D.is_point_in_polygon(flat,architecture_owner_poly): continue
		var best := INF
		for i in range(architecture_owner_poly.size()):
			var a := architecture_owner_poly[i]
			var b := architecture_owner_poly[(i+1)%architecture_owner_poly.size()]
			best = minf(best,flat.distance_to(Geometry2D.get_closest_point_to_segment(flat,a,b)))
		if best>.85: return false
	return true

# F12 looks along the current camera ray. This is a read-only diagnostic
# even for cosmetic objects without physics. It does not delete anything.

func _architecture_inspect_view() -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera): return
	var origin := camera.global_position
	var end := origin-camera.global_basis.z*750.0
	var nearest := 750.0
	var description := ""
	for child in get_children():
		if not child is GeometryInstance3D or not child.is_visible_in_tree(): continue
		if not (child is MeshInstance3D or child is MultiMeshInstance3D): continue
		var node := child as GeometryInstance3D
		var inv := node.global_transform.affine_inverse()
		var a := inv*origin
		var b := inv*end
		if node.get_aabb().intersects_segment(a,b)==null: continue
		if node is MultiMeshInstance3D:
			var multi: MultiMesh = node.multimesh
			if multi==null or multi.mesh==null: continue
			var bounds := multi.mesh.get_aabb()
			for i in range(multi.instance_count):
				var transform := multi.get_instance_transform(i)
				if absf(transform.basis.determinant())<.000001: continue
				var part_inv := transform.affine_inverse()
				var hit: Variant = bounds.intersects_segment(part_inv*a,part_inv*b)
				if hit==null: continue
				var world := node.global_transform*(transform*Vector3(hit))
				var distance := origin.distance_to(world)
				if distance>=nearest: continue
				nearest = distance
				var center := node.global_transform*transform.origin
				description = "batch=%s instance=%d center=%s scale=%s hit=%s material=%s" % [node.name,i,str(center),str(transform.basis.get_scale()),str(world),str(node.material_override)]
		elif node is MeshInstance3D:
			var mesh: Mesh = node.mesh
			if mesh==null: continue
			var vertices := mesh.get_faces()
			for i in range(0,vertices.size()-2,3):
				var hit: Variant = Geometry3D.segment_intersects_triangle(a,b,vertices[i],vertices[i+1],vertices[i+2])
				if hit==null: continue
				var world := node.global_transform*Vector3(hit)
				var distance := origin.distance_to(world)
				if distance>=nearest: continue
				nearest = distance
				description = "mesh=%s hit=%s bounds=%s material=%s" % [node.name,str(world),str(node.get_aabb()),str(node.material_override)]
	print("MyCity F12 ARQUITECTURA | ",description if not description.is_empty() else "sin geometria urbana en la mira"," | camera=",origin)


# Photo-specific house frontage. Keep the mapped footprint, original
# doorway lattice, portal depth and mission thresholds. No street moves.
