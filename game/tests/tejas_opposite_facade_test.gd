extends SceneTree
# Geometry/serialization audit for the three photo-matched opposite lots.
# No gameplay checkpoint is opened or written. Headless checks colors/cache;
# a real renderer additionally validates the complete MultiMesh awning hull.
const World = preload("res://cuba_world.gd")
const Facades = preload("res://real_facades.gd")
const Opposite = preload("res://tejas_opposite_facade.gd")
const IDS := ["397336695","668462303","668462304"]
var failures := 0
var checks := 0

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL opposite Tejas: ",label)

func area(poly: PackedVector2Array) -> float:
	if poly.size()<3: return 0.0
	var value := 0.0
	var anchor := poly[0]
	# Scalar, translated shoelace avoids float32 Vector2.cross cancellation
	# at city coordinates around 400m, where a zero-width sliver read .0078m².
	for i in range(poly.size()):
		var next := poly[(i+1)%poly.size()]
		value += (float(poly[i].x)-anchor.x)*(float(next.y)-anchor.y)-(float(poly[i].y)-anchor.y)*(float(next.x)-anchor.x)
	return absf(value)*.5

func area_sum(pieces: Array) -> float:
	var value := 0.0
	for poly in pieces: value += area(poly)
	return value

func valid_poly(poly: PackedVector2Array) -> bool:
	if poly.size()<3 or area(poly)<.01: return false
	for p in poly:
		if not p.is_finite(): return false
	return not Geometry2D.triangulate_polygon(poly).is_empty()

func _colliders(world) -> Array:
	var result: Array = []
	for body in world.get_children():
		if not body is StaticBody3D: continue
		for child in body.get_children():
			if not child is CollisionShape3D: continue
			if child.shape is BoxShape3D or child.shape is CylinderShape3D:
				result.append({"transform":body.transform*child.transform,"shape":child.shape})
	return result

func _clear_of_columns(point: Vector3,colliders: Array) -> bool:
	for record in colliders:
		var transform: Transform3D = record.transform
		var local: Vector3 = transform.affine_inverse()*point
		var distance := 0.0
		if record.shape is BoxShape3D:
			var half: Vector3 = record.shape.size*.5
			if transform.origin.y-half.y>1.7: continue
			distance = Vector2(maxf(0,absf(local.x)-half.x),maxf(0,absf(local.z)-half.z)).length()
		else:
			if transform.origin.y-float(record.shape.height)*.5>1.7: continue
			distance = Vector2(local.x,local.z).length()-float(record.shape.radius)
		if distance<.28: return false
	return true

func _walking_band(plan: Dictionary,colliders: Array) -> bool:
	var poly: PackedVector2Array = plan.poly
	var lower: PackedVector2Array = plan.lower
	var cap: Dictionary = plan.get("cap",{})
	var cap_limit := -INF
	if not cap.is_empty():
		for p in lower:
			cap_limit = maxf(cap_limit,(Vector3(p.x,0,p.y)-Vector3(cap.mid)).dot(Vector3(cap.normal)))
	# Find a contiguous 1.2m-long x .9m-wide band within the actual porch cut.
	# Pillars additionally need to clear the player's .28m horizontal radius.
	for face in plan.faces:
		var a: Vector3 = face.a
		var b: Vector3 = face.b
		var normal: Vector3 = face.normal
		var tangent := (b-a).normalized()
		var width := a.distance_to(b)
		for step in range(maxi(0,floori((width-1.2)/.35))):
			for depth_step in range(15):
				var center: Vector3 = a+tangent*(.6+step*.35)-normal*(.55+depth_step*.25)
				var okay := true
				for along in [-.6,0.0,.6]:
					for across in [-.45,0.0,.45]:
						var point: Vector3 = center+tangent*float(along)+normal*float(across)
						var flat := Vector2(point.x,point.z)
						if not Geometry2D.is_point_in_polygon(flat,poly) or Geometry2D.is_point_in_polygon(flat,lower) or not _clear_of_columns(point,colliders): okay = false
						if not Geometry2D.is_point_in_polygon(flat,plan.roof_core): okay = false
						# An awning alcove must not accidentally stand in for the
						# actual blue corner arcade after the second recess is added.
						if not cap.is_empty() and (point-Vector3(cap.mid)).dot(Vector3(cap.normal))<=cap_limit+.01: okay = false
				if okay:
					print("OPPOSITE TEJAS PORTAL | walking band=1.2x0.9 | center=",center)
					return true
	return false

func _load_visible_details(world,focus: Vector3) -> int:
	world._detail_stream_update(focus)
	var loaded := 0
	# The production _process drains this queue within its frame budget.
	# This synchronous headless audit uses the identical batch constructor.
	for key in world.detail_stream_pending:
		var entry: Dictionary = world.detail_stream_tiles[key]
		while int(entry.next)<entry.items.size():
			entry.nodes.append(world._create_city_box_batch(entry.items[int(entry.next)]))
			entry.next = int(entry.next)+1
			loaded += 1
	world.detail_stream_pending.clear()
	for key in world.detail_stream_tiles:
		var entry: Dictionary = world.detail_stream_tiles[key]
		var center: Vector3 = entry.center
		if Vector2(center.x-focus.x,center.z-focus.z).length()<=world.DETAIL_LOAD_RADIUS:
			check(int(entry.next)==entry.items.size(),"all near detail batches activated")
	return loaded

func _box_counts(world) -> Dictionary:
	var counts: Dictionary = {}
	for key in world.box_groups: counts[key] = world.box_groups[key].transforms.size()
	return counts

