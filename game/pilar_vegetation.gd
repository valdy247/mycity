extends Node3D
# Stable tree positions. Satellite crown centres are estimates, not surveyed
# trunks. OSM trees and clear urban pockets are fallback, never labelled CHM.
const DATA := "res://pilar_canopy.json"
var city
var satellite: Array = []
var occupied: Dictionary = {}
var batches: Dictionary = {}
var accepted := 0
var rejected := 0
var resized := 0
var planting_beds := 0
var pending_parks: Array = []
var planned: Array = []
var door_cells: Dictionary = {}
var volume_box := BoxShape3D.new()
var soil_mesh := CylinderMesh.new()
var soil_mat := StandardMaterial3D.new()
var leaf := SphereMesh.new()
var bark := CylinderMesh.new()
var foliage := StandardMaterial3D.new()
var wood := StandardMaterial3D.new()

func prepare(world) -> void:
	city = world
	if FileAccess.file_exists(DATA):
		var file := FileAccess.open(DATA,FileAccess.READ)
		if file!=null:
			var data = JSON.parse_string(file.get_as_text())
			if data is Dictionary and data.get("trees") is Array:
				satellite = data.trees
	leaf.radius = .5
	leaf.height = 1.0
	leaf.radial_segments = 10
	leaf.rings = 5
	bark.top_radius = .20
	bark.bottom_radius = .50
	bark.height = 1.0
	bark.radial_segments = 7
	foliage.vertex_color_use_as_albedo = true
	foliage.roughness = 1.0
	wood.vertex_color_use_as_albedo = true
	wood.roughness = 1.0
	soil_mesh.top_radius = .5
	soil_mesh.bottom_radius = .5
	soil_mesh.height = 1.0
	soil_mesh.radial_segments = 12
	soil_mat.vertex_color_use_as_albedo = true
	soil_mat.roughness = 1.0

func has_satellite() -> bool:
	return not satellite.is_empty()

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/5.0),floori(p.z/5.0))

func queue_park_tree(p: Vector3,h: float,r: float,seed_value: int) -> void:
	pending_parks.append({"p":p,"h":h,"r":r,"seed":seed_value})

func _index_doors() -> void:
	for door in city.npc_doorways:
		var at: Vector3 = door.threshold
		var key := _cell(at)
		if not door_cells.has(key): door_cells[key] = []
		door_cells[key].append(door)

func _clear(p: Vector3,radius: float) -> bool:
	if absf(p.x)>1240.0 or absf(p.z)>1240.0: return false
	var margin := clampf(radius*.34,.85,1.65)
	var shape: PackedVector2Array = city.street_geometry.rect(p-Vector3.FORWARD*margin,p+Vector3.FORWARD*margin,margin*2.0)
	if not city.street_geometry.clear(shape) or city._stadium_reserved(shape) or city.real_facades.reserved(shape): return false
	if not city.market_reservation.is_empty() and not Geometry2D.intersect_polygons(shape,city.market_reservation).is_empty(): return false
	for fp in city.geography.footprints_near(p,margin+3.0):
		if not Geometry2D.intersect_polygons(shape,fp.poly).is_empty(): return false
	for lot in city._lots_near(p):
		if not Geometry2D.intersect_polygons(shape,city._lot_polygon(lot)).is_empty(): return false
	for route in city.park_walkways:
		var a: Vector3 = route.a
		var b: Vector3 = route.b
		if Geometry3D.get_closest_point_to_segment(p,a,b).distance_to(p)<margin+1.10: return false
	# Leave door thresholds and their approaches open.
	var door_key := _cell(p)
	for dx in range(-2,3):
		for dz in range(-2,3):
			for door in door_cells.get(door_key+Vector2i(dx,dz),[]):
				var at: Vector3 = door.threshold
				if at.y>2.0: continue
				var end: Vector3 = at+Vector3(door.normal)*2.5
				if Geometry3D.get_closest_point_to_segment(p,at,end).distance_to(p)<margin+float(door.width)*.5: return false
	# Preserve playing fields and waste sites rather than inferring planting beds.
	for park in city.parks.areas:
		if not bool(park.get("ponton",false)) and not bool(park.get("dump",false)): continue
		if not Geometry2D.intersect_polygons(shape,park.poly).is_empty(): return false
	# Ground/roof check is performed by footprint tests, including a margin.
	var key := _cell(p)
	for dx in range(-2,3):
		for dz in range(-2,3):
			for old in occupied.get(key+Vector2i(dx,dz),[]):
				var prev: Vector3 = old.p
				if prev.distance_to(p)<maxf(2.5,minf(6.0,(radius+float(old.r))*.65)): return false
	return true

