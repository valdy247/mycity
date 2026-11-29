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
		mesh.radial_segments = 32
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
	var tire := material(Color("#202124"),0.0,.92)
	var white := material(Color("#dedacb"),0.0,.68)
	var steel := material(Color("#646e72"),.55,.35)
	var chrome := material(Color("#c7ccd0"),.68,.28)
	# Rounded tyre shoulders, whitewall, inset steel rim and hubcap.
	var tyre_key := "rounded_tyre"
	if not shapes.has(tyre_key):
		var tyre := TorusMesh.new()
		tyre.inner_radius = .215
		tyre.outer_radius = .328
		tyre.rings = 36
		tyre.ring_segments = 12
		shapes[tyre_key] = tyre
	var rubber_mesh := instance(pivot,shapes[tyre_key],Vector3.ZERO,tire)
	rubber_mesh.rotation.z = PI*.5
	disc(pivot,Vector3.ZERO,.275,.18,tire,Vector3.RIGHT)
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

# A fitted side skin: stations trace the actual wheel openings, rather
# than laying a slab across the tyres. Surfaces are cached across cars.
static func side_skin(key: String,stations: Array[Vector4],side: float) -> ArrayMesh:
	var id := key+str(side)
	if shapes.has(id): return shapes[id] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(stations.size()-1):
		var a := stations[i]
		var b := stations[i+1]
		var ar: Array[Vector3] = [Vector3(side*(a.y-.07),a.z,a.x),Vector3(side*a.y,lerpf(a.z,a.w,.28),a.x),Vector3(side*(a.y-.014),lerpf(a.z,a.w,.78),a.x),Vector3(side*(a.y-.075),a.w,a.x)]
		var br: Array[Vector3] = [Vector3(side*(b.y-.07),b.z,b.x),Vector3(side*b.y,lerpf(b.z,b.w,.28),b.x),Vector3(side*(b.y-.014),lerpf(b.z,b.w,.78),b.x),Vector3(side*(b.y-.075),b.w,b.x)]
		for j in range(3):
			var verts: Array[Vector3] = [ar[j],ar[j+1],br[j],ar[j+1],br[j+1],br[j]]
			if side>0: verts.reverse()
			for v in verts: st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	shapes[id] = mesh
	return mesh

static func surface_quad(parent: Node3D,a: Vector3,b: Vector3,c: Vector3,d: Vector3,mat: Material) -> void:
	var key := str(a)+str(b)+str(c)+str(d)
	if not shapes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [a,b,c,a,c,d]: st.add_vertex(v)
		st.generate_normals()
		shapes[key] = st.commit()
	instance(parent,shapes[key],Vector3.ZERO,mat)

static func strip(parent: Node3D,a: Vector3,b: Vector3,thickness: float,mat: Material) -> void:
	var part := box(parent,(a+b)*.5,Vector3(thickness,a.distance_to(b),thickness),mat)
	part.quaternion = Quaternion(Vector3.UP,(b-a).normalized())

static func window_material(interactive: bool) -> StandardMaterial3D:
	var key := "glass_clear" if interactive else "glass_dark"
	if not mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(.43,.59,.64,.22) if interactive else Color("#344b56")
		m.metallic = .13
		m.roughness = .23
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if interactive: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mats[key] = m
	return mats[key]

static func framed_window(parent: Node3D,a: Vector3,b: Vector3,c: Vector3,d: Vector3,glass: Material,frame: Material) -> void:
	surface_quad(parent,a,b,c,d,glass)
	for pair in [[a,b],[b,c],[c,d],[d,a]]:
		strip(parent,pair[0],pair[1],.018,frame)

static func wheel_arch(parent: Node3D,x: float,z: float,mat: Material) -> void:
	# Thin rolled chrome around the actual wheel opening.
	for i in range(12):
		var a := PI*float(i)/12.0
		var b := PI*float(i+1)/12.0
		strip(parent,Vector3(x,.33+sin(a)*.383,z+cos(a)*.383),Vector3(x,.33+sin(b)*.383,z+cos(b)*.383),.016,mat)

