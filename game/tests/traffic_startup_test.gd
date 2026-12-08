extends SceneTree
const Services = preload("res://monte_services.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var service := Services.new()
	root.add_child(service)
	var route: Array = []
	for i in range(6):
		route.append({"p":Vector3(float(i)*80.0,0,0)})
	service.home_traffic_routes.append(route)
	service._queue_initial_traffic()
	if service.vehicles.size()!=0 or service.traffic_jobs.size()!=3:
		push_error("Traffic startup must queue, not create, initial vehicles")
		quit(1)
		return
	for job in service.traffic_jobs:
		if job.kind!="home":
			quit(1)
			return
	# No expensive work twice in the same rendered frame, even with
	# several physics catch-up ticks.
	service.startup_phase = 2
	service.startup_frame = Engine.get_process_frames()
	service._initialize()
	if service.startup_phase!=2:
		push_error("Startup advanced twice in one rendered frame")
		quit(1)
		return
	print("Staged traffic initialization: OK")
	quit()
