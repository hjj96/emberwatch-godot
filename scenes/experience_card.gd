extends Button
## Input stays on a stable button. Only the painted face moves during a deal.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const TIER_TONES := {1:UI.MUTED,2:Color("#98dcff"),3:Color("#ddafff"),4:UI.GOLD}
const ICONS := {
	"size":preload("res://assets/rewards/projectile.svg"),
	"walls":preload("res://assets/rewards/sections.svg"),
	"damage":preload("res://assets/rewards/axe.svg"),
	"rate":preload("res://assets/rewards/rate.svg"),
	"range":preload("res://assets/rewards/range.svg"),
}
const TRAIT := {"size":"Размер снаряда", "walls":"Секции стен", "damage":"Урон", "rate":"Скорострельность", "range":"Дальность выстрела"}
const TONES := {"size":Color("#6dcaff"), "walls":Color("#ffd29c"), "base":UI.GOLD, "damage":Color("#ff7247"), "rate":Color("#4effc8"), "range":Color("#c795ff")}
const ELEMENTS := {4:Color("#b0fd4b"), 5:Color("#e995ff"), 11:Color("#ff963a"),
	14:Color("#52cfff"), 51:Color("#89faff"), 66:Color("#62e9ff"), 67:Color("#ffd464")}
const FACE := Vector2(304,376)
const STRIDE := FACE.x + 30.0
const CENTER := Vector2(FACE.x*.5,121)
# Short combat cues fit in the journal-style tiles without shrinking the title.
const ATTACK := {
	1:"Стреляет по одной цели",
	2:"Бьёт по группе врагов",
	3:"Ядро взрывается при ударе",
	4:"Отравляет цель",
	5:"Иногда стреляет дважды",
	11:"Усиливает урон по врагам",
	14:"После взрыва бьёт молния",
	51:"Замедляет врага вдвое",
	66:"Возвратный диск",
	67:"Удар по кромке",
}
var _well := UI.box(UI.INK,UI.LINE,8)
var _key := UI.box(UI.INK,UI.LINE,5,0,0,2)
var _key_on := UI.box(UI.GOLD,UI.MINT,5,0,0,2)
var _rank := UI.box(UI.INK,UI.LINE,5)
var _percent := UI.box(UI.MINT,UI.INK,15,0,0,2)
var _focus := UI.box(Color.TRANSPARENT,UI.GOLD,10,0,0,3)
var _shadow := UI.box(Color("#180c0999"),Color.TRANSPARENT,10,0,0,0)

var highlight := false
var for_goal := false
var focus_amount := 0.0
var slot_number := 0
var kind: String
var stat: String
var reward: String
var badge: String
var title: String
var _usage: String
var advice := {}
var _stamp := 0.0
var art: Texture2D
var _tower := 0
var _tier := 0
var _side := 0.0
var _departing := false
var tone: Color
var _pointer := Vector2.ZERO
var _lean := Vector2.ZERO
var _age := 0.0
var _hover_age := 0.0
var _choice := 0.0
var _muted := 0.0
var _discard := 0.0
static var _light: GradientTexture2D
const LENS = preload("res://scenes/frontier_lens.gd")
var _foil:Sprite2D
var _gold:ShaderMaterial

func _ready() -> void:
	if DisplayServer.get_name()!="headless":
		_foil=Sprite2D.new()
		_foil.name="Foil"
		_gold=ShaderMaterial.new()
		_gold.shader=preload("res://scenes/reward_foil.gdshader")
		_foil.material=_gold
		_foil.hide()
		add_child(_foil)
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "pressed", "hover", "disabled", "hover_pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())

