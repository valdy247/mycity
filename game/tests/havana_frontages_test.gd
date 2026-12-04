extends SceneTree
# Synthetic frontage regression checks. No local OSM download required.
const World = preload("res://cuba_world.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func _run() -> void:
	var world := World.new()
	root.add_child(world)
	world.set_process(false)
	var poly := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,8),Vector2(0,8)])
	var face := {"a":Vector3.ZERO,"b":Vector3(10,0,0),"mid":Vector3(5,0,0),"normal":Vector3(0,0,-1),"road":{"arcade_corridor":true},"score":0.0}
	var cut := world._district_cut(poly,face,2.35)
	_check(not cut.is_empty(),"valid rectangular lot supports a continuous setback")
	_check(absf(world._district_area(cut)-56.5)<.05,"setback retains actual lot outline and rear mass")
	_check(world._district_inside(poly,Vector3(5,0,.43),Vector3.RIGHT,Vector3(0,0,-1),.32,.32),"column base fits inside mapped parcel")
	_check(not world._district_inside(poly,Vector3(5,0,.05),Vector3.RIGHT,Vector3(0,0,-1),.32,.32),"column crossing the frontage is rejected")
	var narrow := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,2),Vector2(0,2)])
	_check(world._district_cut(narrow,face,2.35).is_empty(),"narrow footprint keeps its original solid building")
	var concave := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,3),Vector2(4,3),Vector2(4,8),Vector2(0,8)])
	var concave_cut := world._district_cut(concave,face,2.35)
	_check(not concave_cut.is_empty() and world._district_area(concave_cut)<world._district_area(concave),"connected concave parcel can support a safe setback")
	var split := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,8),Vector2(7,8),Vector2(7,2),Vector2(3,2),Vector2(3,8),Vector2(0,8)])
	_check(world._district_cut(split,face,2.35).is_empty(),"disconnected rear mass is rejected rather than joined by a fake wall")
	_check(world._district_home_reserved(poly,[Vector3(5,0,4)]),"saved home inside parcel stays protected")
	_check(not world._district_home_reserved(poly,[Vector3(40,0,40)]),"unrelated parcel can be transformed")
	_check(world._district_tower_levels({"building:levels":"10"},32.5,"levels")==10,"ten storeys are not high-rise family")
	_check(world._district_tower_levels({"building:levels":"11"},35.75,"levels")==11,"eleven storeys qualify")
	_check(world._district_tower_levels({"building:levels":"20"},65.0,"levels")==20,"retain twenty storeys")
	_check(world._district_tower_levels({},65.0,"height")==20,"derive tower storeys from mapped height")
	_check(world._district_tower_levels({},65.0,"estimated")==0,"do not invent towers from estimated height")
	var recesses: Array = []
	var recess_at: Vector3 = world._district_recess(poly,Vector3(5,0,-.045),Vector3.RIGHT,Vector3.FORWARD,1.2,.8,2.2,.2,recesses)
	_check(recesses.size()==1,"valid window creates one real visual cavity")
	_check(absf(recess_at.z-.155)<.001,"window inset is behind the original wall")
	world._district_recess(poly,Vector3(.15,0,-.045),Vector3.RIGHT,Vector3.FORWARD,1.2,.8,2.2,.2,recesses)
	_check(recesses.size()==1,"corner-crossing cavity is rejected")
	var condition_counts: Dictionary = {}
	for i in range(1000):
		var id := str(i*197+13)
		var condition: int = world._district_condition(id)
		_check(condition==world._district_condition(id),"condition remains stable")
		condition_counts[condition] = true
	_check(condition_counts.size()==4,"four occupied-building condition levels; ruin is separate")
	var family_counts: Dictionary = {}
	for i in range(1000):
		var id := str(i*137+41)
		var avenue_family: String = world._district_family(id,true)
		var side_family: String = world._district_family(id,false)
		_check(avenue_family==world._district_family(id,true),"stable avenue family")
		_check(avenue_family!="popular" and side_family!="commercial","family respects street type")
		family_counts[avenue_family] = true
		family_counts[side_family] = true
	_check(family_counts.size()==6,"all six architecture families are represented")
	var split_front := PackedVector2Array([Vector2(0,0),Vector2(6,0),Vector2(10,0),Vector2(10,8),Vector2(0,8)])
	var first_face := face.duplicate(true)
	first_face.b = Vector3(6,0,0)
	first_face.mid = Vector3(3,0,0)
	var complete: Array = world._district_complete_faces(split_front,[first_face])
	_check(complete.size()==2,"aligned second street-facing segment is included")
	var counts := {"special":0,"columns":0,"ruin":0,"open":0}
	var examples: Dictionary = {}
	for i in range(10000):
		var id := str(i*1327+127)
		var profile := world._district_profile(id)
		counts[profile] += 1
		if not examples.has(profile): examples[profile] = id
		_check(profile==world._district_profile(id),"stable profile by OSM identifier")
	var expected := {"special":.10,"columns":.8167,"ruin":.0333,"open":.05}
	for profile in counts:
		_check(absf(float(counts[profile])/10000.0-float(expected[profile]))<.03,"target distribution "+String(profile))
	var side_counts := {3.35:0,6.55:0,9.75:0}
	for i in range(10000):
		var side_height: float = world._district_estimated_side_height(str(i*1327+127))
		side_counts[side_height] += 1
	_check(absf(float(side_counts[3.35])/10000.0-.35)<.04,"one storey side streets")
	_check(absf(float(side_counts[6.55])/10000.0-.40)<.04,"two storey side streets")
	_check(absf(float(side_counts[9.75])/10000.0-.25)<.04,"three storey side streets")
	var shell_surfaces := world.map_surfaces.size()
	var shell_batches := world.box_groups.size()
	world._district_ruin_shell(poly,9.8,27)
	_check(world.map_surfaces.size()==shell_surfaces,"ruin shell does not extrude a solid wall or roof")
	_check(world.box_groups.size()>shell_batches,"ruin shell creates separate masonry pieces")
	# Run the actual mapped-building generation for each feasible style.
	for profile in examples:
		var id := String(examples[profile])
		var fp := {"id":id,"poly":poly,"center":Vector3(5,0,4),"tags":{}}
		_check(world._district_build(fp,Vector2i.ZERO,7.0,"estimated",[face]),"generate "+String(profile))
		var record: Dictionary = world.editable_buildings.get(id,{})
		_check(record.get("district_profile","")==profile,"correct realized profile "+String(profile))
		_check(record.get("poly",PackedVector2Array())==poly,"preserve canonical footprint "+String(profile))
		if profile!="ruin":
			_check(float(record.height)>=4.0,"estimated calzada height no longer defaults to 3.25m")
		else:
			_check(float(record.height)>=6.7,"ruin retains multi-storey standing masonry")
	_check(world._district_calzada({"name":"Calzada del Cerro","aliases":[],"driveable":true}),"Cerro remains a calzada")
	_check(world._district_calzada({"name":"Máximo Gómez","aliases":[],"driveable":true}),"Maximo Gomez remains a calzada")
	var side_face: Dictionary = face.duplicate(true)
	side_face.road = {"name":"Calle local","aliases":[],"driveable":true,"kind":"residential"}
	var side_fp := {"id":"local_side","poly":poly,"center":Vector3(5,0,4),"tags":{}}
	var walkway_count := world.monte_walkways.size()
	_check(world._district_build(side_fp,Vector2i.ZERO,6.0,"estimated",[side_face]),"generate residential side street")
	_check(world.editable_buildings.get("local_side",{}).get("district_profile","")=="residential","side street has no portal")
	_check(world.monte_walkways.size()==walkway_count,"residential street adds no arcade walkway")
	world.free()
	print("MyCity frontage V2: ", "PASS" if failures==0 else "FAIL", " | failures=",failures," | target sample=",counts)
	quit(0 if failures==0 else 1)
