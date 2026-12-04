extends RefCounted
# Reusable, static facade parts. Shared meshes and material/tile MultiMeshes;
# no per-piece Nodes, per-frame work, or decorative collision shapes.
var city
var meshes: Dictionary = {}
var batches: Dictionary = {}

func lathe(key: String,profile: PackedVector2Array,sides: int) -> ArrayMesh:
	if meshes.has(key): return meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(profile.size()-1):
		var lo := profile[j]
		var hi := profile[j+1]
		for i in range(sides):
			var a := TAU*float(i)/float(sides)
			var b := TAU*float(i+1)/float(sides)
			var p := Vector3(cos(a)*lo.x,lo.y,sin(a)*lo.x)
			var q := Vector3(cos(a)*hi.x,hi.y,sin(a)*hi.x)
			var r := Vector3(cos(b)*hi.x,hi.y,sin(b)*hi.x)
			var s := Vector3(cos(b)*lo.x,lo.y,sin(b)*lo.x)
			var na := Vector3(cos(a)*(hi.y-lo.y),lo.x-hi.x,sin(a)*(hi.y-lo.y)).normalized()
			var nb := Vector3(cos(b)*(hi.y-lo.y),lo.x-hi.x,sin(b)*(hi.y-lo.y)).normalized()
			_triangle(st,p,q,r,na,na,nb)
			_triangle(st,p,r,s,na,nb,nb)
	for end in [0,profile.size()-1]:
		var v := profile[int(end)]
		var normal := Vector3.DOWN if int(end)==0 else Vector3.UP
		for i in range(sides):
			var a := TAU*float(i)/float(sides)
			var b := TAU*float(i+1)/float(sides)
			var p := Vector3(cos(a)*v.x,v.y,sin(a)*v.x)
			var q := Vector3(cos(b)*v.x,v.y,sin(b)*v.x)
			_triangle(st,Vector3(0,v.y,0),p if int(end)==0 else q,q if int(end)==0 else p,normal,normal,normal)
	var mesh := st.commit()
	meshes[key] = mesh
	return mesh

func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,na: Vector3,nb: Vector3,nc: Vector3) -> void:
	# Godot front faces use clockwise winding; retain outward normals.
	for pair in [[a,na],[c,nc],[b,nb]]:
		st.set_normal(pair[1])
		st.add_vertex(pair[0])

func _arch_outline(inner: bool) -> PackedVector2Array:
	var r := .415 if inner else .5
	var bottom := .035 if inner else 0.0
	var rise := .225 if inner else .26
	var points := PackedVector2Array([Vector2(-r,bottom),Vector2(r,bottom)])
	for i in range(13):
		var a := PI*float(i)/12.0
		points.append(Vector2(cos(a)*r,.74+sin(a)*rise))
	return points

func arch(frame: bool) -> ArrayMesh:
	var key := "arch_ring" if frame else "arch_panel"
	if meshes.has(key): return meshes[key]
	var outer := _arch_outline(false)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if frame:
		var inner := _arch_outline(true)
		for i in range(outer.size()):
			var j := (i+1)%outer.size()
			var a := Vector3(outer[i].x,outer[i].y,0)
			var b := Vector3(outer[j].x,outer[j].y,0)
			var c := Vector3(inner[j].x,inner[j].y,0)
			var d := Vector3(inner[i].x,inner[i].y,0)
			_triangle(st,a,b,c,Vector3.BACK,Vector3.BACK,Vector3.BACK)
			_triangle(st,a,c,d,Vector3.BACK,Vector3.BACK,Vector3.BACK)
			var normal := (b-a).cross(Vector3.BACK).normalized()
			_triangle(st,a,a+Vector3.FORWARD*.12,b,normal,normal,normal)
			_triangle(st,b,a+Vector3.FORWARD*.12,b+Vector3.FORWARD*.12,normal,normal,normal)
	else:
		var indices := Geometry2D.triangulate_polygon(outer)
		for i in range(0,indices.size(),3):
			var a := outer[indices[i]]
			var b := outer[indices[i+1]]
			var c := outer[indices[i+2]]
			_triangle(st,Vector3(a.x,a.y,0),Vector3(b.x,b.y,0),Vector3(c.x,c.y,0),Vector3.BACK,Vector3.BACK,Vector3.BACK)
	var mesh := st.commit()
	meshes[key] = mesh
	return mesh

func add(mesh: Mesh,material: StandardMaterial3D,at: Vector3,basis: Basis,detail: bool = false) -> void:
	var tile := Vector2i(floori(at.x/96.0),floori(at.z/96.0))
	var origin := Vector3(float(tile.x)*96.0,0,float(tile.y)*96.0)
	var mat: StandardMaterial3D = city._textured(material,at)
	var key := str(tile)+":"+str(mesh.get_instance_id())+":"+str(mat.get_instance_id())+":"+str(detail)
	if not batches.has(key): batches[key] = {"mesh":mesh,"mat":mat,"origin":origin,"transforms":[],"detail":detail}
	batches[key].transforms.append(Transform3D(basis,at-origin))

func flush() -> void:
	for batch in batches.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = batch.mesh
		multi.instance_count = batch.transforms.size()
		for i in range(multi.instance_count): multi.set_instance_transform(i,batch.transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.name = "FacadeParts"
		instance.multimesh = multi
		instance.material_override = batch.mat
		instance.position = batch.origin
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if bool(batch.detail):
			instance.visibility_range_end = 100.0
			instance.visibility_range_end_margin = 8.0
			# Keep this fine-detail cutoff independent of the city's coarser
			# detail quality setting; the range is serialized in compiled scenes.
		else:
			instance.add_to_group("city_shadow_batches")
		city.add_child(instance)
	batches.clear()