func configure(slot: int, track: Node) -> void:
	for_goal = false
	slot_number = slot + 1
	_side = slot-(track.CARD_COUNT-1)*.5
	disabled = false
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var item: Dictionary = track.choices[slot]
	kind = item.get("kind", "")
	stat = item.stat
	tone = TONES[stat]
	if stat == "base":
		_tower = item.tower
		_tier = RECIPES.chain(_tower).size()
		var row: Dictionary = track._forge.combat.rules.catalog[_tower]
		title = row.name
		art = load("res://assets/forge/%d.webp" % _tower)
		reward = LANG.t(ATTACK.get(_tower,row.role))
		_usage = LANG.t("Поставь отдельно") if _tier==1 else LANG.t("Готовая башня")
		tone = ELEMENTS.get(_tower, UI.GOLD)
	else:
		art = null
		_tier = 0
		title = LANG.t(TRAIT[stat])
		reward = "×%d" % item.count if stat == "walls" else "+%d%%" % item.percent
		match stat:
			"walls": _usage = LANG.t("В бою · 2 для строительства")
			"size": _usage = LANG.t("Шире зона попадания")
			_: _usage = LANG.t("Усиление одной башни")
	badge=LANG.t("УР. %d")%_tier if art else reward
	advice=preload("res://scenes/reward_advice.gd").describe(track._forge,item)
	_stamp=0.0
	if not advice.is_empty(): _usage=advice.usage
	accessibility_name = "%d. %s. %s. %s" % [slot_number, title, reward, _usage]
	if not advice.is_empty(): accessibility_name+=". "+advice.effect+". "+advice.note
	if art: accessibility_name += ". " + LANG.t("УРОВЕНЬ  %d") % _tier
	_age = -.065*slot
	_choice = 0.0
	_muted = 0.0
	focus_amount = 0.0
	_lean = Vector2.ZERO
	select(false)
	animate(0.0,-1,0.0,false)

func mark_goal(wanted: bool) -> void:
	if for_goal==wanted: return
	var tag := " · "+LANG.t("Для цели")
	for_goal=wanted
	if wanted: accessibility_name+=tag
	else: accessibility_name=accessibility_name.trim_suffix(tag)
	queue_redraw()

func mark_taken() -> void:
	mark_goal(false)
	disabled = true
	_stamp=.26
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	accessibility_name += ". " + LANG.t("В запасе")
	select(false)
	animate(0.0,-1,0.0,false)

func select(active: bool, pointer := Vector2.ZERO) -> void:
	_pointer = pointer.clamp(Vector2(-1,-1),Vector2.ONE)
	if highlight == active: return
	highlight = active
	if active: _hover_age = 0.0
	z_index = 1 if active else 0

func animate(dt: float, selected: int, progress: float, finishing: bool) -> void:
	_age += dt
	_stamp=maxf(0.0,_stamp-dt)
	_hover_age += dt
	_choice = progress if highlight or disabled else 0.0
	_departing = finishing
	var dim := .08 if selected>=0 and not highlight else 0.0
	_muted = lerpf(_muted,dim,1.0-exp(-11.0*dt))
	focus_amount = lerpf(focus_amount,1.0 if highlight else 0.0,1.0-exp(-16.0*dt))
	_lean = _lean.lerp(_pointer*focus_amount,1.0-exp(-14.0*dt))
	_discard = smoothstep(0,.68,progress) if finishing and not highlight and not disabled else 0.0
	var fade := maxf(smoothstep(.40,1.0,_choice),_discard) if finishing else 0.0
	self_modulate = Color.WHITE.darkened(_muted)
	self_modulate.a = smoothstep(0.0,.16,_age)*(1.0-fade)
	queue_redraw()

# The lower inventory and the full-size reward use the same silhouettes.
static func draw_boost(canvas: CanvasItem, boost: String, center: Vector2, width: float) -> void:
	canvas.draw_texture_rect(ICONS[boost],Rect2(center-Vector2.ONE*width*.5,Vector2.ONE*width),false)

static func glow(canvas: CanvasItem, center: Vector2, extent: Vector2, tint: Color) -> void:
	if not _light:
		_light = GradientTexture2D.new()
		_light.width = 256
		_light.height = 256
		_light.fill = GradientTexture2D.FILL_RADIAL
		_light.fill_from = Vector2(.5,.5)
		_light.fill_to = Vector2(1,.5)
		_light.gradient = Gradient.new()
		_light.gradient.offsets = PackedFloat32Array([0,.27,.68,1])
		_light.gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,.62),Color(1,1,1,.1), Color(1,1,1,0)])
	canvas.draw_texture_rect(_light,Rect2(center-extent*.5,extent),false,tint)

