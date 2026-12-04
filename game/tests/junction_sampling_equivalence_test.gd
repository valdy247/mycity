extends SceneTree
const Bypass = preload("res://traffic_bypass.gd")
const Streets = preload("res://street_geometry.gd")
var failures := 0
var sample_cases := 0
var gate_cases := 0

class TestStreets extends Streets:
	var test_junctions: Array = []
	func intersections_near(_p: Vector3,_reach: float) -> Array:
		return test_junctions

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL junction equivalence: ",label)

# Frozen before optimization: traffic_bypass-before-235310.gd, 2026-11-30.
# Keep all arithmetic, thresholds and eager sequence construction unchanged.
func _reference_samples(origin: Vector3,route: Array,index: int,loop: bool,continuation: Array,resume: int) -> Array:
	var samples: Array = [{"p":origin,"distance":0.0,"d":Vector3.ZERO}]
	var previous := origin
	var traveled := 0.0
	var points: Array = []
	for offset in range(mini(80,route.size())):
		var at := index+offset
		if at>=route.size() and not loop: break
		points.append(route[at%route.size()])
	if not continuation.is_empty():
		for offset in range(mini(45,continuation.size())):
			points.append(continuation[(resume+offset)%continuation.size()])
	for item in points:
		var target: Vector3 = item.p if item is Dictionary else item
		target.y = origin.y
		var diff := target-previous
		var length := diff.length()
		if length<.01: continue
		var d := diff/length
		var extent := minf(length,48.0-traveled)
		if extent<=.01: break
		var count := maxi(1,ceili(extent/1.0))
		for i in range(1,count+1):
			var step := extent*float(i)/float(count)
			samples.append({"p":previous+d*step,"distance":traveled+step,"d":d})
		traveled += extent
		previous = target
		if traveled>=47.99: break
	return samples

# Frozen selection block, with no early-zero shortcut or distance caching.
func _reference_flat_distance(a: Vector3,b: Vector3) -> float:
	return Vector2(a.x-b.x,a.z-b.z).length()

func _reference_selection(origin: Vector3,samples: Array,nearby: Array,extent: float) -> Dictionary:
	var selected: Dictionary = {}
	var entry := -1
	var exit := -1
	var stop_distance := INF
	for junction in nearby:
		var center: Vector3 = junction.p
		var radius := float(junction.radius)+extent+.65
		var first := -1
		var last := -1
		for i in range(samples.size()):
			var p: Vector3 = samples[i].p
			var inside := _reference_flat_distance(p,center)<=radius
			if first<0:
				if inside: first = i
			elif not inside:
				last = i
				break
		if first<0: continue
		if first==0 and samples.size()>1:
			var next_sample: Vector3 = samples[1].p
			if _reference_flat_distance(origin,center)>=float(junction.radius)+extent-.05 and _reference_flat_distance(next_sample,center)>_reference_flat_distance(origin,center)+.02:
				continue
		var limit := 0.0 if first==0 else float(samples[first-1].distance)
		if limit>=stop_distance: continue
		selected = junction
		entry = first
		exit = last
		stop_distance = limit
	return {"junction":selected,"entry":entry,"exit":exit,"distance":stop_distance}

func _samples_case(origin: Vector3,route: Array,index: int,loop: bool,continuation: Array,resume: int,label: String) -> void:
	var route_before := route.duplicate(true)
	var continuation_before := continuation.duplicate(true)
	var random_seed := 71093+sample_cases
	seed(random_seed)
	var expected_random := randi()
	seed(random_seed)
	var expected := _reference_samples(origin,route,index,loop,continuation,resume)
	_check(randi()==expected_random,label+": frozen sampler does not advance RNG")
	seed(random_seed)
	var actual := Bypass._junction_samples(origin,route,index,loop,continuation,resume)
	_check(randi()==expected_random,label+": lazy sampler does not advance RNG")
	_check(actual==expected,label+": complete ordered samples match exactly")
	_check(route==route_before and continuation==continuation_before,label+": source points remain unchanged")
	_check(not actual.is_empty() and actual[0]=={"p":origin,"distance":0.0,"d":Vector3.ZERO},label+": origin sample retained")
	sample_cases += 1

