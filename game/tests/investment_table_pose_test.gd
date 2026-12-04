extends SceneTree
const Investment = preload("res://investment_story.gd")
const Legacy = preload("res://albertico_story.gd")
const Business = preload("res://business_mission.gd")
const Person = preload("res://street_person.gd")
var failures := 0

class TestStory extends Investment:
	func _task(_value: String) -> void: pass

class TestActor extends Person:
	func animate(_delta: float,_moving: bool,_speed: float = 0.0) -> void: pass

class TestWorld extends Node:
	func pedestrian_segment_clear(_a: Vector3,_b: Vector3) -> bool: return false

class TestGame extends Node:
	var player: CharacterBody3D
	var pivot: Node3D
	var yaw := 0.0
	var controls := Vector2.ZERO
	func _read_controls() -> Vector2: return controls

func _initialize() -> void: _run.call_deferred()
func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func _solid(parent: Node3D,at: Vector3,size: Vector3) -> void:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

func _area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()): area += poly[i].cross(poly[(i+1)%poly.size()])
	return absf(area)*.5

func _visible_top(camera: Camera3D,table: Node3D) -> float:
	var polygon := PackedVector2Array()
	for p in [Vector3(-.725,.835,-.31),Vector3(.725,.835,-.31),Vector3(.725,.835,.31),Vector3(-.725,.835,.31)]:
		polygon.append(camera.unproject_position(table.to_global(p)))
	var viewport := PackedVector2Array([Vector2.ZERO,Vector2(1280,0),Vector2(1280,720),Vector2(0,720)])
	var area := 0.0
	for clipped in Geometry2D.intersect_polygons(polygon,viewport): area += _area(clipped)
	return area/(1280.0*720.0)

func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var game := TestGame.new()
	stage.add_child(game)
	game.player = CharacterBody3D.new()
	stage.add_child(game.player)
	game.player.position = Vector3(59.559776,110.800819,-.773079)
	game.player.floor_snap_length = .30
	var capsule := CapsuleShape3D.new()
	capsule.radius = .33
	capsule.height = 1.6
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	game.player.add_child(collision)
	game.pivot = Node3D.new()
	game.player.add_child(game.pivot)
	game.pivot.position.y = .65
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	stage.add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.fov = 68.0
	var story := TestStory.new()
	stage.add_child(story)
	story.game = game
	story.world = TestWorld.new()
	stage.add_child(story.world)
	story.actor = TestActor.new()
	stage.add_child(story.actor)
	story.actor.position = Vector3(62,110,0)
	var legacy := Legacy.new()
	stage.add_child(legacy)
	legacy.business = Business.new()
	stage.add_child(legacy.business)
	story.table = legacy._table_model(stage)
	_check(story.table.find_children("*","CollisionObject3D",true,false).is_empty(),"actual legacy table has no collision bodies")
	var original_mesh_transforms: Array = []
	for mesh in story.table.get_children(): original_mesh_transforms.append(mesh.transform)
	for pitch in [-.358292371,-.146905050,-.435]:
		game.pivot.rotation = Vector3(pitch,-2.792653084,0)
		camera.global_transform = game.pivot.global_transform
		var forward := -game.pivot.global_basis.z
		forward.y = 0
		forward = forward.normalized()
		story.table.global_position = game.player.global_position+forward*.82-Vector3.UP*.35
		story.table.rotation.y = atan2(forward.x,forward.z)+PI*.5
		var before := _visible_top(camera,story.table)
		story._table_tick(0.0)
		var after := _visible_top(camera,story.table)
		print("Investment table viewport | pitch=",pitch," old=",before," new=",after)
		_check(after<before*.80,"tabletop occlusion falls at both reported camera pitches")
		_check(after<.5,"tabletop leaves the majority of the viewport visible")
		var ray := camera.project_ray_normal(Vector2(640,360))
		var top_y := story.table.to_global(Vector3(0,.835,0)).y
		var along := (top_y-camera.global_position.y)/ray.y
		var crossing := story.table.to_local(camera.global_position+ray*along)
		_check(along<=0.0 or absf(crossing.x)>.725 or absf(crossing.z)>.31,"tabletop leaves the central viewing ray clear")
		_check(story.table.global_position.y>=110.0,"carried legs stay above the actual floor")
	var grip := story.actor.get_meta("mycity_grip_prop") as Node3D
	_check(grip.get_parent()==story.table and bool(story.actor.get_meta("mycity_table_grip")),"hand solver still grips the same table")
	story.actor.global_position = story.table.to_global(Vector3(0,0,.73))
	var near_edge := grip.to_local(story.actor.global_position)
	for side in [-1.0,1.0]:
		var hand := story.table.to_local(grip.to_global(Vector3(signf(near_edge.x)*.63,-.055,float(side)*.22)))
		_check(absf(hand.z-.31)<.001 and absf(absf(hand.x)-.22)<.001 and absf(hand.y-.735)<.001,"both existing hand targets land immediately under the short tabletop edge")
	story.actor.global_position = Vector3(62,110,0)
	for i in range(original_mesh_transforms.size()): _check(story.table.get_child(i).transform==original_mesh_transforms[i],"installed mesh dimensions and local transforms unchanged")
	_solid(stage,Vector3(60,109.9,0),Vector3(5,.2,5))
	_solid(stage,Vector3(62.45,111.4,0),Vector3(.1,2.8,5))
	_solid(stage,Vector3(57.55,111.4,0),Vector3(.1,2.8,5))
	_solid(stage,Vector3(60,111.4,-2.45),Vector3(5,2.8,.1))
	_solid(stage,Vector3(60,111.4,2.45),Vector3(5,2.8,.1))
	story.carry_table = true
	await physics_frame
	game.controls = Vector2(0,1)
	for i in range(34):
		await physics_frame
		story._walk(1.0/60.0)
	_check(game.player.position.z>.35,"real capsule can walk away from the reported position while carrying")
	story.actor.hide()
	game.controls = Vector2.RIGHT
	for i in range(120):
		await physics_frame
		story._walk(1.0/60.0)
	_check(game.player.position.x>61.8 and game.player.position.x<62.09,"room wall still blocks the real capsule")
	_check(absf(game.player.position.y-110.8)<.03,"floor collision remains active")
	stage.free()
	print("MyCity investment table pose: ","PASS" if failures==0 else "FAIL"," | failures: ",failures)
	quit(0 if failures==0 else 1)
