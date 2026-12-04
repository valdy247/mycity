extends RefCounted
# First architectural batch. Only identified OSM footprints are replaced.
# No new renderer, high-resolution textures, terrain or animated objects.
var city
var selected: Dictionary = {}
var school_campuses: Dictionary = {}
const TejasPlan = preload("res://tejas_facade_plan.gd")
const OppositeTejas = preload("res://tejas_opposite_facade.gd")
const MeshBatch = preload("res://facade_mesh_batch.gd")
const MonteBlock = preload("res://monte_pila_matadero_facades.gd")
var monte_block := MonteBlock.new()
const SCHOOLS := ["van_troi","pedagogica"]
const NAMES := {"mimbre":"Casa del Mimbre","pilar":"Iglesia del Pilar","abel":"Policlínico Abel Santamaría","cristina":"Estación Cristina · Museo del Ferrocarril","dependiente":"Hospital La Dependiente","tejas":"Torres de Tejas","cafe_tejas":"Cafetería Esquina de Tejas","cuarta":"4ta Estación PNR Infanta","van_troi":"Escuela Primaria Nguyen Van Troi","pedagogica":"Escuela Pedagógica Fulgencio Oroz Gómez"}

static func profile(id: String,label: String,kind: String) -> String:
	if OS.get_cmdline_user_args().has("--monte-pila-pilot") and MonteBlock.is_enabled(id) and not MonteBlock.uses_legacy(id): return "monte_pila_matadero"
	if id in OppositeTejas.IDS: return "opposite_tejas"
	if id=="362658318": return "cuarta"
	if id=="1408396834" or label.contains("nguyen van troi"): return "van_troi"
	if id=="413030705" or label.contains("fulgencio oroz"): return "pedagogica"
	if label.contains("casa mimbre") or label.contains("casa del mimbre") or label.contains("casa de mimbre"): return "mimbre"
	if id=="437450994" or label.contains("iglesia del pilar") or label.contains("senora del pilar"): return "pilar"
	if id=="194910494" or label.contains("museo del ferrocarril") or label.contains("estacion cristina"): return "cristina"
	if id=="290017021" or label.contains("la dependiente"): return "dependiente"
	if id=="360422640": return "cafe_tejas"
	if id=="320464758" or label in ["tejas 1","tejas 2"]: return "tejas"
	if label.contains("abel santamaria") and (label.contains("policlinico") or kind in ["clinic","hospital","doctors"]): return "abel"
	return ""

func _kind(tags: Dictionary) -> String:
	return String(tags.get("healthcare",tags.get("amenity","")))

func prepare(world) -> void:
	city = world
	monte_block.prepare(world)
	selected.clear()
	school_campuses.clear()
	var candidates: Dictionary = {}
	for fp in city.geography.footprints:
		var tags: Dictionary = fp.tags
		var label: String = city.geography.normalized(String(tags.get("name","")))
		var key := profile(String(fp.id),label,_kind(tags))
		if key.is_empty(): continue
		if city._market_reserved(fp.poly): continue
		if key=="van_troi" and Vector3(fp.center).distance_to(city.geography.project(23.12245,-82.37156))>110.0: continue
		if key=="pedagogica" and Vector3(fp.center).distance_to(city.geography.project(23.12211,-82.37220))>110.0: continue
		if key=="tejas" and Vector3(fp.center).distance_to(city.geography.project(23.11739,-82.37114))>180.0: continue
		if key=="abel" and Vector3(fp.center).distance_to(city.geography.project(23.1195,-82.3690))>450.0: continue
		selected[String(fp.id)] = key
		candidates[key] = true
	# Named clinic node, if present, must lie inside exactly one building.
	if not candidates.has("abel"):
		for poi in city.geography.poi:
			var tags: Dictionary = poi.tags
			var label: String = city.geography.normalized(String(tags.get("name","")))
			if profile("",label,_kind(tags))!="abel": continue
			var pos: Vector3 = poi.position
			if pos.distance_to(city.geography.project(23.1195,-82.3690))>450.0: continue
			var matches: Array = []
			for fp in city.geography.footprints_near(pos,12.0):
				if Geometry2D.is_point_in_polygon(Vector2(pos.x,pos.z),fp.poly) and not city._market_reserved(fp.poly): matches.append(fp)
			if matches.size()==1:
				selected[String(matches[0].id)] = "abel"
				candidates["abel"] = true
				break
	# Player-confirmed pin from the city editor. Accept only an unambiguous
	# containing footprint, never snap to a nearby unrelated building.
	if not candidates.has("abel"):
		var pin: Vector3 = city.geography.project(23.1190534,-82.3687006)
		var matches: Array = []
		for fp in city.geography.footprints_near(pin,12.0):
			if not Geometry2D.is_point_in_polygon(Vector2(pin.x,pin.z),fp.poly): continue
			if city._market_reserved(fp.poly): continue
			matches.append(fp)
		if matches.size()==1:
			var fp: Dictionary = matches[0]
			var tags: Dictionary = fp.tags
			var label: String = city.geography.normalized(String(tags.get("name","")))
			var id := String(fp.id)
			if not selected.has(id) and (label.is_empty() or profile(id,label,_kind(tags))=="abel"):
				selected[id] = "abel"
				candidates["abel"] = true
				print("Abel Santamaría: huella OSM ",id," identificada mediante GPS del editor.")
		if not candidates.has("abel"):
			push_warning("Abel Santamaría: GPS sin huella inequívoca; no se sustituye un edificio vecino.")
	_prepare_schools(candidates)
	for key in NAMES:
		if key!="mimbre" and not candidates.has(key): push_warning("Fachada real pendiente: "+String(NAMES[key])+" (sin huella identificada en OSM local)")

# Use the same verified local geographic association that already places
# the Casa Mimbre sign. Do not select an unrelated neighbouring footprint.
func bind_geographic_places() -> void:
	if selected.values().has("mimbre"): return
	var matches: Array[String] = []
	for id in city.geographic_by_building:
		if selected.has(String(id)): continue
		for place in city.geographic_by_building[id]:
			if profile("",city.geography.normalized(String(place.name)),String(place.kind))!="mimbre": continue
			if not matches.has(String(id)): matches.append(String(id))
	if matches.size()==1:
		selected[matches[0]] = "mimbre"
		print("Casa Mimbre: huella asociada al comercio existente ",matches[0])
	else:
		push_warning("Casa Mimbre: identificación no inequívoca; se conserva el mapa existente.")

func reserved(poly: PackedVector2Array) -> bool:
	if city==null: return false
	for campus in school_campuses.values():
		if not Geometry2D.intersect_polygons(poly,campus.poly).is_empty(): return true
	if selected.is_empty(): return false
	var rect: Rect2 = city.street_geometry.bounds(poly)
	var center := rect.get_center()
	for fp in city.geography.footprints_near(Vector3(center.x,0,center.y),rect.size.length()*.5+2.0):
		if selected.has(String(fp.id)) and not Geometry2D.intersect_polygons(poly,fp.poly).is_empty(): return true
	return false

# Schools: measure the actual OSM campus and building polygons in metres.
# Only fill missing wings inside the closed campus, never over other buildings.
static func _area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		sum += a.x*b.y-b.x*a.y
	return absf(sum)*.5

static func _campus_axes(poly: PackedVector2Array) -> Dictionary:
	var best := INF
	var result: Dictionary = {}
	for i in range(poly.size()):
		var edge := poly[(i+1)%poly.size()]-poly[i]
		if edge.length()<1.0: continue
		var t := edge.normalized()
		var n := Vector2(-t.y,t.x)
		var lo := Vector2(INF,INF)
		var hi := Vector2(-INF,-INF)
		for p in poly:
			var q := Vector2(p.dot(t),p.dot(n))
			lo = lo.min(q)
			hi = hi.max(q)
		var size := hi-lo
		if size.x*size.y>=best: continue
		best = size.x*size.y
		result = {"t":t,"n":n,"lo":lo,"hi":hi,"size":size}
	return result

static func _school_rect(axes: Dictionary,lo: Vector2,hi: Vector2) -> PackedVector2Array:
	var t: Vector2 = axes.t
	var n: Vector2 = axes.n
	var poly := PackedVector2Array()
	for p in [lo,Vector2(hi.x,lo.y),hi,Vector2(lo.x,hi.y)]:
		poly.append(t*p.x+n*p.y)
	return poly

func _school_can_place(key: String,poly: PackedVector2Array,campus: PackedVector2Array,index: int) -> bool:
	var area := _area(poly)
	if area<100.0: return false
	var covered := 0.0
	for piece in Geometry2D.intersect_polygons(poly,campus): covered += _area(piece)
	if covered<area-.15: return false
	if not city.build_allowed(poly).is_empty(): return false
	return not city.map_edits.has("school_"+key+"_"+str(index))

