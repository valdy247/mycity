extends SceneTree
const World = preload("res://cuba_world.gd")
const Facades = preload("res://real_facades.gd")
const Plan = preload("res://tejas_facade_plan.gd")
var failures := 0

class InvalidArcade extends RefCounted:
	func _street_facing_walls(_poly: PackedVector2Array) -> Array:
		return []
	func _arcade_cut(_poly: PackedVector2Array,_front: Dictionary,_depth: float) -> PackedVector2Array:
		return PackedVector2Array()

func _check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL Tejas: ",message)

func _area_sum(pieces: Array) -> float:
	var area := 0.0
	for piece in pieces: area += absf(Plan.signed_area(piece))
	return area

func _render_checks(world,fp: Dictionary,plan: Dictionary) -> void:
	var facade := Facades.new()
	facade.city = world
	facade.selected = {"360422640":"cafe_tejas"}
	var tile := Vector2i(floori(Vector3(fp.center).x/96.0),floori(Vector3(fp.center).z/96.0))
	_check(facade.build(fp,tile),"actual cafe facade builds")
	_check(world.editable_buildings.keys()==["360422640"],"only identified cafe was rendered")
	_check(absf(float(world.editable_buildings["360422640"].height)-9.4)<.001,"photo height applied")
	var custom_batches := 0
	var triangles := 0
	for node in world.get_children():
		if not node is MultiMeshInstance3D: continue
		custom_batches += 1
		var mesh: Mesh = node.multimesh.mesh
		_check(mesh is ArrayMesh,"shared facade mesh is serializable ArrayMesh")
		for i in range(node.multimesh.instance_count):
			var transform: Transform3D = node.multimesh.get_instance_transform(i)
			_check(transform.origin.is_finite() and transform.basis.x.is_finite() and transform.basis.y.is_finite() and transform.basis.z.is_finite(),"finite batched part transform")
			_check(transform.basis.determinant()>0.0,"positive batched part scale")
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			_check(vertices.size()>0 and vertices.size()==normals.size(),"mesh vertex/normal counts")
			for i in range(vertices.size()):
				_check(vertices[i].is_finite() and normals[i].is_finite(),"finite mesh vertex/normal")
				_check(normals[i].length_squared()>.95 and normals[i].length_squared()<1.05,"unit custom mesh normals")
			for i in range(0,vertices.size(),3):
				var cross := (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i])
				if cross.length_squared()<.0000000001: continue
				triangles += 1
				_check(cross.dot(normals[i]+normals[i+1]+normals[i+2])<0.0,"clockwise Godot winding matches outward mesh normals")
	_check(custom_batches>=4 and custom_batches<=10,"small bounded number of shared facade batches")
	_check(triangles>100 and triangles<2000,"bounded finite shared-mesh triangle count")
	# Test the real pillar colliders, including the large low plinths. A
	# player's 0.28m horizontal radius must fit throughout a 0.9m clear band.
	var colliders: Array = []
	for child in world.get_children():
		if not child is StaticBody3D: continue
		for collider in child.get_children():
			if collider is CollisionShape3D and (collider.shape is BoxShape3D or collider.shape is CylinderShape3D):
				colliders.append({"body":child,"collider":collider})
	_check(not colliders.is_empty() and colliders.size()<40,"structural pillar colliders only")
	for record in colliders:
		var collider: CollisionShape3D = record.collider
		var footprint := PackedVector2Array()
		if collider.shape is CylinderShape3D:
			var radius := float(collider.shape.radius)/cos(PI/16.0)
			for i in range(16):
				var at := Vector3(cos(TAU*float(i)/16.0)*radius,0,sin(TAU*float(i)/16.0)*radius)
				var p: Vector3 = Vector3(record.body.position)+collider.transform*at
				footprint.append(Vector2(p.x,p.z))
		else:
			var half: Vector3 = collider.shape.size*.5
			for at in [Vector3(-half.x,0,-half.z),Vector3(half.x,0,-half.z),Vector3(half.x,0,half.z),Vector3(-half.x,0,half.z)]:
				var p: Vector3 = Vector3(record.body.position)+collider.transform*at
				footprint.append(Vector2(p.x,p.z))
		var outside := _area_sum(Geometry2D.clip_polygons(footprint,fp.poly))
		_check(outside<.002,"pillar collision stays inside original safe footprint | outside="+str(outside)+" | center="+str(Vector3(record.body.position)+collider.position))
		for protected in world.street_geometry.near(world.street_geometry.protected_index,footprint):
			_check(_area_sum(Geometry2D.intersect_polygons(footprint,protected))<.002,"pillar collision does not enter protected road/sidewalk")
	for wall in plan.faces:
		for i in range(13):
			var p := Vector3(wall.a).lerp(wall.b,.12+float(i)*.063)
			for depth in [1.0,1.45,1.9]:
				var point: Vector3 = p-Vector3(wall.normal)*float(depth)
				for record in colliders:
					var collider: CollisionShape3D = record.collider
					var local: Vector3 = collider.transform.affine_inverse()*(point-Vector3(record.body.position))
					var distance := 0.0
					if collider.shape is CylinderShape3D:
						distance = Vector2(local.x,local.z).length()-float(collider.shape.radius)
					else:
						var half: Vector3 = collider.shape.size*.5
						distance = Vector2(maxf(0.0,absf(local.x)-half.x),maxf(0.0,absf(local.z)-half.z)).length()
					_check(distance>=.28,"0.9m walking band clears actual pillar colliders plus player radius")
	world._flush_city_boxes()
	world._flush_footprints()
	world._compiled_material_table()
	var nodes: Array = []
	for child in world.get_children(): nodes.append(child)
	var packed: PackedScene = world._compiled_pack(nodes)
	_check(packed!=null,"actual facade nodes support compiled city cache")
	if packed!=null:
		var restored: Node3D = packed.instantiate()
		_check(world._compiled_scene_valid(restored,world.compiled_materials.size()),"compiled cafe scene passes restore validation")
		restored.free()
	print("TEJAS RENDER | custom batches=",custom_batches," | shared mesh triangles=",triangles," | column colliders=",colliders.size())