static func padded(parent: Node3D,key: String,at: Vector3,size: Vector3,mat: Material) -> void:
	# Rounded upholstery with tapered end caps, not hard rectangular blocks.
	var mesh := loft("pad_"+key,[Vector4(-.5,.42,-.35,.35),Vector4(-.43,.5,-.5,.5),Vector4(.43,.5,-.5,.5),Vector4(.5,.42,-.35,.35)])
	var piece := instance(parent,mesh,at,mat)
	piece.rotation.y = PI*.5
	piece.scale = Vector3(size.z,size.y,size.x)

static func improve_interior(root: Node3D,door_a: Node3D,door_b: Node3D) -> void:
	var leather := material(Color("#6d2926"),0.0,.66)
	var insert := material(Color("#9e4b41"),0.0,.72)
	var ivory := material(Color("#d5bda0"),0.0,.78)
	var dash := material(Color("#762b29"),.10,.37)
	var chrome := material(Color("#b7b9b5"),.55,.32)
	var carpet := material(Color("#292727"),0.0,.95)
	hide_at(root,Vector3(0,.97,.73))
	hide_at(root,Vector3(0,1.125,.72))
	padded(root,"dash",Vector3(0,1.025,.70),Vector3(1.34,.19,.31),dash)
	# Fit the headliner inside the narrowed, curved roof. The old slab
	# protruded past the chrome window surrounds when viewed from outside.
	# Remove the old sun strip: the new windshield is raked rearward,
	# so the former interior strip is exposed in front of the roof.
	hide_at(root,Vector3(0,1.58,.895))
	hide_at(root,Vector3(0,1.595,-.09))
	padded(root,"headliner",Vector3(0,1.617,-.105),Vector3(1.23,.045,1.57),ivory)
	# Existing instrument cluster, radio, steering and mirror stay in place.
	for z in [-.82,.16]:
		var seat_z := float(z)
		hide_at(root,Vector3(0,.70,seat_z))
		hide_at(root,Vector3(0,.94,seat_z-.24))
		hide_at(root,Vector3(0,1.155,seat_z-.24))
		padded(root,"seat",Vector3(0,.71,seat_z),Vector3(1.39,.22,.48),leather)
		padded(root,"back",Vector3(0,.96,seat_z-.24),Vector3(1.37,.43,.16),leather)
		padded(root,"top",Vector3(0,1.155,seat_z-.24),Vector3(1.35,.055,.16),ivory)
		for j in range(7):
			var x := -.54+float(j)*.18
			padded(root,"pleat",Vector3(x,.824,seat_z),Vector3(.15,.022,.34),insert)
			padded(root,"backpleat",Vector3(x,.96,seat_z-.148),Vector3(.15,.34,.025),insert)
	for x in [-.39,.39]:
		padded(root,"mat",Vector3(float(x),.644,-.39),Vector3(.48,.022,.30),carpet)
	for panel in [door_a,door_b]:
		if not is_instance_valid(panel): continue
		var inward := -signf(panel.position.x)
		padded(panel,"armrest",Vector3(inward*.092,.055,-.51),Vector3(.065,.060,.32),ivory)
		disc(panel,Vector3(inward*.082,.12,-.25),.027,.018,chrome,Vector3.RIGHT)
		strip(panel,Vector3(inward*.093,.12,-.25),Vector3(inward*.093,.17,-.29),.018,chrome)
	# Small floor tunnel and gear lever, visible from the rear bench.
	padded(root,"tunnel",Vector3(0,.67,.36),Vector3(.20,.10,.62),carpet)
	strip(root,Vector3(0,.71,.37),Vector3(0,.96,.31),.021,chrome)
	disc(root,Vector3(0,.97,.31),.033,.035,carpet,Vector3.UP)

