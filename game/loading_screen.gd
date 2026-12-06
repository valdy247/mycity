extends CanvasLayer
# Shared loading UI; stage progress represents completed work, not elapsed time.
const IMAGE_DIR := "res://characters/local/loading/"
const CARDS := ["daniel.jpg","patrulla.jpg","protagonista.jpg"]
var art: TextureRect
var title_label: Label
var status_label: Label
var percent_label: Label
var bar: ProgressBar
var card_label: Label
var pictures: Array[Texture2D] = []
var captions: Array[String] = []
var picture_index := 0
var clock := 0.0

func _ready() -> void:
	layer = 180
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := ColorRect.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.color = Color("#101b25")
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	art = TextureRect.new()
	root.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015,0.025,0.045,.33)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bottom := ColorRect.new()
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -190
	bottom.color = Color("#101820eb")
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var branding := Label.new()
	root.add_child(branding)
	branding.position = Vector2(30,24)
	branding.text = "MYCITY"
	branding.add_theme_font_size_override("font_size",46)
	branding.add_theme_color_override("font_outline_color",Color("#101820"))
	branding.add_theme_constant_override("outline_size",6)
	var sub := Label.new()
	root.add_child(sub)
	sub.position = Vector2(34,86)
	sub.text = "LA HABANA"
	sub.add_theme_font_size_override("font_size",17)
	sub.add_theme_color_override("font_color",Color("#ffd1a0"))
	card_label = Label.new()
	root.add_child(card_label)
	card_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	card_label.offset_left = 34
	card_label.offset_top = -230
	card_label.offset_bottom = -195
	card_label.add_theme_font_size_override("font_size",15)
	card_label.add_theme_color_override("font_outline_color",Color.BLACK)
	card_label.add_theme_constant_override("outline_size",4)
	title_label = Label.new()
	bottom.add_child(title_label)
	title_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title_label.offset_left = 34
	title_label.offset_top = 16
	title_label.add_theme_font_size_override("font_size",26)
	status_label = Label.new()
	bottom.add_child(status_label)
	status_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	status_label.offset_left = 34
	status_label.offset_top = 61
	status_label.add_theme_font_size_override("font_size",17)
	status_label.add_theme_color_override("font_color",Color("#c8d5df"))
	percent_label = Label.new()
	bottom.add_child(percent_label)
	percent_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	percent_label.offset_right = -34
	percent_label.offset_top = 61
	percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent_label.add_theme_font_size_override("font_size",17)
	bar = ProgressBar.new()
	bottom.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 34
	bar.offset_right = -34
	bar.offset_top = 100
	bar.offset_bottom = 110
	bar.max_value = 100
	bar.show_percentage = false
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#354453")
	track.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background",track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#f1ad70")
	fill.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("fill",fill)
	var hint := Label.new()
	bottom.add_child(hint)
	hint.position = Vector2(34,134)
	hint.text = "Cada calle tiene una historia."
	hint.add_theme_color_override("font_color",Color("#9cabb8"))
	for i in range(CARDS.size()):
		var path: String = IMAGE_DIR+String(CARDS[i])
		if not FileAccess.file_exists(path): continue
		var image := Image.load_from_file(path)
		if image==null or image.is_empty(): continue
		pictures.append(ImageTexture.create_from_image(image))
		captions.append(String(["Casa de Daniel · arte conceptual","Patrulla PNR · modelo del juego","Protagonista · modelo del juego"][i]))
	_show_picture(0)
	set_stage(0,"Iniciando MyCity…","Preparando la partida")

func set_stage(value: float,detail: String,heading: String = "") -> void:
	bar.value = clampf(value,0.0,100.0)
	status_label.text = detail
	percent_label.text = "%d%%" % roundi(bar.value)
	if not heading.is_empty(): title_label.text = heading

func _show_picture(index: int) -> void:
	if pictures.is_empty(): return
	picture_index = posmod(index,pictures.size())
	art.texture = pictures[picture_index]
	card_label.text = captions[picture_index]

func _process(delta: float) -> void:
	if pictures.size()<2: return
	clock += delta
	if clock>=4.0:
		clock = 0.0
		_show_picture(picture_index+1)