func _school_register(key: String,poly: PackedVector2Array,index: int) -> void:
	var rect: Rect2 = city.street_geometry.bounds(poly)
	var id := "school_"+key+"_"+str(index)
	var fp := {"id":id,"poly":poly,"center":Vector3(rect.get_center().x,0,rect.get_center().y),"low":Vector3(rect.position.x,0,rect.position.y),"high":Vector3(rect.end.x,0,rect.end.y),"tags":{"building":"school","name":NAMES[key],"mycity_estimated":true}}
	city.geography.footprints.append(fp)
	city.geography._index(city.geography.footprint_cells,fp.low,fp.high,fp)
	selected[id] = key

func _school_candidate(key: String,poly: PackedVector2Array,campus: PackedVector2Array,index: int) -> bool:
	if not _school_can_place(key,poly,campus,index): return false
	_school_register(key,poly,index)
	return true

# Four connected wings; the central courtyard is never extruded or roofed.
static func _school_ring(axes: Dictionary,a: Vector2,b: Vector2) -> Array[PackedVector2Array]:
	var size := b-a
	var tx := clampf(size.x*.22,4.0,12.0)
	var ty := clampf(size.y*.22,4.0,12.0)
	var result: Array[PackedVector2Array] = []
	if size.x<=tx*2.0+4.0 or size.y<=ty*2.0+4.0: return result
	result.append(_school_rect(axes,a,Vector2(b.x,a.y+ty)))
	result.append(_school_rect(axes,Vector2(a.x,b.y-ty),b))
	result.append(_school_rect(axes,Vector2(a.x,a.y+ty),Vector2(a.x+tx,b.y-ty)))
	result.append(_school_rect(axes,Vector2(b.x-tx,a.y+ty),Vector2(b.x,b.y-ty)))
	return result

func _van_troi_ring(axes: Dictionary,campus: PackedVector2Array) -> int:
	var size: Vector2 = axes.size
	var lo: Vector2 = axes.lo
	var axis: Vector2 = axes.t
	var across: Vector2 = axes.n
	var center2 := axis*(lo.x+size.x*.5)+across*(lo.y+size.y*.5)
	var center := Vector3(center2.x,0,center2.y)
	var nearest := INF
	var front_axis := -1
	var front_low := false
	# Leave more space on the side away from Amenidad for the schoolyard.
	for road in city.geography.roads_near(center,100.0):
		if not city._market_named(road,"amenidad"): continue
		var q := Geometry3D.get_closest_point_to_segment(center,road.a,road.b)
		var distance := q.distance_to(center)
		if distance>=nearest: continue
		nearest = distance
		var direction := Vector2(q.x-center.x,q.z-center.z)
		if absf(direction.dot(axis))>=absf(direction.dot(across)):
			front_axis = 0
			front_low = direction.dot(axis)<0.0
		else:
			front_axis = 1
			front_low = direction.dot(across)<0.0
	for inset_value in [0.0,.025,.05,.075]:
		var inset: float = inset_value
		var low := Vector2(.10+inset,.14+inset)
		var high := Vector2(.90-inset,.84-inset)
		if front_axis==0:
			if front_low: high.x -= .08
			else: low.x += .08
		elif front_axis==1:
			if front_low: high.y -= .06
			else: low.y += .06
		var pieces := _school_ring(axes,lo+size*low,lo+size*high)
		if pieces.size()!=4: continue
		var all_clear := true
		for i in range(4):
			if not _school_can_place("van_troi",pieces[i],campus,i):
				all_clear = false
				break
		if not all_clear: continue
		# Check the entire quadrangle before inserting any wing.
		for i in range(4): _school_register("van_troi",pieces[i],i)
		print("Van Troi: cuatro alas unidas alrededor de patio abierto.")
		return 4
	push_warning("Van Troi: cuadrángulo no cabe sin invadir geometría existente; revisar recinto OSM.")
	return 0

func _prepare_schools(candidates: Dictionary) -> void:
	for key in SCHOOLS:
		var campus: Dictionary = city.geography.school_areas.get(key,{})
		if campus.is_empty(): continue
		var poly: PackedVector2Array = campus.poly
		if city._market_reserved(poly) or _area(poly)<300.0: continue
		school_campuses[key] = campus
		var axes := _campus_axes(poly)
		if axes.is_empty(): continue
		var count := 0
		var mapped_area := 0.0
		for fp in city.geography.footprints:
			var id := String(fp.id)
			if selected.has(id) and selected[id]!=key: continue
			if city.map_edits.has(id): continue
			var building: PackedVector2Array = fp.poly
			var area := _area(building)
			if area<60.0: continue
			var contained := 0.0
			for part in Geometry2D.intersect_polygons(building,poly): contained += _area(part)
			if contained<area*.92: continue
			selected[id] = key
			count += 1
			mapped_area += area
		# Existing U-shaped buildings remain intact. Only when the local map
		# lacks the majority of school mass, add a few conservative wings
		# with clear open space between them (photo-derived approximation).
		var size: Vector2 = axes.size
		var lo: Vector2 = axes.lo
		var added := 0
		if mapped_area<_area(poly)*.20 and minf(size.x,size.y)>=24.0 and key=="van_troi":
			added = _van_troi_ring(axes,poly)
		elif mapped_area<_area(poly)*.20 and minf(size.x,size.y)>=24.0:
			var plans := [
				[Vector2(.12,.12),Vector2(.88,.32)],
				[Vector2(.12,.32),Vector2(.32,.82)],
				[Vector2(.68,.32),Vector2(.88,.82)]
			]
			for i in range(plans.size()):
				var pair: Array = plans[i]
				var a: Vector2 = lo+size*Vector2(pair[0])
				var b: Vector2 = lo+size*Vector2(pair[1])
				# A narrow gap between wings avoids overlapping collision shells.
				a += Vector2(.35,.35)
				b -= Vector2(.35,.35)
				if _school_candidate(key,_school_rect(axes,a,b),poly,i): added += 1
		if count+added>0: candidates[key] = true
		print("Escuela ",NAMES[key]," · recinto OSM ",campus.id," · dimensiones orientadas ",snappedf(size.x,.1)," x ",snappedf(size.y,.1)," m · área recinto ",roundi(_area(poly))," m² · edificios OSM ",count," · alas estimadas ",added)
		if count+added==0: push_warning("Escuela sin huellas utilizables: "+String(NAMES[key]))
		for fp in city.geography.footprints:
			if selected.get(String(fp.id),"")!=key: continue
			var bounds := _campus_axes(fp.poly)
			if bounds.is_empty(): continue
			var dimensions: Vector2 = bounds.size
			print("  Ala ",fp.id," · ",snappedf(dimensions.x,.1)," x ",snappedf(dimensions.y,.1)," m · ",roundi(_area(fp.poly))," m² · centro ",city.geography.coordinate_text(fp.center)," · ",("estimada" if bool(fp.tags.get("mycity_estimated",false)) else "huella OSM"))

