extends Control
## Read-only overlay. Its clock and charged rune can animate without redrawing the hand.
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const LEATHER := Color("#0b1521")
const COPPER := Color("#93653d")
const EMBER := Color("#ff8035")
const RED := Color("#d74225")
const TOP := Vector2(308, 62)
const CALL := Vector2(190, 58)

var g: Node3D
var _stamp := []
var _fire := -1
var _danger_until := -1.0
var _charge := 0
var _ready_since := -1.0
var _blocked := false
var _socket := UI.box(LEATHER, UI.LINE, 5)
var _gold := UI.box(UI.GOLD, UI.MINT, 5)

func setup(game: Node3D) -> void:
	g = game
	name = "HearthHUD"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _duration() -> float:
	return PRESSURE.STAGE_SECONDS if g.siege.wave == PRESSURE.BOSS_WAVE else PRESSURE.ACTIVE_SECONDS

func _seconds_left() -> float:
	var spent: float = g.siege.assault_time() + g.arcade_horde.skipped_breaks
	var stop: float = (g.siege.wave - 1) * PRESSURE.STAGE_SECONDS + _duration()
	return clampf(stop - spent, 0.0, _duration())

func _process(_delta: float) -> void:
	if not is_visible_in_tree(): return
	var skill = g.get("hearth_call")
	var percent := floori(clampf(skill.charge, 0, 1) * 100) if skill else 0
	if _charge < 100 and percent == 100: _ready_since = g.now
	_charge = percent
	_blocked = skill != null and skill.missed > 0.0
	if g.siege.fire < _fire: _danger_until = g.now + 1.8
	_fire = g.siege.fire
	var boss: Dictionary = g.arcade_horde.warlord.boss
	var tick := floori(g.now * 20) if _charge == 100 else 0
	# Watch the scout's visibility directly. A skipped break can take less than
	# one normal HUD refresh interval, even with multiple physics ticks per draw.
	var stamp := [LANG.current, g.arcade_horde.scout.visible, g.siege.phase, g.siege.wave,
		ceili(_seconds_left() * 8), g.now < _danger_until, boss.get("hp",0), _charge, _blocked, tick]
	if stamp == _stamp: return
	_stamp = stamp
	queue_redraw()

func _draw() -> void:
	if _stamp.is_empty() or g.siege.phase == "lose": return
	var scout: Control = g.arcade_horde.scout
	if not scout.visible:
		_watch(Vector2(roundf((size.x-TOP.x)*.5), 14))
	# Respite stops dispatches, but a surviving chieftain can still attack.
	var boss: Dictionary = g.arcade_horde.warlord.boss
	if boss.get("hp",0) > 0:
		var y := scout.get_rect().end.y if scout.visible else 14+TOP.y
		_chief(Vector2(roundf(size.x*.5)-135,y-2),boss)
	_call_sign(Vector2(UI.EDGE, size.y-UI.GAUGE_BOTTOM-UI.GAUGE_SIZE.y-CALL.y-6))

func _watch(p: Vector2) -> void:
	var alarm: bool = g.now < _danger_until
	var text := LANG.t("Защищай костёр")
	var accent := UI.GOLD
	var event: String = g.siege.opening.get("event","")
	if PRESSURE.EVENTS.TITLES.has(event):
		text = LANG.t(PRESSURE.EVENTS.TITLES[event])
	if alarm:
		text = LANG.t("Костёр под ударом!")
		accent = UI.DANGER
	UI.plank(self, Rect2(p,TOP), 9)
	draw_texture_rect(UI.HELM, Rect2(p+Vector2(12,13), Vector2(50,30)), false)
	var wave_text := (LANG.t("Волна %d") % g.siege.wave).to_upper()
	if g.siege.wave <= PRESSURE.BOSS_WAVE: wave_text += " / %d" % PRESSURE.BOSS_WAVE
	var wave_size := 21
	while wave_size>16 and UI.heading().get_string_size(wave_text,HORIZONTAL_ALIGNMENT_LEFT,-1,wave_size).x>148:
		wave_size-=1
	draw_string(UI.heading(), p+Vector2(68,27), wave_text, HORIZONTAL_ALIGNMENT_LEFT,150,wave_size,accent)
	draw_string(UI.body(), p+Vector2(68,44), text, HORIZONTAL_ALIGNMENT_LEFT,152,14,accent if alarm else UI.TEXT)
	draw_line(p+Vector2(220,11),p+Vector2(220,43),UI.LINE,1)
	var left := _seconds_left()
	var seconds := ceili(left)
	var time := "%02d:%02d" % [floori(seconds/60.0), seconds%60]
	draw_string(UI.heading(), p+Vector2(221,35), time, HORIZONTAL_ALIGNMENT_CENTER,73,21,UI.TEXT)
	# Drains toward the next respite in five-second lengths.
	var span := int(_duration() / 5.0)
	var unit := (TOP.x - 42) / span
	for i in span:
		var at := p+Vector2(21+i*unit,50)
		var length := roundf(unit-3)
		draw_line(at,at+Vector2.RIGHT*length,LEATHER,5)
		var fill := length * clampf(left/5.0-i,0.0,1.0)
		if fill > 0: draw_line(at,at+Vector2.RIGHT*fill,accent,3)

