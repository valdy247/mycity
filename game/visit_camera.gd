extends Node3D
# A single physical camera in the existing viewport, not an extra render pass.
# Cut only when the speaker/action changes; validate walls and furniture.
var camera: Camera3D
var previous: Camera3D
var body: CharacterBody3D
var active := false
const MASK := 1|2|4|8|16|32|256

func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "AlberticoCinematic"
	add_child(camera)
	camera.near = .055
	camera.far = 38.0

func _clear(a: Vector3,b: Vector3) -> bool:
	if a.distance_squared_to(b)<.001: return true
	var query := PhysicsRayQueryParameters3D.create(a,b,MASK)
	query.exclude = [body.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _free(at: Vector3) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = .19
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY,at)
	query.collision_mask = MASK
	query.exclude = [body.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _blocked_by_listener(at: Vector3,focus: Vector3,listener: Vector3) -> bool:
	# The player's collision RID is excluded from wall tests, so explicitly
	# keep the other performer out of the foreground of a close-up.
	var a := Vector2(at.x,at.z)
	var b := Vector2(focus.x,focus.z)
	var p := Vector2(listener.x,listener.z)
	return Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)<.40

func cut(kind: String,player: CharacterBody3D,visitor: Node3D,gameplay: Camera3D) -> bool:
	if not is_instance_valid(player) or not is_instance_valid(visitor): return false
	body = player
	var hero := player.global_position+Vector3.UP*.58
	var guest := visitor.global_position+Vector3.UP*1.47
	var axis := guest-hero
	axis.y = 0.0
	if axis.length_squared()<.04: axis = Vector3.FORWARD
	axis = axis.normalized()
	var side := Vector3(-axis.z,0,axis.x)
	var midpoint := (hero+guest)*.5
	var wide := kind in ["wide","bags"]
	var focus := midpoint-Vector3.UP*(.65 if kind=="bags" else .26)
	var speaker := guest if kind=="visitor" else hero
	var listener := hero if kind=="visitor" else guest
	var direction := -axis if kind=="visitor" else axis
	var candidates: Array[Vector3] = []
	if wide:
		for distance: float in [2.8,2.3,1.85,1.45,1.15]:
			for sign_value: float in [1.0,-1.0]:
				candidates.append(midpoint+side*distance*sign_value-axis*.15+Vector3.UP*.14)
	else:
		focus = speaker-Vector3.UP*.13
		for distance: float in [1.85,1.5,1.15,.85]:
			for sign_value: float in [1.0,-1.0]:
				candidates.append(speaker+direction*distance*.72+side*distance*.78*sign_value+Vector3.UP*.10)
				candidates.append(speaker+direction*distance*.35+side*distance*.94*sign_value+Vector3.UP*.10)
	for point in candidates:
		if point.y<110.85 or point.y>112.65: continue
		if not _free(point) or not _clear(point,focus): continue
		if wide:
			if not _clear(point,hero) or not _clear(point,guest): continue
		elif _blocked_by_listener(point,focus,listener): continue
		if not active:
			previous = gameplay
		camera.fov = 68.0 if wide else 49.0
		camera.global_position = point
		camera.look_at(focus)
		camera.make_current()
		active = true
		return true
	# If a tight close-up is obstructed, use a validated two-shot instead.
	if not wide: return cut("wide",player,visitor,gameplay)
	# No wall-safe candidate: keep the last valid composition rather than
	# jumping through a wall. Gameplay remains the fallback on first entry.
	return false

func finish() -> void:
	if active and is_instance_valid(previous): previous.make_current()
	active = false
	previous = null
	body = null
