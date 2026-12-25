extends Control
## Quick construction selector. One press opens it and one explicit confirmation
## changes the preview. World input stays paused until the triggering event is consumed.
const UI = preload("res://scenes/ember_ui.gd")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const ART := [
	preload("res://assets/forge/1.webp"),
	preload("res://assets/forge/2.webp"),
	preload("res://assets/forge/3.webp"),
]
const ICONS := [Vector2(0,-209), Vector2(183,-78), Vector2(124,129), Vector2(-124,129), Vector2(-183,-78)]
const STEP := TAU / 5.0
const INNER := 95.0
const OUTER := 285.0

var game: Node3D
var opened := false
var index := 0
var _old_mouse: Input.MouseMode

func setup(live: Node3D) -> void:
	game = live
	name = "BuildWheel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process_input(false)
	hide()

func open_wheel() -> void:
	if opened or get_tree().paused or not game.play_focused or game.hp <= 0 or game.siege.phase == "lose": return
	var active: int = game.BUILD_SLOTS.find(game.build.selected)
	if active >= 0: index = active
	game.cancel_melee_input()
	game.build.cancel_dismantle()
	_old_mouse = Input.mouse_mode
	if game.engineering and game.engineering.alt_cursor:
		_old_mouse = Input.MOUSE_MODE_CAPTURED
		game.engineering.alt_cursor = false
	get_viewport().gui_release_focus()
	opened = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	if DisplayServer.get_name() != "headless":
		get_viewport().warp_mouse(get_global_transform_with_canvas() * (size * .5))
	set_process_input(true)
	queue_redraw()

func close_wheel(confirm := false, restore_mouse := true) -> void:
	if not opened: return
	opened = false
	set_process_input(false)
	hide()
	get_tree().paused = false
	if restore_mouse: Input.mouse_mode = _old_mouse
	if confirm: game.select_build_slot(index)

func _exit_tree() -> void:
	if opened: close_wheel()

func _choose(slot: int) -> void:
	if slot == index: return
	index = slot
	queue_redraw()

func _scale_factor() -> float:
	return minf(size.x / 900.0, size.y / 810.0) * .86

func _input(event: InputEvent) -> void:
	if not opened: return
	get_viewport().set_input_as_handled()
	if not game.play_focused: return
	if event is InputEventMouseMotion:
		var point := make_canvas_position_local(event.position) - size * .5
		if point.length() >= INNER * _scale_factor():
			_choose(posmod(roundi(Vector2.UP.angle_to(point) / STEP), 5))
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: _choose(posmod(index - 1, 5))
			MOUSE_BUTTON_WHEEL_DOWN: _choose((index + 1) % 5)
			MOUSE_BUTTON_LEFT: close_wheel(true)
			MOUSE_BUTTON_RIGHT: close_wheel()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		match key:
			KEY_C, KEY_ESCAPE: close_wheel()
			KEY_1, KEY_2:
				index = key - KEY_1
				close_wheel(true)
			KEY_LEFT: _choose(posmod(index - 1, 5))
			KEY_RIGHT: _choose((index + 1) % 5)
			KEY_ENTER, KEY_KP_ENTER: close_wheel(true)