static func star(canvas: CanvasItem, point: Vector2, radius: float, color: Color) -> void:
	if radius<.65: return
	var a := Vector2(radius,0)
	var b := Vector2(0,radius*1.35)
	var c := Vector2(radius*.22,radius*.23)
	var d := Vector2(c.x,-c.y)
	canvas.draw_colored_polygon(PackedVector2Array([point+a,point+c,point+b,point-d,
		point-a,point-c,point-b,point+d]),color)

func _line(value: String, y: float, px: int, ink: Color, width := 282.0, body := false) -> void:
	var font := UI.body() if body else UI.heading()
	while px > 12 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var start := Vector2((size.x-width)*.5,roundf(y+(font.get_ascent(px)-font.get_descent(px))*.5))
	draw_string_outline(font,start,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,3,UI.INK)
	draw_string(font,start,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,ink)

func _face(t: float, lift: float) -> void:
	var outer := Rect2(Vector2.ZERO,size)
	# The journal tiles, the inventory and the reward use the same oak and
	# recessed icon treatment. Only the object carries the element's colour.
	draw_style_box(_shadow,Rect2(Vector2(0,5+5*lift),size))
	UI.plank(self,outer,12.0,false)
	if lift>.01 or for_goal:
		_focus.border_color = Color(UI.GOLD,1.0 if for_goal else lift)
		_focus.bg_color = Color(UI.GOLD,.1*lift)
		draw_style_box(_focus,outer.grow(1.0))
	var well := Rect2(12,12,size.x-24,220)
	_well.border_color = UI.LINE.lerp(UI.GOLD,lift*.75)
	draw_style_box(_well,well)
	var center := CENTER-_lean*5.0
	glow(self,center,Vector2(292,222),Color(tone,.26))
	if lift>.01:
		glow(self,center,Vector2(216,202),Color(tone,.30*lift))
	for i in 12:
		var phase := fposmod(t*(.14+.025*(i%4))+i*.618,1.0)
		var p := Vector2(30+fmod(i*113.3,247)+sin(t+i)*4,219-170*phase)
		draw_circle(p,1.2+(i%3)*.36,Color(UI.MINT,sin(phase*PI)*(.24+.54*lift)),true,-1,true)
	# Facets catch the element colour even before mouse focus.
	for i in 4:
		var a := PI*.5*i
		draw_arc(CENTER,94,a+.13,a+PI*.5-.13,22,Color(tone,.24+.14*lift),1.3,true)
		var point := CENTER+Vector2.from_angle(a)*94
		draw_circle(point,2.8,Color(tone,.74),true,-1,true)
	UI.divider(self,Vector2(size.x*.5,232),86,tone)
	_line(title,261,27,UI.TEXT,size.x-35)
	if art: _line(reward,302,20,UI.MINT,size.x-36,true)
	elif stat=="walls": _line(reward,302,35,UI.GOLD)
	else: _line(LANG.t("Усиление").to_upper(),302,21,tone.lightened(.22))
	if disabled:
		if _stamp>0: glow(self,Vector2(size.x*.5,344),Vector2(302,118),Color(UI.MINT,_stamp*3.0))
		draw_style_box(_key_on,Rect2(53,328,size.x-106,32))
		var title_font := UI.heading()
		var y := 344+(title_font.get_ascent(20)-title_font.get_descent(20))*.5
		draw_string(title_font,Vector2(53,y),LANG.t("В запасе").to_upper(),HORIZONTAL_ALIGNMENT_CENTER,size.x-106,20,UI.INK)
	else:
		if advice.is_empty():
			_line(_usage,345,18,UI.MUTED,263,true)
		else:
			var label: String=_usage
			if advice.more>0: label+="  +%d"%advice.more
			_line(label,333,16,UI.TEXT,276,true)
			_line(advice.effect,354,15,UI.DANGER if advice.warning else UI.MINT,276,true)