func _part(p: Vector3,kind: String,pose: Transform3D,color: Color) -> void:
	var tile := Vector2i(floori(p.x/96.0),floori(p.z/96.0))
	var key := str(tile)+":"+kind
	if not batches.has(key): batches[key] = {"kind":kind,"transforms":[],"colors":[]}
	batches[key].transforms.append(pose)
	batches[key].colors.append(color)

func _plan_part(kind: String,pose: Transform3D,color: Color) -> void:
	planned.append({"kind":kind,"pose":pose,"color":color})

func _branch(root: Vector3,end: Vector3,width: float,color: Color) -> void:
	var direction := end-root
	var axis := direction.normalized()
	var reference := Vector3.FORWARD if absf(axis.dot(Vector3.FORWARD))<.95 else Vector3.RIGHT
	var right := axis.cross(reference).normalized()
	var basis := Basis(right,axis,right.cross(axis).normalized())
	_plan_part("bark",Transform3D(basis.scaled_local(Vector3(width,direction.length(),width)),(root+end)*.5),color)

# A conservative oriented bounding box encloses each rendered branch and
# foliage lobe. Test mapped height volumes and actual static collision.
# This also catches party-wall infill, utility huts, columns and balconies
# with collision, which are absent from the original OSM footprints.
func _volume_clear(pose: Transform3D,nearby: Array) -> bool:
	var scale := pose.basis.get_scale().abs()
	var bx := pose.basis.x.abs()
	var by := pose.basis.y.abs()
	var bz := pose.basis.z.abs()
	var extent := (bx+by+bz)*.5+Vector3.ONE*.12
	var lo := pose.origin-extent
	var hi := pose.origin+extent
	var facade_margin := .70 if pose.origin.y>.65 else .10
	var shape := PackedVector2Array([Vector2(lo.x-facade_margin,lo.z-facade_margin),Vector2(hi.x+facade_margin,lo.z-facade_margin),Vector2(hi.x+facade_margin,hi.z+facade_margin),Vector2(lo.x-facade_margin,hi.z+facade_margin)])
	for fp in nearby:
		var id := String(fp.id)
		if not city.editable_buildings.has(id): continue
		var record: Dictionary = city.editable_buildings[id]
		# Allow overhang only when the whole part clears the roof, including
		# a conservative allowance for non-colliding roof ornament.
		if lo.y>float(record.get("height",0.0))+1.35: continue
		if not Geometry2D.intersect_polygons(shape,record.poly).is_empty(): return false
	volume_box.size = scale+Vector3.ONE*.24
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = volume_box
	query.transform = Transform3D(pose.basis.orthonormalized(),pose.origin)
	query.collision_mask = 1
	query.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _ground_height(p: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*.20,p-Vector3.UP*.20,2)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty(): return INF
	var at: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	return at.y if normal.y>.8 else INF

