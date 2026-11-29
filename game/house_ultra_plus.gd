extends RefCounted
# Opt-in, visual-only upgrade for the protagonist's existing rental house.
# Independent of the first ultra patch and its TV implementation.
# All textures are generated locally; no external downloads or saved data.

static func install(home) -> void:
	var interior: Node3D = home.interior
	if not is_instance_valid(interior) or interior.has_node("HouseUltraPlus"): return
	var root := Node3D.new()
	root.name = "HouseUltraPlus"
	interior.add_child(root)
	var mats := _make_materials()
	# Upgrade existing meshes using private materials; never mutate shared
	# city materials, paint albedo, dirt overlays, TV or light-switch states.
	_upgrade_tree(interior,home,mats)
	# A thin floor skin above the structural slab, below the sweepable dirt.
	var floor_mat: StandardMaterial3D = mats["floor"].duplicate()
	floor_mat.uv1_scale = Vector3(28,24,1)
	var floor := PlaneMesh.new()
	floor.size = Vector2(13.6,11.6)
	_mesh(root,floor,Vector3(0,.001,0),floor_mat)
	# Living area: woven rug with a border, separate from the dirt overlay.
	var rug_mat: StandardMaterial3D = mats["rug"].duplicate()
	rug_mat.uv1_scale = Vector3(6,5,1)
	_box(root,Vector3(-4.1,.030,2.68),Vector3(2.63,.009,2.34),rug_mat)
	for z in [1.55,3.81]:
		_box(root,Vector3(-4.1,.036,float(z)),Vector3(2.61,.005,.035),mats["rug_border"])
	for x in [-5.39,-2.81]:
		_box(root,Vector3(float(x),.036,2.68),Vector3(.035,.005,2.24),mats["rug_border"])
	# Bedroom: modest wall decoration, with a wooden frame and paper print.
	var frame := _node(root,Vector3(-6.75,1.72,-3.48),PI*.5)
	_box(frame,Vector3.ZERO,Vector3(.52,.66,.036),mats["wood"])
	_box(frame,Vector3(0,0,.022),Vector3(.45,.59,.009),mats["paper"])
	_box(frame,Vector3(0,-.06,.029),Vector3(.34,.31,.006),mats["print"])
	for i in range(3):
		_box(frame,Vector3(-.085+float(i)*.085,-.025+float(i%2)*.07,.033),Vector3(.045,.15,.005),mats["paper"])
	# Kitchen: believable ceramic wall backsplash with grout and real rims.
	var kitchen: Node3D = home.rental_kitchen
	var wall_mat: StandardMaterial3D = mats["wall_tile"].duplicate()
	wall_mat.uv1_scale = Vector3(10,3,1)
	var back := QuadMesh.new()
	back.size = Vector2(2.50,.59)
	_mesh(kitchen,back,Vector3(.25,1.30,-.342),wall_mat)
	# A wall-mounted rail and utensils, clear of the countertop and doors.
	var rail := _node(kitchen,Vector3(.63,1.47,-.27))
	_cylinder(rail,Vector3.ZERO,.013,.42,mats["chrome"]).rotation.z = PI*.5
	for x in [-.16,.16]:
		_box(rail,Vector3(float(x),0,-.027),Vector3(.032,.045,.052),mats["chrome"])
	_cylinder(rail,Vector3(-.11,-.105,.028),.012,.18,mats["chrome"])
	_sphere(rail,Vector3(-.11,-.205,.028),Vector3(.065,.085,.025),mats["chrome"])
	_cylinder(rail,Vector3(.11,-.095,.025),.012,.16,mats["wood"])
	_box(rail,Vector3(.11,-.20,.025),Vector3(.065,.085,.014),mats["wood"])
	# Fridge logo and a small worn enamel badge, attached to the moving leaf.
	var doors: Dictionary = home.rental_fridge_doors
	if doors.has("pollo"):
		var leaf: Node3D = doors["pollo"]
		_box(leaf,Vector3(.24,.45,.071),Vector3(.15,.038,.008),mats["chrome"])
		for i in range(4):
			_box(leaf,Vector3(.199+float(i)*.025,.45,.077),Vector3(.012,.015,.003),mats["rubber"])
	# Bathroom: rounded porcelain basin with true recessed geometry.
	var sink: Node3D = home.bath_sink
	var toilet: Node3D = home.bath_toilet
	# Hide only the decorative solid spheres; leave all water/collision nodes.
	_hide_sphere(sink,Vector3(0,.88,.02))
	_hide_sphere(sink,Vector3(0,.96,.065))
	_hide_sphere(toilet,Vector3(0,.46,.08))
	# Remove the earlier ultra rims when present to avoid overlapping surfaces.
	for item in [sink,toilet]:
		var parent: Node3D = item
		for child in parent.get_children():
			if child is MeshInstance3D and child.mesh is TorusMesh: child.hide()
	var basin := _lathe([Vector2(.13,-.095),Vector2(.25,-.08),Vector2(.35,-.018),Vector2(.38,.055),Vector2(.37,.08),Vector2(.32,.08),Vector2(.29,.043),Vector2(.23,-.02),Vector2(.12,-.055),Vector2(.001,-.055)])
	var shell_mat: StandardMaterial3D = mats["porcelain"].duplicate()
	shell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bowl := _mesh(sink,basin,Vector3(0,.88,.055),shell_mat)
	bowl.scale.z = .72
	_cylinder(sink,Vector3(0,.829,.055),.024,.009,mats["chrome"])
	var toilet_bowl := _lathe([Vector2(.15,-.10),Vector2(.23,-.07),Vector2(.26,.02),Vector2(.26,.08),Vector2(.235,.095),Vector2(.185,.09),Vector2(.16,.02),Vector2(.09,-.035),Vector2(.001,-.04)])
	var wc := _mesh(toilet,toilet_bowl,Vector3(0,.46,.08),shell_mat)
	wc.scale.z = 1.26
	var seat := TorusMesh.new()
	seat.inner_radius = .185
	seat.outer_radius = .245
	seat.rings = 64
	seat.ring_segments = 24
	var seat_part := _mesh(toilet,seat,Vector3(0,.556,.08),mats["porcelain"])
	seat_part.scale = Vector3(1,.38,1.26)
	# Toilet paper holder, soap on the basin and folded towel detail.
	var holder := _node(root,Vector3(6.73,1.03,-5.21),-PI*.5)
	_box(holder,Vector3.ZERO,Vector3(.19,.065,.04),mats["chrome"])
	_cylinder(holder,Vector3(0,-.025,.10),.065,.105,mats["paper"]).rotation.z = PI*.5
	_cylinder(holder,Vector3(0,-.025,.10),.020,.111,mats["wood"]).rotation.z = PI*.5
	_box(sink,Vector3(-.24,.965,-.075),Vector3(.11,.018,.075),mats["porcelain"])
	_sphere(sink,Vector3(-.24,.99,-.075),Vector3(.086,.034,.057),mats["soap"])
	# Wall-mounted electrical conduit and workshop details.
	var peg := _node(root,Vector3(6.72,1.00,.77),-PI*.5)
	_box(peg,Vector3.ZERO,Vector3(.14,.19,.035),mats["rubber"])
	_box(peg,Vector3(0,.50,-.005),Vector3(.023,.83,.023),mats["chrome"])
	_box(peg,Vector3(0,-.02,.024),Vector3(.065,.075,.018),mats["paper"])
	# Existing lighting remains linked to its original switches. Increase
	# the quality of the light in the house without changing outdoor graphics.
	var groups: Dictionary = home.home_room_lights
	for group in groups.values():
		for item in group:
			var light := item as OmniLight3D
			if light==null: continue
			light.light_energy *= 1.15
			light.shadow_bias = .045
			light.shadow_normal_bias = .45
	print("MyCity: HOUSE ULTRA PLUS active | procedural materials and detailed props")

