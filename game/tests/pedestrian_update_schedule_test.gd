extends SceneTree
const Pedestrians = preload("res://monte_pedestrians.gd")
var failures := 0

func _initialize() -> void:
	var router := Pedestrians.new()
	for hz in [30,60,120]: _frequency(router,hz)
	var urgent := {"yield_target":Vector3.ZERO}
	_check(router._walker_update_dt(urgent,.02,false,5)==0.0,"urgent movement waits for the existing common cadence")
	_check(is_equal_approx(router._walker_update_dt(urgent,.05,true,5),.07),"urgent movement receives all elapsed time at its normal cadence")
	urgent.erase("yield_target")
	for i in range(10): router._walker_update_dt(urgent,.01,false,5)
	var a := {}
	var b := {}
	router._walker_update_dt(a,.5,false,0)
	router._walker_update_dt(b,.5,false,7)
	_check(not is_equal_approx(a.update_wait,b.update_wait),"a long frame preserves individual phases")
	_check(a.update_dt==0.0 and b.update_dt==0.0,"long frames consume accumulated time once")
	seed(971)
	var expected := randi()
	seed(971)
	router._walker_update_dt({},.02,false,18)
	_check(randi()==expected,"scheduling does not change route RNG")
	router.free()
	print("Pedestrian update schedule: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL pedestrian schedule: ",label)

func _frequency(router: Pedestrians,hz: int) -> void:
	var agents: Array = []
	var totals: Array[float] = []
	var updates: Array[int] = []
	for i in range(32):
		agents.append({})
		totals.append(0.0)
		updates.append(0)
	var peak := 0
	var delta := 1.0/float(hz)
	for frame in range(hz*4):
		var count := 0
		for i in range(agents.size()):
			var dt := router._walker_update_dt(agents[i],delta,false,200+i)
			if dt<=0.0: continue
			totals[i] += dt
			updates[i] += 1
			count += 1
		if frame>hz: peak = maxi(peak,count)
	for i in range(agents.size()):
		_check(absf(totals[i]+float(agents[i].update_dt)-4.0)<.0001,"all time accounted for at "+str(hz)+" Hz")
		_check(updates[i]>=59 and updates[i]<=63,"per-person update frequency preserved at "+str(hz)+" Hz")
	_check(peak<32,"walkers no longer all update together at "+str(hz)+" Hz")
	print("Pedestrian schedule | physics_hz=",hz," actors=32 peak_updates=",peak)
