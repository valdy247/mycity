extends RefCounted
# Bounded additive acting over the imported Idle pose. Every override is
# restored before sampling the next animation frame; no accumulating rotations.
const ALIASES := {
	"jaw": ["jawopen","mouthopen","openjaw"],
	"round": ["mouthfunnel","mouthpucker","mouthround"],
	"wide": ["mouthstretchleft","mouthstretchright","mouthstretch","mouthwide"],
	"blink": ["eyeblinkleft","eyeblinkright","eyeblinkl","eyeblinkr","blinkleft","blinkright","blinkl","blinkr","eyeblink","blink","eyesclosed"],
	"brow": ["browinnerup","browouterupleft","browouterupright","browouterupl","browouterupr","browraise"],
	"smile": ["mouthsmileleft","mouthsmileright","mouthsmilel","mouthsmiler","mouthsmile","smileleft","smileright","smilel","smiler","smile"],
	"aa": ["visemeaa","visemea"],
	"ee": ["visemee","visemeee","visemeih"],
	"oo": ["visemeo","visemeoh","visemeou","visemeu"]
}
var rig: Skeleton3D
var actor: Node3D
var bones: Dictionary = {}
var shapes: Array[Dictionary] = []
var saved_bones: Dictionary = {}
var saved_shapes: Array[Dictionary] = []
var elapsed: float = 0.0
var phrase_time: float = 0.0
var phrase_duration: float = 1.0
var phrase_index: int = 0
var speaking: bool = false
var dialogue_active: bool = false
var vowels: PackedStringArray = PackedStringArray()
var body_weight: float = 0.0
var mouth: float = 0.0
var rounded: float = 0.0
var spread: float = 0.0
var smile: float = 0.0
var next_blink: float = 2.3
var blink_elapsed: float = -1.0
var blink_count: int = 0
var has_mouth_shape: bool = false
var has_jaw_shape: bool = false
var smile_target: float = 0.0
var question: bool = false
var all_shape_names: Array[String] = []
var all_bone_names: Array[String] = []

func _normalize(value: String) -> String:
	return value.to_lower().replace("_","").replace("-","").replace(".","").replace(":","").replace(" ","")