func _school_facade(fp: Dictionary,face: Dictionary,h: float,key: String) -> void:
	var primary := key=="van_troi"
	var wall := _mat("school_blue" if primary else "school_ped_wall","#4694c4" if primary else "#c3c8bd")
	var frame := _mat("school_frame","#d3dbd6")
	var dark := _mat("school_windows","#273e48")
	var stripe := _mat("school_pillar" if primary else "school_ped_pillar","#91b8ce" if primary else "#a8ada5")
	var base := _mat("school_base","#7d827d")
	var roof := _mat("school_roof" if primary else "school_ped_roof","#7e959c" if primary else "#827e75")
	var poly: PackedVector2Array = fp.poly
	var levels := maxi(1,roundi(h/3.4))
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		var length := a.distance_to(b)
		if length<1.0: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var mid := (a+b)*.5
		var probe := mid+n*.12
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		_box(mid+n*.08+Vector3.UP*.38,n,length,.76,.18,base)
		_box(mid+n*.12+Vector3.UP*(h-.09),n,length,.20,.35,roof)
		var bays := clampi(roundi(length/3.25),1,42)
		var bay := length/float(bays)
		if length<2.0: continue
		var entrance_wall := n.dot(Vector3(face.normal))>.95 and mid.distance_to(Vector3(face.mid))<1.0
		for j in range(bays):
			var p := a+t*(float(j)+.5)*bay
			var panel := minf(bay*.78,2.6)
			for floor in range(levels):
				var y := (float(floor)+.50)*h/float(levels)+.20
				var entry := entrance_wall and absf(p.distance_to(mid))<bay*.60 and floor==0
				_box(p+n*.08+Vector3.UP*y,n,panel+.18,2.02,.20,frame)
				_box(p+n*.20+Vector3.UP*y,n,panel,1.78,.07,dark)
				if not entry:
					for k in range(3):
						_box(p+n*.25+t*(float(k)-1.0)*panel*.25+Vector3.UP*y,n,.085,1.76,.08,frame)
					for k in range(3):
						_box(p+n*.26+Vector3.UP*(y+(float(k)-1.0)*.44),n,panel,.055,.06,frame)
				else:
					_box(p+n*.25+Vector3.UP*.92,n,panel,1.84,.08,dark)
			if j%2==0:
				_box(p+t*bay*.48+n*.12+Vector3.UP*h*.5,n,.34,h,.28,stripe)
		for floor in range(1,levels):
			_box(mid+n*.09+Vector3.UP*(float(floor)*h/float(levels)),n,length,.17,.19,wall)
	# The real Van Troi photo has a projecting flat entry canopy on posts.
	# Use a checked strip so it never blocks the street or adjacent school.
	var front: Vector3 = face.mid
	var n: Vector3 = face.normal
	var t := (Vector3(face.b)-Vector3(face.a)).normalized()
	var span: float = Vector3(face.a).distance_to(Vector3(face.b))
	var w := minf(7.8,span*.68)
	if w<2.2: return
	var d := 2.3 if primary else 1.7
	var porch := _cuarta_rect(front+n*d*.5,t,n,w,d)
	if city.build_allowed(porch,String(fp.id)).is_empty():
		_box(front+n*d*.5+Vector3.UP*2.85,n,w,.20,d,frame,true)
		for side in [-1.0,1.0]:
			for offset in [-.13,.13]:
				_box(front+n*(d-.25)+t*(float(side)*(w*.5-.38)+float(offset))+Vector3.UP*1.36,n,.15,2.72,.15,frame,true)
	_sign(String(NAMES[key]).to_upper(),front+n*.26+Vector3.UP*3.20,n,w,Color("#e3e6df"))

func _mat(name: String,color: String) -> StandardMaterial3D:
	return city._mat("landmark_"+name,Color(color))

func _box(p: Vector3,n: Vector3,w: float,h: float,depth: float,material: StandardMaterial3D,solid: bool = false) -> void:
	city._cube(p,Vector3(w,h,depth),material,atan2(n.x,n.z),solid)

func _front(fp: Dictionary,key: String) -> Dictionary:
	var poly: PackedVector2Array = fp.poly
	var fallback: Dictionary = city._front_edge(poly)
	if key=="mimbre":
		var best: Dictionary = {}
		var longest_front := 0.0
		for face in city._street_facing_walls(poly):
			if not city._district_calzada(face.road): continue
			var length := Vector3(face.a).distance_to(Vector3(face.b))
			if length>longest_front:
				longest_front = length
				best = face
		if not best.is_empty(): return best
	var wanted := "estevez" if key=="pilar" else ("monte" if key=="abel" else ("cristina" if key=="cristina" else ""))
	if key in SCHOOLS: wanted = "amenidad" if key=="van_troi" else "san joaquin"
	if key=="cuarta":
		var entrance := _cuarta_front(fp)
		if not entrance.is_empty(): return entrance
		wanted = "infanta"
	if not wanted.is_empty():
		for face in city._street_facing_walls(poly):
			if city._market_named(face.road,wanted): return face
	if not fallback.is_empty(): return fallback
	# Set the normal outward even for a recessed footprint without a road.
	var longest := 0.0
	var result: Dictionary = {}
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		if a.distance_to(b)<=longest: continue
		longest = a.distance_to(b)
		var mid := (a+b)*.5
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var probe := mid+n*.15
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		result = {"a":a,"b":b,"mid":mid,"normal":n}
	return result

func _safe_front(point: Vector3) -> bool:
	return not city.street_geometry.point_on_road(point)

func _sign(words: String,p: Vector3,n: Vector3,width: float,color: Color) -> void:
	var label: Label3D = city._label(words,p,minf(.013,width/maxf(1.0,float(words.length())*27.0)),atan2(n.x,n.z),color)
	label.outline_size = 0

func _arch(p: Vector3,n: Vector3,t: Vector3,w: float,h: float,trim: StandardMaterial3D,glass: StandardMaterial3D) -> void:
	city._market_arch(p+n*.045,n,t,w,h,trim)
	city._market_arch(p+n*.072+Vector3.UP*.12,n,t,w*.82,h-.19,glass)

func _roof(poly: PackedVector2Array,center: Vector3,h: float,rise: float,tile: Vector2i,mat: StandardMaterial3D) -> void:
	var mid := Vector2(center.x,center.z)
	if not Geometry2D.is_point_in_polygon(mid,poly): return
	var upper: PackedVector2Array = city._market_scaled(poly,mid,.43)
	for q in upper:
		if not Geometry2D.is_point_in_polygon(q,poly): return
	city._market_roof_band(poly,upper,h,h+rise,mat,tile)
	city._extrude(upper,h+rise-.10,h+rise,mat,tile)

func _church(fp: Dictionary,face: Dictionary,tile: Vector2i,h: float) -> void:
	var n: Vector3 = face.normal
	var t: Vector3 = (Vector3(face.b)-Vector3(face.a)).normalized()
	var mid: Vector3 = face.mid
	var width: float = face.a.distance_to(face.b)
	var plaster := _mat("church_white","#ddd9c9")
	var stone := _mat("church_trim","#e5dfcf")
	var dark := _mat("church_door","#353c36")
	var tiles := _mat("church_roof","#756655")
	var poly: PackedVector2Array = fp.poly
	var center: Vector3 = fp.center
	_roof(poly,center,h,2.35,tile,tiles)
	_box(mid+Vector3.UP*(h-.10)+n*.09,n,width,.25,.23,stone)
	_box(mid+Vector3.UP*3.65+n*.06,n,width,.12,.13,stone)
	for side in [-1.0,1.0]:
		var p := mid+t*float(side)*width*.23
		_arch(p,n,t,minf(2.1,width*.24),3.5,stone,dark)
		var steps_width := minf(2.7,width*.31)
		for i in range(3):
			var at := p+n*(.22+float(i)*.27)
			if _safe_front(at): _box(at+Vector3.UP*(.27-float(i)*.08),n,steps_width,.18,.34,stone,true)
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		var length := a.distance_to(b)
		if length<5.0 or ((a+b)*.5).distance_to(mid)<1.0: continue
		var axis := (b-a).normalized()
		var out := Vector3(-axis.z,0,axis.x)
		var probe := (a+b)*.5+out*.10
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): out = -out
		_box((a+b)*.5+out*.07+Vector3.UP*(h-.1),out,length,.18,.18,stone)
		for j in range(clampi(floori(length/6.0),1,8)):
			var q := a.lerp(b,(float(j)+.5)/float(clampi(floori(length/6.0),1,8)))
			_arch(q+Vector3.UP*2.3,out,axis,1.05,2.7,stone,dark)
	# Single square bell tower with dark domed crown and cross, like the photo.
	var tower_width := minf(4.2,width*.34)
	var tower := mid-t*width*.26-n*(tower_width*.5+.22)
	var fits := true
	for x in [-.5,.5]:
		for z in [-.5,.5]:
			var p := tower+t*float(x)*tower_width+n*float(z)*tower_width
			if not Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),poly): fits = false
	if fits:
		_box(tower+Vector3.UP*(h+1.65),n,tower_width,3.3,tower_width,plaster,true)
		for out in [n,-n,t,-t]:
			var axis := Vector3(-out.z,0,out.x)
			var p: Vector3 = tower+out*(tower_width*.5+.025)+Vector3.UP*(h+.65)
			for side in [-1.0,1.0]:
				_arch(p+axis*float(side)*tower_width*.24,out,axis,tower_width*.32,1.95,stone,dark)
		var dome := SphereMesh.new()
		dome.radial_segments = 12
		dome.rings = 6
		dome.radius = .5
		dome.height = 1.0
		var visual := MeshInstance3D.new()
		visual.mesh = dome
		visual.material_override = tiles
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		city.add_child(visual)
		visual.position = tower+Vector3.UP*(h+3.55)
		visual.scale = Vector3(tower_width,2.1,tower_width)
		_box(tower+Vector3.UP*(h+5.10),n,.12,1.3,.12,dark)
		_box(tower+Vector3.UP*(h+5.30),n,.78,.12,.12,dark)
	_sign("IGLESIA DEL PILAR",mid+n*.10+Vector3.UP*4.12,n,width*.7,Color("#57584f"))