func _new_boxes(world,before: Dictionary) -> Array:
	var boxes: Array = []
	for key in world.box_groups:
		var item: Dictionary = world.box_groups[key]
		for i in range(int(before.get(key,0)),item.transforms.size()):
			var transform: Transform3D = item.transforms[i]
			transform.origin += Vector3(item.origin)
			boxes.append({"transform":transform,"material":item.material,"detail":item.detail,"color":item.get("colors",[])[i] if item.get("colors",[]).size()==item.transforms.size() else Color.WHITE})
	return boxes

func _polygon_gap(a: PackedVector2Array,b: PackedVector2Array) -> float:
	if not Geometry2D.intersect_polygons(a,b).is_empty(): return 0.0
	var gap := INF
	for point in a:
		for i in range(b.size()): gap = minf(gap,point.distance_to(Geometry2D.get_closest_point_to_segment(point,b[i],b[(i+1)%b.size()])))
	for point in b:
		for i in range(a.size()): gap = minf(gap,point.distance_to(Geometry2D.get_closest_point_to_segment(point,a[i],a[(i+1)%a.size()])))
	return gap

func _point_covered(point: Vector2,poly: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(point,poly): return true
	for i in range(poly.size()):
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point,poly[i],poly[(i+1)%poly.size()]))<.002: return true
	return false

func _box_material_named(world,box: Dictionary,name: String) -> bool:
	var base: StandardMaterial3D = world.mats.get(name)
	if base==null: return false
	var authored: StandardMaterial3D = world._textured(base,Vector3.ZERO)
	var paint: Dictionary = world._palette_paint(authored)
	return box.material==paint.material and Color(box.get("color",Color.WHITE)).is_equal_approx(paint.color)

func _material_named(world,material: Material,name: String) -> bool:
	var base: Material = world.mats.get(name)
	if material==base: return true
	if base==null: return false
	for key in world.havana_textures.materials:
		if world.havana_textures.materials[key]==material and String(key).get_slice(":",0)==str(base.get_instance_id()): return true
	return false

func _assembly_checks(world,plans: Dictionary,boxes_by_id: Dictionary,colliders: Array) -> void:
	var main: Dictionary = plans[IDS[0]]
	var strips: Array = main.portal_beam
	check(strips.size()==1,"blue portal frieze is one connected polygon instead of separated boxes")
	if strips.size()!=1: return
	var beam: PackedVector2Array = strips[0]
	check(valid_poly(beam),"continuous portal band triangulates")
	check(area_sum(Geometry2D.clip_polygons(beam,main.poly))<.003,"continuous portal band remains inside source lot")
	var front: Dictionary = main.face
	var monte: Dictionary = main.monte
	var path: Array[Vector3] = [Vector3(monte.a).lerp(monte.b,.55),monte.a,Vector3(main.poly[5].x,0,main.poly[5].y),front.b,Vector3(front.a).lerp(front.b,.765)]
	for i in range(path.size()-1):
		for t in [0.0,.25,.5,.75,1.0]:
			var point := path[i].lerp(path[i+1],float(t))
			check(_point_covered(Vector2(point.x,point.z),beam),"blue band covers every bend without the former .215m/.372m white joints")
	var bottom_area := 0.0
	var top_area := 0.0
	for vertices in world.map_collision.values():
		for i in range(0,vertices.size(),3):
			var a: Vector3 = vertices[i]
			var b: Vector3 = vertices[i+1]
			var c: Vector3 = vertices[i+2]
			var triangle := PackedVector2Array([Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z)])
			if absf(a.y-3.82)<.0001 and absf(b.y-3.82)<.0001 and absf(c.y-3.82)<.0001: bottom_area += area(triangle)
			if absf(a.y-4.42)<.0001 and absf(b.y-4.42)<.0001 and absf(c.y-4.42)<.0001: top_area += area(triangle)
	check(absf(bottom_area-area(beam))<.003 and absf(top_area-area(beam))<.003,"actual portal extrusion caps cover the complete continuous band")
	var blue_contacts := 0
	var neighbor_columns := 0
	var min_vertical_overlap := INF
	for column in colliders:
		var at: Vector3 = column.transform.origin
		var point := Vector2(at.x,at.z)
		if Geometry2D.is_point_in_polygon(point,plans[IDS[1]].poly): neighbor_columns += 1
		var top: float = at.y+column.shape.height*.5
		var overlap := -INF
		if _point_covered(point,beam):
			blue_contacts += 1
			overlap = top-3.82
		else:
			for boxes in boxes_by_id.values():
				for box in boxes:
					if not _box_material_named(world,box,"opposite_tejas_gray"): continue
					var transform: Transform3D = box.transform
					var size := transform.basis.get_scale()
					if transform.origin.y<3.8 or transform.origin.y>4.2: continue
					var local: Vector3 = transform.affine_inverse()*Vector3(at.x,transform.origin.y,at.z)
					if absf(local.x)>.501 or absf(local.z)>.501: continue
					overlap = maxf(overlap,top-(transform.origin.y-size.y*.5))
		min_vertical_overlap = minf(min_vertical_overlap,overlap)
		check(overlap>=.099,"column capital center bears beneath its actual frieze with at least .10m vertical overlap")
	check(blue_contacts>=3,"continuous blue band bears on the corner's round columns")
	check(neighbor_columns>=3,"traditional neighbor retains all three columns instead of rejecting both ends")
	print("OPPOSITE TEJAS ASSEMBLY | connected_bands=",strips.size()," | blue_cap_contacts=",blue_contacts," | neighbor_columns=",neighbor_columns," | min_vertical_overlap=",min_vertical_overlap)

