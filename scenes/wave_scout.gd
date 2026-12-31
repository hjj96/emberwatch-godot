extends Control
## A preview of the actual next dispatch queue, not a second wave generator.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const SIGNALS = preload("res://scenes/field_signals.gd")
const SIDES = preload("res://scenes/raid_forest.gd").SIDES
const SKY := Color("#a5eaff")
const BOSS = SIGNALS.BOSS
var report := {}
var can_skip := false
var seconds_left := 0
var alive := 0
var incoming := false

static func summarize(plan: Dictionary, wave: int) -> Dictionary:
	var fronts: Array=plan.fronts.duplicate()
	fronts.fill(0)
	var chief: String=""
	var boss_front:=-1
	var bats:=0
	var heavy:=0
	var shooters:=0
	var special:=0
	var total:=0
	for row: Dictionary in plan.queue:
		var units: int=row.get("units",1)
		total+=units
		fronts[row.portal]+=units
		if row.type=="flyer": bats+=units
		if row.get("warlord",false): chief=LANG.t("Вождь подкрепления")
		elif row.threat==6:
			chief=LANG.t(BOSS.get(row.bestiary,"Босс"))
			boss_front=row.portal
		elif row.threat>=4: heavy+=units
		if PRESSURE.THREATS.shoots(row): shooters+=units
		var skin: String=row.get("bestiary","")
		var siege: bool=plan.event=="siege" and PRESSURE.THREATS.UNITS.get(skin,{}).has("siege")
		if row.has("plate") or row.get("haste",false) or siege or (plan.event=="grove" and skin==PRESSURE.EVENTS.GROVE):
			special+=units
	if wave==PRESSURE.BOSS_WAVE and not fronts.is_empty():
		# The Warlord is dispatched separately from his escort.
		fronts[0]+=1
		total+=1
		chief=LANG.t("Вождь с севера")
		boss_front=0
	var stage:=LANG.t("Волна %d")%wave
	if not plan.event.is_empty(): stage+="  ·  "+LANG.t(PRESSURE.EVENTS.TITLES[plan.event])
	if wave==PRESSURE.BOSS_WAVE: stage+=LANG.t("  ·  ВОЖДЬ ОРДЫ")
	var heading:="%s  ·  %d %s" % [stage,total,UI.form(total,LANG.t("враг"),LANG.t("врага"),LANG.t("врагов"))]
	var focus: int=plan.get("focus_front",-1)
	var tags: Array=[]
	if not chief.is_empty(): tags.append(["crown",chief,UI.DANGER])
	if bats: tags.append(["bat",LANG.t("Летающие ×%d")%bats,SKY])
	match plan.event:
		"armor": tags.append(["shield",LANG.t("Броня ×%d")%special,SKY])
		"grove": tags.append(["shield",LANG.t("Стражи ×%d")%special,UI.MINT])
		"rush": tags.append(["rush",LANG.t("Быстрые ×%d")%special,UI.MINT])
		"siege": tags.append(["siege",LANG.t("Осадные ×%d")%special,UI.GOLD])
	if heavy and tags.size()<3: tags.append(["shield",LANG.t("Тяжёлые ×%d")%heavy,UI.MINT])
	if shooters and tags.size()<3: tags.append(["arrow",LANG.t("Стрелки ×%d")%shooters,UI.TEXT])
	return {"wave":wave,"fronts":fronts,"focus_front":focus,"total":total,"heading":heading,"tags":tags,"bats":bats,"chief":chief,"special":special,"boss_front":boss_front}

func _ready() -> void:
	name="WaveScout"
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	offset_left=-208
	offset_right=208
	offset_top=14
	offset_bottom=14
	hide()

func show_wave(data: Dictionary, skip: bool, seconds := 0, enemies := 0, shots := false) -> void:
	if is_same(data,report) and can_skip==skip and seconds_left==seconds and alive==enemies and incoming==shots: return
	alive=enemies
	incoming=shots
	visible=not data.is_empty()
	report=data
	can_skip=skip
	seconds_left=seconds
	if visible:
		var height := 38 if report.tags.is_empty() else 60
		offset_bottom=offset_top+height+51+(20 if report.focus_front>=0 or report.boss_front>=0 else 0)
	queue_redraw()

static func fronts_on_map(map: Control, data: Dictionary) -> void:
	for i in mini(SIDES.size(),data.fronts.size()):
		var color:=UI.GOLD if i==data.get("focus_front",-1) else SKY
		if i==data.get("boss_front",-1): color=UI.DANGER
		var amount: int=data.fronts[i]
		if amount<=0: continue
		var axis: Vector2=SIDES[i]
		var side:=axis.orthogonal()
		var width:=maxi(24,8*str(amount).length()+10)
		var half:=Vector2(width*.5,12)
		var depth:=half.dot(axis.abs())
		var p: Vector2=map.MID+axis*(80-depth)
		var edge:=p-axis*(depth-2)
		var arrow:=PackedVector2Array([edge-side*8,edge-axis*7,edge+side*8])
		map.draw_polyline(arrow,UI.INK,6.0,true)
		map.draw_polyline(arrow,color,3.0,true)
		map.draw_style_box(UI.box(UI.INK,color,12,0,0,2),Rect2(p-half,half*2))
		map.draw_string(UI.body(),p+Vector2(-half.x,5),str(amount),HORIZONTAL_ALIGNMENT_CENTER,width,14,color)

