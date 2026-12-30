extends Control
## Read-only overlay. Its clock and charged rune can animate without redrawing the hand.
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const LEATHER := Color("#0b1521")
const COPPER := Color("#93653d")
const EMBER := Color("#ff8035")
const RED := Color("#d74225")
const TOP := Vector2(388, 68)
const LONG_RANGE := ["Костёр · готов","Герой · готов"]
const NEARBY := ["Костёр · цель","Герой · цель"]
const CALL := Vector2(216, 58)

var g: Node3D
var _stamp := []
var _queue := []
var _pending := PackedInt32Array()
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
	return PRESSURE.STAGE_SECONDS

func _seconds_left() -> float:
	var spent: float = g.siege.assault_time() + g.arcade_horde.skipped_breaks
	var stop: float = (g.siege.wave - 1) * PRESSURE.STAGE_SECONDS + _duration()
	return clampf(stop - spent, 0.0, _duration())

# Count the real dispatch queue rather than subtracting kills from the
# scheduled roster. Surviving enemies may belong to a different wave.
func _dispatch_left() -> int:
	var raid: Node3D=g.siege
	var mode: Node=g.arcade_horde
	if raid.phase!="wave" or not mode.auto_spawn or mode.break_left>0: return 0
	# The roster is fixed once planned. Count each squad once, not once
	# per frame, and keep the original cursor even when a gate backs up.
	var queue: Array=raid.opening.queue
	if not is_same(queue,_queue) or _pending.size()!=queue.size()+1:
		_queue=queue
		_pending.resize(queue.size()+1)
		_pending[queue.size()]=0
		for i in range(queue.size()-1,-1,-1):
			_pending[i]=_pending[i+1]+int(queue[i].get("units",1))
	var waiting: int=_pending[mini(raid.spawn_index,queue.size())]
	if raid.wave==PRESSURE.BOSS_WAVE and not mode.warlord.summoned: waiting+=1
	return maxi(0,waiting)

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
	var signals: RefCounted=g.arcade_horde.signals
	var stamp := [LANG.current,signals.alive,signals.camp_target,signals.hero_target,
		signals.priority.get("id",""),signals.priority.get("target",""),_dispatch_left(), g.arcade_horde.scout.visible, g.siege.phase, g.siege.wave,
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
	var y := scout.get_rect().end.y if scout.visible else 14+TOP.y
	if boss.get("hp",0) > 0:
		_chief(Vector2(roundf(size.x*.5)-175,y-2),boss)
	elif g.siege.wave==PRESSURE.BOSS_WAVE and g.arcade_horde.warlord.defeated:
		_strip(Vector2(roundf(size.x*.5)-106,y),212,LANG.t("Вождь повержен"),UI.MINT)
	var target: Dictionary=g.arcade_horde.signals.priority
	if not target.is_empty():
		var hint:="%s · %s → %s"%[g.arcade_horde.signals.road(target.side),target.enemy,target.building]
		var box: Rect2=g.arcade_horde.minimap.alert_box()
		_strip(box.position,box.size.x,hint,UI.GOLD)
	_call_sign(Vector2(UI.EDGE, size.y-UI.GAUGE_BOTTOM-UI.GAUGE_SIZE.y-CALL.y-6))

func _strip(p: Vector2, width: float, label: String, tint: Color) -> void:
	draw_style_box(_socket,Rect2(p,Vector2(width,25)))
	var font_size:=15
	while font_size>11 and UI.body().get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>width-12: font_size-=1
	draw_string(UI.body(),p+Vector2(5,17),label,HORIZONTAL_ALIGNMENT_CENTER,width-10,font_size,tint)

func _watch(p: Vector2) -> void:
	var alarm: bool = g.now < _danger_until
	var text := LANG.t("Защищай костёр")
	var accent := UI.GOLD
	var event: String = g.siege.opening.get("event","")
	if PRESSURE.EVENTS.TITLES.has(event):
		text = LANG.t(PRESSURE.EVENTS.TITLES[event])
	var road: int=g.siege.opening.get("focus_front",-1)
	if road>=0:
		text=LANG.t("Главный удар · %s")%g.arcade_horde.signals.road(road)
	if g.siege.wave==PRESSURE.BOSS_WAVE:
		text=LANG.t("Сохрани костёр до рассвета")
	if alarm:
		text = LANG.t("Костёр под ударом!")
		accent = UI.DANGER
	UI.plank(self, Rect2(p,TOP), 9)
	var waiting:=_dispatch_left()
	if waiting>0:
		# The scheduler reserves slots for squads, including lab actors.
		var full: bool=g.siege.enemies.size()>=g.siege.opening.cap
		var dispatch:=LANG.t("Ждут") if full else LANG.t("Выходят")
		draw_style_box(_socket,Rect2(p+Vector2(11,10),Vector2(59,40)))
		draw_string(UI.body(),p+Vector2(11,24),dispatch,HORIZONTAL_ALIGNMENT_CENTER,59,12,UI.MUTED)
		draw_string(UI.heading(),p+Vector2(11,43),"+%d"%waiting,HORIZONTAL_ALIGNMENT_CENTER,59,17,UI.GOLD)
	else:
		draw_texture_rect(UI.HELM, Rect2(p+Vector2(15,13), Vector2(50,30)), false)
	var wave_text := (LANG.t("Волна %d") % g.siege.wave).to_upper()
	if g.siege.wave <= PRESSURE.BOSS_WAVE: wave_text += " / %d" % PRESSURE.BOSS_WAVE
	var wave_size := 21
	while wave_size>14 and UI.heading().get_string_size(wave_text,HORIZONTAL_ALIGNMENT_LEFT,-1,wave_size).x>114:
		wave_size-=1
	draw_string(UI.heading(), p+Vector2(74,27), wave_text, HORIZONTAL_ALIGNMENT_LEFT,116,wave_size,accent)
	var px:=14
	while px>11 and UI.body().get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>203: px-=1
	draw_string(UI.body(),p+Vector2(74,46),text,HORIZONTAL_ALIGNMENT_LEFT,203,px,accent if alarm else UI.MUTED)
	draw_line(p+Vector2(281,11),p+Vector2(281,47),UI.LINE,1)
	var count: int=g.arcade_horde.signals.alive
	draw_string(UI.body(),p+Vector2(191,26),LANG.t("Враги %d")%count,HORIZONTAL_ALIGNMENT_RIGHT,82,14,UI.DANGER if count else UI.MUTED)
	var left := _seconds_left()
	var seconds := ceili(left)
	var time := "%02d:%02d" % [floori(seconds/60.0), seconds%60]
	var until:=LANG.t("До рассвета") if g.siege.wave==PRESSURE.BOSS_WAVE else LANG.t("До волны")
	draw_string(UI.body(),p+Vector2(283,22),until,HORIZONTAL_ALIGNMENT_CENTER,94,13,UI.MUTED)
	draw_string(UI.heading(),p+Vector2(283,45),time,HORIZONTAL_ALIGNMENT_CENTER,94,22,UI.TEXT)
	# The timer runs through dispatch and cleanup without resetting.
	var span := int(_duration() / 5.0)
	var unit := (TOP.x - 42) / span
	for i in span:
		var at := p+Vector2(21+i*unit,55)
		var length := roundf(unit-3)
		draw_line(at,at+Vector2.RIGHT*length,LEATHER,5)
		var fill := length * clampf(left/5.0-i,0.0,1.0)
		if fill > 0: draw_line(at,at+Vector2.RIGHT*fill,accent,3)

func _chief(origin: Vector2, boss: Dictionary) -> void:
	var fill := 344.0 * clampf(float(boss.hp)/boss.max_hp,0,1)
	var captain: RefCounted=g.arcade_horde.warlord
	var caption:=LANG.t("Вождь в ярости") if captain.furious else LANG.t("Победи вождя")
	caption+=" · %d/%d · "%[boss.hp,boss.max_hp]+LANG.t("Костёр до +%d")%captain.CAMP_REPAIR
	draw_style_box(_socket,Rect2(origin,Vector2(350,26)))
	draw_rect(Rect2(origin+Vector2(3,3),Vector2(fill,20)),RED)
	draw_rect(Rect2(origin+Vector2(3,3),Vector2(fill,2)),UI.DANGER)
	var pixels:=15
	while pixels>12 and UI.body().get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x>340: pixels-=1
	draw_string_outline(UI.body(),origin+Vector2(0,18),caption,HORIZONTAL_ALIGNMENT_CENTER,350,pixels,3,LEATHER)
	draw_string(UI.body(),origin+Vector2(0,18),caption,HORIZONTAL_ALIGNMENT_CENTER,350,pixels,UI.TEXT)

func _call_sign(p: Vector2) -> void:
	var charged := _charge == 100
	var title := LANG.t("Зов очага")
	UI.plank(self,Rect2(p,CALL),8,true,not charged)
	if charged:
		var signals: RefCounted=g.arcade_horde.signals
		for i in 2:
			var hot: bool=signals.camp_target if i==0 else signals.hero_target
			var at:=p+Vector2(59,8+i*22)
			draw_style_box(_gold if hot else _socket,Rect2(at,Vector2(54,19)))
			draw_string(UI.body(),at+Vector2(0,14),"G" if i==0 else "Shift+G",HORIZONTAL_ALIGNMENT_CENTER,54,13,LEATHER if hot else UI.GOLD)
			var hint: String=LONG_RANGE[i] if not hot else NEARBY[i]
			draw_string(UI.body(),at+Vector2(58,14),LANG.t(hint),HORIZONTAL_ALIGNMENT_LEFT,87,12,UI.MINT if hot else UI.DANGER if _blocked else UI.TEXT)
	else:
		draw_string(UI.heading(),p+Vector2(59,25),title,HORIZONTAL_ALIGNMENT_LEFT,120,16,UI.MUTED)
		draw_style_box(_socket,Rect2(p+Vector2(173,17),Vector2(27,24)))
		draw_string(UI.heading(),p+Vector2(173,35),"G",HORIZONTAL_ALIGNMENT_CENTER,27,17,UI.GOLD)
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