func _column_mesh_checks(world,plans: Dictionary,colliders: Array) -> void:
	var material := world.mats.get("opposite_tejas_column") as StandardMaterial3D
	check(material!=null and material.vertex_color_use_as_albedo,"assembled column material preserves painted geometry colors")
	var body: Color = world.mats["opposite_tejas_gray"].albedo_color
	var count := 0
	var meshes := 0
	for node in world.get_children():
		if not node is MultiMeshInstance3D or node.material_override!=material: continue
		meshes += 1
		var base_min := INF
		var base_max := -INF
		var shaft_min := INF
		var shaft_max := -INF
		var base_points := PackedVector3Array()
		for surface in range(node.multimesh.mesh.get_surface_count()):
			var arrays: Array = node.multimesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			check(colors.size()==vertices.size(),"one column mesh contains colors for both plinth and shaft")
			for i in range(vertices.size()):
				if colors[i].is_equal_approx(body):
					shaft_min = minf(shaft_min,vertices[i].y)
					shaft_max = maxf(shaft_max,vertices[i].y)
				else:
					base_min = minf(base_min,vertices[i].y)
					base_max = maxf(base_max,vertices[i].y)
					base_points.append(vertices[i])
		check(absf(base_min)<.001 and absf(base_max-.80)<.001,"painted plinth is one full-height .80m base")
		check(shaft_min>=.70 and shaft_min<=base_max-.039,"shaft begins inside the plinth with at least .04m overlap and no protruding ground ring")
		check(shaft_max>=4.04,"unified shaft reaches its bearing capital")
		count += node.multimesh.instance_count
		if DisplayServer.get_name()=="headless": continue
		for copy in range(node.multimesh.instance_count):
			var transform: Transform3D = node.transform*node.multimesh.get_instance_transform(copy)
			var projected := PackedVector2Array()
			for vertex in base_points:
				var point: Vector3 = transform*vertex
				projected.append(Vector2(point.x,point.z))
			var footprint := Geometry2D.convex_hull(projected)
			if footprint.size()>1 and footprint[0].is_equal_approx(footprint[-1]): footprint.remove_at(footprint.size()-1)
			var supported := false
			for plan in plans.values():
				if Geometry2D.is_point_in_polygon(Vector2(transform.origin.x,transform.origin.z),plan.poly): supported = area_sum(Geometry2D.clip_polygons(footprint,plan.poly))<.003
			check(supported,"actual rotated plinth footprint remains in its own source lot")
			var aligned := false
			for column in colliders:
				var center: Vector3 = column.transform.origin
				if Vector2(center.x,center.z).distance_to(Vector2(transform.origin.x,transform.origin.z))<.002: aligned = true
			check(aligned,"unified visual column aligns with its physical support")
	check(meshes>=2 and count==colliders.size(),"every physical column has one assembled visual instance")
	print("OPPOSITE TEJAS COLUMNS | assembled_instances=",count," | meshes=",meshes," | transform_footprints=",DisplayServer.get_name()!="headless")

func _projection_interval(box: Dictionary,axis: Vector3) -> Vector2:
	var transform: Transform3D = box.transform
	var radius := (absf(axis.dot(transform.basis.x))+absf(axis.dot(transform.basis.y))+absf(axis.dot(transform.basis.z)))*.5
	var center := axis.dot(transform.origin)
	return Vector2(center-radius,center+radius)

func _return_door_checks(world,plan: Dictionary,boxes: Array) -> void:
	var panes: Array = []
	var frames: Array = []
	var walls: Array = []
	for box in boxes:
		var transform: Transform3D = box.transform
		var size := transform.basis.get_scale()
		if _box_material_named(world,box,"opposite_tejas_dark") and absf(size.x-1.48)<.01 and absf(size.y-3.10)<.01: panes.append(box)
		if _box_material_named(world,box,"opposite_tejas_cream") and absf(size.x-1.60)<.01 and absf(size.y-3.22)<.01: frames.append(box)
		if _box_material_named(world,box,"opposite_tejas_porch") and absf(size.y-4.10)<.01 and absf(transform.origin.y-2.05)<.01: walls.append(box)
	check(panes.size()==1 and frames.size()==1 and walls.size()==1,"return entrance has an actual pane, frame and rear wall")
	if panes.size()!=1 or frames.size()!=1 or walls.size()!=1: return
	var n: Vector3 = plan.face.normal
	var pane := _projection_interval(panes[0],n)
	var frame := _projection_interval(frames[0],n)
	var wall := _projection_interval(walls[0],n)
	var frame_wall_overlap := minf(frame.y,wall.y)-maxf(frame.x,wall.x)
	var exposed_gap := pane.x-wall.y
	check(frame_wall_overlap>=.01,"return door frame physically intersects the rear wall instead of floating in the corridor")
	check(exposed_gap>=-.002 and exposed_gap<=.04,"return door pane is exposed directly in front of its supporting wall")
	var wall_transform: Transform3D = walls[0].transform
	var frame_transform: Transform3D = frames[0].transform
	var local: Vector3 = wall_transform.affine_inverse()*frame_transform.origin
	var frame_local := wall_transform.basis.inverse()*frame_transform.basis
	var half_x := (absf(frame_local.x.x)+absf(frame_local.y.x)+absf(frame_local.z.x))*.5
	var half_y := (absf(frame_local.x.y)+absf(frame_local.y.y)+absf(frame_local.z.y))*.5
	check(absf(local.x)+half_x<=.501 and absf(local.y)+half_y<=.501,"rear wall supports the complete door frame width and height")
	print("OPPOSITE TEJAS RETURN DOOR | frame_wall_overlap=",frame_wall_overlap," | exposed_pane_gap=",exposed_gap)

