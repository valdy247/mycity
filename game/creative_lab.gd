extends "res://daniel_mission.gd"
# Independent interior workshop. Reuse the tested materials, mesh bounds,
# collisions and editor without creating a city, party or mission save.
var player: CharacterBody3D
var play_camera: Camera3D
var status: Label
var party_hud_hidden := false
var lab_yaw := 0.0
var lab_pitch := -.08
var lab_looking := false
var shared_box := BoxMesh.new()
var material_cache: Dictionary = {}
var hanging_surface_shader: Shader
var jail_gate: AnimatableBody3D
var gate_open := false
var gate_blocked := false
const GATE_Z := -.955
const GATE_TRAVEL := 1.23
var entry_door: AnimatableBody3D
var entry_open := false
var entry_blocked := false
const ENTRY_Z := 3.72
const ENTRY_HINGE := Vector3(-.55,0,3.60)
const ENTRY_ANGLE := PI*.5

func _ready() -> void:
	var started := Time.get_ticks_msec()
	game = self
	business = self
	room = Node3D.new()
	room.name = "Calabozo"
	add_child(room)
	room.position = ROOM
	_build_lab()
	_add_reception_poster()
	_make_lab_player()
	var hud := CanvasLayer.new()
	add_child(hud)
	status = Label.new()
	status.position = Vector2(16,16)
	hud.add_child(status)
	_update_hud()
	creative = InteriorCreative.new()
	room.add_child(creative)
	creative.setup(self,creative_wall,"calabozo")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	creative.open()
	print("MyCity creativo calabozo: ",Time.get_ticks_msec()-started," ms | sin ciudad ni NPC")

func _mat(color: Color) -> StandardMaterial3D:
	if material_cache.has(color): return material_cache[color]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = .84
	material_cache[color] = m
	return m

func _box(parent: Node3D,p: Vector3,size: Vector3,color: Color) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = shared_box
	obj.material_override = _mat(color)
	parent.add_child(obj)
	obj.position = p
	obj.scale = size
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return obj

func _build_lab() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#252930")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#e7e8e9")
	env.environment.ambient_light_energy = .16
	add_child(env)
	var plaster := Color("#bcb9ac")
	var floor_color := Color("#a59a88")
	creative_wall = _qa_house_finish(plaster,false)
	_load_wall_texture()
	var floor_mat := _load_floor_texture(floor_color)
	# Two equal 6.8 x 4.9 m compartments separated by a central open doorway.
	# Dimensions include the same wall thickness as Daniel's QA house.
	_solid(Vector3(0,-.10,-1.1),Vector3(6.8,.20,9.8),floor_color,floor_mat)
	for x in [-3.40,3.40]:
		_solid(Vector3(x,1.43,-1.1),Vector3(.16,2.86,9.8),plaster,creative_wall)
	_solid(Vector3(0,1.43,-5.92),Vector3(6.8,2.86,.16),plaster,creative_wall)
	# The entrance occupies a real opening in the reception's exterior wall.
	for x in [-2.0,2.0]:
		_solid(Vector3(x,1.43,ENTRY_Z),Vector3(2.8,2.86,.16),plaster,creative_wall)
	_solid(Vector3(0,2.51,ENTRY_Z),Vector3(1.20,.70,.16),plaster,creative_wall)
	_build_entry_door()
	var ceiling_color := Color("#dedbd2")
	var ceiling_mat := _load_horizontal_texture(ceiling_color,"techo_4ta.png",true)
	_solid(Vector3(0,2.88,-1.1),Vector3(6.8,.14,9.8),ceiling_color,ceiling_mat)
	for x in [-2.0,2.0]:
		_solid(Vector3(x,1.43,-1.1),Vector3(2.8,2.86,.14),plaster,creative_wall)
	_solid(Vector3(0,2.50,-1.1),Vector3(1.20,.72,.14),plaster,creative_wall)
	_build_jail_gate()
	_build_hanging_lights()

