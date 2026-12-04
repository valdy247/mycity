extends RefCounted
# Photo-specific static architecture; the source street/lot geometry is immutable.
const Batch = preload("res://facade_mesh_batch.gd")
const IDS := ["397336695","668462303","668462304"]
var city
var poly := PackedVector2Array()
var parts
var materials: Dictionary = {}
var boxes := 0
var tanks := 0
var columns := 0

static func _valid(p: PackedVector2Array) -> bool:
	return p.size()>=3 and not Geometry2D.triangulate_polygon(p).is_empty()

static func _faces(p: PackedVector2Array) -> Array:
	var out: Array = []
	for i in range(p.size()):
		var a := Vector3(p[i].x,0,p[i].y)
		var b := Vector3(p[(i+1)%p.size()].x,0,p[(i+1)%p.size()].y)
		if a.distance_to(b)<.15: continue
		var t := (b-a).normalized()
		var n := Vector3(-t.z,0,t.x)
		var probe := (a+b)*.5+n*.05
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),p): n = -n
		out.append({"a":a,"b":b,"mid":(a+b)*.5,"normal":n})
	return out

static func _notch(p: PackedVector2Array,face: Dictionary,at: float,width: float,depth: float) -> PackedVector2Array:
	var n: Vector3 = face.normal
	var t := (Vector3(face.b)-Vector3(face.a)).normalized()
	var center: Vector3 = Vector3(face.a).lerp(face.b,at)
	var cut := PackedVector2Array()
	for q in [center-t*width*.5+n*.3,center+t*width*.5+n*.3,center+t*width*.5-n*depth,center-t*width*.5-n*depth]:
		cut.append(Vector2(q.x,q.z))
	var pieces := Geometry2D.clip_polygons(p,cut)
	return pieces[0] if pieces.size()==1 and _valid(pieces[0]) else p

static func make_plan(world,fp: Dictionary) -> Dictionary:
	var p: PackedVector2Array = fp.poly.duplicate()
	if not String(fp.id) in IDS or not _valid(p): return {}
	var faces: Array = world._street_facing_walls(p)
	if faces.is_empty(): return {}
	var front: Dictionary = faces[0]
	var monte: Dictionary = faces[0]
	for candidate in faces:
		if String(candidate.road.name).contains("10 de Octubre"): front = candidate
		else: monte = candidate
	var role := "corner" if String(fp.id)==IDS[0] else ("high" if String(fp.id)==IDS[1] else "green")
	var lower := p.duplicate()
	var upper := PackedVector2Array()
	var crown := PackedVector2Array()
	var traditional := PackedVector2Array()
	var cap: Dictionary = {}
	var ground := 4.25 if role=="corner" else (4.15 if role=="high" else 3.30)
	var height := 10.65 if role=="corner" else (7.65 if role=="high" else ground)
	if role=="corner":
		var west := INF
		for q in p: west = minf(west,q.x)
		cap = {"normal":Vector3.LEFT,"mid":Vector3(west,0,fp.center.z)}
		lower = world._clip_inward(lower,cap,3.25)
		lower = world._clip_inward(lower,monte,2.15)
		lower = _notch(lower,front,.46,6.2,1.85)
		lower = _notch(lower,front,.89,3.55,2.90)
		upper = world._clip_inward(p,front,2.2)
		upper = world._clip_inward(upper,monte,3.15)
		var right := (Vector3(front.a)-Vector3(front.b)).normalized()
		crown = world._clip_inward(upper,{"mid":Vector3(front.b)+right*9.0,"normal":right},0.0)
		# The lower traditional wing belongs to the Monte frontage, not the
		# green shop. It ends before the blue corner arcade.
		var a: Vector3 = Vector3(monte.a).lerp(monte.b,.53)
		# Extend before clipping so this wing follows the actual party wall,
		# whose angle differs from a perpendicular cut at the street endpoint.
		var b: Vector3 = Vector3(monte.b)+(Vector3(monte.b)-Vector3(monte.a)).normalized()*.8
		var n: Vector3 = monte.normal
		var band := PackedVector2Array()
		for q in [a-n*.03,b-n*.03,b-n*3.85,a-n*3.85]: band.append(Vector2(q.x,q.z))
		var clipped := Geometry2D.intersect_polygons(p,band)
		if clipped.size()==1: traditional = clipped[0]
	elif role=="high":
		lower = world._clip_inward(p,front,1.8)
		upper = p.duplicate()
	else:
		lower = _notch(p,front,.66,3.55,1.5)
	var plan := {"poly":p,"lower":lower,"upper":upper,"crown":crown,"traditional":traditional,"face":front,"monte":monte,"faces":faces,"height":height,"ground":ground,"role":role,"cap":cap}
	for name_value in ["lower","upper","crown","traditional"]:
		plan[name_value+"_core"] = _core(plan[name_value],faces,p)
	var canopy_faces := faces.duplicate()
	for edge in _faces(p):
		if Vector3(edge.normal).x<-.2: canopy_faces.append(edge)
	plan.roof_core = _core(p,canopy_faces,p)
	plan.portal_beam = []
	if role=="corner":
		# A single strip follows the corner. Independent shortened boxes left
		# white gaps at every bend, even though each individual box was closed.
		var path := PackedVector2Array()
		var from: Vector3 = Vector3(monte.a).lerp(monte.b,.55)
		var to: Vector3 = Vector3(front.a).lerp(front.b,.765)
		for q in [from,Vector3(monte.a),Vector3(p[5].x,0,p[5].y),Vector3(front.b),to]: path.append(Vector2(q.x,q.z))
		for strip in Geometry2D.offset_polyline(path,.68,Geometry2D.JOIN_MITER,Geometry2D.END_BUTT):
			for piece in Geometry2D.intersect_polygons(strip,p):
				if _valid(piece): plan.portal_beam.append(piece)
	return plan

