extends SceneTree
const World = preload("res://cuba_world.gd")
const EXPECTED := ["578108833","578108832","578108831","578108830"]
const HOME := "578108825"
var failures := 0

func _check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL photo neighbors: ",message)

func _area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		area += a.x*b.y-b.x*a.y
	return absf(area)*.5

func _pieces_area(pieces: Array) -> float:
	var area := 0.0
	for poly in pieces: area += _area(poly)
	return area

func _initialize() -> void:
	var world := World.new()
	if not world.load_map():
		printerr("FAIL photo neighbors: map unavailable")
		world.free()
		quit(1)
		return
	var pin := world.geography.project(23.1223007,-82.3668138)
	var raw_home: Dictionary = world._photo_home_target(pin)
	_check(not raw_home.is_empty(),"raw photo lookup failed")
	if raw_home.is_empty():
		world.free()
		quit(1)
		return
	_check(String(raw_home.id)==HOME,"unexpected raw residence")
	var raw_neighbors: Dictionary = world._photo_neighbor_targets(raw_home,HOME)
	_check(raw_neighbors.keys()==EXPECTED,"raw ID ordering changed")
	# Reproduce startup: saved edits and protected street clipping first.
	world._load_map_edits()
	var clipped: Dictionary = {}
	for fp in world.geography.footprints:
		if String(fp.id) in EXPECTED or String(fp.id)==HOME:
			clipped[String(fp.id)] = fp.poly.duplicate()
	_check(clipped.has(HOME),"clipped residence missing")
	var home_before: PackedVector2Array = clipped.get(HOME,PackedVector2Array())
	var photo: Dictionary = world._photo_home_target(pin)
	_check(not photo.is_empty(),"clipped photo lookup failed")
	if photo.is_empty():
		world.free()
		quit(1)
		return
	_check(String(photo.id)==HOME,"unexpected clipped residence")
	var neighbors: Dictionary = world._photo_neighbor_targets(photo,HOME)
	_check(neighbors.keys()==EXPECTED,"clipped ID ordering changed")
	_check(not neighbors.has(HOME),"residence selected as neighbor")
	var face: Dictionary = photo.front
	var n: Vector3 = face.normal
	var right := Vector3(n.z,0,-n.x)
	var origin: Vector3 = face.mid
	var previous_along := 0.0
	for id in EXPECTED:
		_check(neighbors.has(id) and clipped.has(id),"missing clipped neighbor "+id)
		if not neighbors.has(id) or not clipped.has(id): continue
		_check(neighbors[id].get("poly") is PackedVector2Array,"render outline missing "+id)
		if not neighbors[id].get("poly") is PackedVector2Array: continue
		var front: Dictionary = neighbors[id].front
		var poly: PackedVector2Array = neighbors[id].poly
		var width := Vector3(front.a).distance_to(front.b)
		if id==EXPECTED[0]: _check(width>=10.0,"Alborada frontage still narrow")
		if id==EXPECTED[1]: _check(width>=11.0,"first colonial frontage still narrow")
		var extra := _pieces_area(Geometry2D.clip_polygons(poly,clipped[id]))
		_check(extra<.002,"shape expands outside clipped footprint "+id+": "+str(extra))
		var street_area := 0.0
		for protected in world.street_geometry.near(world.street_geometry.protected_index,poly):
			street_area += _pieces_area(Geometry2D.intersect_polygons(poly,protected))
		_check(street_area<.002,"shape intersects protected road/sidewalk "+id+": "+str(street_area))
		var delta: Vector3 = front.mid-origin
		var along := delta.dot(right)
		_check(along>previous_along,"neighbors are not ordered to the right "+id)
		_check(Vector3(front.normal).dot(n)>.80 and absf(delta.dot(n))<12.0,"neighbor is not on residence street side "+id)
		previous_along = along
		var lower: PackedVector2Array = world._arcade_cut(poly,front,2.85)
		_check(not lower.is_empty(),"safe arcade cannot be cut "+id)
		# Nine cross-sections of a 0.9m band behind the piers and in front
		# of the rear wall catch a facade extending across a clipped notch.
		for i in range(9):
			var at: Vector3 = Vector3(front.a).lerp(front.b,.1+float(i)*.1)
			for depth in [1.05,1.5,1.95]:
				var point: Vector3 = at-Vector3(front.normal)*float(depth)
				var flat := Vector2(point.x,point.z)
				_check(Geometry2D.is_point_in_polygon(flat,poly),"walking band leaves footprint "+id)
				_check(not Geometry2D.is_point_in_polygon(flat,lower),"walking band blocked by rear wall "+id)
		print("AUDIT clipped OSM=",id," | width=",width," | outside area=",extra," | street area=",street_area," | GPS=",world.geography.coordinate_text(front.mid))
	for fp in world.geography.footprints:
		if String(fp.id)==HOME: _check(fp.poly==home_before,"residence polygon mutated")
	# A recorded player edit must keep the clipped polygon/frontage intact.
	world.map_edits[EXPECTED[0]] = {"paint":"#123456"}
	var edited := world._photo_neighbor_shape(EXPECTED[0],neighbors[EXPECTED[0]].front)
	_check(edited.poly==clipped[EXPECTED[0]],"player-edited footprint must not be flattened")
	if failures==0:
		print("AUDIT photo neighbors: raw/clipped ordering, full safe widths, protected sidewalks, residence preservation and 0.9m clear walking band: PASS")
	world.free()
	quit(0 if failures==0 else 1)
