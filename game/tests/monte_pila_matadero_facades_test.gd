extends SceneTree
# CPU geometry/catalog/replacement checks using the real clipped local map.
# This isolated runner does not open or write gameplay checkpoints.
const World = preload("res://cuba_world.gd")
const Facades = preload("res://real_facades.gd")
const Block = preload("res://monte_pila_matadero_facades.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool,message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL Monte block: ",message)

func fingerprint(value: Variant) -> String:
	return var_to_bytes(value).hex_encode().sha256_text()

func _triangles_valid(geometry: Dictionary) -> bool:
	var vertices: PackedVector3Array = geometry.vertices
	if vertices.is_empty() or vertices.size()%3!=0: return false
	for i in range(0,vertices.size(),3):
		for j in range(3):
			if not vertices[i+j].is_finite(): return false
		if (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).length_squared()<.000000000001: return false
	return true

func _run() -> void:
	var world := World.new()
	root.add_child(world)
	world.set_process(false)
	check(world.geography.load_map(),"local OSM loads")
	world.street_geometry.build(world.geography)
	world._load_map_edits()
	world.real_facades.monte_block.prepare(world)
	var block = world.real_facades.monte_block
	var roads_before := fingerprint(world.geography.roads)
	var outlines_before := fingerprint(world.geography.footprints)
	var found: Dictionary = {}
	for fp in world.geography.footprints: found[String(fp.id)] = fp
	check(Block.IDS.size()==34,"surveyed scope includes 34 retained frontline buildings")
	check(not Block.IDS.has("656857798") and not Block.IDS.has("656857801") and not Block.IDS.has("578665351"),"removed and hidden rear buildings cannot be resurrected by profiles")
	check(Block.profile_for("outside-block").is_empty(),"unidentified building has no profile")
	var enabled_ordinary := 0
	var portal_runs: Array = []
	for id in Block.IDS:
		var spec := Block.profile_for(id)
		if spec.is_empty(): continue
		if Block.uses_legacy(id):
			check(block.make_plan(found[id]).is_empty(),"legacy home/neighbors cannot enter full replacement: "+id)
			check(Facades.profile(id,"","")!="monte_pila_matadero","legacy renderer keeps priority: "+id)
			if bool(spec.get("preserve_existing_colors",false)):
				var mat := world._mat("legacy_probe_"+id,Color("#6789ab"))
				check(block.legacy_material(id,"trim_color",mat)==mat,"missing explicit legacy palette field preserves original material: "+id)
			continue
		enabled_ordinary += 1
		check(found.has(id),"enabled surveyed footprint survives current road clipping: "+id)
		if not found.has(id): continue
		var fp: Dictionary = found[id]
		var before := fingerprint(fp)
		var plan: Dictionary = block.make_plan(fp)
		check(not plan.is_empty(),"valid all-or-nothing replacement plan: "+id)
		if plan.is_empty(): continue
		check(plan.poly==fp.poly,"canonical outline is preserved: "+id)
		check(absf(Block.area(plan.envelope)-Block.area(fp.poly))<.001,"render envelope only removes numerical zero-area clipping spikes: "+id)
		check(_triangles_valid(world._extrusion_geometry(plan.envelope,.5,3.0)),"complete roof envelope has no degenerate fin triangles: "+id)
		for core in [plan.lower,plan.upper]:
			check(Block.valid_polygon(core),"closed envelope is triangulable: "+id)
			var outside := 0.0
			for piece in Geometry2D.clip_polygons(core,fp.poly): outside += Block.area(piece)
			check(outside<.02,"structure remains a subset of its parcel: "+id)
			check(_triangles_valid(world._extrusion_geometry(core,.5,3.0)),"structural sides, top and underside have finite nondegenerate triangles: "+id)
		if id=="408213196":
			var porch_pieces := Geometry2D.clip_polygons(plan.poly,plan.lower)
			check(porch_pieces.size()==1,"curved two-front arcade is one connected region, without notch fins")
		var children_before := world.get_child_count()
		var tile := Vector2i(floori(fp.center.x/96.0),floori(fp.center.z/96.0))
		var built: Dictionary = block.build(fp,tile)
		check(not built.is_empty(),"replacement emits the prevalidated plan: "+id)
		if float(plan.depth)>.1:
			for face in plan.faces:
				portal_runs.append({"id":id,"face":face,"depth":float(plan.depth)})
		check(String(world.editable_buildings.get(id,{}).get("facade_profile",""))=="monte_pila_matadero","editable metadata marks actual replacement: "+id)
		var shapes_before := fingerprint(world.map_collision)
		check(block.build(fp,tile).is_empty(),"same ID cannot emit duplicate replacement: "+id)
		check(shapes_before==fingerprint(world.map_collision),"duplicate request adds no second shell/collider: "+id)
		check(before==fingerprint(fp),"renderer does not mutate footprint/tags: "+id)
		for index in range(children_before,world.get_child_count()):
			var node := world.get_child(index)
			check(node is StaticBody3D or node is MeshInstance3D or node is MultiMeshInstance3D or node is Label3D,"new nodes remain compatible with compiled cache")
		check(Facades.profile(id,"","")=="monte_pila_matadero","ordinary building is selected before generic rendering: "+id)
	check(block.built_ids.size()==enabled_ordinary,"exactly one replacement per enabled ordinary profile")
	check(roads_before==fingerprint(world.geography.roads),"road axes, widths, names and directions remain byte-identical")
	check(outlines_before==fingerprint(world.geography.footprints),"all clipped footprints remain byte-identical")
	var raw: Dictionary = found["656857813"]
	var synthetic := {"enabled":true,"height_m":7.8,"levels":2,"ground_height_m":3.8,"portal_depth_m":1.9}
	check(not block.make_plan(raw,synthetic).is_empty(),"recessed row at >9m asphalt gap is not snapped forward or lost by generic matcher")
	check(block.make_plan(raw,{"enabled":true,"height_m":NAN}).is_empty(),"invalid profile is rejected before emitting geometry")
	for item in world.mats.values():
		check(is_equal_approx(item.albedo_color.a,1.0) and item.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"all new building materials remain opaque")
	# Probe a player-sized capsule along each complete arcade run against the
	# generated structural and column colliders. A single clear patch cannot
	# demonstrate that a pedestrian can traverse the rest of the frontage.
	world._flush_footprints()
	await physics_frame
	await physics_frame
	var capsule := CapsuleShape3D.new()
	capsule.radius = .27
	capsule.height = 1.55
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var probe_count := 0
	for run in portal_runs:
		var face: Dictionary = run.face
		var a: Vector3 = face.a
		var b: Vector3 = face.b
		var t := (b-a).normalized()
		var n: Vector3 = face.normal
		var distance := a.distance_to(b)
		var count := maxi(2,ceili((distance-1.7)/.35))
		var clear := true
		for index in range(count+1):
			var station := lerpf(.85,distance-.85,float(index)/count)
			var point := a+t*station-n*((float(run.depth)+.70)*.5)+Vector3.UP*.82
			query.transform = Transform3D(Basis.IDENTITY,point)
			if not world.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): clear = false
			probe_count += 1
		check(clear,"player capsule traverses the entire arcade frontage: "+String(run.id))
	print("MONTE PILA ARCADES | capsule_probes=",probe_count," | complete_runs=",portal_runs.size())
	var snapshot := block.report()
	var restored := Block.new()
	restored.restore_report(snapshot)
	check(restored.report()==snapshot,"compiled-cache diagnostic state restores exactly")
	print("MONTE PILA MODULE | ",JSON.stringify(block.report()))
	print("MONTE PILA TEST | checks=",checks," | failures=",failures)
	world.free()
	quit(0 if failures==0 else 1)
