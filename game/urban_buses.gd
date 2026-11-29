extends Node3D
const CityHuman = preload("res://city_human_visual.gd")
const VehicleLights = preload("res://vehicle_lights.gd")
const MapData = preload("res://pilar_map.gd")
const StreetGeometry = preload("res://street_geometry.gd")
const Planner = preload("res://urban_bus_routes.gd")
const TrafficBypass = preload("res://traffic_bypass.gd")
const StreetPerson = preload("res://street_person.gd")
var alight_handler: Callable
var resident_release_handler: Callable
signal stop_priority(stop: Dictionary,bus: CharacterBody3D)
var horn_stream: AudioStreamWAV
var pedestrian_world: Node
const BUS_LENGTH := 9.4
const BUS_WIDTH := 2.45
const MAX_PASSENGERS := 18
const BUS_SAFE_GAP := 1.0
const BUS_BRAKE := 6.0
var safety_shape := BoxShape3D.new()
var data: MapData
var streets: StreetGeometry
var planner := Planner.new()
var buses: Array = []
var stops: Array = []
var materials: Dictionary = {}
var meshes: Dictionary = {}
var serial := 1000000
var pedestrian_update := 0.0
var player_bus: Dictionary = {}
var player_board_stop: Dictionary = {}
var player_exit_requested := false

func setup(map_data: MapData,street_geometry: StreetGeometry,anchor: Vector3,avoid: Array,city: Node = null) -> void:
	pedestrian_world = city
	data = map_data
	streets = street_geometry
	_make_horn()
	safety_shape.size = Vector3(BUS_WIDTH+.12,2.96,BUS_LENGTH+.12)
	planner.setup(data)
	for line in ["MONTE","CERRO"]:
		var route := planner.plan(line,anchor)
		if route.is_empty():
			push_warning("Guagua: no hay circuito vial seguro para "+line)
			continue
		var itinerary := _round_bus_corners(_make_itinerary(route,line))
		if itinerary.size()<4: continue
		var start_index := -1
		for i in range(itinerary.size()):
			var item: Dictionary = itinerary[i]
			if not item.has("stop"): continue
			var p: Vector3 = item.p
			var free := true
			for other in avoid:
				var at: Vector3 = other
				if p.distance_to(at)<15.0:
					free = false
					break
			if free:
				start_index = i
				break
		if start_index<0: continue
		var model := _make_bus(line,buses.size())
		var body: CharacterBody3D = model.body
		var item: Dictionary = itinerary[start_index]
		var stop: Dictionary = item.stop
		var direction: Vector3 = stop.direction
		var start_point: Vector3 = item.p
		body.position = start_point+Vector3.UP*.035
		body.rotation.y = atan2(direction.x,direction.z)
		var bus := {"body":body,"door":model.door,"route":itinerary,"index":start_index,"speed":0.0,"line":line,"dwell":0.0,"active_stop":{},"onboard":[],"transfer":{},"served":0,"blocked":0.0}
		buses.append(bus)
		avoid.append(body.position)
	print("Guaguas urbanas: ",buses.size()," circuitos, ",stops.size()," paradas.")

func _make_horn() -> void:
	horn_stream = AudioStreamWAV.new()
	horn_stream.format = AudioStreamWAV.FORMAT_16_BITS
	horn_stream.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(22050)
	for i in range(11025):
		var t := float(i)/22050.0
		var envelope := minf(t/.025,1.0)*clampf((.50-t)/.08,0.0,1.0)
		var pulse := 1.0 if t<.20 or t>.27 else 0.0
		var wave := sin(t*TAU*310.0)*.65+sin(t*TAU*392.0)*.35
		samples.encode_s16(i*2,int(wave*envelope*pulse*11000.0))
	horn_stream.data = samples

func _horn(body: CharacterBody3D) -> void:
	var audio := body.get_node_or_null("Claxon") as AudioStreamPlayer3D
	if audio==null:
		audio = AudioStreamPlayer3D.new()
		audio.name = "Claxon"
		audio.stream = horn_stream
		audio.unit_size = 9.0
		audio.max_distance = 75.0
		audio.volume_db = -5.0
		body.add_child(audio)
		audio.position = Vector3(0,1.2,4.3)
	audio.play()

# Only walkers in the actual vehicle corridor count as obstacles;
# passengers waiting on the sidewalk do not trigger the horn.
func _pedestrian_blocks(stop: Dictionary,body: CharacterBody3D) -> bool:
	var center: Vector3 = stop.position
	var d: Vector3 = stop.direction
	var side := Vector3(-d.z,0,d.x)
	var approach := maxf(0.0,(center-body.global_position).dot(d))
	for node in get_tree().get_nodes_in_group("bus_yield_walkers"):
		var person := node as Node3D
		if person==null or not person.is_visible_in_tree(): continue
		var offset := person.global_position-center
		if absf(offset.y)>.8: continue
		if absf(offset.dot(side))<BUS_WIDTH*.5+.32 and offset.dot(d)>=-approach-BUS_LENGTH*.5 and offset.dot(d)<=BUS_LENGTH*.5+.8:
			return true
	return false

# Some pedestrians are visual agents rather than collision bodies. The
# bus must still yield to them along its immediate swept corridor.
func _walker_clearance(body: CharacterBody3D,d: Vector3,reach: float) -> float:
	var side := Vector3(-d.z,0,d.x)
	var free := reach
	for node in get_tree().get_nodes_in_group("bus_yield_walkers"):
		var person := node as Node3D
		if person==null or not person.is_visible_in_tree(): continue
		var offset := person.global_position-body.global_position
		if absf(offset.y)>1.0: continue
		var along := offset.dot(d)
		if along<0.0 or along>reach+BUS_LENGTH*.5+.35: continue
		if absf(offset.dot(side))>BUS_WIDTH*.5+.32: continue
		free = minf(free,maxf(0.0,along-BUS_LENGTH*.5-.35))
	return free

# Round steering transitions once when the circuit is created. A bus
# cannot pivot like a taxi. Keep every boarding stop exactly in place.
func _round_bus_corners(raw: Array) -> Array:
	if raw.size()<4: return raw
	var result: Array = []
	for i in range(raw.size()):
		var item: Dictionary = raw[i]
		if item.has("stop"):
			result.append(item)
			continue
		var corner: Vector3 = item.p
		var before: Vector3 = raw[posmod(i-1,raw.size())].p
		var after: Vector3 = raw[(i+1)%raw.size()].p
		var incoming := corner-before
		var outgoing := after-corner
		var short := minf(incoming.length(),outgoing.length())
		if short<1.0 or incoming.normalized().dot(outgoing.normalized())>.975:
			result.append(item)
			continue
		var a := incoming.normalized()
		var b := outgoing.normalized()
		var rounded: Array = []
		for factor in [.46,.35,.25]:
			var trim := minf(9.0,short*float(factor))
			var entry := corner-a*trim
			var exit_point := corner+b*trim
			var count := maxi(5,ceili(trim*2.0/.7))
			rounded.clear()
			var valid := true
			for k in range(count+1):
				var t := float(k)/float(count)
				var p := entry.lerp(corner,t).lerp(corner.lerp(exit_point,t),t)
				var direction := (corner-entry).lerp(exit_point-corner,t).normalized()
				if direction.length_squared()<.5 or not TrafficBypass._on_road(streets,p,direction,BUS_WIDTH,BUS_LENGTH):
					valid = false
					break
				rounded.append({"p":p,"node":""})
			if valid: break
			rounded.clear()
		if rounded.is_empty(): result.append(item)
		else: result.append_array(rounded)
	return result

