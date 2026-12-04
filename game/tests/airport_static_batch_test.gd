extends SceneTree
const Batch = preload("res://airport_static_batch.gd")
var failures := 0

func _check(ok: bool,message: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL airport batch: ",message)

func _initialize() -> void:
	_run.call_deferred()

func _box(parent: Node3D,mesh: Mesh,material: StandardMaterial3D,at: Vector3) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visual)
	visual.position = at
	return visual

func _run() -> void:
	var terminal := Node3D.new()
	root.add_child(terminal)
	terminal.transform = Transform3D(Basis(Vector3.UP,.41).scaled(Vector3(1.2,1.2,1.2)),Vector3(100,2,-20))
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var red := StandardMaterial3D.new()
	red.albedo_color = Color.RED
	var green := StandardMaterial3D.new()
	green.albedo_color = Color.GREEN
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var a := _box(terminal,unit,red,Vector3(3,1,-2))
	a.rotation = Vector3(.21,.72,-.13)
	a.scale = Vector3(3.2,.25,1.8)
	var b := _box(terminal,unit,red,Vector3(10,2,-3))
	b.rotation = Vector3(-.1,-.43,.06)
	b.scale = Vector3(.4,4.1,2.2)
	var originals: Array[MeshInstance3D] = [a,b,_box(terminal,unit,red,Vector3(35,1,-2)),_box(terminal,unit,green,Vector3(10,1,-3)),_box(terminal,unit,red,Vector3(-.25,1,-2))]
	var expected: Array[Transform3D] = []
	var references: Array[WeakRef] = []
	for visual in originals:
		expected.append(visual.global_transform)
		references.append(weakref(visual))
	var gate_light := _box(terminal,unit,red,Vector3(2,2,2))
	var slat := _box(terminal,unit,red,Vector3(3,2,2))
	var transparent := _box(terminal,unit,glass,Vector3(4,2,2))
	var hidden := _box(terminal,unit,red,Vector3(5,2,2))
	hidden.hide()
	var other_mesh := _box(terminal,BoxMesh.new(),red,Vector3(6,2,2))
	var actor := Node3D.new()
	terminal.add_child(actor)
	var nested := _box(actor,unit,red,Vector3(7,2,2))
	var body := StaticBody3D.new()
	terminal.add_child(body)
	body.position = Vector3(3,1,-2)
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	body.add_child(collider)
	var body_transform := body.global_transform
	var stats: Dictionary = Batch.pack_boxes(terminal,unit,[gate_light,slat])
	_check(int(stats.boxes)==5 and int(stats.batches)==4,"group by material/spatial cell, including negative coordinates")
	var actual: Array[Transform3D] = []
	var red_instances := 0
	var green_instances := 0
	for child in terminal.get_children():
		if not child is MultiMeshInstance3D: continue
		var batch := child as MultiMeshInstance3D
		_check(batch.multimesh.mesh==unit,"shared unit mesh preserved")
		_check(batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"shadow policy preserved")
		_check(batch.material_override==red or batch.material_override==green,"original material resources shared")
		if batch.material_override==red: red_instances += batch.multimesh.instance_count
		if batch.material_override==green: green_instances += batch.multimesh.instance_count
		for i in range(batch.multimesh.instance_count): actual.append(batch.global_transform*batch.multimesh.get_instance_transform(i))
	_check(actual.size()==expected.size() and red_instances==4 and green_instances==1,"instance count and colours preserved")
	# The dummy renderer returns identity for MultiMesh transforms. Exercise
	# their actual GPU storage in the same test with the Windows GL driver.
	if DisplayServer.get_name()=="headless":
		print("Airport batch transform readback: SKIP on dummy renderer; run with Windows GL driver")
	else:
		for target in expected:
			var matched := -1
			for i in range(actual.size()):
				if actual[i].is_equal_approx(target):
					matched = i
					break
			_check(matched>=0,"full rotated/scaled world transform retained")
			if matched>=0: actual.remove_at(matched)
		if failures==0: print("Airport batch full rotated/scaled world transforms: PASS")
	_check(body.get_parent()==terminal and collider.get_parent()==body and body.global_transform.is_equal_approx(body_transform),"collision body/shape/transform untouched")
	await process_frame
	for ref in references: _check(ref.get_ref()==null,"original renderer released")
	_check(is_instance_valid(gate_light) and gate_light.visible,"gate light excluded")
	_check(is_instance_valid(slat) and slat.visible,"animated conveyor slat excluded")
	_check(is_instance_valid(transparent) and transparent.visible and transparent.material_override==glass,"transparent glass excluded")
	_check(is_instance_valid(hidden) and not hidden.visible,"hidden mesh untouched")
	_check(is_instance_valid(other_mesh) and other_mesh.visible,"non-unit mesh untouched")
	_check(is_instance_valid(nested) and nested.get_parent()==actor,"nested actor geometry untouched")
	stats = Batch.pack_boxes(terminal,unit,[gate_light,slat])
	_check(int(stats.boxes)==0 and int(stats.batches)==0,"repeat does not duplicate batches")
	terminal.free()
	if failures==0: print("Airport static batches: shared colour resources, spatial groups, exclusions, unchanged collisions and idempotence: PASS")
	quit(0 if failures==0 else 1)