func _clinic(face: Dictionary,h: float,recess: bool) -> void:
	var mid: Vector3 = face.mid
	var n: Vector3 = face.normal
	var t: Vector3 = (Vector3(face.b)-Vector3(face.a)).normalized()
	var width: float = face.a.distance_to(face.b)
	var blue := _mat("abel_blue","#538b9b")
	var dark := _mat("abel_glass","#354c53")
	var grille := _mat("abel_lattice","#aa8576")
	var count := clampi(roundi(width/3.4),3,12)
	var bay := width/float(count)
	for i in range(count):
		var p := mid+t*((float(i)+.5)*bay-width*.5)
		_box(p+n*(-1.55 if recess else .05)+Vector3.UP*1.6,n,bay*.79,3.0,.09,dark)
		_box(p+t*bay*.48+n*.10+Vector3.UP*1.6,n,.28,3.2,.25,blue,recess)
		for floor in [4.55,7.1]:
			_box(p+n*.055+Vector3.UP*float(floor),n,bay*.84,1.40,.07,dark)
			_box(p+n*.085+Vector3.UP*float(floor),n,bay*.80,1.24,.05,grille)
			for j in range(5):
				_box(p+n*.12+t*((float(j)-2.0)*bay*.145)+Vector3.UP*float(floor),n,.055,1.24,.045,dark)
			for j in range(4):
				_box(p+n*.13+Vector3.UP*(float(floor)+(float(j)-1.5)*.27),n,bay*.80,.05,.04,dark)
	for y in [3.3,5.65,8.1,h-.15]:
		_box(mid+n*.09+Vector3.UP*float(y),n,width,.20,.24,blue)
	_sign("POLICLÍNICO ABEL SANTAMARÍA",mid+n*.18+Vector3.UP*(h-.75),n,width*.92,Color("#e4e9e4"))

func _station(face: Dictionary,h: float,lowered: bool) -> void:
	var mid: Vector3 = face.mid
	var n: Vector3 = face.normal
	var t: Vector3 = (Vector3(face.b)-Vector3(face.a)).normalized()
	var width: float = face.a.distance_to(face.b)
	var cream := _mat("station_cream","#e0d8bc")
	var trim := _mat("station_trim","#c4b79a")
	var dark := _mat("station_window","#354849")
	var count := clampi(roundi(width/4.6),3,12)
	var bay := width/float(count)
	var depth := -1.7 if lowered else .045
	for i in range(count):
		var p := mid+t*((float(i)+.5)*bay-width*.5)
		_arch(p+n*depth+Vector3.UP*.22,n,t,bay*.76,3.9,trim,dark)
		var column := p+t*bay*.48-n*.20
		_box(column+Vector3.UP*2.30,n,.44,4.6,.44,cream,lowered)
		for y in [.22,4.48]:
			_box(column+Vector3.UP*float(y),n,.68,.28,.68,trim)
	for y in [4.85,h-.12]:
		_box(mid+n*.07+Vector3.UP*float(y),n,width,.38,.40,trim)
	_sign("FERROCARRIL DEL OESTE",mid+n*.31+Vector3.UP*5.33,n,width*.82,Color("#786347"))

func _hospital(face: Dictionary,h: float) -> void:
	var mid: Vector3 = face.mid
	var n: Vector3 = face.normal
	var t: Vector3 = (Vector3(face.b)-Vector3(face.a)).normalized()
	var width: float = face.a.distance_to(face.b)
	var stone := _mat("hospital_stone","#d3cdbd")
	var dark := _mat("hospital_window","#3e4d49")
	var count := clampi(roundi(width/3.2),3,18)
	var bay := width/float(count)
	for i in range(count):
		var p := mid+t*((float(i)+.5)*bay-width*.5)
		_arch(p+Vector3.UP*.28,n,t,bay*.60,3.15,stone,dark)
		if h>6.0: _arch(p+Vector3.UP*4.25,n,t,bay*.60,2.35,stone,dark)
		_box(p+t*bay*.47+n*.06+Vector3.UP*(h*.5),n,.22,h,.21,stone)
	_box(mid+n*.11+Vector3.UP*(h-.20),n,width,.30,.34,stone)
	_sign("HOSPITAL LA DEPENDIENTE",mid+n*.17+Vector3.UP*3.75,n,width*.88,Color("#596963"))

func _tower(fp: Dictionary,h: float) -> void:
	var poly: PackedVector2Array = fp.poly
	var wall := _mat("tejas_band","#b9bab3")
	var glass := _mat("tejas_windows","#4b585b")
	var levels := clampi(roundi(h/3.1),12,24)
	var step := h/float(levels)
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		var width := a.distance_to(b)
		if width<2.5: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var mid := (a+b)*.5
		var probe := mid+n*.10
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		# Long horizontal window ribbons visible from a distance. At most
		# three vertical subdivisions, not a window mesh for each apartment.
		for floor in range(1,levels):
			var y := (float(floor)+.47)*step
			_box(mid+n*.035+Vector3.UP*y,n,width*.86,step*.34,.17,glass)
			_box(mid+n*.08+Vector3.UP*(y-step*.24),n,width*.98,.18,.16,wall)
			for divider in [-.22,0.0,.22]:
				_box(mid+t*width*float(divider)+n*.09+Vector3.UP*y,n,.19,step*.40,.18,wall)

# Photo-matched corner cafe. Round columns, turned balusters and arched
# surrounds share four low-poly meshes; all other parts use city box batches.
func _tejas_cafe(fp: Dictionary,face: Dictionary,tile: Vector2i,h: float,plan: Dictionary) -> bool:
	var poly: PackedVector2Array = plan.poly
	var cream := _mat("cafe_tejas_cream_v2","#e1ddc6")
	var blue := _mat("cafe_tejas_blue_v2","#286e86")
	var green := _mat("cafe_tejas_green_v2","#568c7b")
	var white := _mat("cafe_tejas_balusters","#dddaca")
	var dark := _mat("cafe_tejas_recess_v2","#2c3935")
	var wood := _mat("cafe_tejas_wood_v2","#79554f")
	var stone := _mat("cafe_tejas_stone_v2","#a9aaa0")
	cream.cull_mode = BaseMaterial3D.CULL_DISABLED
	for material in [cream,blue,green]:
		city.texture_kinds[material.get_instance_id()] = "historic_plaster"
	var ground := minf(float(plan.ground),h-3.5)
	var depth: float = plan.depth
	var lower: PackedVector2Array = plan.lower
	var open_portal: bool = not plan.recessed.is_empty()
	if open_portal and not city._extrude(lower,0.0,ground,cream,tile): return false
	if not city._extrude(poly,ground if open_portal else 0.0,h,cream,tile): return false
	var parts := MeshBatch.new()
	parts.city = city
	var shaft: ArrayMesh = parts.lathe("tejas_column",PackedVector2Array([Vector2(1,0),Vector2(1,.035),Vector2(.83,.08),Vector2(.80,.88),Vector2(1,.94),Vector2(1,1)]),10)
	var spindle: ArrayMesh = parts.lathe("stone_baluster",PackedVector2Array([Vector2(.50,0),Vector2(.48,.14),Vector2(.90,.37),Vector2(.72,.59),Vector2(.29,.79),Vector2(.46,1)]),6)
	var columns: Array[Vector3] = []
	var faces: Array = plan.faces
	var trim_faces: Array = faces+plan.curve
	# The fascia, balcony slab and cornice follow the rounded corner.
	for wall in trim_faces:
		var a: Vector3 = wall.a
		var b: Vector3 = wall.b
		var n: Vector3 = wall.normal
		var width := a.distance_to(b)
		var mid := (a+b)*.5
		_box(mid-n*.09+Vector3.UP*(ground-.22),n,width+.025,.58,.30,blue)
		_box(mid+n*.07+Vector3.UP*(ground+.07),n,width+.025,.18,.36,green)
		_box(mid+n*.10+Vector3.UP*(ground+.23),n,width+.025,.12,.42,white)
		_box(mid+n*.08+Vector3.UP*(ground+1.08),n,width+.025,.14,.31,green)
		_box(mid+n*.08+Vector3.UP*(ground+1.18),n,width+.025,.07,.35,white)
		_box(mid+n*.05+Vector3.UP*(h-.45),n,width+.025,.15,.21,cream)
		_box(mid+n*.09+Vector3.UP*(h-.24),n,width+.025,.26,.34,green)
		_box(mid+n*.12+Vector3.UP*(h-.08),n,width+.025,.09,.43,white)
		var count := maxi(1,roundi(width/.34))
		for i in range(count):
			var p := a.lerp(b,(float(i)+.5)/float(count))+n*.08+Vector3.UP*(ground+.29)
			parts.add(spindle,white,p,Basis.IDENTITY.scaled(Vector3(.083,.72,.083)),true)
	for wall in faces:
		var a: Vector3 = wall.a
		var b: Vector3 = wall.b
		var n: Vector3 = wall.normal
		var tangent := (b-a).normalized()
		var width := a.distance_to(b)
		var mid := (a+b)*.5
		var bays := clampi(roundi(width/3.6),2,12)
		var step := width/float(bays)
		for i in range(bays):
			var p := a+tangent*(float(i)+.5)*step
			var back := p-n*(depth-.07) if open_portal else p+n*.06
			if city._wall_has_opening(lower,back,n):
				_box(back+n*.045+Vector3.UP*2.43,n,step*.85,2.45,.08,dark)
				_box(back+n*.11+Vector3.UP*.54,n,step*.88,1.08,.14,cream)
				_box(back+n*.17+Vector3.UP*1.10,n,step*.92,.11,.30,stone)
				_box(back+n*.13+Vector3.UP*2.55,n,.065,2.65,.05,blue)
				_box(p-n*(depth*.5)+Vector3.UP*(ground-.12),n,.18,.20,depth,blue)
			_tejas_window(parts,p,n,minf(1.66,step*.60),ground+1.09,h-ground-1.76,green,dark,wood,white)
		for i in range(bays+1):
			var p := a+tangent*clampf(float(i)*step,.72,width-.72)-n*.36
			_tejas_column(parts,shaft,p,n,ground,blue,columns,open_portal)
		# Blue corner-pier blocks carry the upper stone balustrade rails.
		for x in [.18,width-.18]:
			_box(a+tangent*float(x)+n*.08+Vector3.UP*(ground+.68),n,.26,.84,.30,green)
		var sign_w := minf(width-.80,8.5)
		var sign_at := mid+n*.115+Vector3.UP*(ground-.24)
		_box(sign_at,n,sign_w,.54,.075,blue)
		var right := Vector3(n.z,0,-n.x)
		var title: Label3D = city._label("Esquina de Tejas",sign_at-right*sign_w*.12+n*.055,minf(.011,sign_w*.70/520.0),atan2(n.x,n.z),Color("#bf4e5d"))
		title.font_size = 64
		title.outline_size = 8
		title.outline_modulate = Color("#fff3df")
		_sign("Cafetería",sign_at+right*sign_w*.39+n*.06,n,sign_w*.19,Color("#f5f0d8"))
	# One structural corner column, with curved balustrade above it.
	if not plan.curve.is_empty():
		var curve: Array = plan.curve
		var wall: Dictionary = curve[curve.size()/2]
		var p: Vector3 = wall.a
		var n: Vector3 = (Vector3(curve[curve.size()/2-1].normal)+Vector3(wall.normal)).normalized()
		_tejas_column(parts,shaft,p-n*.40,n,ground,blue,columns,open_portal)
		_tejas_window(parts,p,n,1.28,ground+1.09,h-ground-1.76,green,dark,wood,white)
	parts.flush()
	print("Tejas FOTO | radio=",plan.radius," | columnas=",columns.size()," | porticos=",plan.recessed.size()," | altura=",h)
	return true

