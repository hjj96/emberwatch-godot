extends Button
## An actionable HUD chip. The rest of the screen remains available to
## combat and the top-left reference sheet can occupy this space on F1.
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const I = preload("res://scenes/hero/insignia.gd")
const T = preload("res://scenes/hero/techniques.gd")
var g:Node3D
var kit:RefCounted
var _key:=UI.box(UI.INK,UI.LINE,4)
var _watch:=UI.box(Color("0a1220"),Color("746445"),7)
var _gold:=UI.face(true)
var _last:=[]

func setup(live:Node3D) -> void:
	g=live
	name="WeaponHUD"
	kit=g.hero_kit
	position=Vector2(UI.EDGE,104)
	size=Vector2(280,62)
	I.plain(self)
	pressed.connect(func(): g.armory.open())
	refresh()

func refresh() -> void:
	visible=not g.shortcuts_open and g.hp>0 and g.siege.phase in ["wave","prep"]
	if not visible: return
	var m:RefCounted=g.hero_motion
	var state:=[kit.weapon,kit.pending,kit.points,kit.dash_ready,kit.healing_at,_cancel_ready(),g.now<kit.charged_until,
		m.chain_next if g.now<m.chain_until else -1,LANG.current]
	if _last!=state:
		_last=state
		accessibility_name=LANG.t("Герой")+" · "+LANG.t(T.NAMES[kit.weapon])+" · "+LANG.t("Очки героя") +" "+str(kit.points)
		queue_redraw()
		set_process(true)

func _cancel_ready() -> bool:
	return g.build.selected!="" or not g.battle_forge.armed.is_empty()

func _process(_dt:float) -> void:
	var animate:bool=g.now-maxf(kit.earned_at,kit.healing_at)<2.7 or g.now-kit.switched_at<.46 or g.now<kit.dash_ready+.4
	if not animate: set_process(false)
	queue_redraw()

func _draw() -> void:
	if not g: return
	var index:int=kit.pending if kit.pending>=0 else kit.weapon
	var paint:Color=T.TINT[index]
	UI.plank(self,Rect2(Vector2.ZERO,size),7.,false,kit.points==0 and not is_hovered())
	var beat:=sin(PI*clampf((g.now-kit.switched_at)/.32,0.,1.))
	draw_style_box(_watch,Rect2(8,7,48,48))
	I.weapon(self,index,Vector2(32,31),45.+beat*7.,-.30*beat)
	draw_style_box(_key,Rect2(63,9,23,20))
	I.string_at(self,63,24,23,"F",14,UI.GOLD)
	var label:=LANG.t(T.NAMES[index])+("…" if kit.pending>=0 else "")
	I.fill(self,Vector2(92,24),label,18,paint,71,HORIZONTAL_ALIGNMENT_LEFT,true)
	var m:RefCounted=g.hero_motion
	var count:int=T.STEPS[index].size()
	var progress:int=m.chain_step if g.now<m.chain_until and kit.pending<0 else -1
	for i in count:
		var x:=159.+i*10.
		var active:bool=i<=progress
		draw_set_transform(Vector2(x,18),PI*.25)
		draw_rect(Rect2(-2.8,-2.8,5.6,5.6),paint if active else Color("524939"))
		draw_set_transform(Vector2.ZERO)
	var building:bool=_cancel_ready()
	var ready:=clampf(1.-(kit.dash_ready-g.now)/kit.dash_period(),0.,1.)
	var empowered:bool=g.now<=kit.charged_until
	var value:=LANG.t("Отмена") if building else LANG.t("Рывок") if ready>=1. else LANG.decimal("%.1f"%maxf(.1,kit.dash_ready-g.now))
	if empowered and not building: value="+%d%%"%roundi(100.*(kit.dash_bonus()-1.))
	I.fill(self,Vector2(64,46),LANG.t("ПКМ"),13,UI.GOLD,40)
	I.fill(self,Vector2(102,46),value,15,UI.MINT if ready>=1. or empowered else UI.MUTED,78)
	if not building:
		draw_line(Vector2(64,51),Vector2(182,51),UI.INK,3.)
		draw_line(Vector2(64,51),Vector2(64+118*ready,51),UI.MINT if ready>=1. else paint,2.)
	var age:float=g.now-kit.earned_at
	var pulse:=sin(minf(PI*5.,age*6.4)) if age<2.46 and kit.points>0 else 0.
	var zone:=Rect2(192,8,79,46).grow(1.38*pulse)
	var on:bool=kit.points>0 or is_hovered()
	draw_style_box(_gold if on else _watch,zone)
	var ink:=UI.INK if on else UI.MUTED
	draw_string(UI.body(),Vector2(196,26),"H",HORIZONTAL_ALIGNMENT_CENTER,71,16,ink)
	draw_string(UI.heading(),Vector2(196,45),"+%d"%kit.points if kit.points else LANG.t("Герой"),HORIZONTAL_ALIGNMENT_CENTER,71,17,ink)
	# Keep the world live when a point arrives. The invitation expires
	# while the unspent counter stays visible until the player opens H.
	if kit.points>0 and age<2.66:
		var alpha:=smoothstep(.0,.14,age)*(1.-smoothstep(2.14,2.66,age))
		var y:=68.+(1.-alpha)*7.
		var rect:=Rect2(0,y,280,38)
		draw_rect(rect,Color(UI.INK,alpha*.95))
		draw_rect(rect,Color(UI.GOLD,alpha*.78),false,1.3)
		var font:=UI.body()
		draw_string(font,Vector2(7,y+24),LANG.t("Новое очко героя  ·  Нажми H"),HORIZONTAL_ALIGNMENT_CENTER,266,16,Color(UI.GOLD,alpha))
	var drain:float=g.now-kit.healing_at
	if drain<.95:
		I.string_at(self,0,(132. if age<2.66 and kit.points>0 else 89.)-drain*16.,60,"+%d"%kit.healed,21,Color(UI.MINT,1.-smoothstep(.41,.95,drain)),true)
