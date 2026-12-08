extends RefCounted
# Explicit, isolated chapter-1 test entries. Normal Continue never uses these.
const STARTS := ["arrival","bed","brush","wash","door","clean","return_door"]

static func requested(args: PackedStringArray) -> String:
	for arg in args:
		if arg.begins_with("--start-from="):
			return arg.trim_prefix("--start-from=").strip_edges().to_lower()
	return ""

static func valid(stage: String) -> bool:
	return stage in STARTS

static func resume_city(stage: int,ride_finished: bool,complete: int,fresh: bool,replay: bool,taxi_test: bool) -> bool:
	return stage==complete and ride_finished and not fresh and not replay and not taxi_test

static func preview_life(stage: String) -> Dictionary:
	var chapter := {"step":0,"dropped":[false,false]}
	if stage!="arrival":
		# Completed airport transfer, two delivered cases and verified fare.
		# Keep the actual arrival story's checkpoint validation intact.
		chapter = {"step":2,"dropped":[true,true],"fare_scene_done":true,"fare_revision":2,"fare_lines_completed":4,"taxi_payment_pending":true,"morning_stage":stage}
		if stage in ["clean","return_door"]:
			chapter.morning_stage = "done"
			chapter.morning_complete = true
			chapter.bags_given_to_albertico = true
			chapter.albertico_sale_pending = true
			chapter.investment_stage = stage
	return {"adaptation":chapter,"garage":{"bathroom":{"door":PI*.5,"need":18.0,"rate":.35,"hands_dirty":false,"flush":false}}}
