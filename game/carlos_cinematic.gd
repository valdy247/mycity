extends RefCounted
# Authored short scenes: bounded actors, real placements and mapped road route.
const Car = preload("res://classic_taxi_visual.gd")
var job
var mode := ""
var clock := 0.0
var camera: Camera3D
var layer: CanvasLayer
var caption: Label
var prop: MeshInstance3D
var helper: Node3D
var car: Node3D
var door: Node3D
var driver: Node3D
var patient: Node3D
var route: Array[Vector3] = []
var route_index := 0
var goal_count := 0
var start_count := 0
var return_trip := false
var snapshot: Transform3D

func _init(owner_job) -> void: job = owner_job
func active() -> bool: return not mode.is_empty()

func _shot(title: String) -> void:
	if not is_instance_valid(camera):
		camera = Camera3D.new()
		job.add_child(camera)
		camera.fov = 60
		camera.far = 420
		layer = CanvasLayer.new()
		layer.layer = 85
		job.add_child(layer)
		caption = Label.new()
		layer.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		caption.position.y -= 70
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size",24)
		caption.add_theme_constant_override("outline_size",8)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.text = title
	camera.make_current()

func finish() -> void:
	mode = ""
	if is_instance_valid(prop): prop.queue_free()
	prop = null
	if is_instance_valid(helper): helper.queue_free()
	if is_instance_valid(camera): camera.queue_free()
	if is_instance_valid(layer): layer.queue_free()
	helper = null
	camera = null
	layer = null
	caption = null
	job.game.play_camera.make_current()
	job.game.player.velocity = Vector3.ZERO

func work() -> void:
	if active() or job.count()>=job.slots.size(): return
	mode = "work"
	clock = 0
	start_count = job.count()
	goal_count = job.slots.size()
	if job.care.state()=="none":
		goal_count = 0
		while goal_count<job.slots.size() and int(job.slots[goal_count].row)<6: goal_count += 1
	goal_count = maxi(goal_count,job.count()+1)
	_shot("AVANCE RÁPIDO · Carlos coloca los bloques contigo" if job.care.state()=="none" else "AVANCE RÁPIDO · Terminas la pared")
	job.worker.show()
	camera.global_position = job.roof.to_global(Vector3(3.2,2.7,3.2))
	camera.look_at(job.roof.to_global(Vector3(0,1,-.6)))
	prop = job.business._box(job.roof,Vector3.ZERO,Vector3(.39,.19,.19),Color("#a4a39b"))
	prop.mesh = job._block_mesh()
	prop.material_override = job._concrete()
	job._save()

func accident() -> void:
	mode = "accident"
	clock = 0
	_shot("Carlos: ¡Ay, la mano! · La obra se detiene")
	job._solid(Vector3(1.7,.38,-.6),Vector3(.45,.76,.45),Color("#999a90"))
	job.worker.position = Vector3(1.25,0,-.4)
	job.worker.rotation = Vector3(0,PI,0)
	camera.global_position = job.roof.to_global(Vector3(2.8,1.9,1.7))
	camera.look_at(job.roof.to_global(Vector3(1.25,.95,-.4)))
	if is_instance_valid(prop): prop.queue_free()
	prop = job.business._box(job.roof,Vector3(1.5,1.1,-.6),Vector3(.39,.19,.19),Color("#92958b"))
	prop.mesh = job._block_mesh()
	prop.material_override = job._concrete()
	job.data.care = "accident"
	job._save()

func tick(delta: float) -> void:
	if not active(): return
	clock += delta
	if mode=="work":
		var cycle := fmod(clock,.27)/.27
		var index := mini(job.count(),job.slots.size()-1)
		var at: Vector3 = job.slots[index].p
		var source := Vector3(-2.4,0,1.6)
		var work_at := Vector3(clampf(at.x,-1.3,1.3),0,-.65)
		job.worker.position = source.lerp(work_at,minf(1.0,cycle*2.0))
		job.worker.rotation.y = PI
		job.worker.set_meta("story_handshake",cycle>.4)
		job.worker.animate(delta,true,4.0)
		prop.position = job.worker.position+job.worker.basis*Vector3(.25,1,.35)
		if cycle>.65: prop.position = prop.position.lerp(at,(cycle-.65)/.35)
		var expected := mini(goal_count,start_count+int(clock/.27))
		var before: int = job.count()
		while job.count()<expected:
			job._place_visual(job.count())
			job.data.placed = job.count()+1
			if job.count()==job._lintel_start(): job._lintel()
		if job.count()!=before: job._refresh_guide()
		if job.count()>=goal_count:
			job.data.bedded = -1
			job.data.mortar = 0
			job.data.montage_done = true
			job._save()
			if job.care.state()=="none": accident()
			else:
				finish()
				job.worker.hide()
				job.business._notify("Pared terminada · Coloca la ventana.")
	elif mode=="accident":
		var fall := clampf((clock-.6)/.6,0,1)
		prop.position = Vector3(1.5,1.1,-.6).lerp(Vector3(1.45,.1,-.7),fall)
		prop.rotation.z = fall*.7
		job.worker.rotation.z = -.2*sin(minf(clock,1.5))
		job.worker.set_meta("story_handshake",true)
		job.worker.animate(delta,false)
		var arms: Array = job.worker.get("arms")
		if arms.size()>=2:
			arms[0].rotation = Vector3(-.85,0,.4)
			arms[1].rotation = Vector3(-1.0,0,-.55)
		if clock>=3:
			job.worker.position = Vector3(2.65,0,.3)
			job.worker.rotation = Vector3(0,0,-.14)
			job.data.care = "injured"
			job._save()
			finish()
	elif mode=="boarding":
		door.rotation.y = sin(clampf(clock/4.0,0,1)*PI)*1.1
		var target: Vector3 = car.to_global(Vector3(.36,0,-.45))
		patient.global_position = snapshot.origin.lerp(target,clampf((clock-1)/2,0,1))
		patient.animate(delta,clock<2.5,.8)
		if is_instance_valid(helper):
			helper.global_position = patient.global_position+car.global_basis.z*.6+car.global_basis.x*.3
			var toward: Vector3 = patient.global_position-helper.global_position
			helper.rotation.y = atan2(toward.x,toward.z)
			helper.animate(delta,clock<2.5,.8)
			var support_arms: Array = helper.get("arms")
			for arm in support_arms: arm.rotation.x = -.8
		if clock>=3: patient.scale = Vector3.ONE*.82
		if clock>=4:
			patient.reparent(car)
			patient.position = Vector3(.36,.08,-.45)
			patient.rotation = Vector3.ZERO
			door.rotation.y = 0
			finish()
			job.care._start_drive()
	elif mode=="drive":
		_drive(delta)