func _make_itinerary(route: Array[String],line: String) -> Array:
	var result: Array = []
	var since_stop := 160.0
	for i in range(route.size()-1):
		var edge: Dictionary = planner.edges.get(route[i]+":"+route[i+1],{})
		if edge.is_empty(): continue
		var a: Vector3 = data.points[route[i]]
		var b: Vector3 = data.points[route[i+1]]
		var d := (b-a).normalized()
		var length := a.distance_to(b)
		var width := float(edge.width)
		var right := Vector3(-d.z,0,d.x)
		var lane := data.lane_distance(edge,BUS_WIDTH,int(edge.get("lanes_per_direction",1))==2)
		if length>5.0:
			result.append({"p":a+d*minf(3.0,length*.22)+right*lane})
		var is_major := width>=7.2 or planner._corridor(edge,line)
		if length>=15.0 and is_major:
			var midpoint := (a+b)*.5
			var mapped := false
			var stop_name := ""
			var best_poi := 11.0
			for place in data.poi:
				var tags: Dictionary = place.tags
				if tags.get("highway","")!="bus_stop" and not tags.get("public_transport","") in ["platform","stop_position"]: continue
				var location: Vector3 = place.position
				var along := (location-a).dot(d)
				if along<6.0 or along>length-6.0: continue
				var q := a+d*along
				var side_distance := (location-q).dot(right)
				if side_distance< -.75 or side_distance>width*.5+6.0: continue
				if location.distance_to(q)<best_poi:
					best_poi = location.distance_to(q)
					midpoint = q
					mapped = true
					stop_name = String(tags.get("name",""))
			if since_stop>=125.0 or (mapped and since_stop>=55.0):
				var stop := _make_stop(midpoint,d,width,lane,line,edge,mapped,stop_name)
				if not stop.is_empty():
					result.append({"p":stop.position,"stop":stop})
					since_stop = 0.0
		result.append({"p":b+right*lane})
		since_stop += length
	return result

func _on_sidewalk(p: Vector3) -> bool:
	if streets.point_on_road(p): return false
	var q := Vector2(p.x,p.z)
	var tiny := PackedVector2Array([q-Vector2(.02,.02),q+Vector2(.02,-.02),q+Vector2(.02,.02),q+Vector2(-.02,.02)])
	for poly in streets.near(streets.protected_index,tiny):
		if Geometry2D.is_point_in_polygon(q,poly):
			return true
	return false

func _make_stop(mid: Vector3,d: Vector3,width: float,lane: float,line: String,edge: Dictionary,mapped: bool,name_value: String) -> Dictionary:
	var right := Vector3(-d.z,0,d.x)
	var desired := mid+right*data.lane_distance(edge,BUS_WIDTH,true)
	var p := streets.safe_stop_on_edge(edge.a,edge.b,desired,BUS_LENGTH,BUS_WIDTH)
	if not streets.intersection_clear_for_stop(p,BUS_LENGTH,BUS_WIDTH): return {}
	var sidewalk := mid+(p-desired)+right*(width*.5+.70)
	for other in stops:
		var old: Vector3 = other.position
		if old.distance_to(p)<27.0: return {}
	# Full vehicle and waiting queue must fit, not merely the centre point.
	for v in streets.rect(p-d*BUS_LENGTH*.5,p+d*BUS_LENGTH*.5,BUS_WIDTH):
		if not streets.point_on_road(Vector3(v.x,0,v.y)): return {}
	for shift in [-2.3,-1.2,0.0,1.2,2.3]:
		if not _on_sidewalk(sidewalk+d*float(shift)): return {}
	var root := Node3D.new()
	add_child(root)
	root.position = sidewalk+Vector3.UP*.065
	root.rotation.y = atan2(d.x,d.z)
	_part(root,Vector3(0,1.05,0),Vector3(.08,2.1,.08),Color("#77746a"))
	_part(root,Vector3(0,2.05,0),Vector3(.65,.38,.11),Color("#244d78"))
	for side in [-1.0,1.0]:
		var label := Label3D.new()
		label.text = "PARADA"
		label.font_size = 40
		label.pixel_size = .0021
		label.outline_size = 0
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.visibility_range_end = 60.0
		root.add_child(label)
		label.position = Vector3(0,2.05,float(side)*.067)
		label.rotation.y = PI if float(side)<0.0 else 0.0
	var stop := {"position":p,"wait":sidewalk+Vector3.UP*.065,"direction":d,"right":right,"line":line,"name":name_value if not name_value.is_empty() else data.street_label(String(edge.name)),"mapped":mapped,"queue":[],"cooldown":0.0,"root":root,"departing":[]}
	for i in range(3):
		_add_waiter(stop)
	stops.append(stop)
	return stop

func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = .85
		materials[key] = material
	return materials[key] as StandardMaterial3D

func _part(root: Node3D,p: Vector3,dimensions: Vector3,color: Color) -> MeshInstance3D:
	if not meshes.has(dimensions):
		var mesh := BoxMesh.new()
		mesh.size = dimensions
		meshes[dimensions] = mesh
	var instance := MeshInstance3D.new()
	instance.mesh = meshes[dimensions] as BoxMesh
	instance.material_override = _mat(color)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	instance.position = p
	return instance

# Reference-inspired Havana city bus: white/blue livery, flat front,
# panoramic glazing, real wheel openings, and a hollow passenger cabin.
func _bus_strip(root: Node3D,x: float,lo: float,hi: float,y: float,h: float,color: Color) -> void:
	if hi-lo<.025: return
	_part(root,Vector3(x,y,(lo+hi)*.5),Vector3(.065,h,hi-lo),color)

func _bus_wheel(root: Node3D,x: float,z: float,dark: Color,rim: Color) -> void:
	for layer in range(3):
		var mesh := CylinderMesh.new()
		mesh.top_radius = [.51,.32,.13][layer]
		mesh.bottom_radius = mesh.top_radius
		mesh.height = [.29,.055,.065][layer]
		mesh.radial_segments = 16 if layer==0 else 12
		var wheel := MeshInstance3D.new()
		wheel.mesh = mesh
		wheel.material_override = _mat(dark if layer==0 else (rim if layer==1 else dark))
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wheel)
		wheel.rotation.z = PI*.5
		wheel.position = Vector3(x+signf(x)*[0.0,.155,.19][layer],.51,z)

func _bus_glass(root: Node3D,p: Vector3,dimensions: Vector3) -> void:
	var pane := _part(root,p,dimensions,Color("#526b7790"))
	var glass := pane.material_override as StandardMaterial3D
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = .34

