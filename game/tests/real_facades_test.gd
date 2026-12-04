extends SceneTree
const Facades = preload("res://real_facades.gd")
func _initialize() -> void:
	if Facades.profile("","casa del mimbre","")!="mimbre" or not Facades.NAMES.has("mimbre"):
		quit(1)
		return
	if Facades.profile("437450994","","")!="pilar" or Facades.profile("320464758","","")!="tejas" or Facades.profile("","policlinico abel santamaria","clinic")!="abel" or not Facades.profile("","escuela abel santamaria","school").is_empty():
		quit(1)
		return
	if Facades.profile("362658318","","")!="cuarta" or not Facades.profile("","4ta estacion pnr infanta","police").is_empty():
		quit(1)
		return
	var axes := {"t":Vector2.RIGHT,"n":Vector2.DOWN}
	var wings := Facades._school_ring(axes,Vector2.ZERO,Vector2(50,40))
	if wings.size()!=4:
		quit(1)
		return
	var total := 0.0
	for wing in wings:
		if Geometry2D.is_point_in_polygon(Vector2(25,20),wing):
			quit(1)
			return
		total += Facades._area(wing)
	if absf(total-(2000.0-28.0*22.4))>.1:
		quit(1)
		return
	print("Landmark identities and open school courtyard: PASS")
	quit(0)