static func _node(parent: Node3D,at: Vector3,angle: float=0.0) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	n.rotation.y = angle
	return n

static func _mesh(parent: Node3D,mesh: Mesh,at: Vector3,mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	parent.add_child(n)
	n.position = at
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

static func _box(parent: Node3D,at: Vector3,size: Vector3,mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _mesh(parent,m,at,mat)

static func _cylinder(parent: Node3D,at: Vector3,radius: float,height: float,mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 48
	return _mesh(parent,m,at,mat)

static func _sphere(parent: Node3D,at: Vector3,size: Vector3,mat: Material) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = .5
	m.height = 1.0
	m.radial_segments = 40
	m.rings = 20
	var n := _mesh(parent,m,at,mat)
	n.scale = size
	return n

static func _hide_sphere(parent: Node3D,at: Vector3) -> void:
	for child in parent.get_children():
		if child is MeshInstance3D and child.mesh is SphereMesh and child.position.distance_to(at)<.005:
			child.hide()

static func _lathe(profile: Array) -> ArrayMesh:
	# Revolved porcelain shell with an inward-facing continuous inner wall.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 64
	for j in range(profile.size()-1):
		var a: Vector2 = profile[j]
		var b: Vector2 = profile[j+1]
		for i in range(sides):
			var t0 := TAU*float(i)/float(sides)
			var t1 := TAU*float(i+1)/float(sides)
			var v0 := Vector3(cos(t0)*a.x,a.y,sin(t0)*a.x)
			var v1 := Vector3(cos(t1)*a.x,a.y,sin(t1)*a.x)
			var v2 := Vector3(cos(t1)*b.x,b.y,sin(t1)*b.x)
			var v3 := Vector3(cos(t0)*b.x,b.y,sin(t0)*b.x)
			for v in [v0,v1,v2,v0,v2,v3]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()

static func _material(color: Color,roughness: float,metal: float=0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metal
	return m

static func _make_materials() -> Dictionary:
	var result := {
		"wood":_material(Color("#806247"),.68),
		"fabric":_material(Color("#b1a08a"),.95),
		"plaster":_material(Color("#e2dac8"),.98),
		"porcelain":_material(Color("#f1eee5"),.24),
		"chrome":_material(Color("#bcc4c3"),.28,.55),
		"paper":_material(Color("#e9e1d1"),.92),
		"print":_material(Color("#79918b"),.85),
		"rubber":_material(Color("#414643"),.92),
		"soap":_material(Color("#b9cbbc"),.50),
		"floor":_material(Color("#d3c1a2"),.55),
		"wall_tile":_material(Color("#d4ded6"),.32),
		"rug":_material(Color("#9b917d"),.98),
		"rug_border":_material(Color("#6e6553"),.98)
	}
	for key in ["wood","fabric","plaster","floor","wall_tile","rug"]:
		var material: StandardMaterial3D = result[key]
		var maps := _texture(key)
		material.albedo_texture = maps[0]
		material.normal_enabled = true
		material.normal_texture = maps[1]
		material.normal_scale = .48 if key in ["wood","fabric","rug"] else .28
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return result

static func _texture(kind: String) -> Array:
	var n := 512
	var img := Image.create(n,n,false,Image.FORMAT_RGB8)
	var height := Image.create(n,n,false,Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3017 + kind.hash()
	var noise := FastNoiseLite.new()
	noise.seed = 604
	noise.frequency = .028
	for y in range(n):
		for x in range(n):
			var u := float(x)/float(n)
			var v := float(y)/float(n)
			var grain := noise.get_noise_2d(float(x),float(y))
			var grit := rng.randf_range(-.035,.035)
			var c := .91+grain*.08+grit
			var h := .50+grain*.055+grit*.35
			if kind=="wood":
				var streak := sin(TAU*(u*43.0+sin(v*TAU)*.6+grain*.65))
				c = .85+streak*.09+grain*.075+grit
				h = .5+streak*.05
			elif kind in ["fabric","rug"]:
				var weave := sin(TAU*u*100.0)*sin(TAU*v*100.0)
				c = .88+weave*.08+grit+grain*.035
				h = .5+weave*.075
			elif kind in ["floor","wall_tile"]:
				var d := minf(minf(u,1.0-u),minf(v,1.0-v))
				var edge := smoothstep(.009,.023,d)
				var chips := 0.0
				if kind=="floor" and grit>.027: chips = -.12
				c = lerpf(.58,.95+grain*.065+grit+chips,edge)
				h = lerpf(.37,.54+grain*.025,edge)
			c = clampf(c,0.0,1.0)
			height.set_pixel(x,y,Color(h,h,h))
			img.set_pixel(x,y,Color(c,c,c))
	height.bump_map_to_normal_map(1.2)
	img.generate_mipmaps()
	height.generate_mipmaps(true)
	return [ImageTexture.create_from_image(img),ImageTexture.create_from_image(height)]

static func _upgrade_tree(node: Node,home,mats: Dictionary) -> void:
	if node==home.television or node.name=="HouseUltraPlus": return
	if node is MeshInstance3D:
		var part := node as MeshInstance3D
		var base := part.material_override as StandardMaterial3D
		# Preserve procedural dirt, active paints, translucent surfaces and
		# emissive switch/clock/food effects. Only enhance plain opaque objects.
		if base!=null and base.albedo_texture==null and not base.emission_enabled and base.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:
			var c := base.albedo_color
			var key := c.to_html(false)
			var kind := ""
			if key in ["77563e","554233","82694e","8a6d51","9b8062","78614a","8b7155","76573e","83654f","8a7057","8a6d54","685144","a39b82","c9bda1","cec3ac","bcb098","79694e"]:
				kind = "wood"
			elif key in ["9f8b72","788477","ad7961","819b9c","a7b8b4","eee9d8","ded3bd","d5c3a6","96a69c","a49a84","807968","d9d5c7"]:
				kind = "fabric"
			elif key in ["a9b5b5","b0bdbd","a6b2b1","a9b4b4","9caaa9","b4bfc0","c2b8a6","c9b27d","bca985","626b68","77756a"]:
				kind = "chrome"
			elif key in ["efeee6","efede2","f5f2e8","f4f1e7","e5e3d7","e5e2d8","d5ddd7","e8e9e5","e1e7e3","c3cbc7"]:
				kind = "porcelain"
			if not kind.is_empty():
				var mat: StandardMaterial3D = mats[kind].duplicate()
				mat.albedo_color = c
				part.material_override = mat
	for child in node.get_children():
		_upgrade_tree(child,home,mats)