func _mat(name: String,color: String,kind: String="") -> StandardMaterial3D:
	var mat: StandardMaterial3D = city._mat("opposite_tejas_"+name,Color(color))
	if not kind.is_empty(): city.texture_kinds[mat.get_instance_id()] = kind
	mat.roughness = .94
	materials[name] = mat
	return mat

func _inside(p: Vector3,margin: float) -> bool:
	return _fits(p,margin,poly)

func _fits(p: Vector3,margin: float,outline: PackedVector2Array) -> bool:
	for x in [-margin,margin]:
		for z in [-margin,margin]:
			if not Geometry2D.is_point_in_polygon(Vector2(p.x+x,p.z+z),outline): return false
	return true

func _box(at: Vector3,n: Vector3,w: float,h: float,d: float,mat: StandardMaterial3D,solid: bool=false,detail: bool=false) -> bool:
	var t := Vector3(n.z,0,-n.x)
	for x in [-w*.5,w*.5]:
		for z in [-d*.5,d*.5]:
			var p: Vector3 = at+t*float(x)+n*float(z)
			if not Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),poly): return false
	city._cube(at,Vector3(w,h,d),mat,atan2(n.x,n.z),solid,detail)
	boxes += 1
	return true

func _window(at: Vector3,n: Vector3,w: float,h: float,bars: bool=false,mullion: bool=false) -> void:
	_box(at-n*.12,n,w+.12,h+.12,.14,materials.cream)
	_box(at-n*.025,n,w,h,.035,materials.dark)
	var t := Vector3(n.z,0,-n.x)
	if mullion or bars: _box(at-n*.003,n,.035,h,.02,materials.cream,false,true)
	if bars:
		for i in [-1.0,1.0]: _box(at+t*i*w*.29-n*.003,n,.025,h,.018,materials.cream,false,true)
		for i in [-1.0,0.0,1.0]: _box(at+Vector3.UP*i*h*.26-n*.003,n,w,.025,.018,materials.cream,false,true)

func _span(face: Dictionary,lo: float,hi: float,y: float,h: float,depth: float,d: float,mat: StandardMaterial3D) -> void:
	var p: Vector3 = Vector3(face.a).lerp(face.b,(lo+hi)*.5)-Vector3(face.normal)*depth+Vector3.UP*y
	_box(p,face.normal,Vector3(face.a).distance_to(face.b)*(hi-lo),h,d,mat)

func _brick_span(face: Dictionary,lo: float,hi: float) -> void:
	# Broad textured panels rather than individual brick geometry.
	_span(face,lo,hi,.43,.86,.09,.16,materials.brick)