func _tejas_column(parts,shaft: ArrayMesh,p: Vector3,n: Vector3,ground: float,blue: StandardMaterial3D,columns: Array[Vector3],solid: bool) -> void:
	for old in columns:
		if old.distance_to(p)<.80: return
	if not _safe_front(p): return
	columns.append(p)
	_box(p+Vector3.UP*.48,n,.69,.96,.69,blue,solid)
	_box(p+Vector3.UP*1.01,n,.57,.12,.57,blue)
	parts.add(shaft,blue,p+Vector3.UP*1.04,Basis.IDENTITY.scaled(Vector3(.26,ground-1.25,.26)))
	_box(p+Vector3.UP*(ground-.16),n,.64,.28,.64,blue)
	if solid:
		var tile := Vector2i(floori(p.x/96.0),floori(p.z/96.0))
		var shape := CylinderShape3D.new()
		shape.radius = .26
		shape.height = ground-1.04
		var collider := CollisionShape3D.new()
		collider.shape = shape
		var body: StaticBody3D = city._chunk_body(tile,1)
		body.add_child(collider)
		collider.position = p+Vector3.UP*(1.04+shape.height*.5)-body.position

func _tejas_window(parts,p: Vector3,n: Vector3,w: float,sill: float,h: float,green: StandardMaterial3D,dark: StandardMaterial3D,wood: StandardMaterial3D,white: StandardMaterial3D) -> void:
	var angle := atan2(n.x,n.z)
	var right := Vector3(n.z,0,-n.x)
	var basis := Basis(Vector3.UP,angle).scaled_local(Vector3(w,h,1))
	var at := p+Vector3.UP*sill
	parts.add(parts.arch(false),dark,at+n*.045,basis)
	parts.add(parts.arch(true),green,at+n*.20,basis)
	for side in [-1.0,1.0]:
		var leaf := at+right*float(side)*w*.205+n*.105+Vector3.UP*(h*.37)
		_box(leaf,n,w*.37,h*.70,.075,wood)
		for y in [-.22,.22]:
			_box(leaf+Vector3.UP*(float(y)*h)+n*.05,n,w*.28,.05,.03,dark)
	_box(at+n*.18+Vector3.UP*(h*.74),n,w*.83,.07,.05,green)
	_box(at+n*.15+Vector3.UP*(h*.38),n,.045,h*.69,.045,green)
	_box(at+n*.17-Vector3.UP*.065,n,w+.22,.13,.30,white)
	# Three inexpensive fanlight ribs under the curved surround.
	for x in [-.23,0.0,.23]:
		var rise := h*(.23 if float(x)==0.0 else .18)
		_box(at+right*float(x)*w+n*.14+Vector3.UP*(h*.74+rise*.5),n,.035,rise,.035,green)

# Exterior-only interpretation of the reference photo supplied by the player.
# Preserve the mapped footprint; height, ornament spacing and window size
# are visual estimates, not survey measurements. No source photo texture.
# Select a long outward-facing wall even when the original footprint is
# farther from the street than the normal frontage search radius.
func _cuarta_front(fp: Dictionary) -> Dictionary:
	var poly: PackedVector2Array = fp.poly
	var best := INF
	var result: Dictionary = {}
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		var span := a.distance_to(b)
		if span<4.0: continue
		var t := (b-a).normalized()
		var mid := (a+b)*.5
		var n := Vector3(-t.z,0,t.x)
		var probe := mid+n*.15
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		for road in city.geography.roads_near(mid,45.0):
			if not bool(road.driveable): continue
			var ra: Vector3 = road.a
			var rb: Vector3 = road.b
			if absf(t.dot((rb-ra).normalized()))<.72: continue
			var q := Geometry3D.get_closest_point_to_segment(mid,ra,rb)
			var delta := q-mid
			if delta.length()<.2 or n.dot(delta.normalized())<.80: continue
			var gap := delta.length()-float(road.width)*.5
			if gap<0.0 or gap>35.0: continue
			var score: float = gap - minf(span,25.0)*.22
			# The existing geographic catalog identifies the Infanta station.
			if city._market_named(road,"infanta"): score -= 10.0
			if score>=best: continue
			best = score
			result = {"a":a,"b":b,"mid":mid,"normal":n,"road":road,"gap":gap}
	if result.is_empty(): return result
	var chosen_normal: Vector3 = result.normal
	var chosen_mid: Vector3 = result.mid
	var chosen_axis := (Vector3(result.b)-Vector3(result.a)).normalized()
	var chosen_span: float = Vector3(result.a).distance_to(Vector3(result.b))
	var outermost := .45
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		var span := a.distance_to(b)
		if span<2.8 or span>12.0: continue
		if absf((b-a).normalized().dot(chosen_axis))<.95: continue
		var mid := (a+b)*.5
		var advance := (mid-chosen_mid).dot(chosen_normal)
		if advance<=outermost or advance>6.5: continue
		if absf((mid-chosen_mid).dot(chosen_axis))>chosen_span*.65+span*.5: continue
		var probe := mid+chosen_normal*.15
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): continue
		outermost = advance
		result = {"a":a,"b":b,"mid":mid,"normal":chosen_normal,"road":result.road,"gap":maxf(0.0,float(result.gap)-advance)}
	return result

