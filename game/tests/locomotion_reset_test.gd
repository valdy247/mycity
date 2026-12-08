extends SceneTree
const Visual = preload("res://mixamo_player.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var visual := Visual.new()
	root.add_child(visual)
	var animator := AnimationPlayer.new()
	visual.add_child(animator)
	visual.animator = animator
	var library := AnimationLibrary.new()
	for clip: String in ["idle","walk","run","sprint","jump"]:
		var animation := Animation.new()
		animation.length = 1.0
		animation.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(clip,animation)
		visual.clips[clip] = clip
	animator.add_animation_library("",library)
	visual.tick(.016,1.65,true)
	if visual.current!="walk":
		quit(1)
		return
	visual.stop_locomotion()
	if visual.current!="idle" or animator.assigned_animation!="idle" or not is_equal_approx(animator.speed_scale,1.0):
		quit(1)
		return
	# An external clip can invalidate the cached state.
	animator.play("walk")
	visual.tick(.016,0.0,true)
	if animator.assigned_animation!="idle":
		quit(1)
		return
	visual.tick(.016,3.6,true)
	visual.stop_locomotion()
	if animator.assigned_animation!="idle":
		quit(1)
		return
	print("Locomotion cinematic reset: OK")
	quit()
