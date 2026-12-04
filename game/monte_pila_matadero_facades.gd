extends RefCounted
# Photo catalog replaces verified existing OSM buildings before generic meshes
# and colliders are generated. Roads, lot outlines and mission interiors stay
# authoritative. No frame callback, remote request or photographic billboard.
const Batch = preload("res://facade_mesh_batch.gd")
const DATA_PATH := "res://data/monte_pila_matadero_profiles.json"
const IDS := ["408213199","408213196","578108825","578108833","578108832","578108831","578108830","578108828","578108827","578108826","656857810","656857811","656857812","656857813","656857814","656857805","656857804","656857803","578271672","578271671","578271670","578665349","578665350","578665348","656857786","656857785","656857802","656857800","656857797","656857796","656857795","668462335","668462334","668462333"]
const ROAD_NODES := ["258610915","7352251074","2402002946","2924689069","2924689068","2924689070","258610916","327550968","258610917","7745279105","7745279106","9872311347","2402002949","7745279107","2924689071","258610918","2924689072","471548210"]
const LEGACY_IDS := ["578108825","578108833","578108832","578108831","578108830"]
static var _catalog: Dictionary = {}
static var _catalog_loaded := false
var city
var parts
var poly := PackedVector2Array()
var mats: Dictionary = {}
var built_ids: Array[String] = []
var legacy_fields: Dictionary = {}
var rejected_ids: Array[String] = []
var piece_count := 0
var support_positions: Array[Vector3] = []

static func profile_for(id: String) -> Dictionary:
	if not id in IDS: return {}
	if not _catalog_loaded:
		_catalog_loaded = true
		if FileAccess.file_exists(DATA_PATH):
			var file := FileAccess.open(DATA_PATH,FileAccess.READ)
			if file!=null and file.get_length()<1024*1024:
				var data: Variant = JSON.parse_string(file.get_as_text())
				if data is Dictionary and int(data.get("schema",0))==1 and data.get("profiles") is Dictionary:
					_catalog = data.profiles
	var spec: Variant = _catalog.get(id,{})
	if not spec is Dictionary or not bool(spec.get("enabled",false)): return {}
	return spec.duplicate(true)

static func is_enabled(id: String) -> bool:
	return not profile_for(id).is_empty()

static func uses_legacy(id: String) -> bool:
	return id in LEGACY_IDS

static func valid_polygon(outline: PackedVector2Array) -> bool:
	if outline.size()<3: return false
	for point in outline:
		if not point.is_finite(): return false
	return area(outline)>.10 and not Geometry2D.triangulate_polygon(outline).is_empty()

static func area(outline: PackedVector2Array) -> float:
	if outline.is_empty(): return 0.0
	var anchor := outline[0]
	var total := 0.0
	for i in range(outline.size()):
		var a := outline[i]-anchor
		var b := outline[(i+1)%outline.size()]-anchor
		total += float(a.x)*b.y-float(b.x)*a.y
	return absf(total)*.5

static func structural_outline(outline: PackedVector2Array) -> PackedVector2Array:
	# Street clipping can leave a near-zero-area out-and-back spike. Keep
	# the canonical parcel untouched; suppress only these numerical slivers
	# in the rendered envelope so they cannot become tall double-sided fins.
	var clean := outline.duplicate()
	var changed := true
	while changed and clean.size()>3:
		changed = false
		for index in range(clean.size()):
			var previous := clean[(index+clean.size()-1)%clean.size()]
			var point := clean[index]
			var next := clean[(index+1)%clean.size()]
			if point.distance_to(previous)<.001 or previous.distance_to(next)<.001:
				clean.remove_at(index)
				changed = true
				break
	if not valid_polygon(clean) or absf(area(clean)-area(outline))>.001: return outline.duplicate()
	return clean

static func color_value(spec: Dictionary,key: String,fallback: Color) -> Color:
	var value := String(spec.get(key,""))
	if not Color.html_is_valid(value): return fallback
	var color := Color(value)
	color.a = 1.0
	return color

func prepare(world) -> void:
	city = world
	parts = Batch.new()
	parts.city = world
	built_ids.clear()
	legacy_fields.clear()
	rejected_ids.clear()
	piece_count = 0

func legacy_color(id: String,key: String,fallback: Color) -> Color:
	if not uses_legacy(id): return fallback
	var spec := profile_for(id)
	if spec.is_empty() or not spec.has(key) or not Color.html_is_valid(String(spec[key])): return fallback
	if not legacy_fields.has(id): legacy_fields[id] = []
	if not key in legacy_fields[id]: legacy_fields[id].append(key)
	return color_value(spec,key,fallback)