func _batch_bus_shell(root: Node3D) -> void:
	# Consolidate all fixed opaque panels into one mesh per material.
	# Keep transparent windows separate for sorting and doors separate
	# for animation. This avoids dozens of independent draw calls.
	var batches: Dictionary = {}
	var originals: Array[MeshInstance3D] = []
	for child in root.get_children():
		if not child is MeshInstance3D: continue
		var part := child as MeshInstance3D
		var material := part.material_override as StandardMaterial3D
		if material==null or material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED: continue
		var key := material.get_instance_id()
		if not batches.has(key):
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			batches[key] = {"surface":surface,"material":material}
		var tool: SurfaceTool = batches[key].surface
		tool.append_from(part.mesh,0,part.transform)
		originals.append(part)
	for key in batches:
		var tool: SurfaceTool = batches[key].surface
		var view := MeshInstance3D.new()
		view.mesh = tool.commit()
		view.material_override = batches[key].material
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(view)
	for part in originals:
		root.remove_child(part)
		part.queue_free()

func _make_bus(line: String,index: int) -> Dictionary:
	var body := CharacterBody3D.new()
	body.name = "Guagua_"+line
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.collision_layer = 1
	body.collision_mask = 1|4|8|32
	add_child(body)
	body.add_to_group("autonomous_traffic")
	var white := Color("#e5e4db")
	var blue := Color("#2986bc")
	var pale_blue := Color("#65afd1")
	var dark := Color("#303739")
	var rubber := Color("#242729")
	var metal := Color("#8b9191")
	var black := Color("#20292d")
	var floor_color := Color("#65645e")
	var half := BUS_LENGTH*.5
	var side_x := BUS_WIDTH*.5-.033
	# Flat underframe with no solid block through the wheel arches.
	_part(body,Vector3(0,.65,0),Vector3(1.40,.35,BUS_LENGTH-.6),dark)
	_part(body,Vector3(0,.91,-.77),Vector3(BUS_WIDTH-.15,.14,7.50),floor_color)
	_part(body,Vector3(.43,.91,3.65),Vector3(1.45,.14,1.30),floor_color)
	_part(body,Vector3(0,.91,4.35),Vector3(BUS_WIDTH-.15,.14,.62),floor_color)
	# Slightly stepped roof shoulders and full-length white roof.
	_part(body,Vector3(0,2.82,0),Vector3(BUS_WIDTH-.02,.30,BUS_LENGTH-.04),white)
	_part(body,Vector3(0,3.00,0),Vector3(BUS_WIDTH-.19,.13,BUS_LENGTH-.17),white)
	# Side skins segmented around both wheel openings and front entrance.
	for side in [-1.0,1.0]:
		var x := float(side)*side_x
		var cuts: Array[float] = [-half,-3.46,-2.18,-.82,.60,1.51,2.79,half]
		# Right side uses a forward door; other side remains continuous.
		if side<0.0:
			cuts.append(2.92)
			cuts.append(4.12)
			cuts.sort()
		for k in range(cuts.size()-1):
			var lo: float = cuts[k]
			var hi: float = cuts[k+1]
			var mid := (lo+hi)*.5
			if side<0.0 and mid>2.92 and mid<4.12: continue
			var arch := absf(mid+2.82)<.64 or absf(mid-2.15)<.64
			var bottom := 1.09 if arch else .39
			_bus_strip(body,x,lo,hi,(bottom+1.46)*.5,1.46-bottom,white)
			_bus_strip(body,x+float(side)*.037,lo,hi,1.28,.30,blue)
			if not arch:
				_bus_strip(body,x+float(side)*.037,lo,hi,.53,.18,pale_blue)
		# Window frames and individual panes leave the cabin genuinely hollow.
		var frames: Array[float] = [-4.62,-3.36,-2.07,-.78,.51,1.80,3.09,4.62]
		if side<0.0:
			frames = [-4.62,-3.36,-2.07,-.78,.51,1.80,2.92,4.12,4.62]
		for k in range(frames.size()-1):
			var lo: float = frames[k]
			var hi: float = frames[k+1]
			if side<0.0 and lo>=2.91 and hi<=4.13: continue
			_bus_strip(body,x,lo,lo+.065,2.03,1.14,dark)
			_bus_strip(body,x,lo,hi,2.64,.13,white)
			_bus_strip(body,x,lo,hi,1.49,.10,dark)
			_bus_glass(body,Vector3(x,2.045,(lo+hi)*.5),Vector3(.025,1.0,maxf(.04,hi-lo-.09)))
		_bus_strip(body,x,4.53,4.68,2.03,1.16,dark)
		for z in [-2.82,2.15]:
			_bus_wheel(body,float(side)*1.07,float(z),rubber,metal)
		# Wheel wells protrude slightly into the cabin above the wheels.
		for z in [-2.82,2.15]:
			_part(body,Vector3(float(side)*.89,1.02,float(z)),Vector3(.57,.35,1.18),dark)
	# Two visible entry steps and a separate sliding pair of door leaves.
	_part(body,Vector3(-.89,.33,3.52),Vector3(.60,.13,1.18),dark)
	_part(body,Vector3(-.67,.60,3.52),Vector3(.76,.13,1.18),floor_color)
	_part(body,Vector3(-.49,.86,3.52),Vector3(.65,.13,1.18),floor_color)
	_part(body,Vector3(-side_x,2.65,3.52),Vector3(.10,.16,1.20),white)
	var door := Node3D.new()
	body.add_child(door)
	door.position = Vector3(-BUS_WIDTH*.5-.045,1.53,3.52)
	for side in [-1.0,1.0]:
		var leaf := Node3D.new()
		door.add_child(leaf)
		leaf.position.z = float(side)*.30
		leaf.set_meta("closed_z",leaf.position.z)
		_part(leaf,Vector3(0,-.60,0),Vector3(.06,1.08,.57),white)
		_part(leaf,Vector3(-.04,-.35,0),Vector3(.035,.24,.57),blue)
		_part(leaf,Vector3(0,1.05,0),Vector3(.06,.10,.57),dark)
		for edge in [-.265,.265]:
			_part(leaf,Vector3(0,.49,float(edge)),Vector3(.06,1.10,.05),dark)
		_bus_glass(leaf,Vector3(0,.49,0),Vector3(.025,1.06,.48))
	# Front fascia: large dark destination board over a split windshield.
	_part(body,Vector3(0,1.05,half-.035),Vector3(BUS_WIDTH-.05,1.24,.09),white)
	_part(body,Vector3(0,1.19,half+.025),Vector3(BUS_WIDTH-.06,.30,.05),blue)
	_part(body,Vector3(0,.62,half+.025),Vector3(BUS_WIDTH-.06,.23,.05),pale_blue)
	_part(body,Vector3(0,.43,half+.045),Vector3(BUS_WIDTH-.08,.16,.16),dark)
	_part(body,Vector3(0,2.68,half),Vector3(BUS_WIDTH-.12,.38,.10),black)
	_part(body,Vector3(0,1.71,half),Vector3(BUS_WIDTH-.12,.12,.10),black)
	for side in [-1.0,1.0]:
		var x := float(side)
		_part(body,Vector3(x*1.10,2.12,half),Vector3(.12,.92,.10),black)
		_bus_glass(body,Vector3(x*.55,2.13,half+.045),Vector3(1.03,.83,.026))
		_part(body,Vector3(x*.91,.93,half+.065),Vector3(.43,.23,.055),dark)
		_part(body,Vector3(x*.91,.93,half+.10),Vector3(.31,.16,.04),Color("#f3efcf"))
		_part(body,Vector3(x*1.12,.91,half+.10),Vector3(.09,.16,.04),Color("#dca54b"))
		var wiper := _part(body,Vector3(x*.53,1.96,half+.08),Vector3(.033,.48,.026),black)
		wiper.rotation.z = x*.60
		_part(body,Vector3(x*1.30,2.37,half-.38),Vector3(.26,.055,.06),black)
		_part(body,Vector3(x*1.39,2.29,half-.38),Vector3(.13,.29,.16),dark)
	_part(body,Vector3(0,2.12,half+.065),Vector3(.045,.92,.08),black)
	_part(body,Vector3(0,.77,half+.07),Vector3(.54,.13,.045),black)
	var sign_label := Label3D.new()
	sign_label.text = line
	sign_label.font_size = 52
	sign_label.pixel_size = .0035
	sign_label.modulate = Color("#e9b96d")
	sign_label.outline_size = 0
	body.add_child(sign_label)
	sign_label.position = Vector3(0,2.68,half+.075)
	var fleet := Label3D.new()
	fleet.text = str(5304+index)
	fleet.font_size = 36
	fleet.pixel_size = .0035
	fleet.modulate = black
	fleet.outline_size = 0
	body.add_child(fleet)
	fleet.position = Vector3(.70,1.57,half+.075)
	var side_id := Label3D.new()
	side_id.text = "TRANSPORTE URBANO"
	side_id.font_size = 36
	side_id.pixel_size = .0030
	side_id.modulate = Color("#e9e9e1")
	side_id.outline_size = 0
	side_id.rotation.y = -PI*.5
	body.add_child(side_id)
	side_id.position = Vector3(-side_x-.046,1.28,-.65)
	# Rear panel and tail lamps.
	_part(body,Vector3(0,1.0,-half+.03),Vector3(BUS_WIDTH-.05,1.28,.09),white)
	_part(body,Vector3(0,1.22,-half-.025),Vector3(BUS_WIDTH-.06,.30,.05),blue)
	_part(body,Vector3(0,2.68,-half),Vector3(BUS_WIDTH-.08,.24,.08),white)
	_part(body,Vector3(0,1.68,-half),Vector3(BUS_WIDTH-.08,.12,.08),dark)
	_bus_glass(body,Vector3(0,2.14,-half-.03),Vector3(2.04,.84,.035))
	for side in [-1.0,1.0]:
		var x := float(side)
		_part(body,Vector3(x*1.09,2.14,-half),Vector3(.13,.94,.10),white)
		_part(body,Vector3(x*1.02,.91,-half-.06),Vector3(.18,.34,.055),Color("#b53d39"))
	# Simple seats and yellow hand rails, visible behind the tinted glass.
	for z in [-3.7,-2.25,-.85,.55,1.95]:
		for side in [-1.0,1.0]:
			var x := float(side)*.74
			_part(body,Vector3(x,1.18,float(z)),Vector3(.72,.16,.46),Color("#51616a"))
			_part(body,Vector3(x,1.48,float(z)-.22),Vector3(.72,.48,.10),Color("#51616a"))
	for x in [-.48,.48]:
		_part(body,Vector3(float(x),2.51,-.6),Vector3(.035,.035,6.6),Color("#c5ae55"))
		for z in [-3.55,-.70,2.1]:
			_part(body,Vector3(float(x),1.75,float(z)),Vector3(.04,1.52,.04),Color("#c5ae55"))
	_batch_bus_shell(body)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(BUS_WIDTH,3.02,BUS_LENGTH)
	collision.shape = shape
	body.add_child(collision)
	collision.position.y = 1.54
	VehicleLights.attach(body,Vector3(.91,.93,half+.127),Vector3(1.02,.91,-half-.095),Vector3(.30,.15,.025),Vector3(.17,.32,.025))
	return {"body":body,"door":door}