func _icon(at: Vector2, symbol: String, tint: Color) -> void:
	var shape:=PackedVector2Array()
	match symbol:
		"bat":
			shape=PackedVector2Array([Vector2(-11,-5),Vector2(-5,-4),Vector2(-2,0),Vector2(-2,-5),Vector2(0,-3),Vector2(2,-5),Vector2(2,0),Vector2(5,-4),Vector2(11,-5),Vector2(8,3),Vector2(5,2),Vector2(0,7),Vector2(-5,2),Vector2(-8,3)])
		"crown":
			shape=PackedVector2Array([Vector2(-9,-5),Vector2(-4,-1),Vector2(0,-8),Vector2(4,-1),Vector2(9,-5),Vector2(6,5),Vector2(-6,5)])
			draw_line(at+Vector2(-6,7),at+Vector2(6,7),tint,1.5)
		"rush":
			for x in [-7,1]:
				draw_polyline(PackedVector2Array([at+Vector2(x,-6),at+Vector2(x+6,0),at+Vector2(x,6)]),tint,3,true)
		"shield":
			shape=PackedVector2Array([Vector2(-7,-5),Vector2(0,-8),Vector2(7,-5),Vector2(6,3),Vector2(0,8),Vector2(-6,3)])
		"siege":
			draw_line(at+Vector2(-6,7),at+Vector2(4,-3),tint,3,true)
			draw_line(at+Vector2(-1,-8),at+Vector2(9,2),tint,6,true)
		"arrow":
			draw_line(at+Vector2(-7,7),at+Vector2(5,-5),tint,2,true)
			shape=PackedVector2Array([Vector2(8,-8),Vector2(6,1),Vector2(-1,-6)])
	if not shape.is_empty():
		for i in shape.size(): shape[i]+=at
		draw_colored_polygon(shape,tint)
		if symbol=="shield": draw_line(at+Vector2(0,-5),at+Vector2(0,4),UI.PANEL,1.7)

func _row_width(px: int) -> float:
	var width: float=-12.0
	for tag: Array in report.tags:
		width+=UI.body().get_string_size(tag[1],HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+35
	return width

func _draw() -> void:
	if report.is_empty(): return
	UI.plank(self,Rect2(Vector2.ZERO,size),9.0)
	var px:=17
	while px>12 and UI.heading().get_string_size(report.heading,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>size.x-28: px-=1
	draw_string(UI.heading(),Vector2(14,24),report.heading,HORIZONTAL_ALIGNMENT_CENTER,size.x-28,px,UI.MINT)
	px=15
	while px>11 and _row_width(px)>size.x-26: px-=1
	var x:=roundf((size.x-_row_width(px))*.5)
	for tag: Array in report.tags:
		_icon(Vector2(x+10,42),tag[0],tag[2])
		draw_string(UI.body(),Vector2(x+23,47),tag[1],HORIZONTAL_ALIGNMENT_LEFT,-1,px,tag[2])
		x+=UI.body().get_string_size(tag[1],HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+35
	var y:=size.y-33
	var focus: int=report.focus_front
	if report.boss_front>=0:
		var tip:=LANG.t("%s · Удар героя ослабит босса на 4 с")%SIGNALS.road(report.boss_front)
		draw_string(UI.body(),Vector2(12,y-28),tip,HORIZONTAL_ALIGNMENT_CENTER,size.x-24,15,UI.GOLD)
	elif focus>=0:
		var surge:=LANG.t("Главный удар · %s ×%d")%[SIGNALS.road(focus),report.fronts[focus]]
		draw_string(UI.body(),Vector2(12,y-28),surge,HORIZONTAL_ALIGNMENT_CENTER,size.x-24,15,UI.GOLD)
	draw_line(Vector2(20,y-24),Vector2(size.x-20,y-24),Color(UI.LINE,.7),1)
	var clock:=LANG.t("До следующей волны  %02d:%02d")%[floori(seconds_left/60.0),seconds_left%60]
	draw_string(UI.body(),Vector2(12,y-6),clock,HORIZONTAL_ALIGNMENT_CENTER,size.x-24,15,UI.TEXT)
	var safe:=alive==0 and not incoming
	draw_string(UI.body(),Vector2(12,y+16),status(),HORIZONTAL_ALIGNMENT_CENTER,190 if can_skip else size.x-24,15,UI.MINT if safe else UI.DANGER)
	if not can_skip: return
	var label:=LANG.t("Начать сейчас")
	var trim:=UI.GOLD if safe else UI.LINE
	draw_style_box(UI.box(UI.RAISED,trim,4),Rect2(205,y,50,21))
	draw_string(UI.body(),Vector2(205,y+16),"Enter",HORIZONTAL_ALIGNMENT_CENTER,50,14,UI.TEXT)
	draw_string(UI.body(),Vector2(262,y+16),label,HORIZONTAL_ALIGNMENT_LEFT,142,14,UI.MINT if safe else UI.MUTED)

func status() -> String:
	if alive>0: return LANG.t("Врагов на поле · %d")%alive
	return LANG.t("Под обстрелом") if incoming else LANG.t("Передышка")
