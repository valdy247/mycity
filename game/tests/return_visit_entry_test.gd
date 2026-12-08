extends SceneTree
const Investment = preload("res://investment_story.gd")

func _initialize() -> void:
	# The previously approved player staging point is within the generic
	# 1.10 m guard but outside the authored conversation clearance.
	var hero := Vector3(-1.52,110,4.02)
	var start := Vector3(-.70,110,5.50)
	var old_min := Investment.return_visit_minimum(false)
	var scene_min := Investment.return_visit_minimum(true)
	var guest: Vector3 = Investment.RETURN_GUEST_PATH[-1]
	if hero.distance_to(guest)>=old_min or hero.distance_to(guest)<=scene_min:
		push_error("Fixture must reproduce the previous separation conflict")
		quit(1)
		return
	for target in Investment.RETURN_GUEST_PATH:
		for i in range(101):
			var step := start.lerp(target,float(i)/100.0)
			if step.distance_to(hero)<=scene_min:
				push_error("Authored entry route overlaps the protagonist")
				quit(1)
				return
		start = target
	print("Return visit staging regression: OK")
	quit()
