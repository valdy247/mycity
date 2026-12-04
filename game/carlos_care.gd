extends RefCounted
# Authored fiction. The marketplace is local game UI, never a real purchase.
const ROOM := Vector3(70,160,0)
const SUPPLY_COST := 180
var job
var hospital := Vector3.ZERO
var companion: Node3D
var courier: Node3D
var elapsed := 0.0

func _init(owner_job) -> void: job = owner_job
func state() -> String: return String(job.data.get("care","none"))
func pending() -> bool: return state() not in ["none","recovered"]
func inside() -> bool: return state() in ["triage","supply","market","delivery","handoff","observation","discharge"]

func objective() -> String:
	return {"accident":"Un bloque resbala. Carlos se golpea la mano.","injured":"Detén la obra. Habla con Carlos (E).","transport":"Baja con Carlos por la escalera (E). El vecino tiene un carro.","escort":"Acércate a Carlos y acompáñalo hasta el carro del vecino.","load":"Ayuda a Carlos a subir por la puerta trasera (E).","travelling":"Viajas con Carlos. El vecino conduce a urgencias.","arrival":"Entra a urgencias con Carlos (E).","triage":"Carlos está en la camilla. Habla con la enfermera (E).","supply":"Busca material en el mercado local del teléfono.","market":"Abre el mercado junto a la enfermera (E) o en P → Carlos.","delivery":"Recoge el pedido en la puerta cuando llegue (E).","handoff":"Entrega el paquete cerrado a la enfermera (E).","observation":"Acompaña a Carlos durante la atención.","discharge":"Habla con Carlos; el vecino te lleva de regreso (E).","returning":"De regreso a la obra en el carro del vecino."}.get(state(),"")

func trigger() -> void:
	if state()!="none": return
	job._drop_held()
	job.data.mortar = 0
	job.cinema.accident()

func action() -> String:
	if not job.active:
		if state()=="arrival" and job.game.player.global_position.distance_to(hospital+Vector3.UP*.86)<4: return "[E] Entrar a urgencias con Carlos"
		if state() in ["escort","load"] and is_instance_valid(companion) and job.game.player.global_position.distance_to(companion.global_position)<3:
			return "[E] Ayudar a Carlos a subir al carro" if state()=="load" else "[E] Acompañar a Carlos hasta el carro"
		return ""
	if state()=="injured" and job._aim(Vector3(2.65,1,.3),Vector3(.65,1,.65)): return "[E] Hablar con Carlos"
	if state()=="transport" and job._aim(job.STAIR+Vector3.UP*.3,Vector3(.7,.6,.7)): return "[E] Bajar y acompañar a Carlos"
	if state()=="discharge" and job._aim(Vector3(2.65,1,.3),Vector3(.8,.7,1)): return "[E] Hablar con Carlos"
	if inside():
		if state() in ["triage","handoff","market","supply"] and job._aim(Vector3(0,1,-1.8),Vector3(1.2,1,.7)):
			return "[E] Abrir mercado local" if state() in ["market","supply"] else "[E] Hablar con la enfermera"
		if state()=="delivery" and elapsed>=5 and job._aim(Vector3(0,1,2.6),Vector3(.65,1,.6)): return "[E] Recoger el pedido"
	return ""