func configure(owner: Node3D,skeleton: Skeleton3D,model: Node3D) -> void:
	restore()
	actor = owner
	rig = skeleton
	bones.clear()
	shapes.clear()
	all_shape_names.clear()
	all_bone_names.clear()
	has_mouth_shape = false
	has_jaw_shape = false
	if is_instance_valid(rig):
		for index in range(rig.get_bone_count()):
			var raw_name: String = String(rig.get_bone_name(index))
			all_bone_names.append(raw_name)
			var name: String = _normalize(raw_name)
			for key: String in ["head","leftarm","rightarm","leftforearm","rightforearm","jaw","lowerjaw"]:
				if name==key or (name.begins_with("mixamorig") and name.ends_with(key) and not (key=="jaw" and name.ends_with("lowerjaw"))):
					bones[key] = index
	for node in model.find_children("*","MeshInstance3D",true,false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		var source_mesh: ArrayMesh = mesh.mesh as ArrayMesh
		if source_mesh==null: continue
		for index in range(mesh.get_blend_shape_count()):
			var raw_name: String = String(source_mesh.get_blend_shape_name(index))
			all_shape_names.append(String(mesh.name)+"/"+raw_name)
			var name: String = _normalize(raw_name)
			for kind in ALIASES:
				var found: bool = false
				for alias in ALIASES[kind]:
					if name==String(alias) or name.ends_with(String(alias)):
						found = true
						break
				if not found: continue
				shapes.append({"mesh":mesh,"index":index,"kind":String(kind)})
				if String(kind) in ["jaw","aa","ee","oo"]: has_mouth_shape = true
				if String(kind)=="jaw": has_jaw_shape = true
				break
	var labels: Array[String] = []
	for entry in shapes:
		if not labels.has(String(entry.kind)): labels.append(String(entry.kind))
	print("MyCity FACE: ",actor.name," | morphs=",labels," | jaw=",bones.has("jaw") or bones.has("lowerjaw")," | controls=",shapes.size())
	if not has_mouth_shape and not bones.has("jaw") and not bones.has("lowerjaw"):
		print("MyCity FACE: model needs facial rig for real mouth movement; no mesh distortion applied.")

# Inspect the actual imported asset, including controls whose names have
# not yet been mapped. A body-only skeleton is not a facial rig.
func facial_report() -> Dictionary:
	var channels: Dictionary = {}
	for entry in shapes:
		var kind: String = String(entry.kind)
		channels[kind] = int(channels.get(kind,0))+1
	var jaw_bone: bool = bones.has("jaw") or bones.has("lowerjaw")
	return {"raw_morphs":all_shape_names,"raw_bones":all_bone_names,
		"mapped_channels":channels,"jaw_bone":jaw_bone,
		"mouth_supported":has_mouth_shape or jaw_bone,
		"smile_supported":channels.has("smile"),
		"blink_supported":channels.has("blink"),
		"brow_supported":channels.has("brow")}

# Diagnostic only: exaggerate one isolated channel so that lack of actual
# mesh deformation cannot be mistaken for subtle dialogue animation.
func supports_expression(kind: String) -> bool:
	if kind=="neutral": return true
	var channels: Dictionary = facial_report().get("mapped_channels",{})
	if kind=="jaw" or kind=="aa":
		return channels.has(kind) or has_jaw_shape or bones.has("jaw") or bones.has("lowerjaw") or channels.has("aa")
	if kind=="ee": return channels.has("ee") or (has_jaw_shape and channels.has("wide"))
	if kind=="oo": return channels.has("oo") or (has_jaw_shape and channels.has("round"))
	return channels.has(kind)

func preview_expression(kind: String,weight: float) -> void:
	if has_jaw_shape and kind in ["aa","ee","oo"]:
		_shape("jaw",weight*(1.0 if kind=="aa" else (.42 if kind=="ee" else .58)))
		if kind=="ee": _shape("wide",weight*.8)
		elif kind=="oo": _shape("round",weight*.85)
		return
	if kind=="aa" and not has_mouth_shape:
		preview_expression("jaw",weight)
		return
	if kind=="jaw" and not has_jaw_shape:
		if has_mouth_shape:
			_shape("aa",weight)
		else:
			var jaw_key: String = "jaw" if bones.has("jaw") else "lowerjaw"
			_offset(jaw_key,Vector3.RIGHT,weight*.25)
	else:
		_shape(kind,weight)

func begin_line(text: String,duration: float,index: int,is_speaker: bool) -> void:
	phrase_time = 0.0
	phrase_duration = maxf(.25,duration)
	phrase_index = index
	dialogue_active = true
	speaking = is_speaker
	var lower: String = text.to_lower()
	smile_target = .30 if is_speaker and ("gracias" in lower or "tremenda" in lower or "claro" in lower) else 0.0
	question = is_speaker and "?" in text
	vowels.clear()
	for k in range(text.length()):
		var ch: String = text.substr(k,1).to_lower()
		if ch in ["a","á","e","é","i","í","o","ó","u","ú","ü"]:
			vowels.append(ch)
		elif ch in [".",",","!","?",";",":"]:
			vowels.append(" ")
	if vowels.is_empty(): vowels.append("a")

func set_speaking(value: bool) -> void:
	speaking = value

func stop_dialogue() -> void:
	speaking = false
	dialogue_active = false
	smile_target = 0.0
	question = false

func restore() -> void:
	if is_instance_valid(rig):
		for index in saved_bones:
			var original: Quaternion = saved_bones[index]
			rig.set_bone_pose_rotation(int(index),original)
	saved_bones.clear()
	for entry in saved_shapes:
		var mesh: MeshInstance3D = entry.mesh
		if is_instance_valid(mesh): mesh.set_blend_shape_value(int(entry.index),float(entry.value))
	saved_shapes.clear()

func _offset(key: String,axis: Vector3,angle: float) -> void:
	if not is_instance_valid(rig) or not is_instance_valid(actor) or absf(angle)<.0001: return
	var index: int = int(bones.get(key,-1))
	if index<0: return
	var base: Quaternion = rig.get_bone_pose_rotation(index)
	if not saved_bones.has(index): saved_bones[index] = base
	var basis: Basis = (rig.global_basis*rig.get_bone_global_pose(index).basis).orthonormalized()
	var world_axis: Vector3 = actor.global_basis.orthonormalized()*axis
	var local_axis: Vector3 = (basis.inverse()*world_axis).normalized()
	rig.set_bone_pose_rotation(index,(base*Quaternion(local_axis,angle)).normalized())

# Smooth gesture with a distinct rest period, never a repeating full-body loop.
static func pulse(time: float,start: float,duration: float) -> float:
	if time<=start or time>=start+duration: return 0.0
	var p: float = (time-start)/duration
	return smoothstep(0.0,.38,p)*(1.0-smoothstep(.55,1.0,p))

static func gesture_weights(time: float,line_index: int) -> Vector3:
	var cycle: int = floori(time/3.1)
	var local: float = fposmod(time,3.1)
	var style: int = posmod(line_index+cycle,3)
	var beat: float = pulse(local,.20,1.25)
	if style==0: return Vector3(beat,0.0,beat*.35)
	if style==1: return Vector3(0.0,beat*.82,-beat*.30)
	return Vector3(beat*.32,beat*.45,beat*.65)

func _shape(kind: String,value: float) -> void:
	if value<.001: return
	for entry in shapes:
		if String(entry.kind)!=kind: continue
		var mesh: MeshInstance3D = entry.mesh
		if not is_instance_valid(mesh): continue
		var index: int = int(entry.index)
		var base: float = mesh.get_blend_shape_value(index)
		saved_shapes.append({"mesh":mesh,"index":index,"value":base})
		mesh.set_blend_shape_value(index,clampf(base+(1.0-base)*value,0.0,1.0))

func tick(delta: float,allow_body: bool) -> void:
	elapsed += delta
	phrase_time += delta
	var active: bool = speaking and phrase_time<phrase_duration
	body_weight = move_toward(body_weight,1.0 if active and allow_body else 0.0,delta*3.0)
	var finish_fade: float = 1.0-smoothstep(maxf(0.0,phrase_duration-.45),phrase_duration,phrase_time)
	var weights: Vector3 = gesture_weights(phrase_time,phrase_index)*body_weight*finish_fade
	if allow_body:
		# Keep feet, hips and fingers in the native pose. Small, asymmetrical
		# shoulder and elbow accents, with long stretches of relaxed arms.
		_offset("rightarm",Vector3.RIGHT,-.14*weights.x)
		_offset("rightforearm",Vector3.RIGHT,-.30*weights.x)
		_offset("leftarm",Vector3.RIGHT,-.12*weights.y)
		_offset("leftforearm",Vector3.RIGHT,-.25*weights.y)
		var nod: float = weights.z*.075
		if dialogue_active and not active:
			nod += pulse(fposmod(phrase_time,4.7),1.15,.70)*.06
		_offset("head",Vector3.RIGHT,nod)
		_offset("head",Vector3.UP,.045*(weights.x-weights.y))
	var opening: float = 0.0
	var round_target: float = 0.0
	var wide_target: float = 0.0
	if active and not vowels.is_empty():
		# Text-timed approximation, not phoneme-aligned audio lip sync.
		var position: float = clampf(phrase_time/phrase_duration,0.0,.9999)*float(vowels.size())
		var ch: String = vowels[mini(floori(position),vowels.size()-1)]
		var envelope: float = sin(PI*fposmod(position,1.0))
		if ch!=" ":
			opening = envelope*(.82 if ch in ["a","á"] else .47)
			round_target = envelope*.68 if ch in ["o","ó","u","ú","ü"] else 0.0
			wide_target = envelope*.48 if ch in ["e","é","i","í"] else 0.0
	mouth = move_toward(mouth,opening,delta*7.0)
	rounded = move_toward(rounded,round_target,delta*6.0)
	spread = move_toward(spread,wide_target,delta*6.0)
	smile = move_toward(smile,smile_target if dialogue_active else 0.0,delta*.7)
	if elapsed>=next_blink and blink_elapsed<0.0: blink_elapsed = 0.0
	var blink: float = 0.0
	if blink_elapsed>=0.0:
		blink_elapsed += delta
		blink = pulse(blink_elapsed,0.0,.16)
		if blink_elapsed>=.16:
			blink_elapsed = -1.0
			blink_count += 1
			next_blink = elapsed+2.5+float(posmod(blink_count*7,11))*.21
	_shape("blink",blink)
	_shape("smile",smile)
	_shape("brow",weights.length()*(.22 if question else .11))
	if has_jaw_shape:
		_shape("jaw",mouth)
		_shape("round",rounded)
		_shape("wide",spread)
	else:
		_shape("aa",mouth*(1.0-maxf(rounded,spread)))
		_shape("ee",spread)
		_shape("oo",rounded)
	if not has_mouth_shape:
		var jaw_key: String = "jaw" if bones.has("jaw") else "lowerjaw"
		_offset(jaw_key,Vector3.RIGHT,mouth*.25)
