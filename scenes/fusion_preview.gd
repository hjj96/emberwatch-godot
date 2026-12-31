extends Control
## Both the draft and the field describe the same directed recipe. The result
## is a journal thumbnail, never a second 3D viewport or a simulated purchase.
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const CARD = preload("res://scenes/experience_card.gd")
const FIELD := Vector2(458,94)
const DRAFT := Vector2(416,54)
var result := 0
var tier := 0
var _installed := 0
var title := ""
var recipe := ""
var art: Texture2D
var _effect := ""
var _stats := ""
var _warning := false
var _language := ""
var _slate := UI.box(Color("#0b1725f6"),Color("#506072"),8)
var _badge := UI.box(UI.INK,UI.LINE,5)

func _init() -> void:
	name="FusionPreview"
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()

func sync(g:Node3D,rig:Dictionary) -> void:
	var intent:Dictionary=g.battle_forge.armed
	var valid:bool=not intent.is_empty() and intent.card is int and intent.target==rig.get("id","") \
		and intent.info.installed==rig.get("forge_id",g.battle_forge.CHASSIS.get(rig.get("type",""),0)) \
		and rig.hp>0 and g.hp>0 and g.siege.phase in ["prep","wave"]
	# Keep the original prompt as the spoken equivalent. A lost target,
	# cancellation or death must immediately give the ordinary hint back.
	if visible!=valid: g.prompt.self_modulate.a=0. if valid else 1.
	if valid: present(g.battle_forge.combat.rules.catalog,intent.info)
	else: hide()

func present(catalog:Dictionary,info:Dictionary) -> void:
	var id:int=info.get("result",0)
	if id==0:
		hide()
		return
	var effect:String=info.get("field_effect",info.effect)
	var stats:String=info.get("stats","")
	var source: int=info.get("installed",RECIPES.PAIRS[id][0])
	if result!=id or _installed!=source or _language!=LANG.current or _warning!=info.warning or _effect!=effect or _stats!=stats:
		_language=LANG.current
		result=id
		_installed=source
		var component:=RECIPES.ingredient(source,id)
		tier=RECIPES.chain(id).size()
		title=catalog[id].name
		recipe="%s  +  %s"%[catalog[source].name,catalog[component].name]
		art=load("res://assets/forge/%d.webp"%id)
		_warning=info.warning
		_effect=effect
		_stats=stats
		accessibility_name="%s → %s. %s. %s"%[recipe,title,LANG.t("УРОВЕНЬ  %d")%tier,_effect]
		if not _stats.is_empty(): accessibility_name+=". "+_stats
		queue_redraw()
	show()

func _line(font:Font,at:Vector2,value:String,px:int,ink:Color,width:float) -> void:
	while px>12 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width: px-=1
	draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,width,px,ink)

func _draw() -> void:
	if not art: return
	var compact:=size==DRAFT
	var tone:Color=CARD.TIER_TONES[tier]
	draw_style_box(_slate,Rect2(Vector2.ZERO,size))
	var center:=Vector2.ONE*size.y*.5
	CARD.glow(self,center,Vector2.ONE*size.y,Color(tone,.31))
	draw_texture_rect(art,Rect2(2,2,size.y-4,size.y-4),false)
	var left:=size.y+6.
	var width:=size.x-left-12.
	var top:=21. if compact else 28.
	draw_line(Vector2(left-9,8),Vector2(left-9,size.y-8),Color(tone,.4),1)
	_line(UI.heading(),Vector2(left,top),title,18 if compact else 22,UI.TEXT,width-70.)
	_badge.border_color=Color(tone,.55)
	draw_style_box(_badge,Rect2(size.x-73,top-16,62,22))
	draw_string(UI.heading(),Vector2(size.x-73,top),LANG.t("УР. %d")%tier,HORIZONTAL_ALIGNMENT_CENTER,62,16,tone)
	_line(UI.body(),Vector2(left,top+(22 if compact else 25)),recipe,15 if compact else 17,tone,width)
	if not compact:
		var details:=_effect
		if not _stats.is_empty():
			details+=" · "+_stats
			if UI.body().get_string_size(details,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x>width:
				details=_effect if _warning else _stats
		_line(UI.body(),Vector2(left,76),details,15,UI.DANGER if _warning else UI.MUTED,width)
