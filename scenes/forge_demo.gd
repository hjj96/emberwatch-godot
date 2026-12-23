extends Control
## A short, repeatable illustration of a recipe, isolated from the combat world.
signal closed
const FIELD = preload("res://scenes/forge_field.gd")
const DURATION := 4.2
const LEGENDS = preload("res://scenes/forge_legends.gd")
const PREVIEWS := [19,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65]
var field: Node3D
var clock := 0.0
var paused := false
var _pause: Button
var _progress: ColorRect

static func supports(id: int) -> bool:
	return id in PREVIEWS

func start(row: Dictionary) -> void:
	var ui: Control = get_parent().get_parent()
	size = Vector2(1440,810)
	position = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui._label(self, Rect2(48,85,720,54), "%02d    %s" % [row.id, row.name.to_upper()], 30, ui.INK, true)
	ui._label(self, Rect2(774,85,610,54), row.role, 21, ui.GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
	field = LEGENDS.new() if row.id >= ui.RULES.FIRST_LEGEND else FIELD.new()
	view.add_child(field)
	field.setup(row.id)
	_progress = ColorRect.new()
	_progress.color = ui.GOLD
	_progress.position = Vector2(48,654)
	_progress.size = Vector2(1,4)
	add_child(_progress)
	ui._label(self, Rect2(49,670,780,109), row.effect, 19, ui.INK)
	_pause = ui._button(self, Rect2(856,698,165,52), "Пауза", _toggle)
	ui._button(self, Rect2(1032,698,153,52), "Сначала", _restart)
	var done: Button = ui._button(self, Rect2(1196,698,196,52), "К верстаку", closed.emit)
	done.grab_focus()

func _restart() -> void:
	clock = 0.0
	if paused:
		_toggle()

func _toggle() -> void:
	paused = not paused
	_pause.text = "Продолжить" if paused else "Пауза"

func _process(delta: float) -> void:
	if not paused:
		clock = fmod(clock + delta, DURATION)
		field.pose(clock)
		_progress.size.x = clock * 1344.0 / DURATION