func _cuarta_rect(p: Vector3,t: Vector3,n: Vector3,w: float,d: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for pair in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var q: Vector3 = p+t*pair.x*w*.5+n*pair.y*d*.5
		result.append(Vector2(q.x,q.z))
	return result

# The street-facing extension is an original model, not a measured footprint.
# Reject any geometry that would occupy a protected street or another lot.
func _cuarta_stair_run(fp: Dictionary,face: Dictionary,w: float) -> float:
	var front: Vector3 = face.mid
	var n: Vector3 = face.normal
	var t := (Vector3(face.b)-Vector3(face.a)).normalized()
	# At most a compact stair flight, never an extended corridor.
	for d in [1.8,1.5,1.2,.9]:
		var run: float = d
		var poly := _cuarta_rect(front+n*run*.5,t,n,w,run)
		if city.build_allowed(poly,String(fp.id)).is_empty(): return run
	return 0.0

func _cuarta_window(p: Vector3,n: Vector3,t: Vector3,w: float,h: float,blue: StandardMaterial3D,dark: StandardMaterial3D,white: StandardMaterial3D) -> void:
	# Projected jambs, sill and voussoirs remain visible beyond detail LOD.
	_arch(p+n*.15,n,t,w,h,blue,dark)
	for side in [-1.0,1.0]:
		_box(p+t*float(side)*w*.46+n*.11+Vector3.UP*h*.34,n,.18,h*.68,.26,blue)
	_box(p+n*.17+Vector3.UP*.04,n,w+.16,.18,.36,blue)
	for k in range(7):
		_box(p+n*.24+Vector3.UP*(.19+float(k)*h*.085),n,w*.70,.08,.06,white)

func _cuarta_tower(center: Vector3,n: Vector3,t: Vector3,w: float,h: float,pale: StandardMaterial3D,blue: StandardMaterial3D,dark: StandardMaterial3D) -> void:
	# A full-height tower, not an ornament attached to a flat roof.
	_box(center+Vector3.UP*h*.5,n,w,h,w,pale,true)
	for out_value in [n,-n,t,-t]:
		var out: Vector3 = out_value
		var axis := Vector3(-out.z,0,out.x)
		var edge := center+out*w*.5
		_box(edge+Vector3.UP*(h-2.4),out,w,.22,.22,blue)
		_box(edge+Vector3.UP*(h-.1),out,w,.26,.30,pale)
		for j in range(3):
			var p := edge+axis*(float(j)-1.0)*w*.32
			_box(p-out*.10+Vector3.UP*(h+.25),out,w*.20,.50,.32,pale)
		for side in [-1.0,1.0]:
			_box(edge+axis*float(side)*w*.21+out*.06+Vector3.UP*(h-1.35),out,.19,1.18,.14,dark)

# Where the street setback is occupied, carve an actual recessed porch
# into the existing footprint rather than placing a fake arch on a wall.
func _cuarta_plan(fp: Dictionary,face: Dictionary) -> Dictionary:
	var poly: PackedVector2Array = fp.poly
	var front: Vector3 = face.mid
	var n: Vector3 = face.normal
	var t := (Vector3(face.b)-Vector3(face.a)).normalized()
	var span: float = Vector3(face.a).distance_to(Vector3(face.b))
	var width := minf(8.0,maxf(2.4,span-.32))
	# The user's overhead image shows a short central projection already
	# included in the source polygon. Separate that lower entrance volume
	# from the taller body using the original parallel flank edges.
	var depths: Array[float] = []
	for point in poly:
		var v := Vector3(point.x,0,point.y)
		var d := (front-v).dot(n)
		if d>=1.15 and d<=minf(6.5,span*.95): depths.append(d)
	depths.sort()
	for d in depths:
		var flank_left := front-n*(d+.18)-t*(span*.5+.45)
		var flank_right := front-n*(d+.18)+t*(span*.5+.45)
		var fits := true
		for point in [flank_left,flank_right]:
			var v: Vector3 = point
			var outside := v+n*.36
			if not Geometry2D.is_point_in_polygon(Vector2(v.x,v.z),poly) or Geometry2D.is_point_in_polygon(Vector2(outside.x,outside.z),poly): fits = false
		if not fits: continue
		var core: PackedVector2Array = city._clip_inward(poly,face,d)
		if core.size()<3 or Geometry2D.triangulate_polygon(core).is_empty(): continue
		if _area(core)<_area(poly)*.68: continue
		var stair := _cuarta_stair_run(fp,face,width)
		return {"width":width,"depth":d,"stair":stair,"core":core,"lower":core,"projection":true,"recess":false}
	# If the OSM outline does not include a usable projection, carve the
	# porch into the front itself. Do not extend the building into the road.
	width = minf(6.4,span*.65)
	if width>=2.4:
		for d in [2.5,2.0,1.5]:
			var run: float = d
			var notch := _cuarta_rect(front-n*(run-.12)*.5,t,n,width+.18,run+.12)
			var cut := Geometry2D.clip_polygons(poly,notch)
			if cut.size()!=1: continue
			var lower: PackedVector2Array = cut[0]
			if lower.size()<3 or Geometry2D.triangulate_polygon(lower).is_empty(): continue
			var fits := true
			for side in [-1.0,1.0]:
				var v := front-n*(run+.04)+t*float(side)*width*.5
				if not Geometry2D.is_point_in_polygon(Vector2(v.x,v.z),poly): fits = false
			if fits: return {"width":width,"depth":run,"stair":_cuarta_stair_run(fp,face,width),"core":poly,"lower":lower,"projection":false,"recess":true}
	return {"width":width,"depth":0.0,"stair":0.0,"core":poly,"lower":poly,"projection":false,"recess":false}

func _cuarta_arch_portal(front: Vector3,n: Vector3,t: Vector3,w: float,depth: float,stairs: float,pale: StandardMaterial3D,stone: StandardMaterial3D,dark: StandardMaterial3D) -> void:
	var floor_y := .96 if stairs>=1.2 else (.60 if stairs>.0 else .12)
	var entry_h := 4.05
	var total_h := floor_y+entry_h+.55
	var opening := minf(3.4,w*.62)
	var jamb := (w-opening)*.5
	var porch := front-n*depth*.5
	# Ground-level plinth and entrance platform. The arch is open, and
	# there is no extra horizontal strip beyond the compact stair flight.
	_box(porch+Vector3.UP*floor_y*.5,n,w,floor_y,depth,stone,true)
	if stairs>.0:
		var count := maxi(3,roundi(floor_y/.16))
		var run := stairs/float(count)
		for j in range(count):
			var y := floor_y*float(count-j)/float(count)
			_box(front+n*((float(j)+.5)*run)+Vector3.UP*y*.5,n,w*.90,y,run+.01,stone,true)
			for side in [-1.0,1.0]:
				_box(front+n*((float(j)+.5)*run)+t*float(side)*w*.46+Vector3.UP*(y+.18)*.5,n,.16,y+.18,run+.01,stone,true)
	for side in [-1.0,1.0]:
		var x := float(side)*(opening*.5+jamb*.5)
		# Front jambs are deep stone piers, not two long opaque walls.
		_box(front-n*.25+t*x+Vector3.UP*(floor_y+entry_h*.5),n,jamb,entry_h,.50,pale,true)
		_box(front+n*.025+t*float(side)*(opening*.5+.10)+Vector3.UP*(floor_y+(entry_h-opening*.5)*.5),n,.20,entry_h-opening*.5,.24,stone)
		# A rear support gives the open porch depth without enclosing it.
		if depth>1.4:
			_box(front-n*(depth-.24)+t*x+Vector3.UP*(floor_y+entry_h*.5),n,jamb,entry_h,.48,pale,true)
	var spring := entry_h-opening*.5
	var slices := 16
	for j in range(slices):
		var dy := opening*.5/float(slices)
		var y := (float(j)+.5)*dy
		var half_gap := sqrt(maxf(0.0,pow(opening*.5,2)-pow(y,2)))
		var side_w := opening*.5-half_gap
		for side in [-1.0,1.0]:
			if side_w>.004:
				_box(front-n*.25+t*float(side)*(half_gap+side_w*.5)+Vector3.UP*(floor_y+spring+y),n,side_w+.012,dy+.012,.50,pale,true)
			_box(front+n*.045+t*float(side)*(half_gap+.075)+Vector3.UP*(floor_y+spring+y),n,.18,dy+.025,.16,stone)
	_box(porch+Vector3.UP*(total_h-.275),n,w,.55,depth,pale,true)
	_box(porch+Vector3.UP*total_h,n,w+.13,.18,depth+.10,stone,true)
	var merlons := maxi(3,roundi(w/.64))
	for j in range(merlons):
		_box(front-n*.12+t*((float(j)+.5)*w/float(merlons)-w*.5)+Vector3.UP*(total_h+.23),n,w/float(merlons)*.48,.40,.32,pale)
	_arch(front-n*(depth-.035)+Vector3.UP*floor_y,n,t,minf(2.8,opening*.90),3.15,stone,dark)
	_sign("4TA UNIDAD",front+n*.10+Vector3.UP*(total_h-.27),n,w*.75,Color("#347b9f"))

func _cuarta_facade(fp: Dictionary,face: Dictionary,h: float,plan: Dictionary) -> void:
	var poly: PackedVector2Array = plan.core
	var blue := _mat("cuarta_blue","#4386ad")
	var pale := _mat("cuarta_pale","#a9d0df")
	var stone := _mat("cuarta_stone","#c8ccc4")
	var dark := _mat("cuarta_recess","#273c49")
	var white := _mat("cuarta_louvers","#dddcd2")
	var base := _mat("cuarta_base","#4d92b9")
	var normal: Vector3 = face.normal
	var tangent := (Vector3(face.b)-Vector3(face.a)).normalized()
	var front: Vector3 = face.mid
	var depth: float = plan.depth
	var portal_w: float = plan.width
	var body_front := front-normal*depth if bool(plan.projection) else front
	for i in range(poly.size()):
		var a := Vector3(poly[i].x,0,poly[i].y)
		var b := Vector3(poly[(i+1)%poly.size()].x,0,poly[(i+1)%poly.size()].y)
		var width := a.distance_to(b)
		if width<.5: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var mid := (a+b)*.5
		var probe := mid+n*.15
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): n = -n
		var entrance_wall := n.dot(normal)>.95 and absf((mid-body_front).dot(normal))<.30
		# Base trim split around the opening so it cannot hide the porch.
		if entrance_wall and depth>0.0:
			var offset := (body_front-mid).dot(t)
			var left := clampf(offset-portal_w*.5,-width*.5,width*.5)
			var right := clampf(offset+portal_w*.5,-width*.5,width*.5)
			if left+width*.5>.05: _box(mid+t*((left-width*.5)*.5)+n*.07+Vector3.UP*.80,n,left+width*.5,1.6,.18,base)
			if width*.5-right>.05: _box(mid+t*((right+width*.5)*.5)+n*.07+Vector3.UP*.80,n,width*.5-right,1.6,.18,base)
		else: _box(mid+n*.07+Vector3.UP*.8,n,width,1.6,.18,base)
		_box(mid+n*.11+Vector3.UP*(h-.28),n,width,.25,.28,blue)
		_box(mid-n*.11+Vector3.UP*(h+.14),n,width,.32,.35,pale)
		var count := maxi(1,roundi(width/.86))
		for j in range(count):
			var v := a+t*((float(j)+.5)*width/float(count))-n*.12
			_box(v+Vector3.UP*(h+.45),n,minf(.44,width/float(count)*.55),.46,.34,pale)
		if width<2.5: continue
		var bays := clampi(roundi(width/3.1),1,20)
		var bay := width/float(bays)
		for j in range(bays):
			var v := a+t*((float(j)+.5)*bay)
			var near_entry := entrance_wall and absf((v-body_front).dot(t))<portal_w*.5+bay*.15
			for sill in [1.75,h*.58]:
				if near_entry and float(sill)<2.0: continue
				_cuarta_window(v+Vector3.UP*float(sill),n,t,minf(1.55,bay*.58),2.25,blue,dark,white)
	if depth>.0:
		_cuarta_arch_portal(front,normal,tangent,portal_w,depth,float(plan.stair),pale,stone,dark)
	else:
		_arch(front+Vector3.UP*.08,normal,tangent,minf(3.0,portal_w),3.45,stone,dark)
		_sign("4TA UNIDAD",front+normal*.16+Vector3.UP*4.05,normal,portal_w,Color("#347b9f"))
	# Towers frame the main mass, not the small entrance projection.
	var left := INF
	var right := -INF
	for v in poly:
		var lateral := (Vector3(v.x,0,v.y)-body_front).dot(tangent)
		left = minf(left,lateral)
		right = maxf(right,lateral)
	var tw := clampf((right-left)*.15,2.2,4.3)
	for side in [-1.0,1.0]:
		var reach := right if float(side)>0.0 else -left
		if reach<portal_w*.5+tw*.65: continue
		var x := float(side)*maxf(portal_w*.5+tw*.55,reach-tw*.68)
		var center := body_front+tangent*x-normal*(tw*.5-.65)
		var fit := false
		for shift in [0.0,.45,.90,1.35]:
			var candidate := center-normal*float(shift)
			var rect := _cuarta_rect(candidate,tangent,normal,tw,tw)
			var inside := true
			for v in rect:
				if not Geometry2D.is_point_in_polygon(v,poly): inside = false
			if inside or city.build_allowed(rect,String(fp.id)).is_empty():
				center = candidate
				fit = true
				break
		if fit: _cuarta_tower(center,normal,tangent,tw,h+2.9,pale,blue,dark)