func _awning(at: Vector3,n: Vector3,width: float) -> void:
	var t := Vector3(n.z,0,-n.x)
	var stripes := 28
	var segments := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(stripes):
		var x0 := float(i)/stripes-.5
		var x1 := float(i+1)/stripes-.5
		st.set_color(Color("#e0e1d4") if i%2==0 else Color("#66857f"))
		for j in range(segments+1):
			var a0 := float(j)*PI*.5/segments
			var a1 := float(j+1)*PI*.5/segments
			var y0 := cos(a0) if j<segments else 0.0
			var y1 := cos(a1) if j<segments else -.23
			var z0 := sin(a0) if j<segments else 1.0
			var z1 := sin(a1) if j<segments else 1.0
			var normal0 := Vector3(0,cos(a0),sin(a0)) if j<segments else Vector3.BACK
			var normal1 := Vector3(0,cos(a1),sin(a1)) if j<segments else Vector3.BACK
			var a := Vector3(x0,y0,z0)
			var b := Vector3(x1,y0,z0)
			var c := Vector3(x1,y1,z1)
			var d := Vector3(x0,y1,z1)
			for pair in [[a,normal0],[b,normal0],[c,normal1],[a,normal0],[c,normal1],[d,normal1]]:
				st.set_normal(pair[1])
				st.add_vertex(pair[0])
	var mat := _mat("awning","#ffffff")
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	parts.add(st.commit(),mat,at-n*1.34,Basis(t*width,Vector3.UP*.78,n*1.20),true)

func _tank(at: Vector3,blue: bool,scale_value: float=1.0) -> void:
	if not _inside(at,.62*scale_value): return
	var mesh: ArrayMesh = parts.lathe("opposite_water_tank",PackedVector2Array([Vector2(.38,0),Vector2(.48,.08),Vector2(.48,.84),Vector2(.44,.95),Vector2(.20,1.0)]),10)
	parts.add(mesh,materials.blue if blue else materials.dark,at,Basis.IDENTITY.scaled(Vector3.ONE*scale_value))
	tanks += 1

func _column(at: Vector3,h: float,blue_base: bool,n: Vector3) -> void:
	# Validate the actual round section, not an oversized world-axis square.
	for i in range(24):
		var q := at+Vector3(cos(TAU*i/24),0,sin(TAU*i/24))*.30
		if not Geometry2D.is_point_in_polygon(Vector2(q.x,q.z),poly): return
	var basis := Basis(Vector3.UP,atan2(n.x,n.z))
	for x in [-.28,.28]:
		for z in [-.28,.28]:
			var q := at+basis*Vector3(x,0,z)
			if not Geometry2D.is_point_in_polygon(Vector2(q.x,q.z),poly): return
	var key := "assembled_column_"+str(h)+str(blue_base)
	var mesh: ArrayMesh
	if parts.meshes.has(key):
		mesh = parts.meshes[key]
	else:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var plinth := BoxMesh.new()
		plinth.size = Vector3(.56,.80,.56)
		_copy_colored_mesh(st,plinth,Vector3.UP*.40,materials.blue.albedo_color if blue_base else materials.brick.albedo_color)
		var shaft: ArrayMesh = parts.lathe("column_shaft_"+str(h),PackedVector2Array([Vector2(.23,.76),Vector2(.23,.84),Vector2(.205,h-.33),Vector2(.29,h-.24),Vector2(.29,h)]),12)
		_copy_colored_mesh(st,shaft,Vector3.ZERO,materials.gray.albedo_color)
		mesh = st.commit()
		parts.meshes[key] = mesh
	parts.add(mesh,materials.column,at,basis)
	var body := StaticBody3D.new()
	body.name = "TejasPorchSupport"
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = .30
	shape.height = h
	collision.shape = shape
	collision.position = at+Vector3.UP*h*.5
	body.add_child(collision)
	city.add_child(body)
	columns += 1

func _copy_colored_mesh(st: SurfaceTool,mesh: Mesh,offset: Vector3,color: Color) -> void:
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: indices = arrays[Mesh.ARRAY_INDEX]
		var count := vertices.size() if indices.is_empty() else indices.size()
		for i in range(count):
			var index: int = i if indices.is_empty() else indices[i]
			st.set_color(color)
			st.set_normal(normals[index])
			st.add_vertex(vertices[index]+offset)