func _photo_geometry_checks(world,plans: Dictionary,boxes_by_id: Dictionary,colliders: Array) -> void:
	var main: Dictionary = plans[IDS[0]]
	var traditional: Dictionary = plans[IDS[1]]
	var green: Dictionary = plans[IDS[2]]
	check(is_equal_approx(main.height,10.65) and is_equal_approx(traditional.height,7.65),"main gray mass rises above the two-storey traditional neighbor")
	check(is_equal_approx(green.height,green.ground) and green.upper.is_empty(),"green kiosk stays single-storey")
	check(valid_poly(main.crown) and area(main.crown)<area(main.upper)*.9,"main gray roof has a distinct partial raised crown")
	check(area_sum(Geometry2D.clip_polygons(main.crown,main.upper))<.003,"raised crown remains inside upper mass")
	check(valid_poly(main.traditional) and area(main.traditional)<area(main.poly)*.4,"corner has a bounded traditional Monte wing")
	check(area(main.upper)<area(main.poly)*.85,"gray upper mass is set back from the green shop and arcade")
	var traditional_core: PackedVector2Array = main.traditional_core
	var upper_core: PackedVector2Array = main.upper_core
	check(area_sum(Geometry2D.intersect_polygons(traditional_core,upper_core))>.01,"traditional wing physically overlaps the main core instead of leaving an inset gap")
	var ground_joint := _polygon_gap(main.lower_core,traditional.lower_core)
	# Audit the street-facing traditional wing itself. A separate rear/upper
	# mass can touch 303 while the visible wing still has a .229m trench.
	var upper_joint := _polygon_gap(main.traditional_core,traditional.upper_core)
	check(ground_joint<.003,"397 and 303 retain their shared ground party wall without a shrink gap")
	check(upper_joint<.003,"397 traditional wing directly meets 303 upper mass without the former .229m trench")
	var small_windows := 0
	var heights: Dictionary = {}
	var traditional_windows := 0
	for box in boxes_by_id[IDS[0]]:
		if not _box_material_named(world,box,"opposite_tejas_dark"): continue
		var transform: Transform3D = box.transform
		var size := transform.basis.get_scale()
		if transform.origin.y>5.0 and size.x<=1.20 and size.y<=1.25 and size.z<.06:
			small_windows += 1
			heights[snappedf(transform.origin.y,.01)] = true
	check(small_windows>=4 and small_windows<=10,"main gray wall has few small openings, not a repeated window grid")
	check(heights.size()>=3,"main gray openings are vertically offset")
	for box in boxes_by_id[IDS[1]]:
		if not _box_material_named(world,box,"opposite_tejas_dark"): continue
		var transform: Transform3D = box.transform
		var size := transform.basis.get_scale()
		if transform.origin.y>5.0 and size.y>1.8 and size.x<1.3: traditional_windows += 1
	check(traditional_windows>=2 and traditional_windows<=3,"traditional neighbor has a few tall upper windows")
	check(colliders.size()>=6,"arcades have actual bounded structural supports")
	for record in colliders:
		check(record.shape is CylinderShape3D,"porch supports use round structural columns")
		if record.shape is CylinderShape3D: check(record.shape.radius<=.31 and record.shape.height>=3.5,"round porch columns stay slender and full-height")
	var kiosk_panes := 0
	var kiosk_core: PackedVector2Array = green.lower_core
	for box in boxes_by_id[IDS[2]]:
		if not _box_material_named(world,box,"opposite_tejas_dark"): continue
		var transform: Transform3D = box.transform
		var size := transform.basis.get_scale()
		if size.x<2.5 or size.y<1.5: continue
		kiosk_panes += 1
		var target := Vector2(transform.origin.x,transform.origin.z)
		check(not Geometry2D.is_point_in_polygon(target,kiosk_core),"kiosk dark pane is outside the green structural core")
		# Oblique reference camera previously saw only the notch's green side
		# wall when the dark pane was placed 1.45m inside the shop.
		for i in range(kiosk_core.size()):
			check(Geometry2D.segment_intersects_segment(Vector2(-412,407),target,kiosk_core[i],kiosk_core[(i+1)%kiosk_core.size()])==null,"kiosk pane clears green walls from the reference approach")
	check(kiosk_panes==1,"white kiosk contains a real dark opening")
	print("OPPOSITE TEJAS PHOTO GEOMETRY | small_gray_windows=",small_windows," | varied_heights=",heights.size()," | traditional_tall_windows=",traditional_windows," | kiosk_panes=",kiosk_panes," | party_wall_gaps=",ground_joint,",",upper_joint)