# The ribbon and the wheel use the same illustrations. Blocks are projected in
# local space so the barrier artwork can be reused at any size without textures.
static func draw_icon(canvas: CanvasItem, slot: int, center: Vector2, width: float) -> void:
	if slot >= 2:
		var bounds := Rect2(center - Vector2.ONE * width * .5, Vector2.ONE * width)
		var art: Texture2D = ART[slot-2]
		canvas.draw_texture_rect(art, Rect2(bounds.position + Vector2.DOWN*width*.05, bounds.size), false, Color(0,0,0,.4))
		canvas.draw_texture_rect(art, bounds, false)
		return
	var unit := width * .01
	var iron := Color("#554943")
	var oak := Color("#ae5926")
	if slot == 0:
		for y in [-18,14]:
			_block(canvas, center, unit, Vector3(0,y,-4), Vector3(98,13,9), oak)
		for x in [-35,35]:
			_block(canvas, center, unit, Vector3(x,0,6), Vector3(13,71,13), Color("#d98236"))
			for y in [-29,26]:
				_block(canvas, center, unit, Vector3(x,y,6), Vector3(16,6,16), iron)
			for y in [-18,14]:
				_block(canvas, center, unit, Vector3(x,y,14), Vector3(5,5,3), UI.MINT)
		return
	_block(canvas, center, unit, Vector3(0,-29,0), Vector3(88,10,31), Color("#393f4a"))
	for course in 3:
		var seams := [-42,-16,13,42] if course != 1 else [-42,-29,0,29,42]
		for i in seams.size()-1:
			var start: float = seams[i]
			var end: float = seams[i+1]
			var stone := Color(PLATFORM.SLATE[(i+course*2)%PLATFORM.SLATE.size()]).lightened(.20)
			_block(canvas, center, unit, Vector3((start+end)*.5,course*15-16,0), Vector3(end-start-1.6,13.4,23), stone)
	_block(canvas, center, unit, Vector3(0,27,0), Vector3(92,10,29), oak)
	for x in [-34,34]:
		_block(canvas, center, unit, Vector3(x,27,0), Vector3(6,12,31), iron)

static func _block(canvas: CanvasItem, center: Vector2, unit: float, p: Vector3, dims: Vector3, pigment: Color) -> void:
	var at := center + Vector2(p.x*.89 - p.z*.52, p.x*.23 + p.z*.36 - p.y*.9)*unit
	var right := Vector2(.89,.23) * dims.x * unit * .5
	var front := Vector2(-.52,.36) * dims.z * unit * .5
	var down := Vector2.DOWN * dims.y * unit * .45
	var tip := at + right + front - down
	canvas.draw_colored_polygon(PackedVector2Array([tip,tip-right*2,tip-right*2+down*2,tip+down*2]),pigment)
	canvas.draw_colored_polygon(PackedVector2Array([tip,tip+down*2,tip-front*2+down*2,tip-front*2]),pigment.darkened(.42))
	canvas.draw_colored_polygon(PackedVector2Array([tip,tip-front*2,tip-(front+right)*2,tip-right*2]),pigment.lightened(.32))

func _line(words: String, at: Vector2, px: int, color: Color, font: Font = null, width := 160.0) -> void:
	if not font: font = UI.body()
	while px > 13 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var start := (at + Vector2(-width*.5, (font.get_ascent(px) - font.get_descent(px)) * .5)).round()
	if color != UI.INK:
		draw_string_outline(font, start, words, HORIZONTAL_ALIGNMENT_CENTER, width, px, 3, UI.INK)
	draw_string(font, start, words, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)

func _diamond(at: Vector2, radius: float, color: Color) -> void:
	var v := Vector2.RIGHT * radius
	var w := Vector2.DOWN * radius
	draw_colored_polygon(PackedVector2Array([at-v, at-w, at+v, at+w]), color)