static func _core(source: PackedVector2Array,fronts: Array=[],original: PackedVector2Array=PackedVector2Array()) -> PackedVector2Array:
	if source.is_empty(): return source
	# Recess exposed/decorated faces only. Shrinking party walls on both
	# neighboring lots creates a visible 40 cm trench between the buildings.
	var edges := _faces(source)
	var offsets: Array[float] = []
	for edge in edges:
		var exposed := false
		for front in fronts:
			if Vector3(edge.normal).dot(Vector3(front.normal))>.95: exposed = true
		var on_boundary := false
		var mid := Vector2(edge.mid.x,edge.mid.z)
		for i in range(original.size()):
			if Geometry2D.get_closest_point_to_segment(mid,original[i],original[(i+1)%original.size()]).distance_to(mid)<.002:
				on_boundary = true
		if not on_boundary: exposed = true
		offsets.append(.20 if exposed else 0.0)
	var result := PackedVector2Array()
	for i in range(edges.size()):
		var previous: int = (i+edges.size()-1)%edges.size()
		var a: Dictionary = edges[previous]
		var b: Dictionary = edges[i]
		var na := Vector2(a.normal.x,a.normal.z)
		var nb := Vector2(b.normal.x,b.normal.z)
		var pa := Vector2(a.a.x,a.a.z)-na*offsets[previous]
		var pb := Vector2(b.a.x,b.a.z)-nb*offsets[i]
		var ta := Vector2(a.b.x-a.a.x,a.b.z-a.a.z)
		var tb := Vector2(b.b.x-b.a.x,b.b.z-b.a.z)
		var meet: Variant = Geometry2D.line_intersects_line(pa,ta,pb,tb)
		result.append(meet if meet is Vector2 else Vector2(source[i])-(na*offsets[previous]+nb*offsets[i])*.5)
	return result if _valid(result) else source.duplicate()

static func _clockwise(source: PackedVector2Array) -> PackedVector2Array:
	var result := source.duplicate()
	if not Geometry2D.is_polygon_clockwise(result): result.reverse()
	return result

func _extrude(source: PackedVector2Array,bottom: float,top: float,mat: StandardMaterial3D,tile: Vector2i) -> bool:
	return city._extrude(_clockwise(source),bottom,top,mat,tile)

func _main_upper(plan: Dictionary,tile: Vector2i) -> void:
	for face in _faces(plan.upper):
		var n: Vector3 = face.normal
		var front: bool = n.dot(Vector3(plan.face.normal))>.95
		var side: bool = n.dot(Vector3(plan.monte.normal))>.95
		if not front and not side: continue
		var slots := [[.16,6.05,.9,.80],[.43,9.03,1.0,1.05],[.72,9.0,.7,.72],[.86,5.73,.7,.75]] if front else [[.25,8.85,.80,1.1],[.70,9.2,.70,.85],[.81,6.15,.75,.9]]
		for slot in slots:
			var p: Vector3 = Vector3(face.a).lerp(face.b,float(slot[0]))+Vector3.UP*float(slot[1])
			_window(p,n,float(slot[2]),float(slot[3]),false,true)
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var origin := Vector3(plan.poly[0].x,0,plan.poly[0].y)
	_closed_shell(skin,plan.upper_core,4.25,9.75,origin,plan,tile)
	_closed_shell(skin,plan.crown_core,9.75,10.65,origin,plan,tile)
	parts.add(skin.commit(),materials.wallskin,origin,Basis.IDENTITY)
	# Blue glazed stair/bay at the left roof, not repeated white window rows.
	var monte: Dictionary = plan.monte
	var n: Vector3 = monte.normal
	var bay: Vector3 = Vector3(monte.a).lerp(monte.b,.83)-n*3.65
	_box(bay+Vector3.UP*9.58,n,1.55,3.1,.9,materials.blue)
	for y in [8.25,9.20,10.2,11.05]: _box(bay+n*.46+Vector3.UP*y,n,1.56,.065,.04,materials.cream,false,true)
	_box(bay+n*.46+Vector3.UP*9.62,n,.06,3.0,.04,materials.cream,false,true)
	# Unequal roof groups, away from a regular four-tank row.
	for entry in [[.47,3.45,1.0],[.57,4.2,.84],[.23,4.35,.93],[.68,4.8,.88]]:
		var at: Vector3 = Vector3(plan.face.a).lerp(plan.face.b,float(entry[0]))-Vector3(plan.face.normal)*float(entry[1])
		var radius := .50*float(entry[2])
		if not _fits(at,radius,plan.upper): continue
		var on_crown := Geometry2D.is_point_in_polygon(Vector2(at.x,at.z),plan.crown)
		if on_crown and not _fits(at,radius,plan.crown): continue
		if not on_crown:
			var square := PackedVector2Array([Vector2(at.x-radius,at.z-radius),Vector2(at.x+radius,at.z-radius),Vector2(at.x+radius,at.z+radius),Vector2(at.x-radius,at.z+radius)])
			if not Geometry2D.intersect_polygons(square,plan.crown).is_empty(): continue
		var roof := 10.65 if on_crown else 9.75
		at.y = roof+.03
		_tank(at,float(entry[0])>.5,float(entry[2]))