func _tank_roof_checks(world,plans: Dictionary) -> void:
	if DisplayServer.get_name()=="headless":
		print("OPPOSITE TEJAS TANKS | SKIP roof transforms: dummy MultiMesh requires real renderer")
		return
	var main: Dictionary = plans[IDS[0]]
	var crown: PackedVector2Array = main.crown_core
	var upper: PackedVector2Array = main.upper_core
	var checked := 0
	for node in world.get_children():
		if not node is MultiMeshInstance3D: continue
		var bounds: AABB = node.multimesh.mesh.get_aabb()
		if absf(bounds.size.y-1.0)>.02 or bounds.position.y<-.01 or bounds.size.x>.99 or bounds.size.x<.90: continue
		for copy in range(node.multimesh.instance_count):
			var transform: Transform3D = node.transform*node.multimesh.get_instance_transform(copy)
			if transform.origin.y<9.0: continue
			checked += 1
			var projected := PackedVector2Array()
			var radius := .48/cos(PI/16)
			for i in range(16):
				var point: Vector3 = transform*Vector3(cos(i*TAU/16)*radius,0,sin(i*TAU/16)*radius)
				projected.append(Vector2(point.x,point.z))
			var raised := transform.origin.y>10.0
			var roof: PackedVector2Array = crown if raised else upper
			var unsupported := area_sum(Geometry2D.clip_polygons(projected,roof))
			check(unsupported<.003,"whole tank footprint rests on its actual roof tier")
			if not raised: check(area_sum(Geometry2D.intersect_polygons(projected,crown))<.003,"lower roof tank does not intersect raised crown")
			if unsupported>=.003: print("OPPOSITE TEJAS TANK | unsupported=",unsupported," | origin=",transform.origin," | footprint=",projected)
	check(checked>=3,"several high-roof tanks were checked against their complete footprint")
	print("OPPOSITE TEJAS TANKS | roof_fit_checked=",checked)

func _mesh_checks(world) -> Dictionary:
	var batches := 0
	var instances := 0
	var triangles := 0
	var rendered_triangles := 0
	var batch_groups: Dictionary = {}
	for node in world.get_children():
		check(not node is Light3D,"no facade-specific lights")
		var mesh: Mesh
		var copies := 1
		if node is MultiMeshInstance3D:
			mesh = node.multimesh.mesh
			copies = node.multimesh.instance_count
		elif node is MeshInstance3D:
			mesh = node.mesh
		else: continue
		check(mesh!=null and (mesh is ArrayMesh or mesh is PrimitiveMesh),"facade batch uses serializable static mesh")
		if mesh==null: continue
		batches += mesh.get_surface_count()
		instances += copies
		var material := node.material_override as Material
		var material_name := "unassigned"
		for name_value in world.mats:
			if world.mats[name_value]==material: material_name = String(name_value)
		for texture_key in world.havana_textures.materials:
			if world.havana_textures.materials[texture_key]!=material: continue
			var base_id := String(texture_key).get_slice(":",0)
			for name_value in world.mats:
				if str(world.mats[name_value].get_instance_id())==base_id: material_name = String(name_value)
		var group_key := material_name+(" detail" if node.is_in_group("city_detail_batches") else " structural")
		batch_groups[group_key] = int(batch_groups.get(group_key,0))+mesh.get_surface_count()
		for i in range(copies):
			var t: Transform3D = node.multimesh.get_instance_transform(i) if node is MultiMeshInstance3D else node.transform
			check(t.origin.is_finite() and t.basis.x.is_finite() and t.basis.y.is_finite() and t.basis.z.is_finite(),"finite batched transform")
			check(t.basis.determinant()>0,"positive part scale")
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: indices = arrays[Mesh.ARRAY_INDEX]
			check(not vertices.is_empty() and normals.size()==vertices.size(),"mesh positions and normals")
			for i in range(vertices.size()):
				check(vertices[i].is_finite() and normals[i].is_finite(),"finite mesh data")
				check(absf(normals[i].length()-1)<.02,"unit normals")
			var surface_triangles: int = (vertices.size() if indices.is_empty() else indices.size())/3
			triangles += surface_triangles
			rendered_triangles += surface_triangles*copies
	check(batches<30,"bounded local batches including visible details")
	check(instances<500,"bounded static facade parts including visible details")
	return {"batches":batches,"instances":instances,"shared_triangles":triangles,"instanced_triangles":rendered_triangles,"batch_groups":batch_groups}

func _point_key(point: Vector3) -> String:
	return "%d,%d,%d" % [roundi(point.x*10000),roundi(point.y*10000),roundi(point.z*10000)]

func _weld_point(point: Vector3,vertices: Dictionary) -> Vector3:
	# Float32 interpolation can straddle a decimal rounding boundary even
	# when cap and wall positions differ by only a few micrometers.
	var cell := Vector3i(floori(point.x*5000),floori(point.y*5000),floori(point.z*5000))
	for x in range(-1,2):
		for y in range(-1,2):
			for z in range(-1,2):
				var key := cell+Vector3i(x,y,z)
				for candidate in vertices.get(key,[]):
					if point.distance_squared_to(candidate)<.00000004: return candidate
	if not vertices.has(cell): vertices[cell] = []
	vertices[cell].append(point)
	return point

func _edge_add(edges: Dictionary,a: Vector3,b: Vector3,count: int=1,balance: int=1) -> void:
	var first := _point_key(a)
	var second := _point_key(b)
	if first==second: return
	var forward := first<second
	var key := first+"|"+second if forward else second+"|"+first
	if not edges.has(key): edges[key] = {"a":a if forward else b,"b":b if forward else a,"count":0,"balance":0}
	edges[key].count = int(edges[key].count)+count
	edges[key].balance = int(edges[key].balance)+balance*(1 if forward else -1)