func _line(count: int,step: float) -> Array:
	var result: Array = []
	for i in range(count):
		var point := Vector3(0,float(i%3)*7.0,float(i)*step)
		result.append({"p":point,"tag":i} if i%2==0 else point)
	return result

func _gate_case(body: CharacterBody3D,nearby: Array,label: String) -> void:
	var origin := Vector3.ZERO
	body.position = origin
	var route: Array = [Vector3(0,0,10),{"p":Vector3(0,0,20)}]
	var samples := _reference_samples(origin,route,0,false,[],0)
	var expected := _reference_selection(origin,samples,nearby,Vector2(4.2,1.8).length()*.5)
	_check(not expected.junction.is_empty() and float(expected.distance)==0.0,label+": fixture has a zero-distance winner")
	var streets := TestStreets.new()
	streets.test_junctions = nearby
	var state: Dictionary = {}
	seed(9182)
	var expected_random := randi()
	seed(9182)
	# The winning origin is already inside the crossing. Production returns
	# before physical queries, exposing the selected id in its real claim.
	var limit := Bypass.junction_gate(state,body,streets,route,0,false,1.8,4.2,1.65,1.0/60.0)
	_check(randi()==expected_random,label+": real gate preserves RNG")
	_check(limit==-1.0 and String(state.get("junction_claim",""))==String(expected.junction.id),label+": real gate retains the frozen winner")
	_check(bool(state.get("junction_entered",false)) and bool(body.get_meta("junction_guard",false)),label+": crossing admission remains unchanged")
	_check(streets.intersection_claims.size()==1 and streets.intersection_claims.has(String(expected.junction.id)),label+": only the winning crossing is reserved")
	# StreetGeometry is RefCounted, so release the reference rather than free().
	streets = null
	gate_cases += 1

func _run() -> void:
	var routes: Array = [[],[Vector3.ZERO],[{"p":Vector3(0,7,0)}],_line(3,.2),_line(81,.2),_line(210,6.0),_line(130,0.0)]
	var continuations: Array = [[],_line(3,.5),_line(90,.2),_line(80,0.0)]
	for r in range(routes.size()):
		var route: Array = routes[r]
		for loop in [false,true]:
			for index in [-3,0,maxi(0,route.size()-1),route.size()+2]:
				for c in range(continuations.size()):
					var continuation: Array = continuations[c]
					for resume in [-3,0,maxi(0,continuation.size()-1),continuation.size()+2]:
						_samples_case(Vector3.ZERO,route,int(index),bool(loop),continuation,int(resume),"matrix r%d c%d index%d resume%d loop%s" % [r,c,index,resume,loop])
	for length in [.0,.009999,.01,.010001,.999999,1.0,1.000001,47.989,47.99,47.991,47.999,48.0,48.001,100.0]:
		_samples_case(Vector3.ZERO,[Vector3(0,9,float(length)),Vector3(0,-9,48.02),Vector3(0,0,60)],0,false,_line(50,1),0,"boundary "+str(length))
	var rng := RandomNumberGenerator.new()
	rng.seed = 182047
	for case in range(256):
		var origin := Vector3(rng.randf_range(-1500,1500),rng.randf_range(-3,110),rng.randf_range(-1500,1500))
		var route: Array = []
		var continuation: Array = []
		var previous := origin
		for points in [route,continuation]:
			for i in range(rng.randi_range(0,160)):
				if i%7!=0: previous += Vector3(rng.randf_range(-4,4),rng.randf_range(-3,3),rng.randf_range(-4,4))
				points.append({"p":previous} if i%2==0 else previous)
		_samples_case(origin,route,rng.randi_range(-200,200),rng.randi_range(0,1)==1,continuation,rng.randi_range(-200,200),"seeded "+str(case))
	var body := CharacterBody3D.new()
	root.add_child(body)
	var first := {"id":"first","p":Vector3.ZERO,"radius":2.0,"signal":false}
	var second := {"id":"second","p":Vector3(.2,0,.2),"radius":2.0,"signal":false}
	_gate_case(body,[first,second],"zero tie retains first")
	_gate_case(body,[second,first],"zero tie respects reversed input order")
	_gate_case(body,[{"id":"departing","p":Vector3(0,0,-4.4),"radius":2.0,"signal":false},first,second],"departing safety ring is skipped before zero winner")
	body.free()
	if failures==0 and OS.get_cmdline_user_args().has("--junction-sampling-benchmark"):
		_benchmark()
	print("Junction sampling equivalence: ","PASS" if failures==0 else "FAIL"," | sample_cases=",sample_cases," gate_cases=",gate_cases," failures=",failures)
	quit(0 if failures==0 else 1)

