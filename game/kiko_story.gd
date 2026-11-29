extends Node3D
# Main story bridge: contact in the cell, safe meeting place outside.
# Recorded dialogue and subsequent bicycle mission remain separate.
var game
var business
var world
var state: Dictionary
var retry := 0.0

func setup(controller) -> void:
	game = controller
	business = game.business
	world = game.cuba_world
	if not business.ledger.life_data.has("kiko_story"):
		business.ledger.life_data.kiko_story = {"met":false,"released":false,"called":false}
	state = business.ledger.life_data.kiko_story

func met() -> bool:
	return bool(state.get("met",false))

func location() -> Vector3:
	var p: Dictionary = state.get("location",{})
	return Vector3(float(p.get("x",INF)),float(p.get("y",0.0)),float(p.get("z",INF)))

func _save() -> void:
	business.ledger.save_game()

func cell_dialog(_actor: Node3D) -> void:
	if met():
		business._open("Kiko","Ya tienes mi número, asere. Cuando salgamos, hablamos.")
		business._button("Cerrar",business.close)
		return
	business._open("Kiko","Kiko: ¿Ustedes son del barrio?\nTú: Sí, yo acabo de regresar a Cuba. Estoy empezando de nuevo.\nKiko: Soy Kiko, asere. Si necesitas resolver algún trabajito, llámame cuando salgamos. Apunta mi número.")
	business._button("Guardar contacto de Kiko",_meet)

func _meet() -> void:
	if not met():
		state.met = true
		business.ledger.add_message("Kiko","Guarda mi número. Cuando salgas, llámame.")
		_save()
	business.close()
	business._notify("Contacto desbloqueado · Kiko")

func after_release() -> void:
	if not met(): return
	state.released = true
	_save()

func objective() -> String:
	if not met() or not bool(state.get("released",false)): return ""
	if not bool(state.get("called",false)): return "Llama a Kiko desde tu teléfono."
	return "Punto de encuentro de Kiko desbloqueado. La visita continúa en el siguiente capítulo." if location().is_finite() else "Buscando un punto de encuentro seguro."

func tick(delta: float) -> void:
	if not met() or not bool(state.get("released",false)) or location().is_finite(): return
	retry -= delta
	if retry>0.0: return
	retry = 5.0
	_resolve_location()

func _resolve_location() -> bool:
	if location().is_finite(): return true
	if not game.monte_pedestrians.initialized: return false
	var anchor: Vector3 = game.daniel_mission._house()
	if not anchor.is_finite(): anchor = world.home_spawn
	var candidates: Array = []
	for entry in world.npc_doorways:
		if String(entry.kind)!="home": continue
		var door: Vector3 = entry.threshold
		var d := door.distance_to(anchor)
		if d<55.0 or d>210.0: continue
		if not world.garage_home_site.is_empty() and door.distance_to(world.garage_home_site.door)<6.0: continue
		candidates.append({"entry":entry,"score":absf(d-115.0)})
	candidates.sort_custom(func(a,b): return float(a.score)<float(b.score))
	for candidate in candidates.slice(0,40):
		var site: Dictionary = game.carlos_mission._door_data(candidate.entry)
		if site.is_empty(): continue
		var p: Vector3 = site.p
		var route: PackedVector3Array = game.monte_pedestrians.route_between(anchor,p)
		if route.is_empty() and not world.pedestrian_segment_clear(anchor,p): continue
		state.location = {"x":p.x,"y":p.y,"z":p.z}
		_save()
		return true
	return false

func open_call() -> void:
	if not met(): return
	if not bool(state.get("released",false)):
		business._open("Kiko","Habla con Kiko cuando hayas regresado a casa.")
		business._button("Cerrar",business.close)
		return
	if not _resolve_location():
		business._open("Kiko","Estoy buscando un punto de encuentro. Vuelve a llamar.")
		business._button("Cerrar",business.close)
		return
	if not bool(state.get("called",false)):
		state.called = true
		business.ledger.add_message("Kiko","Llégate por aquí, asere. Te mandé la ubicación.")
		_save()
	business._open("Kiko","¿Qué bolá, asere? Te mandé mi ubicación. Llégate por aquí cuando puedas.")
	business._button("Marcar ubicación",_mark)
	business._button("Cerrar",business.close)

func _mark() -> void:
	if not location().is_finite(): return
	game.garage._set_waypoint(location(),"Kiko · Punto de encuentro")
	_save()
	business.close()