func _set_bus_door(door: Node3D,opened: bool) -> void:
	for child in door.get_children():
		var leaf := child as Node3D
		var closed_z := float(leaf.get_meta("closed_z",0.0))
		leaf.position.z = closed_z+signf(closed_z)*.59 if opened else closed_z
		leaf.position.x = -.065 if opened else 0.0

func _person(style: int) -> Node3D:
	var root := StreetPerson.new()
	add_child(root)
	root.setup(style,false,true)
	CityHuman.watch(root)
	return root

func _queue_position(stop: Dictionary,index: int) -> Vector3:
	var base: Vector3 = stop.wait
	var d: Vector3 = stop.direction
	return base+d*(2.3-float(index)*1.45)

func _add_waiter(stop: Dictionary) -> void:
	var queue: Array = stop.queue
	if queue.size()>=4: return
	serial += 1
	var person := _person(serial)
	person.position = _queue_position(stop,queue.size())
	person.set("social_context","bus_wait")
	var right: Vector3 = stop.right
	person.rotation.y = atan2(-right.x,-right.z)
	queue.append({"node":person,"style":serial})

func _walk_waiting(person: Node3D,target: Vector3,delta: float) -> bool:
	# Queue and sidewalk movement obey shared spacing. Boarding and
	# alighting still use the dedicated door-transfer choreography.
	if pedestrian_world!=null:
		var step := person.global_position.move_toward(target,1.8*delta)
		if not pedestrian_world.call("pedestrian_space_clear",person,step,.65):
			return false
	return _walk(person,target,delta)

func _walk(person: Node3D,target: Vector3,delta: float) -> bool:
	if person is StreetPerson:
		return (person as StreetPerson).walk_to(target,delta,1.8)
	return false

# Transfer ownership of an injured waiting, boarding, or departing passenger.
# Remove all queue references before the incident controller moves the NPC.
func detach_incident_person(person: Node3D) -> bool:
	var found := false
	for stop in stops:
		for key in ["queue","departing"]:
			var entries: Array = stop[key]
			for i in range(entries.size()-1,-1,-1):
				if entries[i].node==person:
					entries.remove_at(i)
					found = true
	for bus in buses:
		var transfer: Dictionary = bus.transfer
		if not transfer.is_empty() and transfer.node==person:
			bus.transfer = {}
			found = true
	return found

func join_stop(stop: Dictionary,person: Node3D) -> bool:
	var queue: Array = stop.queue
	if queue.size()>=4 or not person is StreetPerson: return false
	var walker := person as StreetPerson
	walker.reparent(self,true)
	walker.show()
	walker.social_context = "bus_wait"
	queue.append({"node":walker,"style":walker.style_id})
	return true