func _plan_tree(p: Vector3,h: float,r: float,seed_value: int) -> void:
	planned.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var brown := Color("#594b39").lerp(Color("#827158"),rng.randf())
	var green := Color("#34552c").lerp(Color("#647e3e"),rng.randf())
	var trunk_top := p+Vector3.UP*h*.65
	_branch(p,trunk_top,maxf(.19,h*.047),brown)
	var start_angle := rng.randf_range(0.0,TAU)
	for i in range(6):
		var angle := start_angle+float(i)*TAU/6.0+rng.randf_range(-.22,.22)
		var direction := Vector3(cos(angle),0,sin(angle))
		var center := p+direction*r*.45+Vector3.UP*(h*.76+rng.randf_range(-.10,.08)*h)
		_branch(p+Vector3.UP*h*.36,center,maxf(.09,h*.022),brown)
		var dims := Vector3(r*rng.randf_range(1.15,1.6),h*rng.randf_range(.30,.44),r*rng.randf_range(1.1,1.5))
		_plan_part("leaf",Transform3D(Basis(Vector3.UP,angle).scaled_local(dims),center),green.lerp(Color("#90a359"),rng.randf_range(.0,.25)))
	_plan_part("leaf",Transform3D(Basis.IDENTITY.scaled_local(Vector3(r*1.35,h*.34,r*1.25)),p+Vector3.UP*h*.83),green.lightened(.07))

func _plant(p: Vector3,h: float,r: float,seed_value: int) -> bool:
	if not _clear(p,r):
		rejected += 1
		return false
	var ground := _ground_height(p)
	if not is_finite(ground):
		rejected += 1
		return false
	var bed := clampf(r*.34,.85,1.65)
	var nearby: Array = city.geography.footprints_near(p,r*2.0+5.0)
	# Validate the whole planting bed above the walking surface too.
	var root_check := Transform3D(Basis.IDENTITY.scaled(Vector3(bed*2.0,.40,bed*2.0)),Vector3(p.x,ground+.35,p.z))
	if not _volume_clear(root_check,nearby):
		rejected += 1
		return false
	var base := Vector3(p.x,ground+.035,p.z)
	var fit := false
	var fitted_radius := r
	for attempt in range(3):
		fitted_radius = r*[1.0,.80,.62][attempt]
		if fitted_radius<1.05: continue
		_plan_tree(base,h,fitted_radius,seed_value)
		fit = true
		for part in planned:
			if not _volume_clear(part.pose,nearby):
				fit = false
				break
		if fit:
			if attempt>0: resized += 1
			break
	if not fit:
		rejected += 1
		return false
	var key := _cell(p)
	if not occupied.has(key): occupied[key] = []
	occupied[key].append({"p":p,"r":fitted_radius})
	# A flush visual soil insert on existing ground: no raised planter or
	# change to walking collision. Covers the concrete under each trunk.
	var soil_y := ground+.019
	_part(p,"soil",Transform3D(Basis.IDENTITY.scaled(Vector3(bed*2.0,.036,bed*2.0)),Vector3(p.x,soil_y,p.z)),Color("#655746"))
	_part(p,"soil",Transform3D(Basis.IDENTITY.scaled(Vector3(bed*1.74,.018,bed*1.74)),Vector3(p.x,soil_y+.008,p.z)),Color("#74624b"))
	for part in planned:
		_part(p,String(part.kind),part.pose,part.color)
	var trunk := StaticBody3D.new()
	trunk.collision_layer = 1
	trunk.collision_mask = 0
	trunk.position = base+Vector3.UP*h*.325
	var collider := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.height = h*.65
	cylinder.radius = maxf(.095,h*.0235)
	collider.shape = cylinder
	trunk.add_child(collider)
	add_child(trunk)
	planting_beds += 1
	accepted += 1
	return true