# Draw the key and tier above the illustration, even during a tilt.
func _badges() -> void:
	var key := Rect2(20,20,34,32)
	draw_style_box(_key_on if highlight or disabled else _key,key)
	var font := UI.heading()
	if disabled:
		draw_polyline(PackedVector2Array([Vector2(28,36),Vector2(35,43),Vector2(47,29)]),UI.INK,4,true)
	else:
		var y := key.get_center().y+(font.get_ascent(22)-font.get_descent(22))*.5
		draw_string(font,Vector2(key.position.x,y),str(slot_number),HORIZONTAL_ALIGNMENT_CENTER,key.size.x,22,UI.INK if highlight else UI.TEXT)
	if stat=="walls": return
	if for_goal:
		var target := Rect2(69,20,126,32)
		draw_style_box(_key_on,target)
		var base_y := target.get_center().y+(font.get_ascent(16)-font.get_descent(16))*.5
		draw_string(font,Vector2(target.position.x,base_y),LANG.t("Для цели"),HORIZONTAL_ALIGNMENT_CENTER,target.size.x,16,UI.INK)
	# A framed tier belongs to a tower. Filled seals denote consumable boosts.
	var width:=72. if art else 85.
	var box:=Rect2(size.x-width-20.,20,width,32)
	if art:
		_rank.border_color=TIER_TONES[_tier]
		draw_style_box(_rank,box)
	else:
		_percent.bg_color=tone.lightened(.2)
		draw_style_box(_percent,box)
	var px:=18 if art else 21
	var base:=box.get_center().y+(font.get_ascent(px)-font.get_descent(px))*.5
	draw_string(font,Vector2(box.position.x,base),badge,HORIZONTAL_ALIGNMENT_CENTER,width,px,TIER_TONES[_tier] if art else UI.INK)

# Let the art demonstrate the reward on hover. All motion is local to the
# illustration, independent of the paused battle and its random streams.
func _power(center: Vector2, lift: float) -> void:
	var bright := Color(tone.lightened(.75),lift)
	var t := _hover_age
	match stat:
		"damage":
			var swing := smoothstep(.015,.48,t)
			var hot := sin(PI*swing)*lift
			if hot>.02:
				var tip := -3.2+3.75*swing
				for i in 12:
					var f := 1.0-i/12.0
					var end := tip-i*.15
					draw_arc(center,90,end-.16,end,6,Color(tone,hot*f),14*f,true)
					draw_arc(center,93,end-.16,end,6,Color(UI.MINT,hot*f),5*f,true)
				star(self,center+Vector2.from_angle(tip)*92,13*hot,Color.WHITE)
		"size", "walls", "range":
			var r := 114.0-27.0*smoothstep(0,.27,t)+sin(t*5)*3
			for i in 4:
				var axis := Vector2.from_angle(PI*.25+i*PI*.5)
				var at := center+axis*r
				var wing := axis.orthogonal()*10
				draw_polyline(PackedVector2Array([at+axis*11-wing,at,at+axis*11+wing]),bright,4,true)
		"rate":
			var axis := Vector2(.63,-.78)
			for i in 10:
				var step := fposmod(t*1.7+i*.41,1.0)
				var at := center+axis.orthogonal()*(i-4.5)*16+axis*(step*158-79)
				draw_line(at-axis*23,at,Color(bright,lift*sin(step*PI)),2.3,true)
		"base":
			for i in 3:
				var a := t*2.7+TAU*i/3
				var at := center+Vector2.from_angle(a)*Vector2(106,73)
				glow(self,at,Vector2(61,61),Color(tone,lift))
				star(self,at,8*lift,bright)
				if _tower==14:
					var bolt := PackedVector2Array([center])
					for k in range(1,6):
						var step := k/6.0
						var noise := sin(i*31+k*23+floorf(t*9.0)*3.54)
						bolt.append(center.lerp(at,step)+Vector2.from_angle(a+PI*.5)*noise*13)
					bolt.append(at)
					draw_polyline(bolt,Color(tone,lift*.48),8,true)
					draw_polyline(bolt,bright,2.4,true)