func _start_stop(bus: Dictionary,stop: Dictionary) -> void:
	bus.active_stop = stop
	bus["exit_wait"] = 0.0
	bus.dwell = 4.0
	bus.served = 0
	bus.speed = 0.0
	var body: CharacterBody3D = bus.body
	body.velocity = Vector3.ZERO
	var direction: Vector3 = stop.direction
	body.rotation.y = atan2(direction.x,direction.z)
	var door: Node3D = bus.door
	_set_bus_door(door,true)

# The doorway is on the right (local -X), at Z=3.52. The floor
# surfaces are at .395, .665, .925 and .98 metres above the bus root.
# Align outside the shell before climbing; never cut diagonally through
# the door leaves, side panels, wheel arch or chassis.
func _transfer_ground(body: CharacterBody3D,point: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*1.2,point-Vector3.UP*.8,2)
	ray.exclude = [body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var ground: Vector3 = hit.position
		return ground
	return Vector3(point.x,.065,point.z)

func _door_transfer_path(body: CharacterBody3D,stop: Dictionary) -> PackedVector3Array:
	var wait: Vector3 = stop.wait
	var local_wait := body.to_local(wait)
	var curb_x := minf(-1.85,local_wait.x)
	var align := _transfer_ground(body,body.to_global(Vector3(curb_x,0,3.52)))
	var outside := _transfer_ground(body,body.to_global(Vector3(-1.65,0,3.52)))
	# Each riser is approached at its actual top height. The final point
	# is entirely inside the aisle before the passenger model disappears.
	return PackedVector3Array([align,outside,
		body.to_global(Vector3(-1.27,.395,3.52)),
		body.to_global(Vector3(-.98,.665,3.52)),
		body.to_global(Vector3(-.71,.925,3.52)),
		body.to_global(Vector3(-.22,.98,3.52)),
		body.to_global(Vector3(.04,.98,3.52))])

func _alighting_exit(body: CharacterBody3D,stop: Dictionary,person: Node3D = null) -> Vector3:
	var wait: Vector3 = stop.wait
	var d: Vector3 = stop.direction
	for offset in [4.0,3.4,5.0,-3.5,-4.5]:
		var candidate := wait+d*float(offset)
		if not _on_sidewalk(candidate): continue
		candidate = _transfer_ground(body,candidate)
		if pedestrian_world!=null:
			if not pedestrian_world.call("pedestrian_space_clear",person,candidate,.7,false): continue
			if not pedestrian_world.call("pedestrian_segment_clear",candidate,candidate): continue
		return candidate
	return Vector3.INF

func _finish_alighting(stop: Dictionary,person: Node3D,exit_point: Vector3) -> void:
	person.remove_meta("bus_transfer")
	person.set("social_context","street")
	var accepted := false
	if alight_handler.is_valid(): accepted = bool(alight_handler.call(person))
	if not accepted:
		var d: Vector3 = stop.direction
		stop.departing.append({"node":person,"time":12.0,"target":exit_point+d*5.0})

func _transfer_tick(bus: Dictionary,delta: float) -> void:
	var stop: Dictionary = bus.active_stop
	var body: CharacterBody3D = bus.body
	var onboard: Array = bus.onboard
	var transfer: Dictionary = bus.transfer
	if not transfer.is_empty():
		var person: Node3D = transfer.node
		if not is_instance_valid(person):
			bus.transfer = {}
			return
		person.remove_meta("conversation_until")
		var path: PackedVector3Array = transfer.path
		var index := int(transfer.index)
		transfer.elapsed = float(transfer.get("elapsed",0.0))+delta
		if index<path.size():
			var target := path[index]
			# Step slowly at the entrance and raise the root with each tread.
			var local := body.to_local(person.global_position)
			var stairs := local.x> -1.70 and local.x<-.15 and absf(local.z-3.52)<.65
			var speed := .9 if stairs else 1.6
			if person is StreetPerson and (person as StreetPerson).walk_to(target,delta,speed):
				transfer.index = index+1
			if int(transfer.index)<path.size() and float(transfer.elapsed)<24.0: return
		if bool(transfer.board):
			var local := body.to_local(person.global_position)
			if int(transfer.index)>=path.size() or local.x> -1.0:
				person.hide()
				onboard.append({"style":int(transfer.style),"remaining":int(transfer.remaining)})
				person.queue_free()
				bus.served = int(bus.served)+1
			else:
				# A timed-out passenger outside the cabin returns to the
				# queue; never close doors on a person in the stairwell.
				var safe := _queue_position(stop,stop.queue.size())
				person.global_position = _transfer_ground(body,safe)
				person.remove_meta("bus_transfer")
				person.set("social_context","bus_wait")
				stop.queue.append({"node":person,"style":int(transfer.style)})
				bus.served = 3
		else:
			var exit_point: Vector3 = transfer.exit
			if int(transfer.index)<path.size():
				# Last-resort recovery after the bounded animation timeout.
				person.global_position = exit_point
			_finish_alighting(stop,person,exit_point)
		bus.transfer = {}
		return
	# Alight one passenger at a time, only when a sidewalk exit is free.
	for i in range(onboard.size()):
		if int(onboard[i].remaining)<=0:
			var exit_point := _alighting_exit(body,stop)
			if not exit_point.is_finite(): break
			var passenger_data: Dictionary = onboard.pop_at(i)
			var path := _door_transfer_path(body,stop)
			path.reverse()
			var person := _person(int(passenger_data.style))
			person.global_position = path[0]
			person.rotation.y = atan2(-body.global_basis.x.x,-body.global_basis.x.z)
			person.set_meta("bus_transfer",true)
			path.append(exit_point)
			bus.transfer = {"node":person,"path":path,"index":1,"board":false,"exit":exit_point,"elapsed":0.0}
			return
	var queue: Array = stop.queue
	if not queue.is_empty() and onboard.size()<(MAX_PASSENGERS-1 if bus==player_bus else MAX_PASSENGERS) and int(bus.served)<3:
		var waiting: Dictionary = queue.pop_front()
		var person: Node3D = waiting.node
		if not is_instance_valid(person): return
		person.set_meta("bus_transfer",true)
		bus.transfer = {"node":person,"path":_door_transfer_path(body,stop),"index":0,"board":true,"style":waiting.style,"remaining":2+posmod(int(waiting.style),3),"elapsed":0.0}
		return
	if bus==player_bus and player_exit_requested and stop!=player_board_stop and float(bus.get("exit_wait",0.0))<8.0:
		bus.exit_wait = float(bus.get("exit_wait",0.0))+delta
		return
	bus.dwell = float(bus.dwell)-delta
	if float(bus.dwell)>0.0: return
	for passenger_data in onboard:
		passenger_data.remaining = int(passenger_data.remaining)-1
	var door: Node3D = bus.door
	_set_bus_door(door,false)
	bus.active_stop = {}
	var route: Array = bus.route
	bus.index = (int(bus.index)+1)%route.size()
	stop.cooldown = 8.0

# Use the entire bus envelope, not a centre ray that misses a van
# at one corner or starts beyond the obstacle when already close.
# Player boarding is only offered at an open, stationary bus door.
func nearby_boarding(at: Vector3) -> Dictionary:
	for bus in buses:
		if bus.active_stop.is_empty() or bus.onboard.size()>=MAX_PASSENGERS: continue
		var body: CharacterBody3D = bus.body
		var entrance := body.to_global(Vector3(-1.65,0,3.52))
		var stop: Dictionary = bus.active_stop
		var wait: Vector3 = stop.wait
		if Vector2(at.x-entrance.x,at.z-entrance.z).length()<3.0 and Vector2(at.x-wait.x,at.z-wait.z).length()<5.0:
			return bus
	return {}

func board_player(bus: Dictionary) -> bool:
	if bus.is_empty() or not player_bus.is_empty() or bus.active_stop.is_empty() or bus.onboard.size()>=MAX_PASSENGERS: return false
	player_bus = bus
	player_board_stop = bus.active_stop
	player_exit_requested = false
	bus.dwell = maxf(float(bus.dwell),2.0)
	return true

func player_exit_position(actor: CharacterBody3D,shape: Shape3D) -> Dictionary:
	if player_bus.is_empty() or player_bus.active_stop.is_empty() or player_bus.active_stop==player_board_stop: return {}
	var stop: Dictionary = player_bus.active_stop
	var body: CharacterBody3D = player_bus.body
	var wait: Vector3 = stop.wait
	var direction: Vector3 = stop.direction
	var space := get_world_3d().direct_space_state
	for offset in [3.4,2.3,1.2,0.0,-1.2,-2.3]:
		var p := wait+direction*float(offset)
		if not _on_sidewalk(p): continue
		var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*.6,p-Vector3.UP*.5,1|2)
		ray.exclude = [actor.get_rid(),body.get_rid()]
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y<.65: continue
		var at: Vector3 = hit.position+Vector3.UP*.86
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY,at)
		query.collision_mask = 1|4|8|16
		query.exclude = [actor.get_rid()]
		if space.intersect_shape(query,1).is_empty(): return {"position":at}
	return {}