func _chief(origin: Vector2, boss: Dictionary) -> void:
	var fill := 264.0 * clampf(float(boss.hp)/boss.max_hp,0,1)
	var caption := LANG.t("Вождь Орды")
	draw_style_box(_socket,Rect2(origin,Vector2(270,26)))
	draw_rect(Rect2(origin+Vector2(3,3),Vector2(fill,20)),RED)
	draw_rect(Rect2(origin+Vector2(3,3),Vector2(fill,2)),UI.DANGER)
	draw_string_outline(UI.body(),origin+Vector2(0,18),caption,HORIZONTAL_ALIGNMENT_CENTER,270,15,3,LEATHER)
	draw_string(UI.body(),origin+Vector2(0,18),caption,HORIZONTAL_ALIGNMENT_CENTER,270,15,UI.TEXT)

func _call_sign(p: Vector2) -> void:
	var charged := _charge == 100
	var title := LANG.t("Зов очага")
	UI.plank(self,Rect2(p,CALL),8)
	draw_string(UI.heading(),p+Vector2(59,25),title,HORIZONTAL_ALIGNMENT_LEFT,92,16,UI.TEXT)
	draw_style_box(_gold if charged else _socket, Rect2(p+Vector2(151,17),Vector2(27,24)))
	draw_string(UI.heading(),p+Vector2(151,35),"G",HORIZONTAL_ALIGNMENT_CENTER,27,17,LEATHER if charged else UI.GOLD)
	if _blocked:
		var notice := LANG.t("Цель далеко")
		draw_string(UI.body(),p+Vector2(59,43),notice,HORIZONTAL_ALIGNMENT_LEFT,91,14,UI.DANGER)
	elif charged:
		draw_string(UI.body(),p+Vector2(59,43),LANG.t("Готово").to_upper(),HORIZONTAL_ALIGNMENT_LEFT,91,14,UI.MINT)
	else:
		var at := p+Vector2(60,37)
		draw_line(at,at+Vector2.RIGHT*46,LEATHER,7)
		if _charge: draw_line(at,at+Vector2.RIGHT*(.46*_charge),UI.GOLD,4)
		draw_string(UI.body(),p+Vector2(111,42),"%d%%" % _charge,HORIZONTAL_ALIGNMENT_LEFT,38,14,UI.GOLD)
	_rune(p+Vector2(32,29),charged)

func _rune(at: Vector2, charged: bool) -> void:
	var age: float = g.now - _ready_since
	var pulse := .5+.5*cos(age*3.0) if charged else 0.0
	draw_circle(at,23,LEATHER,true,-1,true)
	draw_circle(at,20,COPPER,false,3,true)
	if charged:
		draw_circle(at,17,Color(EMBER,.24+.26*pulse),true,-1,true)
		draw_circle(at,23+pulse,Color(UI.MINT,.3+.5*pulse),false,1,true)
		if age < .56:
			draw_circle(at,22+age*18,Color(UI.GOLD,1-age/.56),false,2,true)
	if _charge:
		var end := -PI*.5 + TAU*_charge*.01
		draw_arc(at,20,-PI*.5,end,52,UI.GOLD.lerp(UI.TEXT,pulse),3,true)
		draw_circle(at+Vector2.from_angle(end)*20,2.4,UI.TEXT,true,-1,true)
	# Forked bolt over the same chevron as the hero's cloak.
	draw_set_transform(at,0.0,Vector2.ONE*(1.0+.08*pulse))
	draw_polyline(PackedVector2Array([Vector2(-12,3),Vector2(0,13),Vector2(12,3)]),EMBER,2,true)
	draw_colored_polygon(PackedVector2Array([Vector2(5,-14),Vector2(-9,1),Vector2(-1,1),
		Vector2(-4,10),Vector2(9,-5),Vector2(2,-5)]),UI.GOLD.lerp(UI.TEXT,pulse))
	draw_set_transform(Vector2.ZERO)
