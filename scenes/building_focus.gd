extends Control
## Fixed center reticle with one contextual hint for the selected building.

const UI = preload("res://scenes/ember_ui.gd")
var hint := RichTextLabel.new()
var hold := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hint.add_theme_stylebox_override("normal", UI.box(Color.TRANSPARENT, Color.TRANSPARENT, 7, 13, 8, 0))
	hint.add_theme_font_override("normal_font", UI.body())
	hint.add_theme_color_override("font_outline_color", UI.INK)
	hint.add_theme_constant_override("outline_size", 2)
	hint.add_theme_font_size_override("normal_font_size", 14)
	hint.add_theme_color_override("default_color", UI.TEXT)
	hint.add_theme_constant_override("line_separation", 2)
	hint.bbcode_enabled = true
	hint.fit_content = true
	hint.scroll_active = false
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.hide()
	add_child(hint)
	hint.resized.connect(queue_redraw)
	get_parent_control().resized.connect(_layout_hint)
	_layout_hint()

func _layout_hint() -> void:
	# The reticle stays centred. Grow the card upwards from the F1/Esc plate.
	var corner := get_parent_control().size * .5
	hint.size.x = UI.SHORTCUT_WIDTH
	hint.position = corner - Vector2(UI.EDGE + UI.SHORTCUT_WIDTH, UI.GAUGE_BOTTOM + UI.GAUGE_SIZE.y + 6 + hint.size.y)
	queue_redraw()

func show_target(caption: String) -> void:
	var active := not caption.is_empty()
	if active != hint.visible:
		hint.visible = active
		queue_redraw()
	if active and hint.text != caption:
		hint.text = caption
		hint.size.y = 0
		_layout_hint()

func set_hold(fraction: float) -> void:
	hold = clampf(fraction, 0.0, 1.0)
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		show_target("")

func _draw() -> void:
	var ink := Color(UI.INK, .94)
	if hint.visible:
		UI.plank(self, hint.get_rect(), 8.0, false)
		draw_circle(Vector2.ZERO, 9.0, ink, false, 4.0, true)
		draw_circle(Vector2.ZERO, 9.0, UI.GOLD, false, 2.0, true)
		if hold > 0.0:
			var start := -PI*.5
			var finish := start + TAU*hold
			draw_circle(Vector2.ZERO, 17.0, ink, false, 6.0, true)
			draw_arc(Vector2.ZERO, 17.0, start, finish, 48, UI.GOLD, 4.0, true)
			draw_circle(Vector2.from_angle(finish)*17, 2.5, UI.TEXT, true, -1.0, true)
	draw_circle(Vector2.ZERO, 5.0, ink, true, -1.0, true)
	draw_circle(Vector2.ZERO, 3.2, UI.GOLD if hint.visible else UI.TEXT, true, -1.0, true)