func _build_entry_door() -> void:
	var wood := Color("#59412d")
	var panel_color := Color("#75543a")
	var edge := Color("#493727")
	var metal := Color("#8d8979")
	# Narrow masonry opening and timber jambs.
	for x in [-.575,.575]:
		_box(room,Vector3(x,1.075,ENTRY_Z),Vector3(.07,2.15,.23),edge)
	_box(room,Vector3(0,2.125,ENTRY_Z),Vector3(1.20,.07,.23),edge)
	entry_door = AnimatableBody3D.new()
	entry_door.name = "PuertaEntrada4ta"
	entry_door.sync_to_physics = false
	room.add_child(entry_door)
	entry_door.position = ENTRY_HINGE
	_box(entry_door,Vector3(.55,1.055,0),Vector3(1.10,2.09,.065),wood)
	# Two recessed-looking timber panels on each face; restrained worn wood tones.
	for side in [-1.0,1.0]:
		for y in [.56,1.52]:
			_box(entry_door,Vector3(.55,y,side*.036),Vector3(.86,.84,.012),edge)
			_box(entry_door,Vector3(.55,y,side*.044),Vector3(.75,.73,.013),panel_color)
			for i in range(7):
				var x := .24+float(i)*.102
				_box(entry_door,Vector3(x,y,side*.052),Vector3(.006,.70,.002),wood.lightened(float(i%3)*.025))
		_box(entry_door,Vector3(.96,1.04,side*.044),Vector3(.075,.19,.022),metal)
		_box(entry_door,Vector3(.96,1.08,side*.082),Vector3(.04,.035,.08),metal)
		_box(entry_door,Vector3(.905,1.08,side*.116),Vector3(.15,.036,.035),metal)
	for y in [.22,1.85]:
		_box(entry_door,Vector3(.012,y,0),Vector3(.045,.11,.085),metal)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.10,2.09,.075)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = Vector3(.55,1.055,0)
	entry_door.add_child(collider)
	entry_door.collision_layer = 1
	entry_door.collision_mask = 0
	# A small safe exterior threshold for this isolated test scene.
	# Full street/exterior connection will be added when integrating the unit.
	_solid(Vector3(0,-.10,4.24),Vector3(1.50,.20,1.04),Color("#77746d"))
	_qa_collision(Vector3(0,1.05,4.78),Vector3(1.50,2.10,.10))
	for x in [-.76,.76]:
		_qa_collision(Vector3(x,1.05,4.24),Vector3(.10,2.10,1.04))

func _entry_near(at: Vector3) -> bool:
	var p := room.to_local(at)
	return Vector2(p.x,p.z).distance_to(Vector2(0,ENTRY_Z))<=1.8

func _tick_entry_door(delta: float) -> void:
	if not is_instance_valid(entry_door): return
	var angle := entry_door.rotation.y
	var target := ENTRY_ANGLE if entry_open else 0.0
	var next := move_toward(angle,target,delta*2.0)
	entry_blocked = false
	if is_equal_approx(angle,next): return
	# Test the next leaf segment before moving it into the character.
	var p := room.to_local(player.global_position)
	var hinge := Vector2(ENTRY_HINGE.x,ENTRY_HINGE.z)
	var direction := Vector2(cos(next),-sin(next))
	var relative := Vector2(p.x,p.z)-hinge
	var closest := direction*clampf(relative.dot(direction),0.0,1.10)
	if relative.distance_to(closest)<.35:
		entry_blocked = true
		return
	entry_door.rotation.y = next

