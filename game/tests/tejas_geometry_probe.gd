extends SceneTree
const World = preload("res://cuba_world.gd")

func _initialize() -> void:
	var world := World.new()
	if not world.load_map():
		quit(1)
		return
	var raw: Dictionary = {}
	for fp in world.geography.footprints:
		if String(fp.id)=="360422640": raw = fp.duplicate(true)
	if raw.is_empty():
		printerr("TEJAS missing cafe footprint")
		world.free()
		quit(1)
		return
	print("TEJAS RAW center=",raw.center," gps=",world.geography.coordinate_text(raw.center)," tags=",raw.tags," poly=",raw.poly)
	world._load_map_edits()
	var cafe: Dictionary = {}
	for fp in world.geography.footprints:
		if String(fp.id)=="360422640": cafe = fp
	print("TEJAS CLIPPED=",cafe)
	if not cafe.is_empty():
		var faces: Array = world._street_facing_walls(cafe.poly)
		print("TEJAS front=",world._front_edge(cafe.poly))
		for face in faces:
			print("TEJAS STREET FACE width=",Vector3(face.a).distance_to(face.b)," normal=",face.normal," a=",face.a," b=",face.b," score=",face.get("score")," road=",face.road)
		var poly: PackedVector2Array = cafe.poly
		for i in range(poly.size()):
			var a := poly[(i-1+poly.size())%poly.size()]
			var b := poly[i]
			var c := poly[(i+1)%poly.size()]
			print("TEJAS VERTEX index=",i," p=",b," prev=",b.distance_to(a)," next=",c.distance_to(b)," turn=",rad_to_deg((b-a).angle_to(c-b)))
	world.free()
	quit()
