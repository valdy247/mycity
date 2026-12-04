extends SceneTree
const World = preload("res://cuba_world.gd")

func _initialize() -> void:
	var world := World.new()
	world.load_map()
	var raw := world.geography.footprints.duplicate(true)
	var home: Dictionary = world._photo_home_target(world.geography.project(23.1223007,-82.3668138))
	var raw_neighbors: Dictionary = world._photo_neighbor_targets(home,"578108825")
	world._load_map_edits()
	for id in ["578108833","578108832"]:
		var original: Dictionary = {}
		var clipped: Dictionary = {}
		for fp in raw:
			if String(fp.id)==id: original = fp
		for fp in world.geography.footprints:
			if String(fp.id)==id: clipped = fp
		var front: Dictionary = raw_neighbors[id].front
		var n: Vector3 = front.normal
		var t := Vector3(n.z,0,-n.x)
		var origin: Vector3 = front.mid
		print("PROBE id=",id," raw front=",front," | raw poly=",original.poly," | clipped poly=",clipped.poly)
		for p in clipped.poly:
			var delta := Vector3(p.x,0,p.y)-origin
			print("PROBE local u=",delta.dot(t)," v=",delta.dot(n))
		for depth in range(0,25):
			var v := -float(depth)*.25
			var hits: Array[float] = []
			for i in clipped.poly.size():
				var a: Vector2 = clipped.poly[i]
				var b: Vector2 = clipped.poly[(i+1)%clipped.poly.size()]
				var da := (Vector3(a.x,0,a.y)-origin).dot(n)-v
				var db := (Vector3(b.x,0,b.y)-origin).dot(n)-v
				if (da<=0)!=(db<=0):
					var p := a.lerp(b,da/(da-db))
					hits.append((Vector3(p.x,0,p.y)-origin).dot(t))
			hits.sort()
			if hits.size()>=2: print("PROBE depth=",-v," hits=",hits," width=",hits[-1]-hits[0])
	world.free()
	quit()