func _closed_shell(st: SurfaceTool,outline: PackedVector2Array,bottom: float,top: float,origin: Vector3,plan: Dictionary,tile: Vector2i) -> void:
	# Wall color belongs to the solid shell itself. A detached vertical overlay
	# left an uncovered rim between its top and the old inset roof.
	var geometry: Dictionary = city._extrusion_geometry(_clockwise(outline),bottom,top)
	for i in range(geometry.normals.size()):
		var normal: Vector3 = geometry.normals[i]
		if absf(normal.y)<.5: continue
		for j in range(3):
			st.set_color(Color.WHITE)
			st.set_normal(normal)
			st.add_vertex(Vector3(geometry.vertices[i*3+j])-origin)
	if not city.map_collision.has(tile): city.map_collision[tile] = []
	city.map_collision[tile].append_array(Array(geometry.vertices))
	var noise := FastNoiseLite.new()
	noise.seed = 113
	noise.frequency = .83
	for face in _faces(outline):
		var n: Vector3 = face.normal
		var decorated := n.dot(Vector3(plan.face.normal))>.95 or n.dot(Vector3(plan.monte.normal))>.95
		var w: float = Vector3(face.a).distance_to(face.b)
		var nx := maxi(2,ceili(w/.75)) if decorated else 1
		var ny := maxi(2,ceili((top-bottom)/.55)) if decorated else 1
		var offsets := [Vector2(0,0),Vector2(1,1),Vector2(1,0),Vector2(0,0),Vector2(0,1),Vector2(1,1)]
		if Vector3.UP.cross(Vector3(face.b)-Vector3(face.a)).dot(n)>0.0:
			offsets = [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]
		for x in range(nx):
			for y in range(ny):
				for offset in offsets:
					var u: float = (float(x)+offset.x)/nx
					var h := lerpf(bottom,top,(float(y)+offset.y)/ny)
					var p: Vector3 = Vector3(face.a).lerp(face.b,u)+Vector3.UP*h
					var patch := .5+.5*noise.get_noise_2d(u*w*1.3,h*1.1)
					var roof := 10.65 if top<10.0 and Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),plan.crown) else top
					var rim := exp(-(roof-h)*2.5)
					var shade := .97-.12*patch-.40*rim*smoothstep(.28,.65,patch)
					shade -= .12*pow(patch,3.0)
					st.set_color(Color(shade,shade*.995,shade*.975) if decorated else Color.WHITE)
					st.set_normal(n)
					st.add_vertex(p-origin)

func _traditional_front(face: Dictionary,lo: float,hi: float,top: float,back: float,bays: int) -> void:
	var n: Vector3 = face.normal
	# A real recessed corridor with separate doors; its rear is never a single
	# black billboard spanning the whole facade.
	_span(face,lo+.015,hi-.015,2.0,4.0,back+.12,.16,materials.gray)
	_span(face,lo+.015,hi-.015,.55,1.1,back-.015,.10,materials.blue)
	_span(face,lo+.01,hi-.01,4.08,.30,.39,.75,materials.gray)
	_span(face,lo+.01,hi-.01,top-.08,.20,.13,.24,materials.cream)
	_span(face,lo+.01,hi-.01,4.37,.12,.12,.20,materials.cream)
	for i in range(bays):
		var f := lerpf(lo,hi,(float(i)+.5)/bays)
		var at: Vector3 = Vector3(face.a).lerp(face.b,f)
		_window(at-n*(back-.11)+Vector3.UP*1.60,n,1.10,2.9,false,true)
		_window(at+Vector3.UP*5.92,n,1.06,2.02,false,true)
		_span(face,f-.06,f+.06,7.08,.16,.13,.22,materials.gray)
	var end_margin := .60/Vector3(face.a).distance_to(face.b)
	for i in range(bays+1):
		var f := lerpf(lo+end_margin,hi-end_margin,float(i)/bays)
		_column(Vector3(face.a).lerp(face.b,f)-n*.48,4.05,true,n)

