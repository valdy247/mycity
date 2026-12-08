extends RefCounted
# Only prerecorded dialogue goes through this bus. No microphone, network,
# additional audio playback or decoding is required.
const BUS := &"MyCityDialogue"

static func attach(player: AudioStreamPlayer) -> void:
	var index: int = AudioServer.get_bus_index(BUS)
	if index<0:
		AudioServer.add_bus()
		index = AudioServer.get_bus_count()-1
		AudioServer.set_bus_name(index,BUS)
		AudioServer.set_bus_send(index,&"Master")
	player.bus = BUS

static func strength_from_db(db: float) -> float:
	# Suppress recording noise and compress loud syllables. Full-scale jaw
	# opening is reserved for a deliberate expression, not normal speech.
	return smoothstep(-43.0,-12.0,db)

static func strength(player: AudioStreamPlayer) -> float:
	if not is_instance_valid(player) or not player.playing: return 0.0
	var index: int = AudioServer.get_bus_index(player.bus)
	if index<0 or player.bus!=BUS: return 0.0
	var db: float = maxf(AudioServer.get_bus_peak_volume_left_db(index,0),AudioServer.get_bus_peak_volume_right_db(index,0))
	return strength_from_db(db)