func legacy_material(id: String,key: String,fallback: StandardMaterial3D) -> StandardMaterial3D:
	var color := legacy_color(id,key,fallback.albedo_color)
	if color==fallback.albedo_color: return fallback
	return city._mat("monte_pila_legacy_"+id+"_"+key,color)

static func _on_corridor(road: Dictionary) -> bool:
	var a := ROAD_NODES.find(String(road.get("a_id","")))
	var b := ROAD_NODES.find(String(road.get("b_id","")))
	return a>=0 and b>=0 and absi(a-b)==1 and bool(road.get("driveable",false))

func _survey_fronts(outline: PackedVector2Array,other_roads: bool=false) -> Array:
	# Explicit surveyed path, not the generic 7.5m facade snap: the final
	# eastern row sits 8-9.3m behind the asphalt and must retain that setback.
	var result: Array = []
	for i in range(outline.size()):
		var a := Vector3(outline[i].x,0,outline[i].y)
		var b := Vector3(outline[(i+1)%outline.size()].x,0,outline[(i+1)%outline.size()].y)
		if a.distance_to(b)<1.2: continue
		var tangent := (b-a).normalized()
		var n := Vector3(-tangent.z,0,tangent.x)
		var mid := (a+b)*.5
		if Geometry2D.is_point_in_polygon(Vector2((mid+n*.05).x,(mid+n*.05).z),outline): n = -n
		var interior := mid-n*.05
		if not Geometry2D.is_point_in_polygon(Vector2(interior.x,interior.z),outline): continue
		var exterior := mid+n*.05
		if Geometry2D.is_point_in_polygon(Vector2(exterior.x,exterior.z),outline): continue
		var chosen: Dictionary = {}
		var score := INF
		for road in city.geography.roads_near(mid,25.0):
			var on_corridor := _on_corridor(road)
			if not on_corridor and (not other_roads or not bool(road.get("driveable",false))): continue
			if absf((Vector3(road.b)-Vector3(road.a)).normalized().dot(tangent))<.78: continue
			var closest := Geometry3D.get_closest_point_to_segment(mid,road.a,road.b)
			var delta := closest-mid
			var distance := delta.length()
			if distance<.1 or n.dot(delta/distance)<.85 or absf(delta.dot(tangent))>(2.5 if on_corridor else 2.0): continue
			var gap := distance-float(road.width)*.5
			if gap<-.20 or gap>(10.0 if on_corridor else 7.5) or gap>=score: continue
			chosen = road
			score = gap
		if not chosen.is_empty(): result.append({"a":a,"b":b,"mid":mid,"normal":n,"road":chosen,"score":score})
	return result

func _corridor_station(point: Vector3) -> float:
	var total := 0.0
	var best := INF
	var result := 0.0
	for i in range(ROAD_NODES.size()-1):
		if not city.geography.points.has(ROAD_NODES[i]) or not city.geography.points.has(ROAD_NODES[i+1]): continue
		var a: Vector3 = city.geography.points[ROAD_NODES[i]]
		var b: Vector3 = city.geography.points[ROAD_NODES[i+1]]
		var nearest := Geometry3D.get_closest_point_to_segment(point,a,b)
		var distance := point.distance_squared_to(nearest)
		if distance<best:
			best = distance
			result = total+a.distance_to(nearest)
		total += a.distance_to(b)
	return result

