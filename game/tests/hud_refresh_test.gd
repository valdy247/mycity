extends SceneTree
const Business = preload("res://business_mission.gd")
var failures := 0

class TestBusiness extends Business:
	func _refresh_notice() -> void: pass

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL HUD refresh: ",label)

func _run() -> void:
	var business := TestBusiness.new()
	root.add_child(business)
	business.ledger.persistence_enabled = false
	business.hud = Label.new()
	business.add_child(business.hud)
	for i in range(100): business.refresh_hud_if_due()
	_check(business.hud_update_count==1,"duplicate polling shares one update window")
	business.ledger.cash = 321
	business.refresh_hud_if_due()
	_check(business.hud_update_count==2 and business.hud.text.begins_with("321 CUP"),"wallet changes bypass the timer immediately")
	business.ledger.carry = "pollo"
	business.refresh_hud_if_due()
	_check(business.hud_update_count==3 and business.hud.text.contains("Caja:"),"mission inventory updates immediately")
	business.ledger.unread = 3
	business.refresh_hud_if_due()
	_check(business.hud_update_count==4 and business.hud.text.contains("3 nuevos"),"new messages are immediately visible")
	business.hud_expanded = true
	business.refresh_hud_if_due()
	_check(business.hud_update_count==5 and business.hud.text.contains("G: cargar"),"control toggles update immediately")
	business.refresh_hud_if_due(true)
	_check(business.hud_update_count==6,"explicit refresh remains immediate")
	while Time.get_ticks_msec()-business.hud_last_refresh_msec<Business.HUD_REFRESH_MSEC:
		await process_frame
	business.refresh_hud_if_due()
	_check(business.hud_update_count==7,"notices keep their periodic refresh")
	business.free()
	print("HUD coordinated refresh: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