func _benchmark_inputs() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 460812
	var inputs: Array = []
	for trial in range(32):
		var anchor := Vector3(rng.randf_range(-500,500),rng.randf_range(-1,2),rng.randf_range(-500,500))
		var axis := Vector3.FORWARD.rotated(Vector3.UP,rng.randf_range(-PI,PI))
		var spacing := rng.randf_range(5.0,6.0)
		var index := rng.randi_range(20,159)
		var route: Array = []
		var continuation: Array = []
		for i in range(160):
			var point := anchor+axis*(float(i)*spacing)
			route.append({"p":point,"node":"","tag":i} if i%2==0 else point)
		for i in range(100): continuation.append({"p":anchor+axis*(float(160+i)*spacing)})
		inputs.append({"origin":anchor+axis*(float(index-1)*spacing),"route":route,"index":index,"loop":trial%3!=0,"continuation":continuation,"resume":trial%7})
	return inputs

func _benchmark_batch(reference: bool,inputs: Array,repetitions: int) -> Dictionary:
	var checksum := 0.0
	# No await, rendering, I/O or RNG inside the measured synchronous region.
	# Elapsed time can still include operating-system descheduling.
	var started := Time.get_ticks_usec()
	for repetition in range(repetitions):
		for input in inputs:
			var samples: Array
			if reference: samples = _reference_samples(input.origin,input.route,int(input.index),bool(input.loop),input.continuation,int(input.resume))
			else: samples = Bypass._junction_samples(input.origin,input.route,int(input.index),bool(input.loop),input.continuation,int(input.resume))
			var last: Dictionary = samples.back()
			var p: Vector3 = last.p
			var d: Vector3 = last.d
			checksum += float(samples.size())+float(last.distance)+p.x*.001+p.z*.001+d.x*.01+d.z*.01
	return {"sync_elapsed_ms":(Time.get_ticks_usec()-started)/1000.0,"checksum":checksum}

func _benchmark() -> void:
	var inputs := _benchmark_inputs()
	var warm_old := _benchmark_batch(true,inputs,2)
	var warm_new := _benchmark_batch(false,inputs,2)
	_check(warm_old.checksum==warm_new.checksum,"benchmark symmetric warmup consumes identical output")
	var old_times: Array = []
	var new_times: Array = []
	var checksum := 0.0
	for batch in range(6):
		var old: Dictionary
		var current: Dictionary
		if batch%2==0:
			old = _benchmark_batch(true,inputs,12)
			current = _benchmark_batch(false,inputs,12)
		else:
			current = _benchmark_batch(false,inputs,12)
			old = _benchmark_batch(true,inputs,12)
		_check(old.checksum==current.checksum,"benchmark batch outputs match exactly "+str(batch))
		old_times.append(float(old.sync_elapsed_ms))
		new_times.append(float(current.sync_elapsed_ms))
		checksum += float(current.checksum)
	old_times.sort()
	new_times.sort()
	print("Junction sampling synchronous benchmark | inputs=",inputs.size()," calls_per_batch=",inputs.size()*12," batches=6 alternating=true | reference_ms=",old_times," production_ms=",new_times," reference_median_ms=",(old_times[2]+old_times[3])*.5," production_median_ms=",(new_times[2]+new_times[3])*.5," checksum=",checksum)
