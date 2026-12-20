extends Control
## A single next action plus a world-space pointer. Progress is inferred
## from actual structures and actors, so cancelling, rebuilding or skipping
## the suggested opening never locks a player into the tutorial.
const GOLD:=Color("#ffcc7c")
const WARN:=Color("#ff9677")
const INK:=Color("#1a151cef")
var g: Node3D
var target := Vector2.INF
var landmark := ""
var accent := GOLD
var marker:=StyleBoxFlat.new()
var prompt_bg:=StyleBoxFlat.new()

func setup(live: Node3D) -> void:
	g=live
	name="JourneyHud"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for style: StyleBoxFlat in [marker,prompt_bg]:
		style.bg_color=INK
		style.set_border_width_all(1)
		style.border_color=Color("#b58450")
		style.set_corner_radius_all(7)
	prompt_bg.content_margin_top=9
	prompt_bg.content_margin_bottom=9
	prompt_bg.content_margin_left=18
	prompt_bg.content_margin_right=18
	var strip:=CenterContainer.new()
	g.canvas.add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top=-100
	strip.offset_bottom=-12
	strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	strip.grow_vertical=Control.GROW_DIRECTION_BEGIN
	g.prompt.reparent(strip,false)
	g.prompt.add_theme_stylebox_override("normal",prompt_bg)
	g.prompt.add_theme_font_size_override("font_size",18)
	g.prompt.add_theme_color_override("font_color",Color("#fff1da"))
	g.prompt.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	g.prompt.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	g.readout.custom_minimum_size.x=238

func _point(at: Vector2, text: String, urgent:=false) -> void:
	target=at
	landmark=text
	accent=WARN if urgent else GOLD

func _opening() -> String:
	var b: Node3D=g.build
	if not b.records.is_empty():
		var ready:="Первая защита готова"
		for row in b.records.values():
			if row.type=="turret" and row.hp>0:
				ready="Баллиста готова · %d болтов"%row.ammo
				break
		return ready+"   /   Enter — к ночи"
	if not b.blueprints.is_empty():
		var site: Dictionary=b.blueprints.values()[0]
		_point(Vector2(site.x,site.z),"Стройка")
		return b.journey_delivery(site.id)
	var site: Vector2=g.journey.suggested
	_point(site,"Северная тропа")
	if b.selected!="": return ""
	if g.position_xz.distance_to(site)>4.4:
		return "WASD · Подойди к метке у северной тропы"
	return "E · Выбери баллисту. Эйнар принесёт материалы"

func _prepare() -> String:
	var r: Node3D=g.siege
	if r.wave==1: return _opening()
	if g.build.selected!="": return ""
	var bench: Dictionary=g.data.meta.workbench
	var forge:=Vector2(bench.x,bench.z)
	var at_bench:bool=g.position_xz.distance_to(forge)<=3.5
	var empty:Dictionary={}
	var turrets:=0
	for row in g.build.records.values():
		if row.type=="turret" and row.hp>0:
			turrets+=1
			if row.ammo==0: empty=row
	if not empty.is_empty() and g.build.items.bolts>0:
		_point(Vector2(empty.x,empty.z),"Баллиста")
		return "T у баллисты · Заряди орудие"
	if r.wave==2 and turrets<2 and not g.rune_hammer.made:
		if g.progress.camp_level==1 and not at_bench:
			var price: Dictionary=g.progress.rules.camp["2"]
			if g.progress.coins>=price.coins and g.build._affords(price):
				_point(Vector2.ZERO,"Костёр")
				return "P у огня · Открой ковку за 1 монету   /   E · Укрепи запад"
		elif g.progress.camp_level>1 and g.build._affords(g.rune_hammer.cfg.costs.mjolnir):
			_point(forge,"Кузнец")
			return "5 у верстака · Выкуй Мьёльнир   /   T · Сделай болты"
	if at_bench and g.rune_hammer.made and not g.rune_hammer.rune and g.stock.stone>0:
		return "U · Нанеси руну грозы на молот   /   T · Сделай болты"
	if not empty.is_empty():
		_point(forge,"Верстак")
		return "T у верстака · Сделай 12 болтов для баллисты"
	if r.wave==3:
		return "Дозорные прикрывают %s. Вожак придёт с юга"%("север" if g.journey.clan.post==0 else "запад")
	return "Осмотри форт и пополни боезапас"

func _battle(card: PanelContainer) -> String:
	var r: Node3D=g.siege
	var left: int=r.opening.queue.size()-r.kills
	card.cue.text="%s   ·   Осталось %d из %d"%[r.front_label(),left,r.opening.queue.size()]
	if g.journey.danger:
		card.cue.text="Враг у костра!   ·   Осталось %d"%left
		card.cue.add_theme_color_override("font_color",WARN)
		_point(g.journey.danger_at,"У костра",true)
		if g.build.selected!="": return "ПКМ · Выйди из стройки и защити огонь"
		return "Вернись к огню и ударь · ЛКМ" if g.position_xz.length()>5.5 else "Защити костёр · Удерживай ЛКМ"
	if r.warning!="" and r.elapsed<r.warning_until:
		card.cue.text=r.warning
		card.cue.add_theme_color_override("font_color",WARN)
	elif left<=3 and not r.enemies.is_empty():
		_point(r.enemies[0].at,"Последний враг" if left==1 else "Враг",true)
	elif r.wave==3:
		for foe in r.enemies:
			if foe.family=="champion":
				_point(foe.at,"Вожак",true)
				break
	if r.wave==1 and not r.first_shot and r.first_rig!="":
		var rig: Dictionary=g.build.records.get(r.first_rig,{})
		if not rig.is_empty() and r._operator(rig) and r.first_window_end>r.elapsed:
			return "Q · Первый залп"
	return "Удерживай ЛКМ для серии ударов" if r.wave==1 else ""