func make_plan(fp: Dictionary,spec: Dictionary={},provided_faces: Array=[]) -> Dictionary:
	var id := String(fp.get("id",""))
	if not id in IDS or uses_legacy(id): return {}
	if spec.is_empty(): spec = profile_for(id)
	if spec.is_empty() or not bool(spec.get("enabled",false)): return {}
	var outline: PackedVector2Array = fp.poly.duplicate()
	if not valid_polygon(outline): return {}
	var envelope := structural_outline(outline)
	var faces: Array = provided_faces.duplicate(true) if not provided_faces.is_empty() else _survey_fronts(envelope,bool(spec.get("wrap_corners",false)))
	var fronts: Array = []
	var monte_count := 0
	for face in faces:
		var on_monte := _on_corridor(face.road)
		if on_monte: monte_count += 1
		if on_monte or bool(spec.get("wrap_corners",false)): fronts.append(face)
	if monte_count==0 or fronts.is_empty(): return {}
	fronts.sort_custom(func(a,b): return Vector3(a.a).distance_to(a.b)>Vector3(b.a).distance_to(b.b))
	var measured: Dictionary = city._building_height(fp)
	var height := float(spec.get("height_m",measured.metres))
	if String(measured.get("source","estimated"))=="height": height = float(measured.metres)
	var levels := int(spec.get("levels",maxi(1,roundi(height/3.5))))
	var ceiling := float(spec.get("ground_height_m",minf(4.0,height-.40)))
	var depth := float(spec.get("portal_depth_m",0.0))
	var parapet := float(spec.get("parapet_m",.35))
	if not is_finite(height) or height<3.0 or height>30.0 or levels<1 or levels>7: return {}
	if not is_finite(ceiling) or ceiling<2.5 or ceiling>height-.20: return {}
	if not is_finite(depth) or depth<0.0 or depth>4.0 or not is_finite(parapet) or parapet<0.0 or parapet>1.5: return {}
	var upper_setback := .65 if String(spec.get("balcony","none"))!="none" and levels>1 else .16
	var lower := envelope.duplicate()
	var upper := envelope.duplicate()
	for face in fronts:
		lower = city._clip_inward(lower,face,depth+.16)
		upper = city._clip_inward(upper,face,upper_setback)
		if not valid_polygon(lower) or not valid_polygon(upper): return {}
	# Reject an unsafe all-or-nothing plan before modifying shared city buffers.
	for core in [lower,upper]:
		var outside := Geometry2D.clip_polygons(core,outline)
		for piece in outside:
			if area(piece)>.01: return {}
	var start := INF
	var end := -INF
	for face in fronts:
		for point in [face.a,face.b]:
			var station := _corridor_station(point)
			start = minf(start,station)
			end = maxf(end,station)
	return {"id":id,"poly":outline,"envelope":envelope,"lower":lower,"upper":upper,"faces":fronts,
		"height":height,"ceiling":ceiling,"depth":depth,"levels":levels,
		"upper_setback":upper_setback,"parapet":parapet,"spec":spec.duplicate(true),"start_m":start,"end_m":end}

func _material(role: String,color: Color) -> StandardMaterial3D:
	var key := "monte_pila_"+role+"_"+color.to_html(false)
	var mat: StandardMaterial3D = city._mat(key,color)
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	# Reuse the city's existing small opaque texture cache. Reference photos
	# stay outside the runtime and never become one texture per building.
	if role in ["wall","base","bay"]: city.texture_kinds[mat.get_instance_id()] = "historic_plaster"
	elif role=="joinery": city.texture_kinds[mat.get_instance_id()] = "wood"
	elif role=="trim": city.texture_kinds[mat.get_instance_id()] = "stone"
	return mat

func _extrude(outline: PackedVector2Array,bottom: float,top: float,material: StandardMaterial3D,tile: Vector2i) -> void:
	var ordered := outline.duplicate()
	if not Geometry2D.is_polygon_clockwise(ordered): ordered.reverse()
	city._extrude(ordered,bottom,top,material,tile)

func _box(at: Vector3,n: Vector3,size: Vector3,material: StandardMaterial3D,solid: bool=false,detail: bool=false) -> bool:
	if size.x<=.0 or size.y<=.0 or size.z<=.0: return false
	var t := Vector3(n.z,0,-n.x)
	var footprint := PackedVector2Array()
	for q in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
		var point: Vector3 = at+t*q.x*size.x+n*q.y*size.z
		footprint.append(Vector2(point.x,point.z))
	for outside in Geometry2D.clip_polygons(footprint,poly):
		if area(outside)>.001: return false
	city._cube(at,size,material,atan2(n.x,n.z),solid,detail)
	piece_count += 1
	return true

func _support(at: Vector3,n: Vector3,height: float,round_column: bool) -> void:
	for previous in support_positions:
		if previous.distance_to(at)<.65: return
	if not _box(at+Vector3.UP*.20,n,Vector3(.52,.40,.52),mats.base,true): return
	support_positions.append(at)
	if round_column:
		var mesh: ArrayMesh = parts.lathe("monte_pila_column_"+str(snappedf(height,.01)),PackedVector2Array([Vector2(.20,.38),Vector2(.20,height-.30),Vector2(.27,height-.24),Vector2(.27,height)]),10)
		parts.add(mesh,mats.base,at,Basis.IDENTITY)
		# Box collision is shared and deliberately simpler than the round mesh.
		_box(at+Vector3.UP*((height+.40)*.5),n,Vector3(.34,height-.40,.34),mats.base,true)
	else:
		_box(at+Vector3.UP*(height*.5),n,Vector3(.44,height,.44),mats.base,true)
	_box(at+Vector3.UP*(height-.12),n,Vector3(.62,.24,.60),mats.trim)