func _portal(plan: Dictionary) -> void:
	var face: Dictionary = plan.monte
	var n: Vector3 = face.normal
	var tile := Vector2i(floori(poly[0].x/96.0),floori(poly[0].y/96.0))
	for strip in plan.portal_beam: _extrude(strip,3.82,4.42,materials.blue,tile)
	_span(face,.045,.525,2.0,4.0,2.29,.17,materials.porch)
	for f in [.13,.34,.49]:
		var p: Vector3 = Vector3(face.a).lerp(face.b,f)
		_window(p-n*2.12+Vector3.UP*1.67,n,1.15,2.95,false,true)
	for f in [.14,.49]: _column(Vector3(face.a).lerp(face.b,f)-n*.34,4.05,false,n)
	# Wrap the blue cornice and one round support around the actual chamfer.
	for edge in _faces(poly):
		if Vector3(edge.mid).x>-389.5 or Vector3(edge.normal).x>-.2: continue
		if Vector3(edge.normal).dot(n)>.9: continue
		if Vector3(edge.a).distance_to(edge.b)>3.0:
			_column(Vector3(edge.mid)-Vector3(edge.normal)*.34,4.05,false,edge.normal)
	var front: Dictionary = plan.face
	var front_n: Vector3 = front.normal
	_span(front,.77,.97,2.05,4.10,3.03,.16,materials.porch)
	_window(Vector3(front.a).lerp(front.b,.875)-front_n*2.90+Vector3.UP*1.64,front_n,1.48,3.10,false,true)
	# The junction-facing rear wall has its own entrances. Doors placed only
	# on Monte disappear behind this return when viewed from the reference.
	for rear in _faces(plan.lower):
		if Vector3(rear.normal).dot(Vector3.LEFT)<.99: continue
		if Vector3(rear.a).distance_to(rear.b)<2.5: continue
		for f in [.27,.73]:
			_window(Vector3(rear.a).lerp(rear.b,f)+Vector3.UP*1.53,rear.normal,1.05,2.96,false,true)
		_box(Vector3(rear.mid)+Vector3.UP*2.60-Vector3(rear.normal)*.19,rear.normal,.34,.50,.025,materials.cream,false,true)
	# Poster/notice beside the corner entrance.
	var poster: Vector3 = Vector3(face.a).lerp(face.b,.16)-n*2.12+Vector3.UP*2.36
	_box(poster,n,.42,.62,.025,materials.cream,false,true)

func _green_shop(plan: Dictionary) -> void:
	var face: Dictionary = plan.face
	var n: Vector3 = face.normal
	var at: Vector3 = Vector3(face.a).lerp(face.b,.46)
	var t := (Vector3(face.b)-Vector3(face.a)).normalized()
	_span(face,.015,.205,2.10,4.20,.115,.20,materials.green)
	_span(face,.715,.765,2.10,4.20,.115,.20,materials.green)
	_span(face,.015,.765,4.11,.43,.115,.20,materials.green)
	_span(face,.215,.705,4.33,.18,.94,1.88,materials.green)
	_span(face,.215,.705,1.86,3.72,.99,.16,materials.green)
	_window(at-n*.80+Vector3.UP*1.60,n,4.25,1.82,true)
	_box(at-n*.80+Vector3.UP*.49,n,4.45,.98,.13,materials.gray)
	_box(at-n*.13+Vector3.UP*3.94,n,6.15,.62,.22,materials.green)
	_awning(at+Vector3.UP*2.65,n,5.95)
	_brick_span(face,.025,.18)
	_brick_span(face,.715,.77)
	# The brick pier separating the corner shop from the green stall.
	var pier: Vector3 = Vector3(face.a).lerp(face.b,.765)-n*.17
	_box(pier+Vector3.UP*1.99,n,.67,3.98,.30,materials.brick)
	for slot in [[.34,3.66,.56,.38],[.48,3.67,.29,.51]]:
		var p: Vector3 = Vector3(face.a).lerp(face.b,float(slot[0]))-n*.04+Vector3.UP*float(slot[1])
		_box(p,n,float(slot[2]),float(slot[3]),.065,materials.dark)
	# Offset small roof box/duct like the reference, rather than a row of vents.
	_box(at-t*1.35-n*1.05+Vector3.UP*3.37,n,.77,.30,.66,materials.green)
	_tank(Vector3(face.a).lerp(face.b,.38)-n*1.13+Vector3.UP*4.44,true,.97)
	_tank(Vector3(face.a).lerp(face.b,.16)-n*1.14+Vector3.UP*4.40,false,.82)