func interact() -> bool:
	if action().is_empty(): return false
	match state():
		"injured":
			job.business._open("Carlos · Se para la obra","Se me resbaló el bloque y me golpeé la mano contra el borde. El vecino dijo que nos lleva al hospital en su carro.")
			job.business._button("Ayudar a Carlos",_request_transport)
			job.business._button("Cerrar",job.business.close)
		"transport": _prepare_car()
		"escort": job.data.escorting = true
		"load": job.cinema.board(companion)
		"arrival": _enter_hospital()
		"triage":
			job.business._open("Enfermera · Urgencias","Carlos ya está en la camilla y hemos empezado a atenderlo. Para completar la cura faltan vendas y material de sutura; hoy no quedan en el almacén. Hay un anuncio de material sellado en el mercado del barrio. Revisaremos el paquete aquí antes de usarlo.")
			job.business._button("Buscar en el mercado local",_request_supply)
		"supply","market": market()
		"delivery":
			job.data.care = "handoff"
			job._save()
			if is_instance_valid(courier): courier.hide()
			job.business._notify("Llevas el paquete cerrado. Entrégalo a la enfermera.")
		"handoff":
			job.business._open("Enfermera","Gracias. Revisamos el paquete y podemos continuar. Quédate con Carlos mientras terminamos la atención y el registro.")
			job.business._button("Acompañar a Carlos",_observe)
		"discharge":
			job.business._open("Carlos","Gracias por acompañarme y resolver lo del material. Hoy no puedo cargar peso. Mi familia viene a buscarme; el vecino te lleva a la obra para que no regreses caminando.")
			job.business._button("Volver en el carro del vecino",_discharge)
	return true

func _request_transport() -> void:
	job.data.care = "transport"
	job._save()
	job.business.close()

func _safe_point(anchor: Vector3) -> Vector3:
	if not anchor.is_finite(): return Vector3.INF
	var space = job.game.get_world_3d().direct_space_state
	for radius in [0.0,1.5,3.0,5.0,8.0,12.0]:
		for angle in range(12):
			var p: Vector3 = anchor+Vector3(cos(angle*TAU/12),0,sin(angle*TAU/12))*float(radius)
			var ground: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP*3,2))
			if ground.is_empty() or ground.normal.y<.7: continue
			p = ground.position
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = job.game.player_shape.shape
			query.transform = Transform3D(Basis.IDENTITY,p+Vector3.UP*.86)
			query.collision_mask = 1|4|8|32
			query.exclude = [job.game.player.get_rid()]
			if space.intersect_shape(query,1).is_empty(): return p
	return Vector3.INF

func _resolve_hospital() -> void:
	var at: Vector3 = job.world.incident_services.get("hospital",job.world.incident_services.get("clinic",Vector3.INF))
	hospital = _safe_point(at)

func _spawn_companion(at: Vector3) -> void:
	if not at.is_finite(): return
	if is_instance_valid(companion): companion.queue_free()
	companion = load("res://street_person.gd").new()
	job.add_child(companion)
	companion.setup(806)
	companion.global_position = at
	companion.rotation.z = -.12
	job.business._label(companion,"Carlos",Vector3(0,2.03,0))

func _prepare_car() -> void:
	if job.entrance.is_empty(): job._find_roof()
	if job.entrance.is_empty(): return
	var at: Vector3 = job.entrance.p
	if not job.cinema.park(at):
		job.business._notify("No hay un punto de recogida disponible. Carlos espera contigo.")
		return
	job.data.worksite_return = [at.x,at.y,at.z]
	job.data.care = "escort"
	job.leave()
	_spawn_companion(_safe_point(at))
	job.game.garage._set_waypoint(job.cinema.car.global_position,"Carro del vecino · Carlos")
	job._save()

func _travel() -> void: _prepare_car()

func _start_drive() -> void:
	_resolve_hospital()
	if hospital.is_finite() and job.cinema.drive(hospital):
		job.data.care = "travelling"
		job._save()
	else:
		job.data.care = "load"
		job.business._notify("No hay ruta disponible. Puedes reintentar junto al carro.")

func _drive_arrived(back: bool) -> void:
	if back:
		var values: Array = job.data.worksite_return
		var at := _safe_point(Vector3(values[0],values[1],values[2]))
		if at.is_finite(): job.game.player.global_position = at+Vector3.UP*.86
		job.data.care = "recovered"
		job.entrance = {}
		job._find_roof()
		job.business._notify("De vuelta en la obra · Carlos descansa con su familia.")
	else:
		_resolve_hospital()
		if not hospital.is_finite():
			job.business._notify("Buscando un acceso despejado a urgencias…")
			return
		job.game.player.global_position = hospital+Vector3.UP*.86
		job.game.player.velocity = Vector3.ZERO
		_spawn_companion(_safe_point(hospital+Vector3(1.2,0,0)))
		job.data.care = "arrival"
		job.game.garage._set_waypoint(hospital,"Urgencias · Carlos")
	job._save()