func _window(at: Vector3,n: Vector3,width: float,height: float,arch: bool=false) -> void:
	if width<.60 or height<.50: return
	var t := Vector3(n.z,0,-n.x)
	if not _box(at,n,Vector3(width+.18,height+.18,.10),mats.trim): return
	_box(at+n*.058,n,Vector3(width,height,.035),mats.dark)
	_box(at+n*.080,n,Vector3(width-.10,height-.10,.025),mats.joinery)
	_box(at+n*.102,n,Vector3(.035,height-.08,.025),mats.trim,false,true)
	for fraction in [-.30,.30]: _box(at+n*.104+Vector3.UP*height*float(fraction),n,Vector3(width-.08,.035,.02),mats.trim,false,true)
	if arch:
		parts.add(parts.arch(true),mats.trim,at-Vector3.UP*height*.5+n*.12,Basis(t*(width+.24),Vector3.UP*(height+.22),n*.10),true)

func _balcony(at: Vector3,n: Vector3,width: float) -> void:
	var t := Vector3(n.z,0,-n.x)
	if not _box(at-n*.27,n,Vector3(width,.15,.58),mats.trim): return
	for y in [.17,1.02]: _box(at-n*.025+Vector3.UP*float(y),n,Vector3(width,.045,.045),mats.iron,false,true)
	var bars := clampi(ceili(width/.27),3,100)
	for i in range(bars+1):
		_box(at+t*(float(i)/bars-.5)*width-n*.025+Vector3.UP*.60,n,Vector3(.025,.86,.025),mats.iron,false,true)
	for sign_value in [-1.0,1.0]:
		_box(at+t*float(sign_value)*width*.5-n*.29+Vector3.UP*1.02,n,Vector3(.045,.045,.55),mats.iron,false,true)

func _front(face: Dictionary,plan: Dictionary) -> void:
	var spec: Dictionary = plan.spec
	var n: Vector3 = face.normal
	var t := Vector3(n.z,0,-n.x)
	var width := Vector3(face.a).distance_to(face.b)
	var mid: Vector3 = face.mid
	var bay_width := float(spec.get("bay_width_m",0.0))
	var count := clampi(roundi(width/bay_width) if bay_width>1.5 else int(spec.get("bays",roundi(width/3.1))),1,20)
	var step := width/float(count)
	var opening := String(spec.get("opening","rect"))
	if float(plan.depth)>.1:
		for i in range(count+1):
			var at := mid+t*lerpf(-width*.5+.36,width*.5-.36,float(i)/count)-n*.36
			_support(at,n,float(plan.ceiling),String(spec.get("column_shape","square"))=="round")
		var a: Vector3 = mid-t*maxf(.0,width*.5-.60)-n*maxf(.85,float(plan.depth)*.48)
		var b: Vector3 = mid+t*maxf(.0,width*.5-.60)-n*maxf(.85,float(plan.depth)*.48)
		city.monte_walkways.append({"a":a,"b":b,"door":mid-n*(float(plan.depth)-.10),"kind":"home"})
	for i in range(count):
		var at := mid+t*((float(i)+.5)*step-width*.5)-n*(float(plan.depth)+.09)
		# Only decorate the actual continuous rear wall; skip clipped corners.
		if city._wall_has_opening(plan.lower,at-n*.07,n):
			var wall_color := color_value(spec,"wall_color",mats.wall.albedo_color)
			var colors: Variant = spec.get("bay_colors",[])
			if colors is Array and not colors.is_empty():
				var fraction := (_corridor_station(at)-float(plan.start_m))/maxf(.01,float(plan.end_m)-float(plan.start_m))
				var selected := clampi(floori(fraction*colors.size()),0,colors.size()-1)
				wall_color = color_value({"color":colors[selected]},"color",wall_color)
			_box(at-n*.045+Vector3.UP*(float(plan.ceiling)*.5),n,Vector3(step-.05,float(plan.ceiling)-.14,.035),_material("bay",wall_color))
			var wh := minf(3.15,float(plan.ceiling)-.65)
			_window(at+Vector3.UP*(wh*.5+.10),n,minf(1.65,step-.70),wh,opening=="arch")
			city._register_npc_door(at+n*.06,n,"shop" if opening=="shutter" else "home",minf(1.5,step-.70))
			if opening=="shutter":
				for row in range(9):
					_box(at+n*.12+Vector3.UP*(.30+float(row)*(wh-.25)/9.0),n,Vector3(minf(1.6,step-.75),.025,.025),mats.trim,false,true)
	if int(plan.levels)>1:
		var floor_h := (float(plan.height)-float(plan.ceiling))/float(int(plan.levels)-1)
		for level in range(int(plan.levels)-1):
			var floor_y := float(plan.ceiling)+float(level)*floor_h
			for i in range(count):
				var at := mid+t*((float(i)+.5)*step-width*.5)-n*(float(plan.upper_setback)-.08)
				if not city._wall_has_opening(plan.upper,at-n*.08,n): continue
				_window(at+Vector3.UP*(floor_y+floor_h*.49),n,minf(1.60,step*.57),minf(2.55,floor_h-.65),opening=="arch")
				if String(spec.get("balcony","none"))=="individual": _balcony(mid+t*((float(i)+.5)*step-width*.5)-n*.04+Vector3.UP*(floor_y+.06),n,minf(step-.25,2.25))
			if String(spec.get("balcony","none"))=="continuous": _balcony(mid-n*.04+Vector3.UP*(floor_y+.06),n,width-.25)
	# Cornices fit inside the original outline and bridge the facade setback.
	for y in [float(plan.ceiling)-.08,float(plan.height)-.15]:
		_box(mid-n*.22+Vector3.UP*float(y),n,Vector3(width-.10,.19,.40),mats.trim)