static func refine(root: Node3D,paint: Color,interactive: bool,lid: Node3D=null,door_a: Node3D=null,door_b: Node3D=null) -> void:
	var body := material(paint,.05,.45)
	var roof_mat := material(paint.lightened(.09),.05,.44)
	var chrome := material(Color("#b9c1c5"),.45,.38)
	var rubber := material(Color("#26282a"),0.0,.85)
	var lamp := material(Color("#fff2cc"),.05,.24)
	var red := material(Color("#a52223"),.06,.32)
	var glass := window_material(interactive)
	# Delete only the old visual shell from view. Collisions and functional
	# hinges remain. Parked vehicles need no cabin meshes at all.
	if not interactive:
		for child in root.get_children():
			if child is MeshInstance3D: child.hide()
	else:
		for at in [Vector3(0,.39,0),Vector3(0,.74,1.25),Vector3(0,1.66,-.10),Vector3(0,.75,-2.26),Vector3(0,.50,2.25),Vector3(0,.50,-2.30)]:
			hide_at(root,at)
		for z in [-1.04,.89]:
			for y in [1.35,1.08,1.62]: hide_at(root,Vector3(0,float(y),float(z)))
		for side in [-1.0,1.0]:
			var x := float(side)
			for at in [Vector3(x*.83,.77,-1.65),Vector3(x*.78,.82,.45),Vector3(x*.78,1.35,.45),Vector3(x*.70,.76,2.21),Vector3(x*.70,.75,-2.32)]:
				hide_at(root,at)
			for z in [-1.01,.02,.87]: hide_at(root,Vector3(x*.77,1.35,float(z)))
			for z in [-1.39,1.38]: hide_at(root,Vector3(x*.84,.33,float(z)))
	# Low undertray, not a full-width black rectangular chassis.
	instance(root,loft("undertray_v2",[Vector4(-2.20,.62,.24,.46),Vector4(-1.92,.70,.23,.47),Vector4(1.96,.70,.23,.47),Vector4(2.22,.62,.25,.46)]),Vector3.ZERO,rubber)
	instance(root,loft("hood_v2",[Vector4(.65,.76,.78,1.055),Vector4(.84,.81,.76,1.06),Vector4(1.24,.83,.75,1.04),Vector4(1.78,.83,.73,1.00),Vector4(2.10,.79,.70,.94),Vector4(2.28,.73,.61,.85)]),Vector3.ZERO,body)
	# Rounded roof and swept-back glass tie into the same beltline.
	instance(root,loft("roof_v2",[Vector4(-.95,.61,1.585,1.64),Vector4(-.76,.70,1.60,1.72),Vector4(-.40,.73,1.61,1.745),Vector4(.31,.73,1.61,1.745),Vector4(.57,.69,1.60,1.71),Vector4(.70,.61,1.585,1.64)]),Vector3.ZERO,roof_mat)
	framed_window(root,Vector3(-.76,1.055,.87),Vector3(.76,1.055,.87),Vector3(.61,1.615,.68),Vector3(-.61,1.615,.68),glass,chrome)
	framed_window(root,Vector3(.76,1.055,-1.10),Vector3(-.76,1.055,-1.10),Vector3(-.61,1.615,-.94),Vector3(.61,1.615,-.94),glass,chrome)
	instance(root,loft("nose_v2",[Vector4(2.12,.81,.42,.85),Vector4(2.25,.86,.43,.84),Vector4(2.32,.80,.46,.81)]),Vector3.ZERO,body)
	instance(root,loft("tail_v2",[Vector4(-2.32,.79,.45,.91),Vector4(-2.25,.87,.43,.94),Vector4(-2.12,.83,.44,.95)]),Vector3.ZERO,body)
	instance(root,loft("bumper_f_v2",[Vector4(2.20,.84,.44,.54),Vector4(2.30,.96,.42,.55),Vector4(2.38,.87,.44,.54),Vector4(2.42,.72,.46,.52)]),Vector3.ZERO,chrome)
	instance(root,loft("bumper_r_v2",[Vector4(-2.43,.72,.46,.52),Vector4(-2.39,.88,.44,.54),Vector4(-2.30,.96,.42,.55),Vector4(-2.20,.84,.44,.54)]),Vector3.ZERO,chrome)
	box(root,Vector3(0,.685,2.326),Vector3(1.13,.215,.02),rubber)
	for i in range(6):
		box(root,Vector3(0,.596+float(i)*.035,2.344),Vector3(1.12,.013,.023),chrome)
	box(root,Vector3(0,.48,2.426),Vector3(.29,.11,.018),rubber)
	box(root,Vector3(0,.66,-2.335),Vector3(.29,.11,.018),chrome)
	for side in [-1.0,1.0]:
		var x := float(side)
		# Fender stations follow real wheel arch radii.
		var rear: Array[Vector4] = [Vector4(-2.30,.84,.44,.94),Vector4(-2.07,.90,.39,1.01),Vector4(-1.79,.93,.33,1.07)]
		var front: Array[Vector4] = [Vector4(.77,.83,.37,1.055),Vector4(.97,.90,.34,1.055)]
		for j in range(13):
			var angle := PI-PI*float(j)/12.0
			rear.append(Vector4(-1.39+cos(angle)*.383,.93,.33+sin(angle)*.383,1.07))
			front.append(Vector4(1.38+cos(angle)*.383,.93,.33+sin(angle)*.383,1.045))
		rear.append(Vector4(-1.00,.85,.33,1.055))
		front.append(Vector4(1.79,.90,.34,1.00))
		front.append(Vector4(2.26,.84,.44,.89))
		instance(root,side_skin("rear_v2",rear,x),Vector3.ZERO,body)
		instance(root,side_skin("front_v2",front,x),Vector3.ZERO,body)
		# Fender crown blends into the hood and trunk, without filling
		# the luggage compartment under the animated lid.
		instance(root,loft("rear_crown_v2",[Vector4(-2.30,.10,.82,.99),Vector4(-2.04,.13,.82,1.07),Vector4(-1.45,.13,.82,1.09),Vector4(-1.02,.10,.82,1.06)]),Vector3(x*.79,0,0),body)
		instance(root,loft("front_crown_v2",[Vector4(.77,.08,.88,1.05),Vector4(1.05,.12,.85,1.08),Vector4(1.78,.13,.82,1.045),Vector4(2.28,.09,.72,.92)]),Vector3(x*.79,0,0),body)
		instance(root,side_skin("sill_v2",[Vector4(-1.02,.85,.34,.60),Vector4(.78,.85,.34,.60)],x),Vector3.ZERO,body)
		instance(root,side_skin("frontdoor_v3",[Vector4(.035,.84,.59,1.055),Vector4(.77,.84,.59,1.055)],x),Vector3.ZERO,body)
		# Recessed painted door shell closes the open edges of the thin
		# outer skin. Narrow dark jambs replace exposed red cabin gaps.
		box(root,Vector3(x*.765,.82,.402),Vector3(.045,.457,.735),body)
		box(root,Vector3(x*.763,.82,.021),Vector3(.046,.466,.020),rubber)
		box(root,Vector3(x*.766,.82,.779),Vector3(.042,.466,.020),rubber)
		box(root,Vector3(x*.764,.82,-1.007),Vector3(.045,.466,.023),rubber)
		strip(root,Vector3(x*.768,1.054,-1.005),Vector3(x*.768,1.054,.80),.016,chrome)
		framed_window(root,Vector3(x*.77,1.055,.79),Vector3(x*.77,1.055,.04),Vector3(x*.66,1.62,.04),Vector3(x*.61,1.62,.68),glass,chrome)
		strip(root,Vector3(x*.77,1.055,.04),Vector3(x*.66,1.62,.04),.036,body)
		strip(root,Vector3(x*.79,1.055,-1.05),Vector3(x*.61,1.62,-.94),.047,body)
		if not interactive:
			instance(root,side_skin("rear_door_fixed",[Vector4(-1.00,.84,.59,1.055),Vector4(.005,.84,.59,1.055)],x),Vector3.ZERO,body)
			box(root,Vector3(x*.764,.82,-.50),Vector3(.046,.46,.995),body)
			framed_window(root,Vector3(x*.77,1.055,.005),Vector3(x*.77,1.055,-.99),Vector3(x*.61,1.62,-.94),Vector3(x*.66,1.62,.005),glass,chrome)
			box(root,Vector3(x*.851,.94,-.74),Vector3(.018,.026,.13),chrome)
			strip(root,Vector3(x*.846,.84,-.98),Vector3(x*.846,.84,.005),.023,chrome)
		# Seams and continuous side trim follow the actual body.
		strip(root,Vector3(x*.85,.84,.04),Vector3(x*.85,.84,.77),.014,chrome)
		strip(root,Vector3(x*.91,.84,1.02),Vector3(x*.86,.84,2.22),.023,chrome)
		strip(root,Vector3(x*.88,.84,-2.23),Vector3(x*.91,.84,-1.04),.023,chrome)
		box(root,Vector3(x*.855,.94,.11),Vector3(.014,.020,.115),chrome)
		disc(root,Vector3(x*.71,.82,2.277),.136,.07,body,Vector3.BACK)
		disc(root,Vector3(x*.71,.82,2.317),.123,.032,chrome,Vector3.BACK)
		disc(root,Vector3(x*.71,.82,2.339),.107,.018,lamp,Vector3.BACK)
		disc(root,Vector3(x*.76,.83,-2.322),.093,.038,chrome,Vector3.FORWARD)
		disc(root,Vector3(x*.76,.83,-2.349),.073,.022,red,Vector3.FORWARD)
		strip(root,Vector3(x*.78,1.07,.68),Vector3(x*.92,1.14,.68),.030,chrome)
		instance(root,loft("mirror_v2",[Vector4(-.035,.071,-.036,.036),Vector4(-.015,.095,-.045,.045),Vector4(.04,.085,-.04,.04)]),Vector3(x*.95,1.14,.68),chrome)
		for z in [-1.39,1.38]:
			wheel(root,Vector3(x*.84,.33,float(z)))
			wheel_arch(root,x*.93,float(z),chrome)
	var trunk_parent := lid if interactive and is_instance_valid(lid) else root
	var trunk_at := Vector3.ZERO if trunk_parent==lid else Vector3(0,1.0,-1.07)
	if trunk_parent==lid: hide_at(lid,Vector3(0,0,-.60))
	instance(trunk_parent,loft("trunk_v2",[Vector4(-1.20,.73,-.045,.00),Vector4(-1.12,.77,-.045,.035),Vector4(-.22,.77,-.04,.065),Vector4(0,.73,-.04,.035)]),trunk_at,body)
	box(trunk_parent,trunk_at+Vector3(0,.022,-1.17),Vector3(.18,.032,.026),chrome)
	for panel in [door_a,door_b]:
		if not is_instance_valid(panel): continue
		var side := signf(panel.position.x)
		for at in [Vector3(0,0,-.50),Vector3(0,.52,-.50),Vector3(0,.79,-.50),Vector3(0,.52,-.97),Vector3(side*.06,.13,-.79)]:
			hide_at(panel,at)
		instance(panel,side_skin("rear_door_moving_v3",[Vector4(-.989,.066,-.24,.225),Vector4(-.012,.066,-.24,.225)],side),Vector3.ZERO,body)
		# The backing and seal travel with the hinge, never across the doorway.
		box(panel,Vector3(side*.002,-.006,-.50),Vector3(.043,.448,.974),body)
		strip(panel,Vector3(side*.026,-.23,-.986),Vector3(side*.026,.22,-.986),.013,rubber)
		strip(panel,Vector3(side*.026,-.23,-.014),Vector3(side*.026,.22,-.014),.013,rubber)
		framed_window(panel,Vector3(0,.225,-.02),Vector3(0,.225,-.98),Vector3(-side*.17,.79,-.96),Vector3(-side*.12,.79,-.02),glass,chrome)
		strip(panel,Vector3(side*.070,.01,-.97),Vector3(side*.070,.01,-.02),.014,chrome)
		box(panel,Vector3(side*.08,.12,-.78),Vector3(.014,.020,.115),chrome)
	if interactive: improve_interior(root,door_a,door_b)
