extends Control
## Fixed center reticle with one contextual hint for the selected building.

var hint := Label.new()
var hold := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#18171df0")
	panel.border_color = Color("#c79554")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(8)
	panel.content_margin_left = 16
	panel.content_margin_right = 16
	panel.content_margin_top = 8
	panel.content_margin_bottom = 8
	hint.add_theme_stylebox_override("normal", panel)
	hint.add_theme_font_size_override("font_size", 17)
	hint.add_theme_color_override("font_color", Color("#fff1d2"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.hide()
	add_child(hint)

func show_target(caption: String) -> void:
	var active := not caption.is_empty()
	if active != hint.visible:
		hint.visible = active
		queue_redraw()
	if active and hint.text != caption:
		hint.text = caption
		hint.reset_size()
		hint.position = Vector2(-hint.size.x * .5, -hint.size.y - 36).round()

func set_hold(fraction: float) -> void:
	hold = clampf(fraction, 0.0, 1.0)
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		show_target("")

func _draw() -> void:
	var ink := Color("#17111be6")
	var gold := Color("#ffd079")
	if hint.visible:
		draw_circle(Vector2.ZERO, 9.0, ink, false, 4.0, true)
		draw_circle(Vector2.ZERO, 9.0, gold, false, 2.0, true)
		if hold > 0.0:
			draw_circle(Vector2.ZERO, 17.0, ink, false, 6.0, true)
			draw_arc(Vector2.ZERO, 17.0, -PI*.5, -PI*.5 + TAU*hold, 48, Color("#ff9855"), 4.0, true)
	draw_circle(Vector2.ZERO, 5.0, ink, true, -1.0, true)
	draw_circle(Vector2.ZERO, 3.2, gold if hint.visible else Color.WHITE, true, -1.0, true)