func _kiosk(plan: Dictionary) -> void:
	var face: Dictionary = plan.face
	var n: Vector3 = face.normal
	var t := (Vector3(face.b)-Vector3(face.a)).normalized()
	var at: Vector3 = Vector3(face.a).lerp(face.b,.66)
	_window(at-n*.35+Vector3.UP*1.68,n,2.80,1.75,false)
	# White projecting canopy, two posts, counter and colored paper panels.
	_box(at-n*.78+Vector3.UP*2.94,n,3.48,.29,1.34,materials.cream)
	for side in [-1.0,1.0]: _box(at+t*side*1.51-n*.29+Vector3.UP*1.43,n,.17,2.80,.29,materials.cream)
	_box(at-n*.30+Vector3.UP*.53,n,2.92,1.06,.30,materials.cream)
	for i in range(4):
		_box(at+t*(-1.02+.69*i)-n*.135+Vector3.UP*.55,n,.56,.62,.025,materials.blue if i%2==0 else materials.gray,false,true)
	_box(at-n*.135+Vector3.UP*.55,n,.51,.20,.026,materials.blue,false,true)
	_brick_span(face,.02,.38)
	_brick_span(face,.84,.975)
	# Narrow separate doorway and small barred vent to its left.
	_window(Vector3(face.a).lerp(face.b,.18)+Vector3.UP*1.28,n,.88,2.52,false)
	_window(Vector3(face.a).lerp(face.b,.35)+Vector3.UP*2.12,n,.66,.74,true)
	_box(Vector3(face.a).lerp(face.b,.18)-n*.16+Vector3.UP*2.63,n,1.35,.11,.74,materials.brick)

func build(fp: Dictionary,tile: Vector2i) -> Dictionary:
	var plan := make_plan(city,fp)
	if plan.is_empty(): return {}
	poly = plan.poly
	parts = Batch.new()
	parts.city = city
	_mat("green","#83c45d","tejas_green")
	_mat("gray","#b7b3a1","tejas_gray")
	_mat("brick","#945b44","brick")
	_mat("blue","#315667","historic_plaster")
	_mat("dark","#30352f")
	_mat("cream","#c6c5b5")
	_mat("porch","#79766a")
	var skin := _mat("wallskin","#b7b3a1")
	skin.vertex_color_use_as_albedo = true
	var column_material := _mat("column","#ffffff")
	column_material.vertex_color_use_as_albedo = true
	var role: String = plan.role
	if role=="corner":
		if not _extrude(plan.lower_core,0,4.25,materials.porch,tile): return {}
		_extrude(plan.roof_core,3.78,4.38,materials.gray,tile)
		_main_upper(plan,tile)
		if _valid(plan.traditional): _extrude(plan.traditional_core,4.25,7.85,materials.gray,tile)
		_traditional_front(plan.monte,.53,.98,7.85,2.15,2)
		_portal(plan)
		_green_shop(plan)
	elif role=="high":
		if not _extrude(plan.lower_core,0,4.15,materials.gray,tile): return {}
		_extrude(plan.upper_core,4.15,7.65,materials.gray,tile)
		_traditional_front(plan.face,.025,.975,7.65,1.80,2)
	else:
		if not _extrude(plan.lower_core,0,3.30,materials.green,tile): return {}
		_extrude(plan.lower,3.30,3.43,materials.green,tile)
		_kiosk(plan)
	parts.flush()
	plan.boxes = boxes
	plan.tanks = tanks
	plan.columns = columns
	return plan