func tick(delta: float) -> void:
	if state()=="accident" and not job.cinema.active(): job.cinema.accident(); return
	if state() in ["none","recovered"] or job.business.modal_open(): return
	if state() in ["escort","load"]:
		if not is_instance_valid(companion) or not is_instance_valid(job.cinema.car): _prepare_car(); return
		if state()=="escort" and bool(job.data.get("escorting",false)):
			if job.game.player.global_position.distance_to(companion.global_position)>4: return
			var target: Vector3 = job.cinema.car.to_global(Vector3(1.35,0,-.5))
			if companion.walk_to(target,delta,.85):
				job.data.care = "load"
				job._save()
	elif state()=="travelling" and not job.cinema.active():
		if not is_instance_valid(job.cinema.car):
			job._find_roof()
			if not job.entrance.is_empty(): job.cinema.park(job.entrance.p)
		_start_drive()
	elif state()=="returning" and not job.cinema.active(): _return_drive()
	elif state()=="arrival" and not is_instance_valid(companion):
		_resolve_hospital()
		_spawn_companion(_safe_point(hospital+Vector3(1.2,0,0)))
	elif state()=="delivery":
		elapsed += delta
		if elapsed>=5 and not is_instance_valid(courier):
			courier = load("res://street_person.gd").new()
			job.roof.add_child(courier)
			courier.setup(933)
			courier.position = Vector3(0,0,2.6)
			job.business._label(courier,"Pedido del mercado · E",Vector3(0,2.03,0))
	elif state()=="observation":
		elapsed += delta
		if elapsed>=8:
			job.data.care = "discharge"
			job._save()
			job.business._notify("Carlos puede salir · El vecino te espera para regresar.")

func _request_supply() -> void:
	job.data.care = "market"
	job._save()
	market()

func market() -> void:
	job.business._open("Teléfono · Mercado local","ANUNCIOS DEL BARRIO\nVendas y material de sutura · Paquete sellado: 180 CUP.\nEl personal lo revisará en el hospital.\nEntrega en la puerta de urgencias.\n\nOtro anuncio: sin existencias.")
	job.business._button("Comprar paquete · 180 CUP",_buy_supplies,job.business.ledger.cash<SUPPLY_COST)
	if job.business.ledger.cash<SUPPLY_COST: job.business._button("El vecino adelanta el dinero",_borrow_supplies)
	job.business._button("Cerrar",job.business.close)

func _buy_supplies() -> void:
	if state() not in ["market","supply"] or bool(job.data.get("supplies_paid",false)) or job.business.ledger.cash<SUPPLY_COST: return
	job.business.ledger.spend(SUPPLY_COST)
	job.data.supplies_paid = true
	_order()

func _borrow_supplies() -> void:
	if state() not in ["market","supply"]: return
	job.data.supplies_paid = true
	job.data.neighbor_advance = SUPPLY_COST
	_order()

func _order() -> void:
	job.data.care = "delivery"
	elapsed = 0
	job._save()
	job.business.close()

func _observe() -> void:
	job.data.care = "observation"
	elapsed = 0
	job._save()
	job.business.close()

func _bed(at: Vector3) -> void:
	job._solid(at+Vector3(0,.6,0),Vector3(1,.12,2.15),Color("#838e89"))
	job.business._box(job.roof,at+Vector3(0,.73,0),Vector3(.94,.16,2.05),Color("#d7e2db"))
	job.business._box(job.roof,at+Vector3(0,.86,-.72),Vector3(.7,.15,.42),Color("#f0ece2"))
	for x in [-.48,.48]:
		for y in [.92,1.08]: job.business._box(job.roof,at+Vector3(x,y,0),Vector3(.025,.025,1.7),Color("#adb8b2"))
		for z in [-.7,.7]:
			job.business._box(job.roof,at+Vector3(x,.93,z),Vector3(.025,.3,.025),Color("#adb8b2"))
			job.business._box(job.roof,at+Vector3(x,.32,z),Vector3(.04,.55,.04),Color("#838e89"))
			job.business._box(job.roof,at+Vector3(x,.06,z),Vector3(.12,.12,.12),Color("#424945"))

