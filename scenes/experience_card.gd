extends Button
## Input stays on a stable button. Only the painted face moves during a deal.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const FRAME = preload("res://assets/rewards/frame.svg")
const FJORD = preload("res://assets/rewards/fjord.svg")
const ICONS := {
	"damage":preload("res://assets/rewards/axe.svg"),
	"rate":preload("res://assets/rewards/rate.svg"),
	"range":preload("res://assets/rewards/range.svg"),
}
const TRAIT := {"damage":"Урон", "rate":"Скорострельность", "range":"Дальность выстрела"}
const TONES := {"base":UI.GOLD, "damage":Color("#ff7247"), "rate":Color("#4effc8"), "range":Color("#c795ff")}
const ELEMENTS := {4:Color("#b0fd4b"), 5:Color("#e995ff"), 11:Color("#ff963a"),
	14:Color("#52cfff"), 51:Color("#89faff")}
const FACE := Vector2(332,444)
const CENTER := Vector2(166,161)
const GILT := Color("#ffe4a0")
const SHADE := Color("#1b0c14")
static var _cut := PackedVector2Array([Vector2(24,2),Vector2(308,2),Vector2(330,24),Vector2(330,420),
	Vector2(308,442),Vector2(24,442),Vector2(2,420),Vector2(2,24),Vector2(24,2)])

var highlight := false
var focus_amount := 0.0
var slot_number := 0
var kind: String
var stat: String
var reward: String
var title: String
var art: Texture2D
var _tower := 0
var tone: Color
var _pointer := Vector2.ZERO
var _lean := Vector2.ZERO
var _age := 0.0
var _hover_age := 0.0
var _choice := 0.0
var _muted := 0.0
var _discard := 0.0
static var _light: GradientTexture2D

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "pressed", "hover", "disabled", "hover_pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())

func configure(slot: int, track: Node) -> void:
	slot_number = slot + 1
	var item: Dictionary = track.choices[slot]
	kind = item.get("kind", "")
	stat = item.stat
	tone = TONES[stat]
	if stat == "base":
		_tower = item.tower
		var row: Dictionary = track._forge.combat.rules.catalog[_tower]
		title = row.name
		art = load("res://assets/forge/%d.webp" % _tower)
		reward = row.role
		tone = ELEMENTS.get(_tower, UI.GOLD)
	else:
		art = null
		title = LANG.t(TRAIT[stat])
		reward = "+%d%%" % item.percent
	accessibility_name = "%d. %s. %s" % [slot_number, title, reward]
	_age = -.065*slot
	_choice = 0.0
	_muted = 0.0
	focus_amount = 0.0
	_lean = Vector2.ZERO
	select(false)
	animate(0.0,-1,0.0)

func select(active: bool, pointer := Vector2.ZERO) -> void:
	_pointer = pointer.clamp(Vector2(-1,-1),Vector2.ONE)
	if highlight == active: return
	highlight = active
	if active: _hover_age = 0.0
	z_index = 1 if active else 0

func animate(dt: float, selected: int, progress: float) -> void:
	_age += dt
	_hover_age += dt
	_choice = progress if selected == slot_number-1 else 0.0
	var dim := .16 if selected>=0 and not highlight else 0.0
	_muted = lerpf(_muted,dim,1.0-exp(-11.0*dt))
	focus_amount = lerpf(focus_amount,1.0 if highlight else 0.0,1.0-exp(-16.0*dt))
	_lean = _lean.lerp(_pointer*focus_amount,1.0-exp(-14.0*dt))
	_discard = 0.0 if highlight else smoothstep(0,.68,progress)
	var fade := smoothstep(.40,1.0,_choice) if highlight else _discard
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
	while px > 14 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var start := Vector2((size.x-width)*.5,roundf(y+(font.get_ascent(px)-font.get_descent(px))*.5))
	draw_string_outline(font,start,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,3,SHADE)
	draw_string(font,start,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,ink)

func _sky(t: float, lift: float) -> void:
	draw_rect(Rect2(10,48,312,236),SHADE)
	draw_texture_rect(FJORD,Rect2(12,54,308,226),false,tone.lerp(Color.WHITE,.08+.18*lift))
	var center := CENTER - _lean*6.0
	# Rays, moving brass graduation marks and motes behind the artwork.
	for i in 16:
		var angle := t*.11+TAU*i/16.0
		var ray := Vector2.from_angle(angle)*(100.0 if i%2 else 118.0)
		var side := ray.orthogonal()*(.052 if i%2 else .12)
		draw_colored_polygon(PackedVector2Array([center,center+ray-side,center+ray+side]),
			Color(Color.WHITE,.065+.12*lift))
	var rim := tone.lightened(.7)
	draw_circle(center,95,Color(rim,.36+.22*lift),false,1.6,true)
	for i in 8:
		var angle := -t*.19+TAU*i/8.0
		draw_arc(center,100,angle+.045,angle+.74,16,Color(rim,.68),2,true)
		var ray := Vector2.from_angle(angle)
		draw_line(center+ray*91,center+ray*103,Color(rim,.92),2.5,true)
	glow(self,center,Vector2(220,195),Color(rim,.55+lift*.4))
	for i in 24:
		var phase := fposmod(t*(.14+.025*(i%4))+i*.618,1.0)
		var p := Vector2(28+fmod(i*113.3,273)+sin(t+i)*6,253-180*phase)
		var alpha := sin(phase*PI)
		draw_circle(p,1.1+(i%3)*.52,Color(rim,alpha),true,-1,true)

