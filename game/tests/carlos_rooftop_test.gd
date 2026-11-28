extends SceneTree
const Roof = preload("res://carlos_rooftop.gd")
func _initialize() -> void:
	var slots := Roof.plan()
	var okay := not slots.is_empty()
	var last_row := -1
	for slot in slots:
		var p: Vector3 = slot.p
		var size: Vector3 = slot.size
		var row := int(slot.row)
		if row<last_row or size.x<=0 or absf(p.x)+size.x*.5>Roof.WIDTH*.5+.01: okay = false
		if row>=4 and row<=8 and absf(p.x)<.6+size.x*.5-.005: okay = false
		if row==9 and absf(p.x)<1.0+size.x*.5-.005: okay = false
		last_row = row
	print("Carlos rooftop geometry: ", "PASS" if okay else "FAIL", " · ",slots.size()," blocks")
	quit(0 if okay else 1)