func finish_player_ride() -> void:
	player_bus = {}
	player_board_stop = {}
	player_exit_requested = false

func _safety_query(body: CharacterBody3D,at: Vector3,angle: float) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = safety_shape
	query.transform = Transform3D(Basis(Vector3.UP,angle),at+Vector3.UP*1.54)
	query.collision_mask = 1|4|8|32
	query.exclude = [body.get_rid()]
	query.margin = .025
	return query

func _clear_distance(body: CharacterBody3D,d: Vector3,reach: float) -> float:
	var space := get_world_3d().direct_space_state
	var query := _safety_query(body,body.global_position,body.global_rotation.y)
	if not space.intersect_shape(query,1).is_empty():
		# The enlarged sensor may touch curb furniture even when the real
		# bus fits. In that case sweep the actual collision body instead.
		var hit := KinematicCollision3D.new()
		if body.test_move(body.global_transform,d*reach,hit,.001):
			return clampf(hit.get_travel().dot(d),0.0,reach)
		return reach
	query.motion = d*reach
	var fractions := space.cast_motion(query)
	if fractions.size()<2: return 0.0
	return reach*fractions[0]

func _safe_turn(body: CharacterBody3D,angle: float) -> bool:
	var query := _safety_query(body,body.global_position,angle)
	if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return true
	var transform := Transform3D(Basis(Vector3.UP,angle),body.global_position)
	return not body.test_move(transform,Vector3.ZERO,null,.001,true)

func _back_up(bus: Dictionary,body: CharacterBody3D,delta: float) -> bool:
	# A bus already stopped too close to an obstacle can create room
	# for a bypass, but only with clear asphalt behind its full body.
	var remaining := 5.5-float(bus.get("backed_up",0.0))
	if remaining<=0.0: return false
	var forward := body.global_transform.basis.z.normalized()
	var step := minf(.85*delta,remaining)
	var destination := body.global_position-forward*step
	if not TrafficBypass._on_road(streets,destination,forward,BUS_WIDTH,BUS_LENGTH): return false
	if body.test_move(body.global_transform,-forward*(step+.45)): return false
	if not _safe_turn(body,body.global_rotation.y): return false
	body.velocity = -forward*(step/maxf(delta,.001))
	body.move_and_slide()
	bus.backed_up = float(bus.get("backed_up",0.0))+step
	return true

# A long bus cannot steer towards every short offset at a map corner.
# Try a forward curve towards a later waypoint, keeping all pending stops.
# Use the real collision body, not the enlarged sensor, and never move
# the bus during planning. The junction controller still gates execution.
func _recover_bus_route(body: CharacterBody3D,route: Array,index: int) -> Dictionary:
	var origin := body.global_position
	var heading := body.global_basis.z.normalized()
	heading.y = 0.0
	var options: Array = []
	for offset in range(mini(9,route.size())):
		var at := (index+offset)%route.size()
		var item: Dictionary = route[at]
		var target: Vector3 = item.p
		target.y = origin.y
		var distance := origin.distance_to(target)
		if distance>32.0: break
		if distance>=3.5 and (target-origin).dot(heading)>1.0:
			options.append({"index":at,"target":target})
		# A mandatory stop is a possible endpoint, never a skipped point.
		if item.has("stop") or data.signal_nodes.has(String(item.get("node",""))): break
	for option in options.slice(0,5):
		var at := int(option.index)
		var target: Vector3 = option.target
		var next: Vector3 = route[(at+1)%route.size()].p
		next.y = origin.y
		var exit_heading := (next-target).normalized()
		var item: Dictionary = route[at]
		if item.has("stop"): exit_heading = item.stop.direction
		if exit_heading.length_squared()<.1: exit_heading = (target-origin).normalized()
		var distance := origin.distance_to(target)
		for reach in [.32,.48]:
			var handle := clampf(distance*float(reach),1.5,9.0)
			var control_a := origin+heading*handle
			var control_b := target-exit_heading*handle
			var previous := origin
			var previous_heading := heading
			var points: Array = []
			var valid := true
			var count := maxi(5,ceili(distance/.65))
			for i in range(1,count+1):
				var t := float(i)/float(count)
				var p := origin.bezier_interpolate(control_a,control_b,target,t)
				var motion := p-previous
				if motion.length_squared()<.0025:
					valid = false
					break
				var d := motion.normalized()
				# Avoid impossible pivot turns or curves with tight curvature.
				if d.dot(previous_heading)<.94 or not TrafficBypass._on_road(streets,p,d,BUS_WIDTH,BUS_LENGTH):
					valid = false
					break
				var pose := Transform3D(Basis(Vector3.UP,atan2(d.x,d.z)),previous)
				if body.test_move(pose,Vector3.ZERO,null,.001,true) or body.test_move(pose,motion,null,.001):
					valid = false
					break
				points.append({"p":p,"node":"","bypass":true})
				previous = p
				previous_heading = d
			if valid and not points.is_empty():
				return {"path":points,"resume":at}
	return {}

