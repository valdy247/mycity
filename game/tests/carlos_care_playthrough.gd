extends "res://tests/mission_preview.gd"
var checks := 0
func verify(ok: bool,message: String) -> void:
	checks += 1
	if not ok:
		printerr("CARE PLAYTHROUGH FAIL: ",message)
		quit(1)
		assert(ok,message)

func aim(job,at: Vector3,target: Vector3) -> void:
	game.player.global_position = job.roof.to_global(at)
	game.play_camera.look_at(job.roof.to_global(target))

func capture(label: String) -> void:
	await process_frame
	await process_frame
	# New clinical/supporting actors load serially; never approve a frame
	# containing only floating labels while their avatar is still pending.
	var deadline := Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline:
		var ready := true
		for watcher in get_nodes_in_group("city_human_stream_watchers"):
			var person: Node3D = watcher.get("person")
			if not is_instance_valid(person) or not person.is_visible_in_tree(): continue
			var view := game.get_viewport().get_camera_3d()
			if person.global_position.distance_to(view.global_position)>15: continue
			var visual: Node = watcher.get("visual")
			if not is_instance_valid(visual) or not bool(visual.get("initialized")): ready = false
		if ready: break
		await process_frame
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	game.get_viewport().get_texture().get_image().save_png("user://carlos_v2_"+label+".png")

func _start() -> void:
	await super._start()
	if failed: return
	game.set_process(false)
	game.set_physics_process(false)
	var job = game.carlos_mission.rooftop
	verify(job.active and job.count()==0,"fresh isolated roof")
	job._mix()
	job.data.bedded = 0
	for i in range(3):
		aim(job,Vector3(-2.65,.86,3.2),job.SUPPLY)
		verify(job.action_text().contains("Recoger bloque"),"manual block pickup aim")
		job.interact()
		var at: Vector3 = job.slots[job.count()].p
		aim(job,Vector3(at.x,.86,.1),at)
		verify(job.action_text().contains("colocar bloque"),"manual block placement aim")
		job.interact()
	verify(job.count()==3 and int(job.data.manual_blocks)==3,"three player placements")
	job.cinema.work()
	verify(not game.gameplay_input(),"cinematic blocks gameplay input")
	for i in range(30): job.cinema.tick(.1)
	await capture("work")
	for i in range(200):
		if job.cinema.mode!="work": break
		job.cinema.tick(.1)
	verify(job.cinema.mode=="accident","montage leads to visible accident")
	job.cinema.tick(1.2)
	await capture("accident")
	job.cinema.tick(2)
	verify(job.care.state()=="injured" and not job.cinema.active(),"accident hands controls back")
	var built: int = job.count()
	job.care._request_transport()
	job.care._prepare_car()
	verify(job.care.state()=="escort" and is_instance_valid(job.cinema.car),"neighbor car and companion exist")
	await physics_frame
	await physics_frame
	job.data.escorting = true
	for i in range(800):
		if job.care.state()=="load": break
		game.player.global_position = job.care.companion.global_position+Vector3(0,.86,.8)
		job.care.tick(.2)
	verify(job.care.state()=="load","Carlos reaches the passenger door with the player")
	job.cinema.board(job.care.companion)
	job.cinema.tick(1.5)
	await capture("boarding")
	job.cinema.tick(2.6)
	verify(job.care.state()=="travelling" and job.cinema.mode=="drive","loading starts an actual mapped route")
	job.cinema.tick(.2)
	await capture("drive")
	for i in range(1000):
		if not job.cinema.active(): break
		job.cinema.tick(.5)
	verify(job.care.state()=="arrival","driven trip reaches hospital")
	var safe: Vector3 = job.care._safe_point(game.player.global_position-Vector3.UP*.86)
	verify(safe.is_finite(),"hospital arrival capsule fits outside walls")
	job.care._enter_hospital()
	await physics_frame
	await physics_frame
	verify(job.active and job.care.state()=="triage","ward entry")
	verify(is_equal_approx(job.worker.rotation.x,-PI*.5),"Carlos lies on a stretcher")
	game.play_camera.fov = 80
	game.play_camera.global_position = job.roof.to_global(Vector3(.1,2.5,3.5))
	game.play_camera.look_at(job.roof.to_global(Vector3(0,.85,-.3)))
	await capture("hospital")
	aim(job,Vector3(.8,.86,1.5),Vector3(2.65,1,.3))
	await capture("patient")
	job.care._request_supply()
	var cash: int = game.business.ledger.cash
	job.care._buy_supplies()
	job.care._buy_supplies()
	verify(game.business.ledger.cash==cash-180 and job.care.state()=="delivery","market order charged once")
	job.care.tick(5.1)
	aim(job,Vector3(0,.86,1.1),Vector3(0,1,2.6))
	verify(job.care.action().contains("Recoger el pedido"),"order delivery can be collected")
	job.care.interact()
	verify(job.care.state()=="handoff","player carries purchased packet")
	job.care._observe()
	job.care.tick(8.1)
	job.care._discharge()
	verify(job.care.state()=="returning" and job.cinema.mode=="drive","neighbor offers return transport")
	for i in range(1000):
		if not job.cinema.active(): break
		job.cinema.tick(.5)
	verify(job.care.state()=="recovered" and game.player.global_position.distance_to(job.entrance.p)<3,"return trip ends at worksite")
	verify(job.count()==built,"care and both journeys preserve wall")
	job._enter()
	await physics_frame
	await physics_frame
	job.cinema.work()
	for i in range(1000):
		if not job.cinema.active(): break
		job.cinema.tick(.2)
	verify(job.count()==97,"remaining wall completed")
	aim(job,Vector3(0,.86,.4),Vector3(0,1.3,job.WALL_Z))
	job._pickup("window")
	verify(job.action_text().contains("Instalar ventana"),"window actual aim")
	job.interact()
	aim(job,Vector3(2.65,.86,2),Vector3(2.8,1,.3))
	cash = game.business.ledger.cash
	job.interact()
	job.interact()
	verify(job.phase()=="done" and game.business.ledger.cash==cash+job.PAY,"single job reward")
	print("CARE PLAYTHROUGH PASS | checks=",checks," | manual, montage, accident, escort, car, ward, market, return | captures=",OS.get_user_data_dir())
	quit(0)