func park(at: Vector3) -> bool:
	if is_instance_valid(car): car.queue_free()
	var nearest: Dictionary = {}
	var best := INF
	for edge in job.world.geography.roads:
		if not bool(edge.driveable) or float(edge.width)<5: continue
		var a: Vector3 = edge.a
		var b: Vector3 = edge.b
		var p := Geometry3D.get_closest_point_to_segment(at,a,b)
		var sight := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.9,p+Vector3.UP*.9,1)
		if not job.get_world_3d().direct_space_state.intersect_ray(sight).is_empty(): continue
		if at.distance_to(p)<best:
			best = at.distance_to(p)
			nearest = {"p":p,"a":a,"b":b}
	if nearest.is_empty() or best>45: return false
	car = Node3D.new()
	job.add_child(car)
	car.global_position = nearest.p+Vector3.UP*.035
	var forward: Vector3 = (nearest.b-nearest.a).normalized()
	car.rotation.y = atan2(forward.x,forward.z)
	door = Node3D.new()
	car.add_child(door)
	door.position = Vector3(.84,.83,0)
	Car.refine(car,Color("#81aaa4"),true,null,door,null)
	driver = load("res://street_person.gd").new()
	car.add_child(driver)
	driver.setup(933)
	driver.position = Vector3(-.36,.02,.35)
	driver.scale = Vector3.ONE*.82
	job.business._label(car,"CARRO DEL VECINO",Vector3(0,2.3,0))
	return true

func board(actor: Node3D) -> void:
	patient = actor
	snapshot = patient.global_transform
	mode = "boarding"
	clock = 0
	_shot("Ayudas a Carlos a sentarse · El vecino abre la puerta")
	camera.global_position = car.to_global(Vector3(4,2.5,-3))
	camera.look_at(car.to_global(Vector3(.5,1,-.4)))
	helper = load("res://street_person.gd").new()
	job.add_child(helper)
	helper.setup(813)
	helper.global_position = snapshot.origin+car.global_basis.z*.65
	helper.rotation.y = car.rotation.y
	helper.set_meta("story_handshake",true)
	helper.animate(.3,false)

func drive(destination: Vector3,back: bool=false) -> bool:
	var map = job.world.geography
	var first := ""
	var last := ""
	var a_dist := INF
	var b_dist := INF
	for id in map.graph:
		var point: Vector3 = map.points[id]
		var d := point.distance_to(car.global_position)
		if d<a_dist: a_dist=d; first=String(id)
		d = point.distance_to(destination)
		if d<b_dist: b_dist=d; last=String(id)
	var ids: Array = map._path(first,last,"","")
	route.clear()
	for id in ids: route.append(map.points[id]+Vector3.UP*.035)
	if route.is_empty(): return false
	mode = "drive"
	return_trip = back
	route_index = 0
	clock = 0
	_shot("DE REGRESO · El vecino te lleva a la obra" if back else "RUMBO A URGENCIAS · Viajas junto a Carlos")
	return true

func _drive(delta: float) -> void:
	var remaining := delta*18.0
	while remaining>0 and route_index<route.size():
		var target: Vector3 = route[route_index]
		var diff := target-car.global_position
		var distance := diff.length()
		if distance<.05: route_index+=1; continue
		car.rotation.y = lerp_angle(car.rotation.y,atan2(diff.x,diff.z),minf(1.0,delta*6))
		var step := minf(remaining,distance)
		car.global_position += diff.normalized()*step
		Car.spin(car,step)
		remaining -= step
	job.game.player.global_position = car.global_position+Vector3.UP*.86
	job.game.player.velocity = Vector3.ZERO
	var focus := car.global_position+Vector3.UP*1.2
	var desired := car.to_global(Vector3(3.3,2.8,-6))
	var ray := PhysicsRayQueryParameters3D.create(focus,desired,1)
	var hit: Dictionary = job.get_world_3d().direct_space_state.intersect_ray(ray)
	camera.global_position = hit.position+hit.normal*.2 if not hit.is_empty() else desired
	camera.look_at(focus)
	if route_index>=route.size():
		finish()
		job.care._drive_arrived(return_trip)
