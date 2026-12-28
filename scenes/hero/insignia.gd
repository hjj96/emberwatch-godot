extends RefCounted
const ATLAS = preload("res://assets/oak/hero-kit.svg")
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const T = preload("res://scenes/hero/techniques.gd")
const TINT := [Color("ffb454"),Color("66defd"),Color("ff8373"),Color("73e7ba"),Color("da9eff")]

static func weapon(c:CanvasItem,id:int,center:Vector2,extent:float,tilt:=0.) -> void:
	c.draw_set_transform(center,tilt)
	c.draw_texture_rect_region(ATLAS,Rect2(-extent*.5,-extent*.5,extent,extent),Rect2(id*256,0,256,256))
	c.draw_set_transform(Vector2.ZERO)

static func mark(c:CanvasItem,id:int,center:Vector2,extent:float) -> void:
	var size:=Vector2.ONE*extent
	c.draw_texture_rect_region(ATLAS,Rect2(center-size*.5,size),Rect2(id*160,256,160,160))

static func fill(c:CanvasItem,p:Vector2,value:String,px:int,hue:Color,width:float,align:=HORIZONTAL_ALIGNMENT_LEFT,title:=false) -> void:
	var face:=UI.heading() if title else UI.body()
	while px>12 and face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width: px-=1
	c.draw_string(face,p+Vector2.DOWN*1.35,value,align,width,px,Color("#030b16c0"))
	c.draw_string(face,p,value,align,width,px,hue)

static func string_at(c:CanvasItem,x:float,y:float,width:float,text:String,px:int,hue:Color,title:=false) -> void:
	fill(c,Vector2(x,y),text,px,hue,width,HORIZONTAL_ALIGNMENT_CENTER,title)

static func plain(b:Button) -> void:
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var empty:=StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","disabled","focus"]: b.add_theme_stylebox_override(state,empty)
