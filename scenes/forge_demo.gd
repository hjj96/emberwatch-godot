extends Control
## A short, repeatable illustration of a recipe, isolated from the combat world.
const LANG = preload("res://scenes/language.gd")
signal closed
const UI = preload("res://scenes/ember_ui.gd")
const FIELD = preload("res://scenes/forge_field.gd")
const DURATION := 4.2
const LEGENDS = preload("res://scenes/forge_legends.gd")
const RESONANCE = preload("res://scenes/forge_resonance_demo.gd")
var field: Node3D
var clock := 0.0
var paused := false
var _pause: Button
var _progress: ColorRect

static func supports(id: int) -> bool:
	return id == 19 or (id >= 51 and id <= 95)

func start(row: Dictionary) -> void:
	var ui: Control = get_parent().get_parent()
	size = Vector2(1440,810)
	position = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# One continuous oak frame around the live demonstration and controls.
	var surround := Panel.new()
	surround.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surround.position = Vector2(36,78)
	surround.size = Vector2(1368,722)
	surround.add_theme_stylebox_override("panel",UI.oak_box())
	add_child(surround)
	ui._label(self, Rect2(74,90,46,54), "%02d" % row.id, 23, UI.MINT)
	ui._rule(self, Rect2(120,103,1,31), UI.LINE)
	var heading: Label = ui._label(self, Rect2(141,90,800,54), row.name.to_upper(), 28, UI.TEXT, true)
	heading.add_theme_font_override("font", UI.heading())
	ui._label(self, Rect2(958,90,410,54), row.role, 20, UI.GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var frame := SubViewportContainer.new()
	frame.position = Vector2(48,150)
	frame.size = Vector2(1344,504)
	frame.stretch = true
	add_child(frame)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	frame.add_child(view)
	if row.id > ui.RULES.LAST_LEGEND:
		field = RESONANCE.new()
	elif row.id >= ui.RULES.FIRST_LEGEND:
		field = LEGENDS.new()
	else:
		field = FIELD.new()
	view.add_child(field)
	field.setup(row.id)
	ui._rule(self, Rect2(48,654,1344,6), UI.INK)
	_progress = ColorRect.new()
	_progress.color = UI.GOLD
	_progress.position = Vector2(48,654)
	_progress.size = Vector2(1,6)
	add_child(_progress)
	ui._label(self, Rect2(76,670,738,109), row.effect, 19, UI.TEXT)
	_pause = ui._button(self, Rect2(836,699,165,52), LANG.t("Пауза"), _toggle)
	ui._button(self, Rect2(1012,699,153,52), LANG.t("Сначала"), _restart)
	var done: Button = ui._button(self, Rect2(1176,699,192,52), LANG.t("К книге"), closed.emit)
	UI.button(done, true, 19)
	done.focus_mode = Control.FOCUS_ALL
	done.grab_focus()

func _restart() -> void:
	clock = 0.0
	if paused:
		_toggle()

func _toggle() -> void:
	paused = not paused
	_pause.text = LANG.t("Продолжить") if paused else LANG.t("Пауза")

func _process(delta: float) -> void:
	if not paused:
		clock = fmod(clock + delta, DURATION)
		field.pose(clock)
		_progress.size.x = clock * 1344.0 / DURATION
