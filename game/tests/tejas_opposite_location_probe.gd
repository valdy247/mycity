extends SceneTree
const World = preload("res://cuba_world.gd")
func _initialize() -> void:
	var world := World.new()
	if not world.load_map(): quit(1); return
	world._load_map_edits()
	var ids := ["360422640","397336695","668462302","668462303","668462304","362658317","656858143","668462310"]
	var found: Dictionary = {}
	var serial: Dictionary = {}
	for fp in world.geography.footprints:
		if not String(fp.id) in ids: continue
		found[String(fp.id)] = fp
		var poly: Array = []
		for point in fp.poly: poly.append([point.x,point.y])
		var record := {"center":[fp.center.x,fp.center.y,fp.center.z],"gps":world.geography.unproject(fp.center),"tags":fp.tags,"poly":poly,"faces":[]}
		print("OPPOSITE | id=",fp.id," | center=",fp.center," | gps=",world.geography.coordinate_text(fp.center)," | tags=",fp.tags," | poly=",fp.poly)
		for face in world._street_facing_walls(fp.poly):
			record.faces.append({"a":[face.a.x,face.a.y,face.a.z],"b":[face.b.x,face.b.y,face.b.z],"normal":[face.normal.x,face.normal.y,face.normal.z],"width":Vector3(face.a).distance_to(face.b),"road":face.road.name})
			print("FACE | id=",fp.id," | width=",Vector3(face.a).distance_to(face.b)," | a=",face.a," | b=",face.b," | normal=",face.normal," | road=",face.road)
		serial[String(fp.id)] = record
	for other in ["668462303","668462304","668462302"]:
		var area := 0.0
		for piece in Geometry2D.intersect_polygons(found["397336695"].poly,found[other].poly):
			var sum := 0.0
			for i in range(piece.size()): sum += piece[i].cross(piece[(i+1)%piece.size()])
			area += absf(sum)*.5
		print("INTERSECTION | corner397 vs ",other," | square_metres=",area)
	var output := FileAccess.open("C:/mycity/tejas-opposite-location.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(serial,"  "))
	output.close()
	world.free()
	quit()