func refresh(context: StringName) -> void:
	var r: Node3D=g.siege
	var day: Node=g.day_cycle
	var card: PanelContainer=g.siege_hud
	var wheel: bool=g.build_wheel.opened
	var wide:=size.x>=1020
	var map_on: bool=wide and (r.wave>1 or not g.watchtower.scouts.is_empty())
	g.watchtower.minis.visible=map_on and not wheel
	day.dial.offset_top=240 if map_on else 24
	day.dial.offset_bottom=day.dial.offset_top+59
	day.dial.visible=not wheel and (wide or size.x>=800)
	g.hud_panel.visible=not wheel and (wide or g.shortcuts_open)
	if not g.shortcuts_open and not g.crew.local_player:
		var info:="Здоровье  %d / %d"%[g.hp,g.HERO_MAX_HP]
		if r.phase=="prep" or g.build.selected!="":
			info+="\nСундук  %d дерева · %d камня"%[g.stock.wood,g.stock.stone]
			if g.bag.wood+g.bag.stone+g.bag.shard>0:
				info+="\nСумка  %d дерева · %d камня"%[g.bag.wood,g.bag.stone]
			if r.wave>1 or g.progress.coins>0:
				info+="\nМонеты %d · Осколки %d"%[g.progress.coins,g.stock.shard+g.bag.shard]
		if g.field_stones.carried>0: info+="\nКамни %d/2"%g.field_stones.carried
		g.readout.text=info
	g.crosshair.visible=not wheel
	g.prompt.custom_minimum_size.x=clampf(size.x-54,280,660)
	g.prompt.visible=not wheel
	card.visible=not wheel
	target=Vector2.INF
	queue_redraw()
	if wheel: return
	var hint:=""
	var at_dawn: bool=day.phase==&"dawn"
	var number: int=r.wave-1 if at_dawn else r.wave
	var label:="Рассвет" if at_dawn else "Ночь" if r.phase=="wave" or day.phase==&"dusk" else "День"
	card.title.text=("%s %d"%[label,number] if number>3 else "%s %d из 3"%[label,number]).to_upper()
	if r.phase=="wave":
		hint=_battle(card)
	elif at_dawn:
		match number:
			1: card.cue.text="Кузнец нашёл дорогу к огню"
			2: card.cue.text="Дозорные вернулись в лагерь"
			3: card.cue.text="Клан вернулся домой!"
			_: card.cue.text="Огонь устоял"
		hint="Баллисты сразили %d из %d   ·   Награда +%d монет"%[r.last_clear.ballista_kills,r.last_clear.kills,r.last_clear.reward.coins]
	elif day.phase==&"dusk":
		_point(Vector2.ZERO,"Костёр")
		hint="Не дай врагам погасить огонь"
	else:
		var total: int=r.opening.queue.size()
		var unit:="врагов"
		if total%100 not in [11,12,13,14]:
			if total%10==1: unit="враг"
			elif total%10 in [2,3,4]: unit="врага"
		card.cue.text="%s   ·   %d %s"%[r.front_label(),total,unit]
		if r.wave>1: card.cue.text+="   ·   Enter — к ночи"
		hint=_prepare()
		if r.wave>1 and context==&"free" and g.hired_builders.in_range():
			var hire: String=g.hired_builders.hint()
			if g.progress.camp_level>1 and g.progress.camp_hint()!="":
				hint=g.progress.camp_hint()
			if g.hired_builders.team.size()<g.hired_builders.CAP: hint+="\n"+hire
	# Keep local controls for repairs, harvesting, loading and construction.
	# Show the first-night goal instead of upgrades at the starter ballista.
	var opening:bool=r.wave==1 and context==&"service"
	if g.hp>0 and hint!="":
		if g.journey.danger or context==&"free" or opening or (at_dawn and context!=&"busy"):
			g.prompt.text=hint
		elif context==&"service" and r.phase=="prep" and landmark=="Верстак":
			g.prompt.text=hint+"\n"+g.prompt.text
	g.prompt.visible=not g.prompt.text.is_empty()
	prompt_bg.border_color=WARN if g.journey.danger else Color("#b58450")

func _draw() -> void:
	if not target.is_finite() or not g: return
	var world:=Vector3(target.x,g.ground(target)+1.8,target.y)
	var camera: Camera3D=g.cam
	var loc:=camera.unproject_position(world)
	var delta:=loc-size*.5
	if camera.is_position_behind(world):
		var local:=camera.to_local(world)
		delta=Vector2(local.x,maxf(local.z,.1))
		loc=size*.5+delta.normalized()*size.length()
	var dist:=roundi(g.position_xz.distance_to(target))
	var caption:=landmark+(" · %d м"%dist if dist>=4 else "")
	var font:=ThemeDB.fallback_font
	var width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+22
	var limits:=Vector2(width*.5+14,105)
	var anchor:=(loc-Vector2(0,30)).clamp(limits,size-limits)
	var offscreen:=not Rect2(Vector2.ZERO,size).has_point(loc)
	var way:=(loc-anchor).normalized() if offscreen else Vector2.DOWN
	var tip:=anchor+way*(31.0+absf(way.x)*(width*.5-10.0))
	var edge:=way.orthogonal()*7.0
	draw_colored_polygon(PackedVector2Array([tip,tip-way*12.0+edge,tip-way*12.0-edge]),accent)
	marker.border_color=accent
	draw_style_box(marker,Rect2(anchor-Vector2(width*.5,15),Vector2(width,30)))
	draw_string(font,anchor+Vector2(-width*.5,5),caption,HORIZONTAL_ALIGNMENT_CENTER,width,15,accent)