func _build_hanging_lights() -> void:
	var path := "res://characters/local/fiesta/bombillo_4ta.glb"
	var template: Node3D = null
	if FileAccess.file_exists(path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		state.handle_binary_image = 3
		if doc.append_from_file(ProjectSettings.globalize_path(path),state)==OK:
			template = doc.generate_scene(state) as Node3D
	if template!=null:
		var bounds := _qa_mesh_bounds(template,template.transform)
		if not bounds.has_volume() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<.00001:
			template.free()
			template = null
	if template==null:
		_qa_ceiling_lamp(Vector3(0,2.76,1.32),"Luz recibidor",1.3,5.0)
		_qa_ceiling_lamp(Vector3(0,2.76,-3.52),"Luz compartimento",1.3,5.0)
		push_warning("MyCity: bombillo_4ta.glb ausente o no válido; se usan las luces anteriores.")
		return
	_qa_disable_import_collisions(template)
	_remove_imported_lights(template)
	_hanging_lamp(template,Vector3(0,2.76,1.32),"Luz recibidor")
	_hanging_lamp(template,Vector3(0,2.76,-3.52),"Luz compartimento")
	template.free()

func _remove_imported_lights(node: Node) -> void:
	# A GLB may carry embedded lights. The visible bulb is the only source.
	for child in node.get_children():
		if child is Light3D:
			child.free()
		else:
			_remove_imported_lights(child)

func _hanging_lamp(template: Node3D,p: Vector3,label: String) -> void:
	# Preserve the existing editor IDs and transforms, with the upper edge
	# touching the ceiling underside (2.81 m). Both fixtures share GLB meshes.
	var root := Node3D.new()
	room.add_child(root)
	root.position = p
	root.set_meta("creative_asset",label)
	var fitted := Node3D.new()
	root.add_child(fitted)
	var model := template.duplicate() as Node3D
	fitted.add_child(model)
	var bounds := _qa_mesh_bounds(model,model.transform)
	var factor := minf(.52/bounds.size.y,minf(1.15/bounds.size.x,.85/bounds.size.z))
	fitted.scale = Vector3.ONE*factor
	var center := bounds.get_center()
	fitted.position = Vector3(-center.x*factor,.05-bounds.end.y*factor,-center.z*factor)
	# The glass is the lowest part of this upright hanging fixture. Find
	# its actual vertices rather than guessing its X/Z from the entire cable span.
	var height := bounds.size.y*factor
	var glass_bottom := .05-height
	var glass_top := glass_bottom+height*.23
	var lower: Dictionary = {"found":false,"lo":Vector3.ZERO,"hi":Vector3.ZERO}
	_collect_bulb_vertices(fitted,fitted.transform,glass_top,lower)
	var bulb_center := Vector3(0,lerpf(glass_bottom,glass_top,.48),0)
	if bool(lower.found):
		var lo: Vector3 = lower.lo
		var hi: Vector3 = lower.hi
		bulb_center = (lo+hi)*.5
	var materials: Array[ShaderMaterial] = []
	_color_hanging_mesh(fitted,fitted.transform,glass_bottom,glass_top,materials)
	# A point source so close to the ceiling creates an exaggerated hotspot.
	# Keep the origin within the glass but direct the broad beam downwards.
	var lamp := SpotLight3D.new()
	root.add_child(lamp)
	lamp.position = bulb_center
	lamp.rotation.x = -PI*.5
	lamp.light_color = Color("#ffd39a")
	lamp.light_energy = 1.3
	lamp.spot_range = 5.5
	lamp.spot_angle = 80.0
	lamp.spot_attenuation = .30
	lamp.spot_angle_attenuation = .35
	lamp.shadow_enabled = false
	# Weak omnidirectional component at exactly the same glass center.
	# Broad falloff avoids a concentrated ceiling hotspot.
	var spill := OmniLight3D.new()
	root.add_child(spill)
	spill.position = bulb_center
	spill.light_color = lamp.light_color
	spill.light_energy = lamp.light_energy*.22
	spill.omni_range = 4.5
	spill.omni_attenuation = .40
	spill.shadow_enabled = false
	root.set_meta("creative_light",lamp)
	root.set_meta("creative_light_spill",spill)
	root.set_meta("creative_light_shaders",materials)
	party_lights.append(lamp)
	party_lights.append(spill)
	print("MyCity: bombillo instalado: ",label," | luz en ",bulb_center)

func _collect_bulb_vertices(node: Node3D,relative: Transform3D,top: float,result: Dictionary) -> void:
	if node is MeshInstance3D:
		var inst := node as MeshInstance3D
		if inst.mesh!=null:
			for vertex in inst.mesh.get_faces():
				var point: Vector3 = relative*vertex
				if point.y>top: continue
				if not bool(result.found):
					result.found = true
					result.lo = point
					result.hi = point
				else:
					var lo: Vector3 = result.lo
					var hi: Vector3 = result.hi
					result.lo = lo.min(point)
					result.hi = hi.max(point)
	for child in node.get_children():
		if child is Node3D:
			var part := child as Node3D
			_collect_bulb_vertices(part,relative*part.transform,top,result)

func _hanging_shader() -> Shader:
	if hanging_surface_shader!=null: return hanging_surface_shader
	hanging_surface_shader = Shader.new()
	hanging_surface_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D original_image : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_image = false;
uniform bool use_vertex_color = false;
uniform vec4 original_tint : source_color = vec4(1.0);
uniform vec4 height_plane;
uniform float glass_bottom;
uniform float glass_top;
uniform float bulb_energy = 1.3;
varying float fixture_height;
void vertex() {
	fixture_height = dot(height_plane.xyz,VERTEX)+height_plane.w;
}
void fragment() {
	vec3 base = original_tint.rgb;
	if (has_image) { base *= texture(original_image,UV).rgb; }
	if (use_vertex_color) { base *= COLOR.rgb; }
	// Preserve texture colors but prevent a fully black import.
	vec3 wire = max(base,vec3(.042,.024,.014));
	float glass = 1.0-smoothstep(glass_top-(glass_top-glass_bottom)*.15,glass_top,fixture_height);
	vec3 warm = mix(vec3(.68,.29,.065),vec3(1.0,.76,.32),clamp(dot(base,vec3(.299,.587,.114)),0.0,1.0));
	float on = smoothstep(0.0,.35,bulb_energy);
	vec3 glass_color = mix(vec3(.27,.23,.17),vec3(.92,.65,.31),on);
	ALBEDO = mix(wire,glass_color,glass);
	ROUGHNESS = mix(.78,.32,glass);
	METALLIC = 0.0;
	EMISSION = wire*.06*(1.0-glass)+mix(warm,vec3(1.0,.86,.55),.65)*glass*min(bulb_energy*1.1,2.4);
}
"""
	return hanging_surface_shader

func _color_hanging_mesh(node: Node3D,relative: Transform3D,bottom: float,top: float,materials: Array[ShaderMaterial]) -> void:
	if node is MeshInstance3D:
		var inst := node as MeshInstance3D
		if inst.mesh!=null:
			# Capture all active materials before replacing a node-wide override.
			var originals: Array[Material] = []
			for i in range(inst.mesh.get_surface_count()):
				originals.append(inst.get_active_material(i))
			inst.material_override = null
			for i in range(originals.size()):
				var original := originals[i] as BaseMaterial3D
				var mat := ShaderMaterial.new()
				mat.shader = _hanging_shader()
				var tint := Color("#5e4633")
				if original!=null:
					tint = original.albedo_color
					if original.albedo_texture!=null:
						mat.set_shader_parameter("original_image",original.albedo_texture)
						mat.set_shader_parameter("has_image",true)
						if maxf(tint.r,maxf(tint.g,tint.b))<.035: tint = Color.WHITE
					mat.set_shader_parameter("use_vertex_color",original.vertex_color_use_as_albedo)
				mat.set_shader_parameter("original_tint",tint)
				mat.set_shader_parameter("height_plane",Vector4(relative.basis.x.y,relative.basis.y.y,relative.basis.z.y,relative.origin.y))
				mat.set_shader_parameter("glass_bottom",bottom)
				mat.set_shader_parameter("glass_top",top)
				inst.set_surface_override_material(i,mat)
				materials.append(mat)
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		if child is Node3D:
			var part := child as Node3D
			_color_hanging_mesh(part,relative*part.transform,bottom,top,materials)

func _build_jail_gate() -> void:
	# Full-size steel sliding gate in the existing 1.2 m doorway.
	var steel := Color("#414747")
	var worn := Color("#646967")
	for x in [-.60,.60]:
		_box(room,Vector3(x,1.07,-1.1),Vector3(.045,2.14,.19),steel)
	_box(room,Vector3(0,2.14,-1.1),Vector3(1.24,.045,.19),steel)
	# Visible track runs along the reception side of the partition.
	_box(room,Vector3(.615,2.18,GATE_Z),Vector3(2.46,.075,.12),steel)
	jail_gate = AnimatableBody3D.new()
	jail_gate.name = "PuertaReja"
	jail_gate.sync_to_physics = false
	room.add_child(jail_gate)
	jail_gate.position = Vector3(0,0,GATE_Z)
	for x in [-.565,.565]:
		_box(jail_gate,Vector3(x,1.07,0),Vector3(.045,2.06,.065),steel)
	for y in [.065,1.05,2.075]:
		_box(jail_gate,Vector3(0,y,0),Vector3(1.16,.045,.065),steel)
	# Round bars and the steel cross braces share materials.
	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = .014
	bar_mesh.bottom_radius = .014
	bar_mesh.height = 1.98
	bar_mesh.radial_segments = 8
	for i in range(9):
		var bar := MeshInstance3D.new()
		bar.mesh = bar_mesh
		bar.material_override = _mat(worn)
		jail_gate.add_child(bar)
		bar.position = Vector3(-.45+float(i)*.1125,1.07,0)
	_box(jail_gate,Vector3(-.49,1.10,.035),Vector3(.12,.19,.045),steel)
	_box(jail_gate,Vector3(-.43,1.10,.073),Vector3(.07,.16,.035),worn)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.16,2.08,.08)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 1.07
	jail_gate.add_child(collider)
	jail_gate.collision_layer = 1
	jail_gate.collision_mask = 0

func _gate_near(at: Vector3) -> bool:
	var p := room.to_local(at)
	return Vector2(p.x,p.z).distance_to(Vector2(0,GATE_Z))<=2.05

func _tick_jail_gate(delta: float) -> void:
	if not is_instance_valid(jail_gate): return
	var x := jail_gate.position.x
	var target := GATE_TRAVEL if gate_open else 0.0
	var next := move_toward(x,target,delta*1.55)
	gate_blocked = false
	if is_equal_approx(x,next): return
	# Pause the moving gate if the character is in its swept path.
	var p := room.to_local(player.global_position)
	if absf(p.z-GATE_Z)<.38 and p.x>minf(x,next)-.88 and p.x<maxf(x,next)+.88:
		gate_blocked = true
		return
	jail_gate.position.x = next

func _load_floor_texture(fallback: Color) -> Material:
	return _load_horizontal_texture(fallback,"suelo_4ta.png")

func _load_horizontal_texture(fallback: Color,filename: String,ceiling: bool = false) -> Material:
	var path := "res://characters/local/fiesta/"+filename
	if not FileAccess.file_exists(path):
		return _mat(fallback) if ceiling else _qa_house_finish(fallback,true)
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image==null or image.is_empty():
		push_warning("MyCity: textura no válida: "+filename)
		return _mat(fallback) if ceiling else _qa_house_finish(fallback,true)
	var aspect := float(image.get_width())/float(image.get_height())
	var factor := minf(1.0,2048.0/float(maxi(image.get_width(),image.get_height())))
	if factor<1.0:
		image.resize(maxi(1,roundi(image.get_width()*factor)),maxi(1,roundi(image.get_height()*factor)),Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform sampler2D floor_image : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 floor_center;
uniform vec2 crop = vec2(1.0);
uniform float surface_roughness = .82;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	// The landscape texture's long axis follows the full 9.8 m depth.
	// One continuous mapping across both rooms, never tiled.
	vec2 p = world_pos.xz-floor_center.xz;
	vec2 floor_uv = vec2(p.y/9.8,p.x/6.8)+vec2(.5);
	floor_uv = (floor_uv-vec2(.5))*crop+vec2(.5);
	ALBEDO = texture(floor_image,clamp(floor_uv,vec2(0.0),vec2(1.0))).rgb;
	ROUGHNESS = surface_roughness;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("floor_image",ImageTexture.create_from_image(image))
	mat.set_shader_parameter("floor_center",room.global_position+Vector3(0,0,-1.1))
	mat.set_shader_parameter("surface_roughness",.95 if ceiling else .82)
	# Crop rather than stretch so square ceramic tiles stay square.
	var target_aspect := 9.8/6.8
	mat.set_shader_parameter("crop",Vector2(minf(1.0,target_aspect/aspect),minf(1.0,aspect/target_aspect)))
	print("MyCity: ",filename," aplicada una sola vez sobre 6.8 x 9.8 m.")
	return mat

func _load_wall_texture() -> void:
	var path := "res://characters/local/fiesta/pared_4ta.png"
	if not FileAccess.file_exists(path): return
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image==null or image.is_empty():
		push_warning("MyCity: textura de paredes no válida.")
		return
	var aspect := float(image.get_width())/float(image.get_height())
	var factor := minf(1.0,1024.0/float(maxi(image.get_width(),image.get_height())))
	image.resize(maxi(1,roundi(image.get_width()*factor)),maxi(1,roundi(image.get_height()*factor)),Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	creative_wall.set_shader_parameter("wall_image",ImageTexture.create_from_image(image))
	creative_wall.set_shader_parameter("wall_image_width",maxf(.1,2.86*aspect))
	creative_wall.set_shader_parameter("wall_style",4)

func _add_reception_poster() -> void:
	# Local texture, no GLB, no additional light or physics body.
	var path := "res://characters/local/fiesta/cartel_4ta.png"
	if not FileAccess.file_exists(path): return
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image==null or image.is_empty():
		push_warning("MyCity: no se pudo leer el cartel de la 4ta.")
		return
	image.resize(1024,576,Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = .95
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var quad := QuadMesh.new()
	quad.size = Vector2(2.10,1.18125)
	var poster := MeshInstance3D.new()
	poster.mesh = quad
	poster.material_override = material
	poster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(poster)
	# East wall interior surface is x=3.32; desk faces the -X aisle.
	poster.position = Vector3(3.308,1.98,1.10)
	poster.rotation.y = -PI*.5
	poster.set_meta("creative_asset","Cartel 4ta")
	poster.set_meta("creative_texture","cartel_4ta.png")

func _make_lab_player() -> void:
	player = CharacterBody3D.new()
	player.collision_mask = 1
	add_child(player)
	var shape := CapsuleShape3D.new()
	shape.radius = .28
	shape.height = 1.60
	var collider := CollisionShape3D.new()
	collider.shape = shape
	player.add_child(collider)
	player.global_position = ROOM+Vector3(0,.86,2.55)
	play_camera = Camera3D.new()
	play_camera.near = .035
	play_camera.far = 35.0
	play_camera.position.y = .65
	player.add_child(play_camera)
	play_camera.rotation.x = lab_pitch
	play_camera.make_current()

func set_party_hud_hidden(hidden: bool) -> void:
	party_hud_hidden = hidden
	if is_instance_valid(status): status.visible = not hidden

func _update_hud() -> void:
	if is_instance_valid(status):
		status.text = "CALABOZO · F2 editar | WASD caminar | clic derecho mirar"
		if is_instance_valid(player) and _gate_near(player.global_position):
			status.text += "\n[F] "+("Cerrar reja" if gate_open else "Abrir reja")
			if gate_blocked: status.text += " · apártate de la puerta"
		elif is_instance_valid(player) and _entry_near(player.global_position):
			status.text += "\n[F] "+("Cerrar entrada" if entry_open else "Abrir entrada")
			if entry_blocked: status.text += " · apártate de la puerta"

func _input(event: InputEvent) -> void:
	if not is_instance_valid(creative): return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F2:
		if creative.active: creative.close()
		else: creative.open()
		get_viewport().set_input_as_handled()
		return
	if not creative.active and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F:
		if _gate_near(player.global_position):
			gate_open = not gate_open
			get_viewport().set_input_as_handled()
			return
		if _entry_near(player.global_position):
			entry_open = not entry_open
			get_viewport().set_input_as_handled()
			return
	if creative.active and creative.handle_scene_pointer(event):
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(creative): return
	if creative.active:
		creative.handle(event)
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:
		lab_looking = event.pressed
	if event is InputEventMouseMotion and lab_looking:
		lab_yaw -= event.relative.x*.004
		lab_pitch = clampf(lab_pitch-event.relative.y*.004,-1.48,1.48)
		player.rotation.y = lab_yaw
		play_camera.rotation.x = lab_pitch

func _physics_process(delta: float) -> void:
	if not is_instance_valid(creative): return
	if creative.active:
		creative.tick(delta)
		return
	_tick_jail_gate(delta)
	_tick_entry_door(delta)
	_update_hud()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): lab_looking = false
	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): move.z -= 1
	if Input.is_physical_key_pressed(KEY_S): move.z += 1
	if Input.is_physical_key_pressed(KEY_A): move.x -= 1
	if Input.is_physical_key_pressed(KEY_D): move.x += 1
	move = move.normalized().rotated(Vector3.UP,lab_yaw)*2.0
	player.velocity.x = move.x
	player.velocity.z = move.z
	if not player.is_on_floor(): player.velocity.y -= delta*18.0
	else: player.velocity.y = 0.0
	player.move_and_slide()