func _draw() -> void:
	if _foil: _foil.hide()
	if stat.is_empty() or _age<=0: return
	var t := _age
	var side := _side
	var fall := 1.0-clampf(t/.42,0,1)
	var deal := fall*fall*(2.6*fall-1.6)
	var lift := focus_amount
	var fly := smoothstep(.4,1.0,_choice) if _departing else 0.0
	var pop := sin(PI*smoothstep(0,.65,_choice))
	var lean := _lean.x*.044+side*(deal*.15+_discard*.12)
	var scale_up := 1.0+.04*lift-.12*deal+.068*pop-.8*fly-.15*_discard
	if is_pressed() and _choice==0: scale_up-=.025
	var shift := Vector2(-side*(68*deal+STRIDE*fly),82*deal-10*lift+301*fly+72*_discard+6*pop)
	var mid := size*.5
	var face := Transform2D(lean,Vector2(scale_up*(1.0-.10*fall),scale_up),-_lean.y*.023,mid+shift)
	face = face.translated_local(-mid)
	draw_set_transform_matrix(face)
	if lift>.01:
		glow(self,mid,Vector2(580,661),Color(UI.GOLD,.38*lift))
	_face(t,lift)

	var center := CENTER+_lean*Vector2(10,5)+Vector2(0,sin(t*2.35+slot_number)*3.2)
	var kick := sin(PI*smoothstep(0.0,.38,_hover_age))*lift
	if stat == "rate": center += Vector2(7,-4)*kick
	if lift>.02: _power(center,lift)
	var angle := .025*sin(t*1.9)+kick*(-.24 if stat=="damage" else .08)
	var extent := Vector2.ONE*(202.0 if art else 185.0)*(1.0+.067*lift+.04*kick)
	var icon := art if art else ICONS[stat] as Texture2D
	var illustration:=face*Transform2D(angle,center)
	if _foil and not disabled and lift>.02 and LENS.quality==LENS.Quality.CINEMA:
		_foil.texture=icon
		_foil.transform=illustration.scaled_local(extent/icon.get_size())
		_gold.set_shader_parameter("metal",tone)
		_gold.set_shader_parameter("lean",_lean)
		_gold.set_shader_parameter("age",_hover_age)
		_gold.set_shader_parameter("lift",lift*self_modulate.a)
		_gold.set_shader_parameter("chosen",pop)
		_foil.show()
	draw_set_transform_matrix(illustration)
	draw_texture_rect(icon,Rect2(-extent*.5+Vector2(0,7),extent),false,Color(0,0,0,.49))
	draw_texture_rect(icon,Rect2(-extent*.5,extent),false,Color.WHITE.darkened(.44) if disabled else Color.WHITE)
	draw_set_transform_matrix(face)
	_badges()
	# Only the raised card catches the moving glint.
	var sweep := _hover_age/.53 if highlight else -1.0
	if sweep>0 and sweep<1:
		var spot := Vector2(18+(size.x-36)*sweep,2)
		glow(self,spot,Vector2(125,40),Color(UI.MINT,sin(PI*sweep)))
		star(self,spot,10*sin(PI*sweep),Color.WHITE)
	for i in 4:
		var phase := t*2.65+i*3.43
		var at := center+Vector2.from_angle(i*TAU/4+t*.16)*Vector2(116,84)
		var sparkle := pow(maxf(0.0,sin(phase)),5.0)
		if lift>.02 and sparkle>.01:
			glow(self,at,Vector2(38,38),Color(tone,sparkle*lift))
			star(self,at,8*lift*sparkle,Color.WHITE)
	if _choice>0:
		glow(self,center,Vector2(530,600),Color(tone.lightened(.6),pop*.88))
