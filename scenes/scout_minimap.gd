extends Control
## Stable north-up sketch of the terrain; only the assigned scouts fill threats.
const MAP_RECT := Rect2(13,40,186,133)
const BG := Color("#18171de4")
const EDGE := Color("#ac7844")
const GOLD := Color("#ffcc8b")
const MUTED := Color("#c1b6ab")
const ALERT := Color("#ff8e72")
var g: Node3D
var survey: Node3D
var sketch: ImageTexture
var domain:=.0
var font: Font

func setup(live:Node3D, source:Node3D) -> void:
	g=live
	survey=source
	name="ScoutMinimap"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left=-238
	offset_right=-26
	offset_top=24
	offset_bottom=227
	font=ThemeDB.fallback_font
	domain=float(g.data.meta.limit)
	if DisplayServer.get_name()!="headless":
		var paper:=Image.create_empty(75,60,false,Image.FORMAT_RGBA8)
		for y in range(paper.get_height()):
			for x in range(paper.get_width()):
				var p:=Vector2(x/74.0,y/59.0)*2.0*domain-Vector2.ONE*domain
				var h:float=g.ground(p)
				var slope:float=absf(h-g.ground(p+Vector2(-1.3,-1.3)))
				var k:=clampf(h/10.0,-.2,1.0)*.20+clampf(slope*.31,.0,.35)
				var base:=Color("#1c2320").lerp(Color("#536249"),k)
				var wet:float=g._surface(p,g.data.wet)
				if wet>.46: base=base.lerp(Color("#3a5153"),minf(.86,wet))
				paper.set_pixel(x,y,base)
		sketch=ImageTexture.create_from_image(paper)
	queue_redraw()

func to_map(world:Vector2) -> Vector2:
	var unit:Vector2=(world/domain*.5+Vector2.ONE*.5).clamp(Vector2.ZERO,Vector2.ONE)
	return MAP_RECT.position+MAP_RECT.size*unit

func _label(text:String, at:Vector2, width:float, font_px:int, color:Color) -> void:
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,width,font_px,color)

func _diamond(at:Vector2, radius:float, tint:Color) -> void:
	draw_colored_polygon(PackedVector2Array([at+Vector2.UP*radius,at+Vector2.RIGHT*radius,at+Vector2.DOWN*radius,at+Vector2.LEFT*radius]),tint)

func _range(centre:Vector2, rad:float) -> void:
	var position:=to_map(centre)
	var size_per_m:=MAP_RECT.size/(domain*2.0)
	# Keep the circle strictly clipped to its playable plot.
	for n in range(32):
		if n%2==1: continue
		var p:=position+Vector2.from_angle(n*TAU/32)*rad*size_per_m
		var q:=position+Vector2.from_angle((n+1)*TAU/32)*rad*size_per_m
		if MAP_RECT.has_point(p) and MAP_RECT.has_point(q): draw_line(p,q,Color("#d3ae7b7a"),.85,true)

func _draw() -> void:
	if not is_instance_valid(g) or not is_instance_valid(survey): return
	var box:=StyleBoxFlat.new()
	box.bg_color=BG
	box.border_color=EDGE
	box.set_corner_radius_all(10)
	box.set_border_width_all(2)
	draw_style_box(box,Rect2(Vector2.ZERO,size))
	_label("ДОЗОР",Vector2(13,25),95,17,GOLD)
	_label("СЕВЕР ↑",Vector2(138,24),65,12,MUTED)
	if sketch: draw_texture_rect(sketch,MAP_RECT,false)
	else: draw_rect(MAP_RECT,Color("#262e27"))
	draw_rect(MAP_RECT,Color("#82725695"),false,1.0)
	for i in [1,2,3]:
		var aim:=MAP_RECT.position+MAP_RECT.size*float(i)*.25
		draw_line(Vector2(aim.x,MAP_RECT.position.y),Vector2(aim.x,MAP_RECT.end.y),Color("#8c89612e"))
		draw_line(Vector2(MAP_RECT.position.x,aim.y),Vector2(MAP_RECT.end.x,aim.y),Color("#8c89612e"))
	var post: int=-1
	if g.journey:
		post=g.journey.clan.post
		# The attack directions are public. Individual tracks still need
		# a tower scout. Show the post separately in case it is off-route.
		for i in g.siege.opening.routes:
			var p: Dictionary=g.data.meta.portals[int(i)]
			var at:=to_map(Vector2(p.x,p.z))
			var toward:=at.direction_to(to_map(Vector2.ZERO))
			draw_colored_polygon(PackedVector2Array([at+toward*6,at-toward*4+toward.orthogonal()*4,at-toward*4-toward.orthogonal()*4]),ALERT)
		if post>=0:
			var p: Dictionary=g.data.meta.portals[post]
			draw_circle(to_map(Vector2(p.x,p.z)),8.0,GOLD,false,1.8,true)
	elif is_instance_valid(g.raid_forest):
		for site in g.raid_forest.gates:
			if not site.is_empty(): draw_circle(to_map(site.start),2.3,Color("#e2b37dc0"),false,1.1,true)
	else:
		for p:Dictionary in g.data.meta.portals:
			draw_circle(to_map(Vector2(p.x,p.z)),3.0,Color("#a2978798"),false,1.15,true)
	_diamond(to_map(Vector2.ZERO),4.5,Color("#e9b470"))
	for r:Dictionary in g.build.records.values():
		if r.type!="watchtower" or r.hp<=0: continue
		var site:=Vector2(r.x,r.z)
		var pin:=to_map(site)
		var hired:bool=survey.scouts.has(r.id)
		if hired: _range(site,float(survey.TIERS[survey.tier(r)-1].look))
		var tile:=Rect2(pin-Vector2.ONE*3.1,Vector2.ONE*6.2)
		if hired: draw_rect(tile,GOLD)
		else: draw_rect(tile,Color("#8c8179"),false,1.15)
	for hit:Dictionary in survey.marks.values():
		var at:=to_map(hit.at)
		draw_circle(at,3.8,Color("#180f12"),true,-1.0,true)
		if hit.heavy: _diamond(at,3.3,ALERT)
		else: draw_circle(at,2.4,ALERT,true,-1.0,true)
	var hero:=to_map(g.position_xz)
	var heading:=Vector2.UP.rotated(-g.yaw)
	draw_colored_polygon(PackedVector2Array([hero+heading*6.0,hero-heading*3.4+heading.orthogonal()*3.8,hero-heading*1.65,hero-heading*3.4-heading.orthogonal()*3.8]),Color("#b9e8dc"))
	var duty:int=survey.scouts.size()
	var status: String="Дозорный не назначен" if duty==0 else ("Целей в поле зрения: %d"%survey.marks.size() if g.siege.phase=="wave" else "На посту: %d · обзор готов"%duty)
	if g.journey and duty==0:
		status="Стрелки · пути врагов" if post<0 else ("Стража · север" if post==0 else "Стража · запад")
	_label(status,Vector2(13,191),186,12,ALERT if not survey.marks.is_empty() else MUTED)