func _closed_mesh_checks(mesh: ArrayMesh,label: String,allow_ground: bool) -> Dictionary:
	var edges: Dictionary = {}
	var welded: Dictionary = {}
	var triangles := 0
	var inverted := 0
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: indices = arrays[Mesh.ARRAY_INDEX]
		var count := vertices.size() if indices.is_empty() else indices.size()
		for i in range(0,count,3):
			var ia: int = i if indices.is_empty() else indices[i]
			var ib: int = i+1 if indices.is_empty() else indices[i+1]
			var ic: int = i+2 if indices.is_empty() else indices[i+2]
			var a := vertices[ia]
			var b := vertices[ib]
			var c := vertices[ic]
			var agreement := (b-a).cross(c-a).dot(normals[ia]+normals[ib]+normals[ic])
			triangles += 1
			if agreement>=-.0000001: inverted += 1
			var wa := _weld_point(a,welded)
			var wb := _weld_point(b,welded)
			var wc := _weld_point(c,welded)
			_edge_add(edges,wa,wb)
			_edge_add(edges,wb,wc)
			_edge_add(edges,wc,wa)
	check(inverted==0,label+" has only outward clockwise nondegenerate triangles")
	# Grid wall edges and triangulated caps can use different subdivisions.
	# Split unmatched collinear edges at all candidate endpoints before welding.
	var loose: Array = []
	var points: Dictionary = {}
	for edge in edges.values():
		if int(edge.count)%2==0 and int(edge.balance)==0: continue
		loose.append(edge)
		points[_point_key(edge.a)] = edge.a
		points[_point_key(edge.b)] = edge.b
	var fragments: Dictionary = {}
	for edge in loose:
		var a: Vector3 = edge.a
		var direction: Vector3 = Vector3(edge.b)-a
		var length_squared := direction.length_squared()
		var cuts: Array[float] = [0.0,1.0]
		for value in points.values():
			var point: Vector3 = value
			var t := (point-a).dot(direction)/length_squared
			if t<=.000001 or t>=.999999: continue
			if point.distance_squared_to(a+direction*t)<.00000004: cuts.append(t)
		cuts.sort()
		for i in range(cuts.size()-1):
			if (cuts[i+1]-cuts[i])*sqrt(length_squared)<.00005: continue
			_edge_add(fragments,_weld_point(a+direction*cuts[i],welded),_weld_point(a+direction*cuts[i+1],welded),int(edge.count),int(edge.balance))
	var unsealed := 0
	var ground_edges := 0
	var examples: Array = []
	for edge in fragments.values():
		if int(edge.count)%2==0 and int(edge.balance)==0: continue
		if allow_ground and absf(Vector3(edge.a).y)<.0002 and absf(Vector3(edge.b).y)<.0002:
			ground_edges += 1
			continue
		unsealed += 1
		if examples.size()<4: examples.append({"a":edge.a,"b":edge.b,"count":edge.count,"balance":edge.balance})
	check(unsealed==0,label+" walls and caps seal every above-ground edge")
	if unsealed>0 or inverted>0: print("OPPOSITE TEJAS STRUCTURE FAILURE | ",label," | inverted=",inverted," | unsealed=",unsealed," | examples=",examples)
	return {"triangles":triangles,"inverted":inverted,"unsealed":unsealed,"ground_edges":ground_edges}

func _structure_checks(nodes: Array,descriptors: Array,live_material: Material,label: String,live_column: Material=null) -> void:
	var pending: Array = nodes.duplicate()
	var volumes := 0
	var closed_high := 0
	var closed_columns := 0
	var triangles := 0
	var ground_edges := 0
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		pending.append_array(node.get_children())
		var mesh: Mesh
		var high := false
		var column := false
		if node is MeshInstance3D: mesh = node.mesh
		elif node is MultiMeshInstance3D:
			mesh = node.multimesh.mesh
			high = live_material!=null and node.material_override==live_material
			column = live_column!=null and node.material_override==live_column
			var material_id := int(node.get_meta("compiled_override",-1))
			if material_id>=0 and material_id<descriptors.size():
				high = String(descriptors[material_id].get("key",""))=="opposite_tejas_wallskin"
				column = String(descriptors[material_id].get("key",""))=="opposite_tejas_column"
		else: continue
		if not mesh is ArrayMesh or (node is MultiMeshInstance3D and not high and not column): continue
		volumes += 1
		if high: closed_high += 1
		if column:
			closed_columns += 1
			var palette: Dictionary = {}
			for surface in range(mesh.get_surface_count()):
				var arrays := mesh.surface_get_arrays(surface)
				var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
				check(colors.size()==arrays[Mesh.ARRAY_VERTEX].size(),label+" column cache retains complete vertex paint")
				for color in colors: palette[color.to_html()] = true
			check(palette.size()>=2,label+" column cache retains separate plinth/shaft paint in one mesh")
		var report := _closed_mesh_checks(mesh,label+" volume "+str(volumes),not high and not column)
		triangles += int(report.triangles)
		ground_edges += int(report.ground_edges)
	check(volumes>=3,label+" checks actual structural meshes, not only plan polygons")
	check(closed_high==1,label+" contains one sealed colored high-building mesh")
	check(closed_columns>=2,label+" checks unified closed column styles")
	print("OPPOSITE TEJAS STRUCTURE | ",label," | volumes=",volumes," | closed_high=",closed_high," | closed_column_meshes=",closed_columns," | triangles=",triangles," | allowed_ground_edges=",ground_edges)