func build(fp: Dictionary,tile: Vector2i) -> bool:
	var key := String(selected.get(String(fp.id),""))
	if key.is_empty(): return false
	if key=="monte_pila_matadero": return not monte_block.build(fp,tile).is_empty()
	if key=="opposite_tejas":
		var frontage := OppositeTejas.new()
		frontage.city = city
		var plan: Dictionary = frontage.build(fp,tile)
		if plan.is_empty(): return false
		city.editable_buildings[String(fp.id)] = {"poly":plan.poly,"center":fp.center,"height":plan.height,"name":"Esquina frente a Tejas","protected":true,"front":plan.face,"height_source":"photo_estimate"}
		city.real_facade_sites.append({"name":"Esquina frente a Tejas","p":plan.face.mid})
		return true
	var poly: PackedVector2Array = fp.poly
	var face := _front(fp,key)
	if face.is_empty() or Geometry2D.triangulate_polygon(poly).is_empty(): return false
	var tags: Dictionary = fp.tags
	var h := 7.8
	var material := _mat("church_white","#ddd9c9")
	match key:
		"abel":
			h = 10.0
			material = _mat("abel_blue","#538b9b")
		"cristina":
			h = 6.5
			material = _mat("station_cream","#e0d8bc")
		"dependiente":
			h = 7.4
			material = _mat("hospital_stone","#d3cdbd")
		"van_troi","pedagogica":
			h = 10.8 if key=="van_troi" else 9.6
			var levels := String(tags.get("building:levels",""))
			if levels.is_valid_int() and int(levels) in [1,2,3,4,5]: h = float(levels)*3.4
			material = _mat("school_blue" if key=="van_troi" else "school_ped_wall","#4694c4" if key=="van_troi" else "#c3c8bd")
		"cuarta":
			h = 9.2
			material = _mat("cuarta_pale","#a9d0df")
		"mimbre":
			h = 8.05
			material = _mat("mimbre_cement","#b2aea1")
		"cafe_tejas":
			h = 9.4
			material = _mat("cafe_tejas_cream","#d1cbbb")
		"tejas":
			h = 22.0*3.1
			var levels := String(tags.get("building:levels",""))
			if levels.is_valid_float() and float(levels)>=12.0: h = float(levels)*3.1
			material = _mat("tejas_concrete","#c6c5b9")
	var raw := String(tags.get("height","")).trim_suffix("m").strip_edges()
	if raw.is_valid_float() and key in SCHOOLS and float(raw)>=3.0 and float(raw)<=25.0: h = float(raw)
	if raw.is_valid_float() and key=="tejas" and float(raw)>35.0: h = clampf(float(raw),35.0,85.0)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if key=="cafe_tejas":
		var plan := TejasPlan.make(city,fp,face)
		if not _tejas_cafe(fp,face,tile,h,plan): return false
		poly = plan.poly
		if not plan.faces.is_empty(): face = plan.faces[0]
	elif key=="mimbre":
		if not _mimbre(fp,face,tile,h): return false
	else:
		if not _standard_landmark(fp,face,tile,h,material,key): return false
	var name_value := String(NAMES[key])
	if key=="tejas": name_value = String(tags.get("name","Torre de Tejas"))
	var mid: Vector3 = face.mid
	var n: Vector3 = face.normal
	var at := mid+n*.85
	if key=="cuarta":
		var entrance_plan := _cuarta_plan(fp,face)
		var candidate := mid+n*(float(entrance_plan.stair)+.75)
		if city._street_clear(candidate,.25): at = candidate
	city.editable_buildings[String(fp.id)] = {"poly":poly,"center":fp.center,"height":h,"name":name_value,"protected":true,"front":face,"height_source":"photo_estimate" if key in ["cafe_tejas","cuarta","van_troi","pedagogica","mimbre"] else "landmark"}
	city.real_facade_sites.append({"name":name_value,"p":at})
	for place in city.geographic_by_building.get(String(fp.id),[]): city._geo_mark(place,at)
	if key=="cuarta": city.incident_services["police"] = at
	if key=="dependiente": city.incident_services["hospital"] = at
	print("Fachada real: ",name_value," · OSM ",fp.id)
	return true

