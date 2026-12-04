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

func has_satellite() -> bool:
	return not satellite.is_empty()

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/5.0),floori(p.z/5.0))

func _clear(p: Vector3,radius: float) -> bool:
	if absf(p.x)>1240.0 or absf(p.z)>1240.0: return false
	var margin := clampf(radius*.34,.65,1.65)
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
		if Geometry3D.get_closest_point_to_segment(p,a,b).distance_to(p)<1.65: return false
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

func _branch(root: Vector3,end: Vector3,width: float,color: Color) -> void:
	var direction := end-root
	var axis := direction.normalized()
	var reference := Vector3.FORWARD if absf(axis.dot(Vector3.FORWARD))<.95 else Vector3.RIGHT
	var right := axis.cross(reference).normalized()
	var basis := Basis(right,axis,right.cross(axis).normalized())
	_part(root,"bark",Transform3D(basis.scaled_local(Vector3(width,direction.length(),width)),(root+end)*.5),color)

func _plant(p: Vector3,h: float,r: float,seed_value: int) -> bool:
	if not _clear(p,r):
		rejected += 1
		return false
	var key := _cell(p)
	if not occupied.has(key): occupied[key] = []
	occupied[key].append({"p":p,"r":r})
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var brown := Color("#594b39").lerp(Color("#827158"),rng.randf())
	var green := Color("#34552c").lerp(Color("#647e3e"),rng.randf())
	var trunk_top := p+Vector3.UP*h*.65
	_branch(p,trunk_top,maxf(.19,h*.047),brown)
	# Multiple overlapping irregular lobes, instead of a single sphere.
	var start_angle := rng.randf_range(0.0,TAU)
	for i in range(6):
		var angle := start_angle+float(i)*TAU/6.0+rng.randf_range(-.22,.22)
		var direction := Vector3(cos(angle),0,sin(angle))
		var center := p+direction*r*.45+Vector3.UP*(h*.76+rng.randf_range(-.10,.08)*h)
		_branch(p+Vector3.UP*h*.36,center,maxf(.09,h*.022),brown)
		var dims := Vector3(r*rng.randf_range(1.15,1.6),h*rng.randf_range(.30,.44),r*rng.randf_range(1.1,1.5))
		_part(p,"leaf",Transform3D(Basis(Vector3.UP,angle).scaled_local(dims),center),green.lerp(Color("#90a359"),rng.randf_range(.0,.25)))
	_part(p,"leaf",Transform3D(Basis.IDENTITY.scaled_local(Vector3(r*1.35,h*.34,r*1.25)),p+Vector3.UP*h*.83),green.lightened(.07))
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
	if has_satellite():
		for item in satellite:
			if not item is Dictionary or not item.has("lat") or not item.has("lon"): continue
			var p: Vector3 = city.geography.project(float(item.lat),float(item.lon))
			var h := clampf(float(item.get("height",5.0)),2.5,24.0)
			var r := clampf(float(item.get("radius",2.5)),1.1,6.0)
			_plant(p,h,r,hash(str(item.lat)+":"+str(item.lon)))
	else:
		_osm_trees()
		_fallback_pockets()
	for item in batches.values():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = leaf if item.kind=="leaf" else bark
		mm.instance_count = item.transforms.size()
		for i in range(mm.instance_count):
			mm.set_instance_transform(i,item.transforms[i])
			mm.set_instance_color(i,item.colors[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = foliage if item.kind=="leaf" else wood
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	batches.clear()
	print("MyCity vegetation: ",accepted," trees | rejected ",rejected," | source: ","Meta/WRI CHMv2 estimated crowns" if has_satellite() else "OSM + provisional urban pockets")