func _awning_color_checks(world,descriptors: Array,source_poly: PackedVector2Array) -> void:
	var awning := world.mats.get("opposite_tejas_awning") as StandardMaterial3D
	check(awning!=null and awning.vertex_color_use_as_albedo,"awning uses its mesh stripe colors")
	if awning==null: return
	var colored_meshes := 0
	var palette: Dictionary = {}
	for node in world.get_children():
		if not (node is MeshInstance3D or node is MultiMeshInstance3D): continue
		if node.material_override!=awning: continue
		var mesh: Mesh = node.mesh if node is MeshInstance3D else node.multimesh.mesh
		if mesh==null: continue
		colored_meshes += 1
		var projected := PackedVector2Array()
		# The dummy rendering server returns identity for MultiMesh transforms;
		# geometry containment needs the real renderer, colors/cache do not.
		var dummy_multimesh := node is MultiMeshInstance3D and DisplayServer.get_name()=="headless"
		for i in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(i)
			var colors := PackedColorArray()
			if arrays[Mesh.ARRAY_COLOR] is PackedColorArray: colors = arrays[Mesh.ARRAY_COLOR]
			check(not colors.is_empty() and colors.size()==arrays[Mesh.ARRAY_VERTEX].size(),"awning vertex color array covers every vertex")
			for color in colors: palette[color.to_html()] = true
			if dummy_multimesh: continue
			var copies: int = node.multimesh.instance_count if node is MultiMeshInstance3D else 1
			for copy in range(copies):
				var transform: Transform3D = node.transform*node.multimesh.get_instance_transform(copy) if node is MultiMeshInstance3D else node.transform
				for vertex in arrays[Mesh.ARRAY_VERTEX]:
					var position: Vector3 = transform*vertex
					projected.append(Vector2(position.x,position.z))
		if dummy_multimesh:
			print("OPPOSITE TEJAS AWNING | SKIP projected hull: dummy MultiMesh transforms require real renderer; color/cache checks remain active")
			continue
		# The complete projected hull includes the curved surface and valance,
		# so an in-bounds center alone cannot hide a projecting street obstacle.
		var hull := Geometry2D.convex_hull(projected)
		if hull.size()>1 and hull[0].is_equal_approx(hull[-1]): hull.remove_at(hull.size()-1)
		check(valid_poly(hull),"complete awning has a finite projected footprint")
		var outside_area := area_sum(Geometry2D.clip_polygons(hull,source_poly))
		check(outside_area<.003,"complete curved awning stays inside source lot")
		if outside_area>=.003: print("OPPOSITE TEJAS AWNING | outside=",outside_area," | hull=",hull," | source=",source_poly)
		for protected in world.street_geometry.near(world.street_geometry.protected_index,hull):
			check(area_sum(Geometry2D.intersect_polygons(hull,protected))<.003,"complete curved awning clears protected pavement")
	check(colored_meshes>0 and palette.size()>=2,"awning has at least two visible stripe colors")
	var descriptor_index := -1
	for i in range(descriptors.size()):
		if String(descriptors[i].get("key",""))=="opposite_tejas_awning": descriptor_index = i
	check(descriptor_index>=0,"compiled cache records awning material")
	if descriptor_index<0: return
	var descriptor: Dictionary = descriptors[descriptor_index]
	check(bool(descriptor.get("vertex_color",false)),"compiled descriptor retains vertex-color flag")
	var restored: Array = world._compiled_restore_materials(descriptors)
	check(restored.size()==descriptors.size() and bool(restored[descriptor_index].vertex_color_use_as_albedo),"material restoration retains stripe rendering")
	for i in range(restored.size()): check(bool(restored[i].vertex_color_use_as_albedo)==bool(descriptors[i].get("vertex_color",false)),"all restored materials preserve vertex-color behavior")
	var legacy := descriptor.duplicate(true)
	legacy.erase("vertex_color")
	var legacy_world := World.new()
	var restored_legacy: Array = legacy_world._compiled_restore_materials([legacy])
	check(restored_legacy.size()==1 and not bool(restored_legacy[0].vertex_color_use_as_albedo),"older cache descriptors preserve default uncolored materials")
	legacy_world.free()