func _sector(slot: int) -> void:
	var selected := slot == index
	var angle := slot * STEP - PI * .5
	var a := angle - STEP * .5
	var b := angle + STEP * .5
	var shape := PackedVector2Array()
	for i in 41:
		shape.append(Vector2.from_angle(lerpf(a,b,i/40.0)) * OUTER)
	for i in 41:
		shape.append(Vector2.from_angle(lerpf(b,a,i/40.0)) * INNER)
	# Broad, warm sectors with an amber lip on the active choice.
	var tint := UI.RAISED.lerp(UI.GOLD,.23) if selected else UI.PANEL
	draw_colored_polygon(shape, tint)
	draw_arc(Vector2.ZERO, OUTER-10, a, b, 48, Color(UI.GOLD,.28 if selected else .09), 16, false)
	draw_arc(Vector2.ZERO, INNER+8, a, b, 40, Color(UI.INK,.38), 15, false)
	shape.append(shape[0])
	draw_polyline(shape, UI.INK, 4, true)
	if selected:
		draw_polyline(shape, UI.GOLD, 2.5, true)
		_diamond(Vector2.from_angle(angle)*(INNER+8), 6, UI.MINT)
	var p: Vector2 = ICONS[slot]
	draw_icon(self, slot, p, 109 if selected else 101)
	var kind: String = game.BUILD_SLOTS[slot]
	var price: String = game.build_slot_price(slot)
	var horde: Node = game.arcade_horde
	var has_card: bool = slot >= 2 and game.battle_forge.base_count(kind) > 0
	var shortfall: bool = not has_card if slot >= 2 else game.progress.coins < horde.coin_cost(horde.PRICES[kind])
	_line(game.build.NAMES[kind], p+Vector2(0,61), 18, UI.TEXT, UI.heading())
	var cost_tint := UI.MINT if has_card or horde.infinite_gold else UI.GOLD
	_line(price, p+Vector2(0,84), 17, UI.DANGER if shortfall else cost_tint, UI.body(), 114)
	if slot >= 2: return
	var badge := Vector2.from_angle(angle) * 295
	var key := Rect2(badge-Vector2(18,16), Vector2(36,32))
	draw_style_box(UI.box(UI.GOLD if selected else UI.INK, UI.MINT if selected else UI.LINE, 7, 0, 0, 2), key)
	_line(str(slot+1), badge, 19, UI.INK if selected else UI.TEXT, UI.heading(), 32)

func _draw() -> void:
	if not opened: return
	var scale_factor := _scale_factor()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#1b0e08c9"))
	draw_set_transform(size*.5,0,Vector2.ONE*scale_factor)
	draw_circle(Vector2(0,7), 303, Color(UI.INK,.72), true, -1, true)
	draw_circle(Vector2.ZERO, 301, UI.INK, true, -1, true)
	draw_circle(Vector2.ZERO, 295, UI.LINE, false, 8, true)
	draw_circle(Vector2.ZERO, 299, UI.GOLD, false, 2, true)
	for slot in 5:
		if slot != index: _sector(slot)
	_sector(index)
	draw_circle(Vector2.ZERO, INNER-1, UI.INK, true, -1, true)
	draw_circle(Vector2.ZERO, INNER-7, UI.PANEL, true, -1, true)
	draw_circle(Vector2.ZERO, INNER-7, UI.LINE, false, 2, true)
	# Purse medallion
	var coin := Vector2(0,-38)
	draw_circle(coin,16,UI.GOLD.darkened(.48),true,-1,true)
	draw_circle(coin+Vector2.UP*1.5,15,UI.GOLD,true,-1,true)
	draw_circle(coin+Vector2.UP*1.5,11,Color("#cc721a"),true,-1,true)
	_diamond(coin+Vector2.UP*1.5,7,UI.MINT)
	var cash: String = "∞" if game.arcade_horde.infinite_gold else game.arcade_horde.gold_text(game.progress.coins)
	_line(cash,Vector2(0,6),32 if cash.length()<7 else 25,UI.GOLD,UI.heading(),146)
	_line("Золото",Vector2(0,41),17,UI.TEXT)
	UI.plank(self, Rect2(-213,-403,426,79), 11.0)
	_line("СТРОИТЕЛЬСТВО", Vector2(0,-378), 29, UI.TEXT, UI.heading(), 354)
	_line("Игра на паузе",Vector2(0,-346),17,UI.MINT)
	UI.plank(self, Rect2(-434,331,868,46), 8.0, false)
	_line("Колесо мыши — выбор     ·     Левая кнопка — подтвердить     ·     Правая кнопка — отменить", Vector2(0,354),18,UI.TEXT,UI.body(),830)
	draw_set_transform(Vector2.ZERO)