func _face(t: float, lift: float) -> void:
	draw_texture_rect(FRAME,Rect2(Vector2.ZERO,size),false)
	var accent := tone.lightened(.22)
	var font := UI.heading()
	var baseline := 36.0+(font.get_ascent(23)-font.get_descent(23))*.5
	draw_string(font,Vector2(15,baseline),str(slot_number),HORIZONTAL_ALIGNMENT_CENTER,40,23,GILT)
	_line(LANG.t("ОСНОВА БАШНИ") if art else LANG.t("УСИЛЕНИЕ"),34,18,GILT,179)
	_line(title,309,31,UI.TEXT)
	_line(reward,352,25 if art else 51,accent,274)
	_line(LANG.t("Построй или объедини") if art else LANG.t("Для одной башни"),399,19,Color("#ebcfb0"),235,true)
	for side in [-1,1]:
		var edge := Vector2(side*70,0)
		draw_line(Vector2(166,382)+edge*.18,Vector2(166,382)+edge,Color(tone,.46),1.4,true)
	star(self,Vector2(166,382),4,accent)
	var gem := Vector2(166,270)
	glow(self,gem,Vector2(66,50),Color(tone,.6+.33*lift))
	draw_colored_polygon(PackedVector2Array([gem+Vector2.UP*12,gem+Vector2.RIGHT*11,gem+Vector2.DOWN*12,gem+Vector2.LEFT*11]),tone)
	star(self,gem,7,Color(Color.WHITE,.86+sin(t*3)*.14))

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
					draw_arc(center,93,end-.16,end,6,Color(GILT,hot*f),5*f,true)
				star(self,center+Vector2.from_angle(tip)*92,13*hot,Color.WHITE)
		"range":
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
	if stat.is_empty() or _age<=0: return
	var t := _age
	var side := slot_number-2
	var fall := 1.0-clampf(t/.42,0,1)
	var deal := fall*fall*(2.6*fall-1.6)
	var lift := focus_amount
	var fly := smoothstep(.4,1.0,_choice)
	var pop := sin(PI*smoothstep(0,.65,_choice))
	var lean := _lean.x*.07+side*(deal*.23+_discard*.12)
	var scale_up := 1.0+.066*lift-.15*deal+.1*pop-.8*fly-.15*_discard
	if is_pressed() and _choice==0: scale_up-=.025
	var shift := Vector2(-side*(92*deal+374*fly),130*deal-21*lift+290*fly+82*_discard+11*pop)
	var mid := size*.5
	var face := Transform2D(lean,Vector2(scale_up*(1.0-.17*fall),scale_up),-_lean.y*.023,mid+shift)
	face = face.translated_local(-mid)
	draw_set_transform_matrix(face)
	glow(self,mid+Vector2.DOWN*23,Vector2(570,680),Color(Color.BLACK,.87))
	if lift>.01:
		glow(self,mid,Vector2(655,744),Color(tone,.55*lift))
		draw_polyline(_cut, Color(tone,.2*lift),16,true)
		draw_polyline(_cut, Color(tone.lightened(.55),lift),7,true)
	_sky(t,lift)
	_face(t,lift)

	var center := CENTER+_lean*Vector2(13,9)+Vector2(0,sin(t*2.35+slot_number)*3.6-3*lift)
	var kick := sin(PI*smoothstep(0.0,.38,_hover_age))*lift
	if stat == "rate": center += Vector2(8,-7)*kick
	if lift>.02: _power(center,lift)
	var angle := .025*sin(t*1.9)+kick*(-.24 if stat=="damage" else .08)
	var extent := Vector2.ONE*(209.0 if art else 199.0)*(1.0+.087*lift+.05*kick)
	var icon := art if art else ICONS[stat] as Texture2D
	draw_set_transform_matrix(face*Transform2D(angle,center))
	draw_texture_rect(icon,Rect2(-extent*.5+Vector2(0,7),extent),false,Color(0,0,0,.49))
	draw_texture_rect(icon,Rect2(-extent*.5,extent),false)
	draw_set_transform_matrix(face)
	# A glint travels around the frame once on entry, again on hover.
	var sweep := _hover_age/.66 if highlight else (t-.07)/.65
	if sweep>0 and sweep<1:
		var spot := Vector2(24+284*sweep,6)
		glow(self,spot,Vector2(125,40),Color(GILT,sin(PI*sweep)))
		star(self,spot,10*sin(PI*sweep),Color.WHITE)
	for i in 6:
		var phase := t*2.65+i*3.43
		var at := center+Vector2.from_angle(i*TAU/6+t*.16)*Vector2(116,84)
		var sparkle := pow(maxf(0.0,sin(phase)),5.0)
		if sparkle>.01:
			glow(self,at,Vector2(38,38),Color(tone,sparkle))
			star(self,at,(5+5*lift)*sparkle,Color.WHITE)
	if _choice>0:
		glow(self,center,Vector2(530,600),Color(tone.lightened(.6),pop*.88))