func build(fp: Dictionary,tile: Vector2i) -> Dictionary:
	var plan := make_plan(fp)
	if plan.is_empty():
		var requested := String(fp.get("id",""))
		if is_enabled(requested) and not uses_legacy(requested) and not requested in rejected_ids: rejected_ids.append(requested)
		return {}
	var id := String(plan.id)
	if id in built_ids: return {}
	poly = plan.poly
	support_positions.clear()
	var spec: Dictionary = plan.spec
	mats = {"wall":_material("wall",color_value(spec,"wall_color",Color("#b7b5a5"))),
		"base":_material("base",color_value(spec,"base_color",Color("#777f77"))),
		"trim":_material("trim",color_value(spec,"trim_color",Color("#c8c4b4"))),
		"joinery":_material("joinery",color_value(spec,"joinery_color",Color("#5a6561"))),
		"dark":_material("recess",Color("#253032")),"iron":_material("iron",Color("#292d2d")),
		"roof":_material("roof",Color("#827f73"))}
	_extrude(plan.lower,0.0,float(plan.ceiling)-.14,mats.base,tile)
	_extrude(plan.upper,float(plan.ceiling),float(plan.height)-.13,mats.wall,tile)
	# Complete, closed roof and arcade soffit; no facade-only floating planes.
	_extrude(plan.envelope,float(plan.ceiling)-.14,float(plan.ceiling),mats.trim,tile)
	_extrude(plan.envelope,float(plan.height)-.13,float(plan.height),mats.roof,tile)
	if float(plan.parapet)>.01:
		for face in plan.faces:
			_box(Vector3(face.mid)-Vector3(face.normal)*.18+Vector3.UP*(float(plan.height)+float(plan.parapet)*.5),face.normal,Vector3(Vector3(face.a).distance_to(face.b)-.16,float(plan.parapet),.32),mats.wall)
	for face in plan.faces: _front(face,plan)
	parts.flush()
	built_ids.append(id)
	city.height_sources["mapillary_photo_estimate"] = int(city.height_sources.get("mapillary_photo_estimate",0))+1
	city.editable_buildings[id] = {"poly":fp.poly.duplicate(),"center":fp.center,"height":float(plan.height),"height_source":"mapillary_photo_estimate","name":String(spec.get("name","Monte · edificio de referencia")),"protected":true,"front":plan.faces[0],"facade_profile":"monte_pila_matadero"}
	city.real_facade_sites.append({"name":"Monte · Matadero–Pila","p":plan.faces[0].mid})
	for place in city.geographic_by_building.get(id,[]): city._geo_mark(place,plan.faces[0].mid)
	return plan

func report() -> Dictionary:
	var selected: Array[String] = []
	for id in IDS:
		if is_enabled(id): selected.append(id)
	return {"selected":selected,"built":built_ids.duplicate(),"legacy_palette":legacy_fields.duplicate(true),"rejected":rejected_ids.duplicate(),"decorative_pieces":piece_count}

func restore_report(data: Dictionary) -> void:
	built_ids.clear()
	for id in data.get("built",[]):
		if String(id) in IDS and not uses_legacy(String(id)): built_ids.append(String(id))
	rejected_ids.clear()
	for id in data.get("rejected",[]):
		if String(id) in IDS: rejected_ids.append(String(id))
	legacy_fields = data.get("legacy_palette",{}).duplicate(true)
	piece_count = int(data.get("decorative_pieces",0))
