extends SceneTree
const Ledger = preload("res://business_ledger.gd")
var failures := 0
var folder := ""
var stems: Array[String] = ["ledger","retry"]

func _initialize() -> void:
	var user_folder := OS.get_user_data_dir().replace("\\","/")
	if not (user_folder.ends_with("/MyCityReview/AirportCapture") or OS.get_user_data_dir().replace("\\","/").ends_with("/MyCityReview/RecoveryIntegration")):
		printerr("REFUSED: autosave disk fixture requires isolated AirportCapture")
		quit(1)
		return
	folder = "user://ledger_autosave_fixture_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK:
		quit(1)
		return
	_run.call_deferred()

func _check(value: bool,label: String) -> void:
	if value: return
	failures += 1
	printerr("FAIL ledger autosave: ",label)

func _text(path: String) -> String:
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null: return ""
	return file.get_as_text()

func _data(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(_text(path))
	return parsed if parsed is Dictionary else {}

func _write(path: String,value: String) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	_check(file!=null,"fixture can open only its own file")
	if file!=null:
		file.store_string(value)
		file.close()

func _run() -> void:
	var ledger := Ledger.new()
	ledger.save_path = folder+"/ledger.json"
	ledger.life_data = {"minutes":480.0,"floor_marks":{"a":"dirt"}}
	ledger.save_game()
	_check(ledger.save_write_count==1,"initial valid primary created")
	var serialized := ledger.save_serialization_count
	for i in range(40):
		ledger.life_data.minutes = 481.0+i
		ledger.request_autosave()
	_check(ledger.save_serialization_count==serialized and _data(ledger.save_path).city_life.minutes==480.0,"requests do no serialization or disk writes")
	ledger.tick_autosave(.06)
	ledger.request_autosave()
	ledger.tick_autosave(.06)
	_check(ledger.autosave_pending and ledger.save_serialization_count==serialized,"nearby callers share the quiet window")
	ledger.tick_autosave(.05)
	_check(not ledger.autosave_pending and ledger.save_serialization_count==serialized+1,"one serialization persists all forty-one requests")
	_check(_data(ledger.save_path).city_life.minutes==520.0,"flush snapshots the latest state rather than request-time data")
	_check(_data(ledger.save_path+".bak").city_life.minutes==480.0,"atomic backup keeps previous valid primary")
	var writes := ledger.save_write_count
	for i in range(5):
		ledger.life_data.minutes = 600.0+i
		ledger.request_autosave()
		ledger.tick_autosave(.051)
	_check(not ledger.autosave_pending and ledger.save_write_count==writes+1,"continuous requests cannot exceed the .25 second deadline")
	ledger.life_data.minutes = 700.0
	ledger.request_autosave()
	_check(ledger.spend(1000),"real wallet transaction succeeds")
	_check(_data(ledger.save_path).cash==9000 and _data(ledger.save_path).city_life.minutes==700.0,"payment immediately persists money and latest housekeeping together")
	_check(not ledger.autosave_pending,"immediate transaction cancels queued autosave")
	serialized = ledger.save_serialization_count
	ledger.tick_autosave(1.0)
	ledger.flush_autosave()
	_check(ledger.save_serialization_count==serialized,"cancelled autosave cannot serialize or write again")
	ledger.accept()
	ledger.factory_arrival()
	_check(_data(ledger.save_path).stage==2,"mission checkpoint stays immediate")
	ledger.request_autosave()
	_check(ledger.buy("pollo",1),"real paid crate purchase succeeds")
	_check(_data(ledger.save_path).cash==6800 and _data(ledger.save_path).pending.pollo==1,"paid crate and balance are durable before any autosave tick")
	_check(ledger.pick_up("pollo") and _data(ledger.save_path).carry=="pollo","pickup is immediately durable")
	_check(ledger.load_vehicle("fixture_taxi") and _data(ledger.save_path).cargo.fixture_taxi.pollo==1,"vehicle box transfer is immediately durable")
	_check(ledger.unload_vehicle("fixture_taxi") and ledger.deliver() and ledger.hire(),"delivery and final stage remain unchanged")
	ledger.life_data.chapter = {"investment_complete":true,"taxi_payment_pending":true,"investment_boxes":{"pollo":"stored","huevos":"stored","aceite":"stored"}}
	ledger.request_autosave()
	ledger.save_game()
	_check(_data(ledger.save_path).stage==4 and bool(_data(ledger.save_path).city_life.chapter.investment_complete),"final mission and payment flags are immediate")
	ledger.life_data.minutes = 800.0
	ledger.request_autosave()
	ledger.flush_autosave()
	_check(not ledger.autosave_pending and _data(ledger.save_path).city_life.minutes==800.0,"explicit exit flush persists pending timer state")
	serialized = ledger.save_serialization_count
	ledger.request_autosave()
	ledger.tick_autosave(.11)
	_check(not ledger.autosave_pending and ledger.save_serialization_count==serialized+1,"unchanged-state flush still clears the queue")
	var valid := _text(ledger.save_path)
	_write(ledger.save_path+".tmp",valid)
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(ledger.save_path))==OK,"fixture simulates interrupted primary rename")
	var recovered := Ledger.new()
	recovered.save_path = ledger.save_path
	recovered.load_game()
	_check(recovered.stage==4 and recovered.cash==6800 and bool(recovered.life_data.chapter.investment_complete),"complete temporary snapshot recovers wallet and mission")
	recovered.save_game()
	_check(not _data(recovered.save_path).is_empty(),"recovered temporary repairs primary")
	_write(ledger.save_path+".bak",_text(ledger.save_path))
	_write(ledger.save_path,"{}")
	var backup := Ledger.new()
	backup.save_path = ledger.save_path
	backup.load_game()
	_check(backup.stage==4 and bool(backup.life_data.chapter.taxi_payment_pending),"valid backup recovers after corrupt primary")
	backup.save_game()
	_check(not _data(ledger.save_path).is_empty() and not _data(ledger.save_path+".bak").is_empty(),"repair preserves valid primary and backup")
	var retry := Ledger.new()
	retry.save_path = folder+"/missing/ledger.json"
	retry.life_data = {"marker":"first"}
	retry.save_game()
	_check(retry.autosave_pending and retry.save_write_count==0,"I/O failure retains a retry request")
	var attempts := retry.save_attempt_count
	retry.tick_autosave(.5)
	_check(retry.save_attempt_count==attempts,"failed disk write does not retry every frame")
	retry.save_path = folder+"/retry.json"
	retry.life_data.marker = "latest"
	retry.request_autosave()
	retry.tick_autosave(.51)
	_check(not retry.autosave_pending and _data(retry.save_path).city_life.marker=="latest","bounded retry persists latest state after storage recovers")
	_check(ledger.save_max_elapsed_ms>=ledger.save_last_elapsed_ms and ledger.save_write_count<=ledger.save_serialization_count,"diagnostic counters remain consistent")
	print("Ledger autosave disk | requests=",ledger.autosave_request_count," serializations=",ledger.save_serialization_count," writes=",ledger.save_write_count," last_ms=",ledger.save_last_elapsed_ms," max_ms=",ledger.save_max_elapsed_ms)
	_cleanup()
	print("Ledger autosave disk fixture: ","PASS" if failures==0 else "FAIL"," | failures=",failures)
	quit(0 if failures==0 else 1)

func _cleanup() -> void:
	for stem in stems:
		for suffix in [".json",".json.tmp",".json.bak",".json.bak.tmp"]:
			var path := ProjectSettings.globalize_path(folder+"/"+stem+suffix)
			if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
