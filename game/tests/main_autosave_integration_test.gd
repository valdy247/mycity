extends SceneTree
const Main = preload("res://main.gd")
const Business = preload("res://business_mission.gd")
const Arrival = preload("res://arrival_story.gd")
var failures := 0

class MinimalGame extends Main:
	func _ready() -> void: pass
	func _physics_process(_delta: float) -> void: pass

class ActiveStory extends Arrival:
	func active() -> bool: return true

func _initialize() -> void:
	if not (OS.get_user_data_dir().replace("\\","/").ends_with("/MyCityReview/AirportCapture") or OS.get_user_data_dir().replace("\\","/").ends_with("/MyCityReview/RecoveryIntegration")):
		printerr("REFUSED: requires isolated AirportCapture profile")
		quit(1)
		return
	_run.call_deferred()

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL Main autosave integration: ",label)

func _run() -> void:
	var game := MinimalGame.new()
	root.add_child(game)
	game.set_process(false)
	var business := Business.new()
	game.add_child(business)
	game.business = business
	var path := "user://main_autosave_integration_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	business.ledger.save_path = path
	var arrival := ActiveStory.new()
	game.add_child(arrival)
	game.arrival_story = arrival
	business.ledger.request_autosave()
	game._process(.06)
	_check(not FileAccess.file_exists(path),"story frame keeps requests queued before debounce expires")
	game._process(.06)
	_check(FileAccess.file_exists(path) and business.ledger.save_write_count==1,"real Main process persists once before the active-story early return")
	paused = true
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	game.set_process(true)
	business.ledger.cash = 777
	business.ledger.request_autosave()
	for i in range(3): await process_frame
	_check(business.ledger.save_write_count==1,"pause does not advance pending autosave time")
	game._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(int(saved.cash)==777 and not business.ledger.autosave_pending,"window close persists newest state even during a paused story")
	game.set_process(false)
	paused = false
	business.ledger.cash = 888
	business.ledger.request_autosave()
	business.ledger.persistence_enabled = false
	DirAccess.remove_absolute(path)
	game._process(.2)
	_check(not FileAccess.file_exists(path),"disabled persistence cannot recreate a reset game's save")
	# Exercise the actual notice widgets and the actual business tick.
	business.hud = Label.new()
	business.add_child(business.hud)
	business.panel = PanelContainer.new()
	business.add_child(business.panel)
	business.panel.hide()
	business.notice_panel = PanelContainer.new()
	business.add_child(business.notice_panel)
	business.notice_title = Label.new()
	business.notice_body = Label.new()
	business.notice_panel.add_child(business.notice_title)
	business.notice_panel.add_child(business.notice_body)
	business.adaptation_mode = true
	business.refresh_hud_if_due(true)
	business._notify("Prueba de aviso")
	_check(business.notice_panel.visible and business.notice_body.text=="Prueba de aviso","new notice appears immediately during HUD cooldown")
	business.panel.show()
	business._refresh_notice()
	_check(not business.notice_panel.visible,"modal UI hides the notice")
	business.panel.hide()
	business._refresh_notice()
	_check(business.notice_panel.visible,"notice returns after the modal closes")
	business.tick(5.1,false,false)
	_check(not business.notice_panel.visible and business.toast_time==0.0,"real business tick expires notices without a forced HUD refresh")
	game.free()
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	print("Main autosave and notice integration: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)