func _initialize() -> void:
	_check(Facades.profile("360422640","","")=="cafe_tejas","cafe OSM identity")
	_check(Facades.profile("320464758","","")=="tejas","tower identity remains separate")
	var world := World.new()
	if not world.load_map():
		printerr("FAIL Tejas: OSM unavailable")
		world.free()
		quit(1)
		return
	world._load_map_edits()
	var fp: Dictionary = {}
	for footprint in world.geography.footprints:
		if String(footprint.id)=="360422640": fp = footprint
	_check(not fp.is_empty(),"cafe footprint present")
	if fp.is_empty():
		world.free()
		quit(1)
		return
	var original: PackedVector2Array = fp.poly.duplicate()
	var face: Dictionary = world._front_edge(fp.poly)
	var before_face := face.duplicate(true)
	var plan: Dictionary = Plan.make(world,fp,face)
	_check(fp.poly==original,"source footprint immutable")
	_check(face==before_face,"source face immutable")
	_check(plan.faces.size()==2,"two street frontages")
	_check(plan.curve.size()==8,"eight shared curved corner segments")
	_check(absf(float(plan.radius)-2.0)<.001,"two metre inward fillet")
	_check(not Geometry2D.triangulate_polygon(plan.poly).is_empty(),"rounded polygon triangulates")
	_check(_area_sum(Geometry2D.clip_polygons(plan.poly,original))<.002,"upper body remains within safe footprint")
	_check(absf(Plan.signed_area(plan.poly))<absf(Plan.signed_area(original)),"corner removes ground instead of expanding")
	var street_overlap := 0.0
	for protected in world.street_geometry.near(world.street_geometry.protected_index,plan.poly):
		street_overlap += _area_sum(Geometry2D.intersect_polygons(plan.poly,protected))
	_check(street_overlap<.002,"no protected road/sidewalk overlap")
	_check(plan.recessed.size()==2,"both arcades validated")
	_check(not plan.lower.is_empty(),"structural lower floor retained")
	_check(_area_sum(Geometry2D.clip_polygons(plan.lower,plan.poly))<.002,"lower body stays inside upper footprint")
	for wall in plan.faces:
		var width := Vector3(wall.a).distance_to(wall.b)
		_check(width>10.0,"long frontage retained")
		for i in range(7):
			var p := Vector3(wall.a).lerp(wall.b,.15+float(i)*.116)
			for depth in [.8,1.25,1.7]:
				var point: Vector3 = p-Vector3(wall.normal)*float(depth)
				var at := Vector2(point.x,point.z)
				_check(Geometry2D.is_point_in_polygon(at,plan.poly),"0.9m walking band within footprint")
				_check(not Geometry2D.is_point_in_polygon(at,plan.lower),"0.9m walking band clear of lower body")
	for i in range(plan.curve.size()):
		var arc: Dictionary = plan.curve[i]
		var probe: Vector3 = arc.mid+Vector3(arc.normal)*.05
		_check(not Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),plan.poly),"curve normal points outward")
		if i>0: _check(Vector3(plan.curve[i-1].b).distance_to(arc.a)<.001,"continuous arc segments")
	var invalid := InvalidArcade.new()
	var fallback := Plan.make(invalid,{"poly":PackedVector2Array([Vector2(0,0),Vector2(2,0),Vector2(2,2),Vector2(0,2)])},{"a":Vector3.ZERO,"b":Vector3(2,0,0),"mid":Vector3(1,0,0),"normal":Vector3(0,0,-1)})
	_check(fallback.recessed.is_empty() and fallback.lower==fallback.poly,"invalid arcade retains closed structural fallback")
	_render_checks(world,fp,plan)
	print("TEJAS PLAN | original area=",absf(Plan.signed_area(original))," | rounded area=",absf(Plan.signed_area(plan.poly))," | street overlap=",street_overlap," | long facades=",Vector3(plan.faces[0].a).distance_to(plan.faces[0].b),",",Vector3(plan.faces[1].a).distance_to(plan.faces[1].b))
	if failures==0: print("Tejas identity, safe inward curve, immutable source, both arcades, 0.9m walking band and solid fallback: PASS")
	world.free()
	quit(0 if failures==0 else 1)