func _standard_landmark(fp: Dictionary,face: Dictionary,tile: Vector2i,h: float,material: StandardMaterial3D,key: String) -> bool:
	var poly: PackedVector2Array = fp.poly
	if key=="cuarta":
		var plan := _cuarta_plan(fp,face)
		if bool(plan.recess):
			if not city._extrude(plan.lower,0.0,5.7,material,tile): return false
			if not city._extrude(poly,5.7,h,material,tile): return false
		else:
			if not city._extrude(plan.core,0.0,h,material,tile): return false
		# The satellite reference shows a muted roof, distinct from blue walls.
		city._extrude(plan.core,h,h+.10,_mat("cuarta_roof","#777d7e"),tile)
		_cuarta_facade(fp,face,h,plan)
		return true
	var lower := poly
	var recess := false
	if key=="cristina" or key=="abel":
		var clipped: PackedVector2Array = city._clip_inward(poly,face,1.8 if key=="cristina" else 1.65)
		if clipped.size()>=3 and not Geometry2D.triangulate_polygon(clipped).is_empty():
			lower = clipped
			recess = true
	var portal_height := 3.3 if key=="abel" else 4.65
	if recess: city._extrude(lower,0.0,portal_height,material,tile)
	if not city._extrude(poly,portal_height if recess else 0.0,h,material,tile): return false
	match key:
		"van_troi","pedagogica": _school_facade(fp,face,h,key)
		"pilar": _church(fp,face,tile,h)
		"abel": _clinic(face,h,recess)
		"cristina": _station(face,h,recess)
		"dependiente":
			_hospital(face,h)
			_roof(poly,fp.center,h,1.35,tile,_mat("hospital_tile","#90725c"))
		"tejas": _tower(fp,h)
	return true

func _mimbre(fp: Dictionary,face: Dictionary,tile: Vector2i,h: float) -> bool:
	var poly: PackedVector2Array = fp.poly
	var a: Vector3 = face.a
	var b: Vector3 = face.b
	var n: Vector3 = face.normal
	var t := (b-a).normalized()
	var mid := (a+b)*.5
	var width := a.distance_to(b)
	if width<3.0: return false
	var cement := _mat("mimbre_cement","#b2aea1")
	var weathered := _mat("mimbre_weathered","#85847b")
	var blue := _mat("mimbre_frames","#315b80")
	var glass := _mat("mimbre_glass","#435b70")
	var dark := _mat("mimbre_dark_glass","#283438")
	var shutter := _mat("mimbre_shutter","#738581")
	var grille := _mat("mimbre_grille","#514f49")
	var ground := 3.85
	# OSM can split a long street frontage into several polygon edges.
	# Select all visible street walls, plus aligned pieces of the same front.
	var faces: Array = [face]
	for candidate in city._street_facing_walls(poly):
		if not city._same_wall(candidate,face): faces.append(candidate)
	for edge_index in range(poly.size()):
		var ea := Vector3(poly[edge_index].x,0,poly[edge_index].y)
		var eb := Vector3(poly[(edge_index+1)%poly.size()].x,0,poly[(edge_index+1)%poly.size()].y)
		if ea.distance_to(eb)<1.25: continue
		var et := (eb-ea).normalized()
		var em := (ea+eb)*.5
		var en := Vector3(-et.z,0,et.x)
		var probe := em+en*.10
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly): en = -en
		if en.dot(n)<.96 or absf((em-mid).dot(n))>3.2: continue
		var candidate := {"a":ea,"b":eb,"mid":em,"normal":en}
		var duplicate := false
		for existing in faces:
			if city._same_wall(existing,candidate): duplicate = true
		if not duplicate: faces.append(candidate)
	var lower := poly
	var recessed: Array = []
	for candidate in faces:
		var cn: Vector3 = candidate.normal
		# Only Monte-facing edges get an arcade. Side street walls receive
		# glazing but no fictional portal wrapping around the block.
		if cn.dot(n)<.90 and not (candidate.has("road") and city._district_calzada(candidate.road)): continue
		for d in [2.55,2.2,1.8,1.4]:
			var cut: PackedVector2Array = city._district_cut(lower,candidate,float(d))
			if cut.is_empty(): continue
			lower = cut
			recessed.append({"face":candidate,"depth":float(d)})
			break
	if not recessed.is_empty():
		if not city._extrude(lower,0.0,ground,cement,tile): return false
	if not city._extrude(poly,ground if not recessed.is_empty() else 0.0,h,cement,tile): return false
	for candidate in faces:
		var depth := 0.0
		for rec in recessed:
			if city._same_wall(rec.face,candidate): depth = float(rec.depth)
		# A collinear segment may already have been clipped by another cut.
		if depth==0.0:
			var cm: Vector3 = candidate.mid
			var cn: Vector3 = candidate.normal
			var ct := (Vector3(candidate.b)-Vector3(candidate.a)).normalized()
			var found: Dictionary = city._district_wall_point(lower,cm,ct,cn,.20,0.0)
			if not found.is_empty():
				var point: Vector3 = found.p
				depth = clampf((cm-point).dot(cn)+.045,0.0,3.0)
		_mimbre_wall(poly,lower,candidate,depth,h,ground,cement,weathered,blue,glass,dark,shutter,grille)
	return true


func _mimbre_wall(poly: PackedVector2Array,lower: PackedVector2Array,face: Dictionary,depth: float,h: float,ground: float,cement: StandardMaterial3D,weathered: StandardMaterial3D,blue: StandardMaterial3D,glass: StandardMaterial3D,dark: StandardMaterial3D,shutter: StandardMaterial3D,grille: StandardMaterial3D) -> void:
	var a: Vector3 = face.a
	var b: Vector3 = face.b
	var n: Vector3 = face.normal
	var t := (b-a).normalized()
	var mid := (a+b)*.5
	var width := a.distance_to(b)
	if width<1.25: return
	var covered := depth>=1.0
	var bays := maxi(1,roundi(width/3.5))
	var bay := width/float(bays)
	var upper_height := h-ground-.80
	for i in range(bays):
		var p := a+t*(float(i)+.5)*bay
		var w := bay*.82
		var q := p+n*.045
		if city._wall_has_opening(poly,q,n) and city._wall_has_opening(poly,q-t*w*.42,n) and city._wall_has_opening(poly,q+t*w*.42,n):
			# Full-height blue metal frame, with three tall glass panes.
			_box(q+Vector3.UP*(ground+.30+upper_height*.5),n,w,upper_height,.11,blue)
			for j in range(3):
				var glass_at := q+t*(float(j)-1.0)*w/3.0+n*.065
				var pane := dark if posmod(i*3+j,5)==0 else glass
				_box(glass_at+Vector3.UP*(ground+.30+upper_height*.5),n,w/3.0-.09,upper_height-.16,.05,pane)
				_box(glass_at+n*.035+Vector3.UP*(ground+.30+upper_height*.32),n,w/3.0-.09,.045,.05,blue)
			_box(p+t*bay*.46+n*.09+Vector3.UP*(ground+upper_height*.5+.30),n,.18,upper_height+.35,.21,cement)
		var wall: Dictionary = city._district_wall_point(lower,p,t,n,w*.40,-depth)
		if not wall.is_empty():
			var back: Vector3 = wall.p
			_box(back+Vector3.UP*1.90,n,w,3.12,.08,dark)
			_box(back+n*.055+Vector3.UP*.63,n,w*.92,1.12,.055,shutter)
			for j in range(3):
				_box(back+t*(float(j)-1.0)*w*.30+n*.085+Vector3.UP*1.83,n,.065,2.98,.065,grille)
			_box(back+n*.09+Vector3.UP*2.18,n,w*.96,.07,.07,grille)
			if i%3==1: city._register_npc_door(back+n*.08,n,"shop",minf(w*.40,1.4))
	for i in range(bays+1):
		var p := a+t*clampf(float(i)*bay,.36,width-.36)-n*.40
		if not covered or not city._district_inside(poly,p,t,n,.27,.27): continue
		city._monte_column(p,ground,cement,atan2(n.x,n.z))
		_box(p+Vector3.UP*.15,n,.50,.30,.50,weathered)
		_box(p+Vector3.UP*(ground-.12),n,.52,.24,.52,cement)
		if i%2==0: _box(p+n*.18+Vector3.UP*.90,n,.11,.55,.025,weathered)
	for y in [ground+.06,h-.18]:
		_box(mid+n*.075+Vector3.UP*float(y),n,width-.08,.28,.23,cement)
		_box(mid+n*.19+Vector3.UP*(float(y)-.12),n,width-.08,.075,.10,weathered)
	if covered:
		var strip: PackedVector2Array = city.street_geometry.rect(a-n*depth*.5,b-n*depth*.5,depth-.06)
		for piece in Geometry2D.intersect_polygons(strip,poly):
			city._draw_street_polygon(piece,.072,cement,"mimbre_portal")
		for i in range(bays):
			var p := a+t*(float(i)+.5)*bay-n*depth*.52
			if not city._district_inside(poly,p,t,n,.25,.25): continue
			city.monte_walkways.append({"a":p-t*bay*.25,"b":p+t*bay*.25,"door":p-n*depth*.43,"kind":"shop"})