func tick(delta: float,boost_requested: bool = false) -> void:
	for bus in buses:
		var boosted: bool = boost_requested and not player_bus.is_empty() and bus==player_bus and not player_exit_requested
		var body: CharacterBody3D = bus.body
		body.set_meta("traffic_priority",BUS_LENGTH)
		body.set_meta("traffic_servicing",not bus.active_stop.is_empty())
		if not bus.active_stop.is_empty():
			TrafficBypass.reset_watchdog(bus)
			bus.traffic_stall = 0.0
			bus.traffic_last = body.global_position
			_transfer_tick(bus,delta)
			continue
		var original: Array = bus.route
		var watch_index := int(bus.get("resume_index",0)) if not bus.get("detour",[]).is_empty() else int(bus.index)
		var restored := TrafficBypass.watchdog(bus,body,streets,original,watch_index,BUS_WIDTH,BUS_LENGTH,2.96,delta,true,18.0)
		if restored>=0:
			bus.index = restored
			bus.detour = []
			bus.detour_index = 0
			bus.blocked_stop_wait = 0.0
			continue
		var detour: Array = bus.get("detour",[])
		var detouring := not detour.is_empty()
		var route: Array = detour if detouring else original
		var index := int(bus.get("detour_index",0)) if detouring else int(bus.index)
		var item: Dictionary = route[index]
		var target: Vector3 = item.p
		target.y = body.position.y
		var diff := target-body.position
		var distance := diff.length()
		var stalled := TrafficBypass.stalled(bus,body,delta)
		var junction_limit := TrafficBypass.junction_gate(bus,body,streets,route,index,not detouring,BUS_WIDTH,BUS_LENGTH,2.96,delta,original if detouring else [],int(bus.get("resume_index",0)))
		bus.junction_limit = junction_limit
		if TrafficBypass.cooperate(bus,body,streets,BUS_WIDTH,BUS_LENGTH,2.96,delta,stalled,target): continue
		if bool(bus.get("cooperative_rejoin",false)):
			bus.cooperative_rejoin = false
			if detouring: bus.index = int(bus.resume_index)
			bus.detour = []
			continue
		bus.horn_cooldown = maxf(0.0,float(bus.get("horn_cooldown",0.0))-delta)
		var priority_stop: Dictionary = {}
		if not detouring:
			if item.has("stop"):
				priority_stop = item.stop
			else:
				var following: Dictionary = original[(index+1)%original.size()]
				if following.has("stop"): priority_stop = following.stop
		var approaching_stop := false
		if not priority_stop.is_empty():
			var stop_at: Vector3 = priority_stop.position
			var stop_dir: Vector3 = priority_stop.direction
			var stop_diff := stop_at-body.global_position
			approaching_stop = (item.has("stop") and distance<.30) or (stop_diff.length()<22.0 and stop_diff.dot(stop_dir)>-.5 and body.global_transform.basis.z.dot(stop_dir)>.75)
		var pedestrian_blocked := false
		if approaching_stop:
			pedestrian_blocked = _pedestrian_blocks(priority_stop,body)
			var stop_at: Vector3 = priority_stop.position
			stop_at.y = body.position.y
			var stop_dir: Vector3 = priority_stop.direction
			var berth := _safety_query(body,stop_at,atan2(stop_dir.x,stop_dir.z))
			var berth_blocked := not get_world_3d().direct_space_state.intersect_shape(berth,1).is_empty()
			if berth_blocked:
				var pose := Transform3D(Basis(Vector3.UP,atan2(stop_dir.x,stop_dir.z)),stop_at)
				berth_blocked = body.test_move(pose,Vector3.ZERO,null,.001,true)
			var approach_blocked := distance>.3 and _clear_distance(body,diff.normalized(),distance)<distance-.08
			if pedestrian_blocked or berth_blocked or approach_blocked:
				if float(bus.horn_cooldown)<=0.0:
					bus.horn_cooldown = 3.5
					_horn(body)
					stop_priority.emit(priority_stop,body)
				# Bound the wait for a genuinely unusable berth. Keep its
				# passengers and retry the same stop on the next circuit.
				var stop_root: Node3D = priority_stop.root
				var stop_id := stop_root.get_instance_id()
				if int(bus.get("blocked_stop_id",0))!=stop_id:
					bus.blocked_stop_id = stop_id
					bus.blocked_stop_wait = 0.0
				if stalled>1.0 or (item.has("stop") and distance<.30):
					bus.blocked_stop_wait = float(bus.get("blocked_stop_wait",0.0))+delta
				if float(bus.get("blocked_stop_wait",0.0))>=12.0 and item.has("stop") and (pedestrian_blocked or berth_blocked or approach_blocked):
					bus.index = (index+1)%original.size()
					bus.blocked_stop_wait = 0.0
					bus.traffic_stall = 0.0
					print("Guagua ",bus.line,": parada temporalmente obstruida; vuelve en el siguiente circuito.")
					continue
				# Stop only for walkers in the actual path or when opening
				# doors at an occupied berth, not a distant obstruction.
				if item.has("stop") and distance<.30 and (pedestrian_blocked or berth_blocked):
					body.velocity = Vector3.ZERO
					bus.speed = 0.0
					continue
			else:
				bus.blocked_stop_wait = 0.0
		if distance<.30:
			bus.traffic_stall = 0.0
			body.velocity = Vector3.ZERO
			if item.has("stop"):
				_start_stop(bus,item.stop)
			elif detouring:
				bus.detour_index = index+1
				if int(bus.detour_index)>=detour.size():
					bus.detour = []
					bus.index = int(bus.resume_index)
			else:
				bus.index = (index+1)%route.size()
			continue
		var d := diff.normalized()
		var speed := minf(17.0 if boosted else 8.5,maxf(.75,sqrt(2.0*3.5*distance)))
		if item.has("stop"):
			speed = minf(speed,maxf(.75,distance*.75))
		var next_target: Vector3 = original[int(bus.get("resume_index",0))].p if detouring and index==route.size()-1 else route[(index+1)%route.size()].p
		var next_dir := (next_target-target).normalized()
		if next_dir.length_squared()>.1 and d.dot(next_dir)<.85:
			speed = minf(speed,maxf(1.1,distance*.7))
		var current_speed := float(bus.speed)
		var reach := maxf(14.0,current_speed*current_speed/(2.0*BUS_BRAKE)+5.0)
		if detouring: reach = maxf(2.0,current_speed*current_speed/(2.0*BUS_BRAKE)+1.2)
		elif next_dir.length_squared()>.1 and d.dot(next_dir)<.85:
			reach = minf(reach,distance+2.0)
		reach = minf(reach,distance+BUS_SAFE_GAP)
		var walker_free := _walker_clearance(body,d,reach)
		if walker_free<reach-.05 and float(bus.horn_cooldown)<=0.0:
			var ahead := body.global_position+d*(walker_free+BUS_LENGTH*.5+.35)
			var best := INF
			var safe_wait := Vector3.ZERO
			for edge in data.roads_near(ahead,12.0):
				if not bool(edge.driveable): continue
				var a: Vector3 = edge.a
				var b: Vector3 = edge.b
				var axis := (b-a).normalized()
				if absf(axis.dot(d))<.75: continue
				var center := Geometry3D.get_closest_point_to_segment(ahead,a,b)
				var dist := ahead.distance_squared_to(center)
				if dist>=best: continue
				var right := Vector3(-d.z,0,d.x)
				var candidate := center+right*(float(edge.width)*.5+.75)
				if not _on_sidewalk(candidate): continue
				best = dist
				safe_wait = candidate
			if best<INF:
				bus.horn_cooldown = 3.5
				_horn(body)
				stop_priority.emit({"position":ahead,"direction":d,"wait":safe_wait},body)
		var free := minf(_clear_distance(body,d,reach),walker_free)
		var blocked := free<reach-.05
		# Distinguish a short impossible steering target from a legitimate
		# wait at a crossing or a blocked stop. Probe at most every 4s.
		if stalled>4.0 and not detouring and distance>.30 and float(bus.get("retreat_remaining",0.0))<=0.0 and Time.get_ticks_msec()>=int(bus.get("route_recovery_after",0)):
			bus.route_recovery_after = Time.get_ticks_msec()+4000
			var repair := _recover_bus_route(body,original,index)
			if repair.is_empty() and blocked and walker_free>=reach-.05:
				repair = TrafficBypass.requested_left_pass(body,original,index,streets,BUS_WIDTH,BUS_LENGTH,data.signal_nodes,2.96)
			if not repair.is_empty():
				bus.detour = repair.path
				bus.detour_index = 0
				bus.resume_index = int(repair.resume)
				bus.traffic_stall = 0.0
				bus.speed = 0.0
				body.velocity = Vector3.ZERO
				print("Guagua ",bus.line,": trayectoria de recuperación validada; punto ",index," -> ",bus.resume_index)
				continue
		if stalled>10.0 and Time.get_ticks_msec()>=int(bus.get("stall_report_after",0)):
			bus.stall_report_after = Time.get_ticks_msec()+30000
			var collision := KinematicCollision3D.new()
			var names: Array[String] = []
			if body.test_move(body.global_transform,d*minf(distance,3.0),collision,.001):
				for k in range(collision.get_collision_count()):
					var collider := collision.get_collider(k)
					if is_instance_valid(collider) and collider is Node: names.append(String(collider.get_path()))
			print("Guagua detenida ",bus.line," punto=",index," parada=",item.has("stop")," posición=",body.global_position," destino=",target," espacio=",snappedf(free,.01)," cruce=",snappedf(junction_limit,.01)," peatones=",snappedf(walker_free,.01)," colisión real=",names)
		var safe_speed := sqrt(2.0*BUS_BRAKE*maxf(0.0,free-BUS_SAFE_GAP))
		if blocked:
			speed = minf(speed,safe_speed)
		speed = TrafficBypass.junction_speed(speed,junction_limit,BUS_BRAKE)
		bus.bypass_cooldown = maxf(0.0,float(bus.get("bypass_cooldown",0.0))-delta)
		if not bool(body.get_meta("junction_guard",false)) and float(bus.get("retreat_remaining",0.0))<=0.0 and (stalled>(5.0 if detouring else 1.0) or (not detouring and not approaching_stop and TrafficBypass.early_lane_pass(body,streets,blocked,free))) and float(bus.bypass_cooldown)<=0.0:
			bus.bypass_cooldown = 1.8
			if detouring:
				# A detour stopped at a crossing is not a failed detour.
				if stalled<5.0: continue
				bus.detour = []
				bus.index = int(bus.resume_index)
				continue
			# A stop remains the destination; the recovery may approach
			# it from the opposing lane but may not skip the boarding.
			var choice := TrafficBypass.recover(body,original,index,streets,BUS_WIDTH,BUS_LENGTH,data.signal_nodes,2.96)
			if not choice.is_empty():
				bus.detour = choice.path
				bus.detour_index = 0
				bus.resume_index = int(choice.resume)
				bus.traffic_stall = 0.0
				bus.speed = minf(current_speed,2.0)
				body.velocity = Vector3.ZERO
				continue
		if not detouring and TrafficBypass.retreat(bus,body,streets,BUS_WIDTH,BUS_LENGTH,delta,stalled>3.5 and current_speed<.12):
			bus.speed = 0.0
			continue
		if stalled<.1 and not blocked: bus.backed_up = 0.0
		if detouring: speed = minf(speed,3.5)
		bus.speed = move_toward(current_speed,speed,delta*(BUS_BRAKE if speed<current_speed else (4.5 if boosted else 2.5)))
		# Hard safety cap: the bus cannot move into its stopping gap even
		# when a player suddenly drives across its route.
		if blocked:
			bus.speed = minf(minf(float(bus.speed),safe_speed),maxf(0.0,free-BUS_SAFE_GAP)/maxf(delta,.001))
		var angle := lerp_angle(body.rotation.y,atan2(d.x,d.z),minf(delta*3.5,1.0))
		if not _safe_turn(body,angle):
			body.velocity = Vector3.ZERO
			bus.speed = 0.0
			continue
		var old_angle := body.rotation.y
		body.rotation.y = angle
		var advance := d*TrafficBypass.junction_advance(minf(float(bus.speed)*delta,distance),junction_limit)
		# Test the real body before moving; avoid slide/push on contact.
		if body.test_move(body.global_transform,advance):
			body.rotation.y = old_angle
			body.velocity = Vector3.ZERO
			bus.speed = 0.0
			continue
		body.velocity = advance/maxf(delta,.001)
		body.move_and_slide()
	pedestrian_update += delta
	if pedestrian_update<.10: return
	var elapsed := pedestrian_update
	pedestrian_update = 0.0
	var camera := get_viewport().get_camera_3d()
	for stop in stops:
		var at: Vector3 = stop.wait
		var near := camera==null or camera.global_position.distance_squared_to(at)<32400.0
		var queue: Array = stop.queue
		for i in range(queue.size()):
			var person: Node3D = queue[i].node
			person.visible = near
			if near:
				_walk_waiting(person,_queue_position(stop,i),elapsed)
		var departing: Array = stop.departing
		for i in range(departing.size()-1,-1,-1):
			var entry: Dictionary = departing[i]
			var person: Node3D = entry.node
			entry.time = float(entry.time)-elapsed
			var target: Vector3 = entry.target
			if near and _on_sidewalk(target):
				_walk_waiting(person,target,elapsed)
			person.visible = near
			if float(entry.time)<=0.0:
				if resident_release_handler.is_valid() and person is StreetPerson: resident_release_handler.call((person as StreetPerson).style_id)
				person.queue_free()
				departing.remove_at(i)
		stop.cooldown = maxf(0.0,float(stop.cooldown)-elapsed)
		if float(stop.cooldown)<=0.0 and queue.size()<3 and not bool(stop.get("pedestrian_managed",false)):
			_add_waiter(stop)
			stop.cooldown = 12.0