func _initialize() -> void:
	var world := World.new()
	if not world.load_map():
		printerr("FAIL opposite Tejas: map unavailable")
		world.free()
		quit(1)
		return
	world._load_map_edits()
	var footprints: Dictionary = {}
	for fp in world.geography.footprints:
		if String(fp.id) in IDS: footprints[String(fp.id)] = fp
	check(footprints.size()==3,"all three identified source lots are present")
	var plans: Dictionary = {}
	var snapshots: Dictionary = {}
	for id in IDS:
		check(Facades.profile(id,"","")=="opposite_tejas","explicit identity "+id)
		if not footprints.has(id): continue
		var fp: Dictionary = footprints[id]
		snapshots[id] = fp.poly.duplicate()
		var plan: Dictionary = Opposite.make_plan(world,fp)
		check(not plan.is_empty(),"plan available "+id)
		if plan.is_empty(): continue
		var schema := true
		for field in ["poly","lower","upper","crown","traditional","lower_core","upper_core","crown_core","traditional_core","roof_core","portal_beam","face","faces","height","ground","role"]:
			check(plan.has(field),"plan field "+field+" "+id)
			if not plan.has(field): schema = false
		if not schema: continue
		plans[id] = plan
		check(fp.poly==snapshots[id],"source polygon remains immutable "+id)
		check(String(plan.role) in ["corner","high","green"],"photo role "+id)
		var height := float(plan.height)
		var ground := float(plan.ground)
		check(not is_inf(height) and not is_nan(height) and not is_inf(ground) and not is_nan(ground) and height>=ground and ground>0,"finite positive heights "+id)
		for field in ["poly","lower","upper","crown","traditional","lower_core","upper_core","crown_core","traditional_core","roof_core"]:
			var poly: PackedVector2Array = plan[field]
			if field in ["upper","crown","traditional","upper_core","crown_core","traditional_core"] and poly.is_empty(): continue
			check(valid_poly(poly),"triangulable "+field+" "+id)
			var expansion := area_sum(Geometry2D.clip_polygons(poly,snapshots[id]))
			check(expansion<.003,"no footprint expansion "+field+" "+id)
			if expansion>=.003: print("OPPOSITE TEJAS CORE EXPANSION | ",id," | ",field," | area=",expansion," | outside=",Geometry2D.clip_polygons(poly,snapshots[id]))
			var overlap := 0.0
			for protected in world.street_geometry.near(world.street_geometry.protected_index,poly): overlap += area_sum(Geometry2D.intersect_polygons(poly,protected))
			check(overlap<.003,"no protected pavement overlap "+field+" "+id)
	var facade := Facades.new()
	facade.city = world
	for id in IDS: facade.selected[id] = "opposite_tejas"
	var boxes_by_id: Dictionary = {}
	for id in IDS:
		if not footprints.has(id): continue
		var fp: Dictionary = footprints[id]
		var tile := Vector2i(floori(Vector3(fp.center).x/96),floori(Vector3(fp.center).z/96))
		var previous_boxes := _box_counts(world)
		check(facade.build(fp,tile),"photo facade builds "+id)
		boxes_by_id[id] = _new_boxes(world,previous_boxes)
		check(fp.poly==snapshots[id],"render leaves source immutable "+id)
	check(world.editable_buildings.size()==3,"only identified lots are replaced")
	for id in world.editable_buildings: check(String(id) in IDS,"unrelated buildings unchanged")
	var colliders := _colliders(world)
	check(colliders.size()<=24,"only bounded structural collisions")
	_photo_geometry_checks(world,plans,boxes_by_id,colliders)
	_assembly_checks(world,plans,boxes_by_id,colliders)
	_return_door_checks(world,plans[IDS[0]],boxes_by_id[IDS[0]])
	for record in colliders:
		var outline := PackedVector2Array()
		var shape = record.shape
		var points: Array[Vector3] = []
		if shape is CylinderShape3D:
			var radius: float = shape.radius/cos(PI/16)
			for i in range(16): points.append(Vector3(cos(i*TAU/16)*radius,0,sin(i*TAU/16)*radius))
		else:
			var half: Vector3 = shape.size*.5
			points = [Vector3(-half.x,0,-half.z),Vector3(half.x,0,-half.z),Vector3(half.x,0,half.z),Vector3(-half.x,0,half.z)]
		for point in points:
			var transformed: Vector3 = record.transform*point
			outline.append(Vector2(transformed.x,transformed.z))
		var remaining: Array = [outline]
		for id in snapshots:
			var next: Array = []
			for piece in remaining: next.append_array(Geometry2D.clip_polygons(piece,snapshots[id]))
			remaining = next
		check(area_sum(remaining)<.003,"support collider stays inside identified lots")
		for protected in world.street_geometry.near(world.street_geometry.protected_index,outline):
			check(area_sum(Geometry2D.intersect_polygons(outline,protected))<.003,"support collider clears protected street and sidewalk")
	for id in plans:
		if String(plans[id].role)=="corner": check(_walking_band(plans[id],colliders),"corner has a free .9m porch band")
	world._flush_city_boxes()
	world._flush_footprints()
	# Production compiles static nodes before enabling streamed details.
	# Keep that list for the serialization test, but measure after activation.
	var nodes: Array = []
	for child in world.get_children(): nodes.append(child)
	var declared_details := 0
	var declared_detail_instances := 0
	for entry in world.detail_stream_tiles.values():
		declared_details += entry.items.size()
		for item in entry.items: declared_detail_instances += item.transforms.size()
	var deferred_loaded := _load_visible_details(world,footprints["397336695"].center)
	check(deferred_loaded==declared_details,"all facade detail lots lie within close-view streaming scope")
	var report := _mesh_checks(world)
	_tank_roof_checks(world,plans)
	report.deferred_batches = declared_details
	report.deferred_instances = declared_detail_instances
	world._compiled_material_table()
	_column_mesh_checks(world,plans,colliders)
	_structure_checks(world.get_children(),world.compiled_materials,world.mats.get("opposite_tejas_wallskin"),"live",world.mats.get("opposite_tejas_column"))
	_awning_color_checks(world,world.compiled_materials,snapshots["397336695"])
	var detail_snapshot: Array = world._compiled_details_snapshot(world.detail_stream_tiles)
	check(detail_snapshot.size()==declared_details,"compiled snapshot retains every deferred detail batch")
	var cached_detail_instances := 0
	for item in detail_snapshot:
		cached_detail_instances += item.transforms.size()
		check(int(item.material)>=0 and int(item.material)<world.compiled_materials.size(),"deferred detail material is restorable")
	check(cached_detail_instances==declared_detail_instances,"compiled snapshot retains every deferred part")
	var packed: PackedScene = world._compiled_pack(nodes)
	check(packed!=null,"photo facade supports compiled cache")
	if packed!=null:
		var restored: Node3D = packed.instantiate()
		check(world._compiled_scene_valid(restored,world.compiled_materials.size()),"compiled scene restore validation")
		_structure_checks([restored],world.compiled_materials,null,"cache")
		restored.free()
	print("OPPOSITE TEJAS AUDIT | ",JSON.stringify(report)," | colliders=",colliders.size()," | checks=",checks," | failures=",failures)
	print("Opposite Tejas geometry, pavement, walkable portal and cache: ","PASS" if failures==0 else "FAIL")
	world.free()
	quit(0 if failures==0 else 1)