func _enter_hospital() -> void:
	job.business.close()
	if job.active and is_instance_valid(job.roof): return
	_resolve_hospital()
	if is_instance_valid(companion): companion.queue_free()
	job.data.care = "triage" if not inside() else state()
	job.active = true
	job.origin = ROOM
	job.roof = Node3D.new()
	job.add_child(job.roof)
	job.roof.global_position = ROOM
	job._solid(Vector3(0,-.055,0),Vector3(8,.11,7.6),Color("#bcbcb0"),2)
	for side in [-1.0,1.0]:
		job._solid(Vector3(side*4,1.5,0),Vector3(.18,3,7.6),Color("#cbd6ca"))
		job._solid(Vector3(0,1.5,side*3.8),Vector3(8,3,.18),Color("#cbd6ca"))
	job.business._box(job.roof,Vector3(0,3.1,0),Vector3(8,.12,7.6),Color("#dce1d8"))
	var lamp := OmniLight3D.new()
	job.roof.add_child(lamp)
	lamp.position = Vector3(0,2.6,0)
	lamp.omni_range = 9
	lamp.light_energy = 1.6
	lamp.shadow_enabled = false
	job._solid(Vector3(0,.5,-1.8),Vector3(2.4,1,.65),Color("#607c76"))
	job.business._label(job.roof,"URGENCIAS · Guardia del barrio",Vector3(0,2.5,-3.4))
	_bed(Vector3(2.65,0,.3))
	job.worker = load("res://street_person.gd").new()
	job.roof.add_child(job.worker)
	job.worker.setup(806)
	job.worker.position = Vector3(2.65,.98,1.15)
	job.worker.rotation.x = -PI*.5
	job.business._label(job.roof,"Carlos · En atención",Vector3(2.65,1.7,.3))
	var nurse = load("res://street_person.gd").new()
	job.roof.add_child(nurse)
	nurse.setup(946)
	nurse.position = Vector3(0,0,-2.6)
	job.business._label(nurse,"Enfermera",Vector3(0,2.03,0))
	for i in range(2):
		var at := Vector3(-2.8,0,-1.4+i*2.6)
		_bed(at)
		var other = load("res://street_person.gd").new()
		job.roof.add_child(other)
		other.setup(813 if i==0 else 945)
		other.position = at+Vector3(0,.98,.85)
		other.rotation.x = -PI*.5
		job.business._label(job.roof,"Paciente",at+Vector3(0,1.6,0))
	job.game.player.global_position = ROOM+Vector3(0,.86,1.1)
	job.game.player.velocity = Vector3.ZERO
	job.game.yaw = 0
	job.game.pitch = 0
	job.game.pivot.rotation = Vector3.ZERO
	job._save()

func _discharge() -> void:
	if state()!="discharge": return
	job.business.close()
	job.data.care = "returning"
	job.data.carlos_helped = true
	job.business.ledger.change_reputation("Carlos",12)
	job.entrance = {"p":hospital}
	job.leave()
	_return_drive()
	job._save()

func _return_drive() -> void:
	_resolve_hospital()
	if not job.cinema.park(hospital): return
	var values: Array = job.data.get("worksite_return",[])
	if values.size()!=3:
		job._find_roof()
		if job.entrance.is_empty(): return
		var p: Vector3 = job.entrance.p
		values = [p.x,p.y,p.z]
		job.data.worksite_return = values
	job.cinema.drive(Vector3(values[0],values[1],values[2]),true)
