extends RefCounted
# Original lightweight classic sedan. The mission retains its original
# colliders, hinges, seats and luggage space. No external assets required.
static var mats: Dictionary = {}
static var shapes: Dictionary = {}

static func material(color: Color,metal: float=0.0,rough: float=.48) -> StandardMaterial3D:
	var key := str(color)+":"+str(metal)+":"+str(rough)
	if not mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metal
		m.roughness = rough
		mats[key] = m
	return mats[key]

static func instance(parent: Node3D,mesh: Mesh,at: Vector3,mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	part.position = at
	return part

# Longitudinal sections: z, half width, bottom y, crown y. Squared oval
# cross-sections give rounded corners rather than rectangular body blocks.
static func loft(key: String,sections: Array[Vector4]) -> ArrayMesh:
	if shapes.has(key): return shapes[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[Vector3] = []
	const N := 16
	for section in sections:
		for j in range(N):
			var angle := TAU*float(j)/float(N)
			var c := cos(angle)
			var sn := sin(angle)
			rings.append(Vector3(signf(c)*pow(absf(c),.35)*section.y,(section.z+section.w)*.5+signf(sn)*pow(absf(sn),.45)*(section.w-section.z)*.5,section.x))
	for i in range(sections.size()-1):
		for j in range(N):
			var a := rings[i*N+j]
			var b := rings[i*N+(j+1)%N]
			var c := rings[(i+1)*N+j]
			var d := rings[(i+1)*N+(j+1)%N]
			for v in [a,c,b,b,c,d]: st.add_vertex(v)
	for j in range(N):
		var next := (j+1)%N
		var first := sections[0]
		var last := sections[sections.size()-1]
		var offset := (sections.size()-1)*N
		for v in [Vector3(0,(first.z+first.w)*.5,first.x),rings[j],rings[next],Vector3(0,(last.z+last.w)*.5,last.x),rings[offset+next],rings[offset+j]]: st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	shapes[key] = mesh
	return mesh

static func box(parent: Node3D,at: Vector3,size: Vector3,mat: Material) -> MeshInstance3D:
	if not shapes.has("unit_box"):
		shapes["unit_box"] = BoxMesh.new()
	var part := instance(parent,shapes["unit_box"],at,mat)
	part.scale = size
	return part

static func disc(parent: Node3D,at: Vector3,radius: float,depth: float,mat: Material,axis: Vector3) -> MeshInstance3D:
	var key := "disc:"+str(radius)+":"+str(depth)
	if not shapes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = depth
		mesh.radial_segments = 20
		mesh.rings = 0
		shapes[key] = mesh
	var part := instance(parent,shapes[key],at,mat)
	part.quaternion = Quaternion(Vector3.UP,axis.normalized())
	return part

static func hide_at(root: Node3D,at: Vector3) -> void:
	for child in root.get_children():
		if child is MeshInstance3D and child.position.distance_to(at)<.012:
			child.hide()

static func wheel(root: Node3D,at: Vector3) -> void:
	var side := signf(at.x)
	var pivot := Node3D.new()
	root.add_child(pivot)
	pivot.position = at
	pivot.add_to_group("mycity_classic_wheel")
	var tire := material(Color("#242526"),0.0,.92)
	var white := material(Color("#dedacb"),0.0,.68)
	var steel := material(Color("#646e72"),.55,.35)
	var chrome := material(Color("#c7ccd0"),.68,.28)
	# Rounded tyre shoulders, whitewall, inset steel rim and hubcap.
	disc(pivot,Vector3.ZERO,.328,.188,tire,Vector3.RIGHT)
	disc(pivot,Vector3(side*.097,0,0),.281,.010,white,Vector3.RIGHT)
	disc(pivot,Vector3(side*.108,0,0),.222,.016,tire,Vector3.RIGHT)
	disc(pivot,Vector3(side*.121,0,0),.183,.024,steel,Vector3.RIGHT)
	disc(pivot,Vector3(side*.140,0,0),.115,.018,chrome,Vector3.RIGHT)
	disc(pivot,Vector3(side*.154,0,0),.048,.012,steel,Vector3.RIGHT)
	for i in range(5):
		var angle := TAU*float(i)/5.0
		disc(pivot,Vector3(side*.140,cos(angle)*.145,sin(angle)*.145),.019,.013,chrome,Vector3.RIGHT)

static func spin(root: Node3D,distance: float) -> void:
	for child in root.get_children():
		if child.is_in_group("mycity_classic_wheel"):
			child.rotate_x(distance/.328)

static func refine(root: Node3D,paint: Color,interactive: bool,lid: Node3D=null,door_a: Node3D=null,door_b: Node3D=null) -> void:
	var body := material(paint,.19,.32)
	var roof_mat := material(paint.lightened(.06),.15,.37)
	var chrome := material(Color("#c9d0d2"),.65,.29)
	var rubber := material(Color("#23282a"),0.0,.85)
	var lamp := material(Color("#fff2cc"),.08,.22)
	var red := material(Color("#ae282a"),.08,.30)
	# Original physics geometry stays untouched.
	hide_at(root,Vector3(0,.74,1.25))
	hide_at(root,Vector3(0,1.66 if interactive else 1.51,-.10))
	hide_at(root,Vector3(0,.50,2.25))
	hide_at(root,Vector3(0,.50,-2.30))
	instance(root,loft("hood",[Vector4(.30,.84,.48,1.00),Vector4(.46,.88,.48,1.02),Vector4(1.65,.90,.48,.98),Vector4(2.10,.87,.49,.88),Vector4(2.23,.74,.52,.78)]),Vector3.ZERO,body)
	var roof_y := 1.66 if interactive else 1.51
	instance(root,loft("roof_hd" if interactive else "roof_parked",[Vector4(-1.11,.67,roof_y-.065,roof_y+.015),Vector4(-.89,.80,roof_y-.065,roof_y+.105),Vector4(.64,.80,roof_y-.065,roof_y+.105),Vector4(.91,.65,roof_y-.065,roof_y+.015)]),Vector3.ZERO,roof_mat)
	instance(root,loft("bumper_front",[Vector4(2.18,.82,.45,.57),Vector4(2.24,.95,.43,.58),Vector4(2.35,.88,.45,.56),Vector4(2.39,.72,.47,.54)]),Vector3.ZERO,chrome)
	instance(root,loft("bumper_rear",[Vector4(-2.40,.74,.46,.55),Vector4(-2.35,.95,.43,.58),Vector4(-2.24,.93,.44,.57),Vector4(-2.19,.82,.45,.56)]),Vector3.ZERO,chrome)
	box(root,Vector3(0,.70,2.235),Vector3(1.15,.23,.055),rubber)
	for i in range(4):
		box(root,Vector3(0,.61+float(i)*.054,2.27),Vector3(1.19,.018,.025),chrome)
	box(root,Vector3(0,.49,2.405),Vector3(.30,.11,.018),rubber)
	box(root,Vector3(0,.63,-2.38),Vector3(.29,.11,.018),chrome)
	for side in [-1.0,1.0]:
		var x := float(side)
		hide_at(root,Vector3(x*.70,.76,2.21))
		hide_at(root,Vector3(x*.70,.75,-2.32))
		hide_at(root,Vector3(x*.83,.77,-1.65))
		instance(root,loft("rear_fender",[Vector4(-2.30,.09,.60,.90),Vector4(-2.14,.15,.58,1.03),Vector4(-1.64,.14,.59,1.08),Vector4(-1.08,.08,.61,.99)]),Vector3(x*.78,0,0),body)
		disc(root,Vector3(x*.71,.81,2.225),.144,.055,chrome,Vector3.BACK)
		disc(root,Vector3(x*.71,.81,2.261),.117,.025,lamp,Vector3.BACK)
		disc(root,Vector3(x*.73,.83,-2.325),.102,.044,chrome,Vector3.FORWARD)
		disc(root,Vector3(x*.73,.83,-2.354),.077,.023,red,Vector3.FORWARD)
		box(root,Vector3(x*.90,.84,1.22),Vector3(.022,.036,1.64),chrome)
		box(root,Vector3(x*.89,.86,-1.65),Vector3(.025,.033,1.05),chrome)
		box(root,Vector3(x*.85,.89,.43),Vector3(.025,.035,.78),chrome)
		box(root,Vector3(x*.86,.99,.15),Vector3(.04,.034,.16),chrome)
		box(root,Vector3(x*.88,1.16,.69),Vector3(.16,.035,.045),chrome)
		instance(root,loft("mirror",[Vector4(-.075,.056,-.045,.045),Vector4(-.045,.105,-.058,.058),Vector4(.045,.105,-.058,.058),Vector4(.075,.065,-.043,.043)]),Vector3(x*.98,1.17,.70),chrome)
		for z in [-1.39,1.38]:
			var at := Vector3(x*.84,.33,float(z))
			hide_at(root,at)
			wheel(root,at)
	if interactive and is_instance_valid(lid):
		hide_at(lid,Vector3(0,0,-.60))
		instance(lid,loft("trunk_lid",[Vector4(-1.20,.75,-.045,.015),Vector4(-1.10,.84,-.045,.065),Vector4(-.16,.84,-.045,.065),Vector4(0,.77,-.045,.015)]),Vector3.ZERO,body)
		box(lid,Vector3(0,.015,-1.18),Vector3(.20,.035,.025),chrome)
	else:
		hide_at(root,Vector3(0,1.0,-1.65))
		instance(root,loft("trunk_lid",[Vector4(-1.20,.75,-.045,.015),Vector4(-1.10,.84,-.045,.065),Vector4(-.16,.84,-.045,.065),Vector4(0,.77,-.045,.015)]),Vector3(0,1.0,-1.07),body)
	for panel in [door_a,door_b]:
		if not is_instance_valid(panel): continue
		var side := signf(panel.position.x)
		hide_at(panel,Vector3(0,0,-.50))
		instance(panel,loft("door",[Vector4(-.98,.045,-.23,.23),Vector4(-.90,.075,-.24,.23),Vector4(-.10,.075,-.24,.23),Vector4(-.02,.045,-.23,.23)]),Vector3.ZERO,body)
		box(panel,Vector3(side*.078,.03,-.50),Vector3(.016,.035,.89),chrome)
		box(panel,Vector3(side*.081,.13,-.78),Vector3(.025,.031,.145),chrome)