func _osm_trees() -> void:
	var parser := XMLParser.new()
	if parser.open(city.geography.source_path)!=OK: return
	var point := Vector3.ZERO
	var id := ""
	var active := false
	var tree := false
	var height := 6.0
	while parser.read()==OK:
		if parser.get_node_type()==XMLParser.NODE_ELEMENT:
			var tag := parser.get_node_name()
			if tag=="node":
				active = not parser.is_empty()
				tree = false
				height = 6.0
				id = parser.get_named_attribute_value_safe("id")
				point = city.geography.project(float(parser.get_named_attribute_value_safe("lat")),float(parser.get_named_attribute_value_safe("lon")))
			elif active and tag=="tag":
				var k := parser.get_named_attribute_value_safe("k")
				var v := parser.get_named_attribute_value_safe("v")
				if k=="natural" and v=="tree": tree = true
				if k=="height" and v.is_valid_float(): height = clampf(float(v),2.5,22.0)
		elif parser.get_node_type()==XMLParser.NODE_ELEMENT_END and parser.get_node_name()=="node":
			if active and tree:
				var q: PackedVector2Array = city.street_geometry.rect(point-Vector3.FORWARD*.4,point+Vector3.FORWARD*.4,.8)
				if not city.parks.reserved(q): _plant(point,height,clampf(height*.38,1.5,5.5),hash(id))
			active = false

func _fallback_pockets() -> void:
	# Conservative estimates only: wider non-street residential spaces.
	# No uniform rows through the dense Cerro blocks.
	var count := 0
	for id in city.editable_buildings:
		if count>=420: break
		var record: Dictionary = city.editable_buildings[id]
		if bool(record.get("protected",false)): continue
		var poly: PackedVector2Array = record.poly
		var faces: Array = city._havana_inner_faces(poly,city._street_facing_walls(poly))
		for face in faces:
			var a: Vector3 = face.a
			var b: Vector3 = face.b
			var n: Vector3 = face.normal
			if a.distance_to(b)<7.0: continue
			var seed_value := posmod(hash(str(id)+str(face.mid)),2147483647)
			if seed_value%5!=0: continue
			var mid: Vector3 = face.mid
			var near: Array = city.geography.footprints_near(mid,16.0)
			var gap: Dictionary = city._havana_gap(mid,n,String(id),near)
			if float(gap.width)<6.0: continue
			var p := mid+n*clampf(float(gap.width)*.50,3.0,6.0)
			var shape: PackedVector2Array = city.street_geometry.rect(p-Vector3.FORWARD,p+Vector3.FORWARD,2.0)
			if city.parks.reserved(shape): continue
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var h := rng.randf_range(4.5,9.0)
			if _plant(p,h,rng.randf_range(2.0,3.6),seed_value): count += 1

func build() -> void:
	# Called after the city has flushed all structural collision meshes.
	# Wait for the physics server to register them before shape queries.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree(): return
	_index_doors()
	if has_satellite():
		for item in satellite:
			if not item is Dictionary or not item.has("lat") or not item.has("lon"): continue
			var p: Vector3 = city.geography.project(float(item.lat),float(item.lon))
			var h := clampf(float(item.get("height",5.0)),2.5,24.0)
			var r := clampf(float(item.get("radius",2.5)),1.1,6.0)
			_plant(p,h,r,hash(str(item.lat)+":"+str(item.lon)))
	else:
		for item in pending_parks:
			_plant(item.p,float(item.h),float(item.r),int(item.seed))
		_osm_trees()
		_fallback_pockets()
	pending_parks.clear()
	for item in batches.values():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = leaf if item.kind=="leaf" else (soil_mesh if item.kind=="soil" else bark)
		mm.instance_count = item.transforms.size()
		for i in range(mm.instance_count):
			mm.set_instance_transform(i,item.transforms[i])
			mm.set_instance_color(i,item.colors[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = foliage if item.kind=="leaf" else (soil_mat if item.kind=="soil" else wood)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	batches.clear()
	print("MyCity vegetation: ",accepted," trees | resized ",resized," | rejected ",rejected," | soil beds ",planting_beds," | source: ","Meta/WRI CHMv2 estimated crowns" if has_satellite() else "OSM + provisional urban pockets")
