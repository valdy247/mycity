extends SceneTree
const Ledger = preload("res://business_ledger.gd")

func _initialize() -> void:
	var directory := OS.get_user_data_dir().replace("\\","/").trim_suffix("/")
	if not directory.ends_with("/MyCityReview/VATLaboratory") or not OS.get_cmdline_user_args().has("--vat-read-only-checkpoint"):
		printerr("VAT CHECKPOINT GUARD REFUSED: isolated profile and explicit read-only flag required")
		quit(1)
		return
	var path := "user://vat_guard_fixture_"+str(Time.get_ticks_usec())+".json"
	var output := FileAccess.open(path,FileAccess.WRITE)
	if output==null:
		quit(1)
		return
	output.store_string(JSON.stringify({"cash":25120,"city_life":{"fixture":true}}))
	output.close()
	var before := FileAccess.get_sha256(path)
	var ledger := Ledger.new()
	ledger.save_path = path
	ledger.load_game()
	var loaded := ledger.cash==25120 and bool(ledger.life_data.get("fixture",false))
	ledger.cash = 1
	ledger.save_game()
	ledger.request_autosave()
	ledger.tick_autosave(.3)
	ledger.flush_autosave()
	var preserved := FileAccess.get_sha256(path)==before
	var no_recovery := not FileAccess.file_exists(path+".bak") and not FileAccess.file_exists(path+".tmp")
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	var passed := loaded and preserved and no_recovery and ledger.cash==1
	print("VAT checkpoint guard: ","PASS" if passed else "FAIL"," | load=",loaded," in_memory_change=",ledger.cash==1," disk_unchanged=",preserved," no_backup_write=",no_recovery)
	quit(0 if passed else 1)
