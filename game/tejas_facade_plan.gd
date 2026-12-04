extends RefCounted
# Geometry-only plan for the identified corner cafe. The source footprint is
# immutable; rounding removes the convex tip, never adds ground over the street.
const RADIUS := 2.0
const CURVE_SEGMENTS := 8
const PORTAL_DEPTH := 2.35

static func signed_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		area += a.x*b.y-b.x*a.y
	return area*.5

static func _valid(poly: PackedVector2Array) -> bool:
	return poly.size()>=3 and absf(signed_area(poly))>.1 and not Geometry2D.triangulate_polygon(poly).is_empty()

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func _world(p: Vector2) -> Vector3:
	return Vector3(p.x,0,p.y)

static func _face(a: Vector2,b: Vector2,source: Dictionary,orientation: float) -> Dictionary:
	var result := source.duplicate(true)
	var axis := (b-a).normalized()
	var normal := Vector2(axis.y,-axis.x)*orientation
	result.a = _world(a)
	result.b = _world(b)
	result.mid = _world((a+b)*.5)
	result.normal = _world(normal)
	return result

static func make(city,fp: Dictionary,face: Dictionary) -> Dictionary:
	var poly: PackedVector2Array = fp.poly.duplicate()
	var faces: Array = []
	if not face.is_empty(): faces.append(face.duplicate(true))
	var result := {"poly":poly,"faces":faces,"curve":[],"lower":poly.duplicate(),"recessed":[],"depth":PORTAL_DEPTH,"ground":4.5,"radius":0.0}
	if face.is_empty() or not _valid(poly): return result
	var first_normal: Vector3 = face.normal
	var best := INF
	var second: Dictionary = {}
	for candidate in city._street_facing_walls(poly):
		if absf(Vector3(candidate.normal).dot(first_normal))>.65: continue
		var score := float(candidate.get("score",INF))
		if score<best:
			best = score
			second = candidate
	if not second.is_empty(): faces.append(second.duplicate(true))
	if faces.size()==2:
		var shared := -1
		for i in range(poly.size()):
			var vertex := _world(poly[i])
			var on_first := minf(vertex.distance_to(face.a),vertex.distance_to(face.b))<.02
			var on_second := minf(vertex.distance_to(second.a),vertex.distance_to(second.b))<.02
			if on_first and on_second:
				shared = i
				break
		if shared>=0:
			var corner := poly[shared]
			var prev := poly[(shared-1+poly.size())%poly.size()]
			var next := poly[(shared+1)%poly.size()]
			var incoming := (corner-prev).normalized()
			var outgoing := (next-corner).normalized()
			var orientation := 1.0 if signed_area(poly)>0.0 else -1.0
			var turn := acos(clampf(incoming.dot(outgoing),-1.0,1.0))
			if incoming.cross(outgoing)*orientation>.01 and turn>.10 and turn<PI-.10:
				var run := minf(RADIUS*tan(turn*.5),minf(corner.distance_to(prev),corner.distance_to(next))*.30)
				var radius := run/tan(turn*.5)
				var start := corner-incoming*run
				var finish := corner+outgoing*run
				var center := start+Vector2(-incoming.y,incoming.x)*orientation*radius
				var arc := PackedVector2Array()
				for i in range(CURVE_SEGMENTS+1):
					arc.append(center+(start-center).rotated(orientation*turn*float(i)/float(CURVE_SEGMENTS)))
				# Pin the last tangent to remove accumulated floating-point drift.
				arc[arc.size()-1] = finish
				var rounded := PackedVector2Array()
				for i in range(poly.size()):
					if i==shared: rounded.append_array(arc)
					else: rounded.append(poly[i])
				if _valid(rounded):
					var extra := 0.0
					for piece in Geometry2D.clip_polygons(rounded,poly): extra += absf(signed_area(piece))
					if extra<.002:
						var shortened: Array = []
						for wall in faces:
							var a := _flat(wall.a)
							var b := _flat(wall.b)
							var other := b if a.distance_to(corner)<.02 else a
							var tangent := start if other.distance_to(prev)<other.distance_to(next) else finish
							if a.distance_to(corner)<.02: a = tangent
							if b.distance_to(corner)<.02: b = tangent
							shortened.append(_face(a,b,wall,orientation))
						faces = shortened
						var curve: Array = []
						for i in range(CURVE_SEGMENTS):
							curve.append(_face(arc[i],arc[i+1],face,orientation))
						poly = rounded
						result.radius = radius
						result.curve = curve
	result.poly = poly
	result.faces = faces
	# Atomic fallback: if either arcade is invalid, retain a closed structural
	# lower floor rather than leaving unsupported/mismatched partial passages.
	var lower := poly.duplicate()
	var recessed: Array = []
	for wall in faces:
		var cut: PackedVector2Array = city._arcade_cut(lower,wall,PORTAL_DEPTH)
		if not _valid(cut):
			result.lower = poly.duplicate()
			result.recessed = []
			return result
		lower = cut
		recessed.append(wall)
	result.lower = lower
	result.recessed = recessed
	return result
