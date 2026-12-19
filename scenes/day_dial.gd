extends Control
## Small brass sundial below the scout map. No input interception, one cached
## background, analytic arrow, redraw only for a changed label or needle.
const PANEL_SIZE:=Vector2(174,59)
const FACE:=Vector2(31,29)
const GOLD:=Color("#e6bc7e")
const PALE:=Color("#e9d8bd")
const STEEL:=Color("#a8c0eb")
const RUST:=Color("#f2a979")
const GODOT_ANGLE:=-2.04
var shell:=StyleBoxFlat.new()
var font: Font
var phase: StringName=&""
var note:=""
var hand:=-1.0
var arrow:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])

func setup() -> void:
	name="NightWatchDial"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left=-PANEL_SIZE.x-26.0
	offset_right=-26.0
	offset_top=240.0
	offset_bottom=offset_top+PANEL_SIZE.y
	shell.bg_color=Color("#19161ee9")
	shell.border_color=Color("#ac7844")
	shell.set_border_width_all(1)
	shell.set_corner_radius_all(8)
	font=ThemeDB.fallback_font

func present(next_phase: StringName, needle: float, text: String) -> void:
	if next_phase==phase and text==note and absf(needle-hand)<.0017: return
	phase=next_phase
	hand=needle
	note=text
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(font): return
	draw_style_box(shell,Rect2(Vector2.ZERO,size))
	var caption: String
	var ink:=GOLD
	match phase:
		&"dusk":
			caption="Сумерки"
			ink=RUST
		&"night":
			caption="Ночь"
			ink=STEEL
		&"dawn":
			caption="Рассвет"
			ink=Color("#f4c9a1")
		&"defeat":
			caption="Ночь"
			ink=Color("#ff958e")
		_: caption="День"
	draw_circle(FACE,21.0,Color("#100d14"),true,-1.0,true)
	draw_circle(FACE,20.0,Color("#9c714a"),false,1.2,true)
	draw_arc(FACE,16.9,GODOT_ANGLE,GODOT_ANGLE+TAU*.38,14,Color("#c79b61"),1.8,true)
	draw_arc(FACE,16.9,GODOT_ANGLE+TAU*.38,GODOT_ANGLE+TAU*.60,10,Color("#b77558"),1.8,true)
	draw_arc(FACE,16.9,GODOT_ANGLE+TAU*.60,GODOT_ANGLE+TAU,15,Color("#647c9e"),1.8,true)
	for j in 8:
		var ray:=Vector2.from_angle(GODOT_ANGLE+TAU*float(j)/8.0)
		draw_line(FACE+ray*12.7,FACE+ray*14.7,Color("#886545"),1.0,true)
	var ray:=Vector2.from_angle(GODOT_ANGLE+TAU*hand)
	var quarter:=ray.orthogonal()
	arrow[0]=FACE+ray*16.1
	arrow[1]=FACE+ray*1.5+quarter*3.1
	arrow[2]=FACE-ray*5.2
	arrow[3]=FACE+ray*1.5-quarter*3.1
	draw_colored_polygon(arrow,ink)
	draw_circle(FACE,2.4,PALE,true,-1.0,true)
	if phase in [&"night",&"defeat"]:
		draw_circle(Vector2(148,19),6.2,ink,true,-1.0,true)
		draw_circle(Vector2(151.6,16.6),5.4,shell.bg_color,true,-1.0,true)
	else:
		var mark:=Vector2(148,19)
		draw_circle(mark,3.8,ink,true,-1.0,true)
		for j in 6:
			var r:=Vector2.from_angle(float(j)*TAU/6.0)
			draw_line(mark+r*5.6,mark+r*7.9,ink,1.0,true)
	draw_string(font,Vector2(58,25),caption,HORIZONTAL_ALIGNMENT_LEFT,80,18,ink)
	draw_string(font,Vector2(58,44),note,HORIZONTAL_ALIGNMENT_LEFT,109,13,PALE)
