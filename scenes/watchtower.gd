extends Node3D
## A completed watchtower provides passive vision. Use live building records
## so unfinished blueprints stay inactive.
const TYPE := "watchtower"
const ART = preload("res://scenes/watchtower_art.gd")
const MAP = preload("res://scenes/scout_minimap.gd")
const TIERS := [
	{"wood":5,"stone":2,"look":26.0},
	{"wood":8,"stone":4,"look":42.0},
]
const CAP := 3
const MAX_CONTACTS := 30
const MAX_LOS := 50
const SCAN := .30
var g: Node3D
var minis: Control
var sources: Array[String]=[]
var marks: Dictionary={}
var prototypes: Dictionary={}
var rack: Node3D
var climb: Dictionary={}
var countdown := .0
var static_heights: Dictionary={}

static func tier(row:Dictionary) -> int:
	return clampi(int(row.get("story",1)),1,2)

static func cost(story:int) -> Dictionary:
	var spec: Dictionary=TIERS[clampi(story-1,0,1)]
	return {"wood":spec.wood,"stone":spec.stone}

static func height(row:Dictionary) -> float:
	return ART.height(tier(row))

static func point(row:Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

static func facing(row:Dictionary) -> Vector2:
	return Vector2.UP.rotated(float(row.yaw))

func setup(live:Node3D, ui:bool) -> void:
	g=live
	rack=Node3D.new()
	rack.name="WatchtowerTemplates"
	add_child(rack)
	rack.hide()
	if ui:
		minis=MAP.new()
		g.canvas.add_child(minis)
		minis.setup(g,self)

func model(story:int) -> Node3D:
	if not prototypes.has(story):
		var n:=ART.make(story)
		rack.add_child(n)
		prototypes[story]=n
	return prototypes[story]

func gate(grade:int) -> String:
	if g.siege.phase!="prep": return "Дозорную башню строят между волнами"
	if grade==2 and g.progress.camp_level<2: return "Для башни II нужен костёр II (P)"
	return ""

func cap_reason(own_plan := "") -> String:
	var existing:=0
	for r:Dictionary in g.build.records.values():
		if r.type==TYPE and r.hp>0: existing+=1
	for r:Dictionary in g.build.blueprints.values():
		if r.id!=own_plan and r.type==TYPE: existing+=1
	return "Лимит дозорных башен: %d"%CAP if existing>=CAP else ""

func reason(row:Dictionary) -> String:
	var warning:=gate(tier(row))
	if warning!="": return warning
	var base:=point(row)
	var door:=base+facing(row)*2.12
	var limit:=float(g.data.meta.limit)
	if absf(door.x)>limit-1 or absf(door.y)>limit-1: return "Оставь площадку перед лестницей"
	if g._surface(door,g.data.wet)>.20 or absf(g.ground(base)-g.ground(door))>.36:
		return "Для лестницы нужна сухая ровная площадка"
	if g._blocked(door,door,0.0,.57,"",false): return "Освободи подход к лестнице"
	return ""

func name_for(story:int) -> String:
	return "Дозорная башня %s"%("II" if story==2 else "I")

func _climb_spot(row:Dictionary, top:bool) -> Vector2:
	return point(row)+facing(row)*(.56 if top else 1.99)

func _deck_y(row:Dictionary) -> float:
	return g.ground(point(row))+height(row)

func _row(id:String) -> Dictionary:
	var r:Dictionary=g.build.records.get(id,{})
	return r if r.get("type","")==TYPE and r.get("hp",0)>0 else {}

func _close_by() -> Dictionary:
	var player:Vector2=g.position_xz
	var floor:String=g.floor_id
	var on_roof:=_row(floor)
	if not on_roof.is_empty(): return on_roof
	if g.air>.42: return {}
	var best:Dictionary={}
	for r:Dictionary in g.build.nearby(player):
		if r.type!=TYPE or r.hp<=0: continue
		if player.distance_squared_to(_climb_spot(r,false))<1.37*1.37: best=r; break
	return best

func hint() -> String:
	if g.hp<=0: return ""
	if not climb.is_empty(): return "Деревянная лестница"
	var r:=_close_by()
	if r.is_empty(): return ""
	var grade:=tier(r)
	var meters := int(TIERS[grade-1].look)
	return "%s · F %s · Обзор %d %s"%[name_for(grade),"спуститься" if r.id==g.floor_id else "подняться",meters,g.UI.form(meters,"метр","метра","метров")]

func use_ladder() -> bool:
	if not climb.is_empty(): return true
	var r:=_close_by()
	if r.is_empty() or g.hp<=0: return false
	if g.attack_at>g.now or not g.field_stones.windup.is_empty():
		g._say("Дождись окончания замаха")
		return true
	var down: bool=r.id==g.floor_id
	var entry:=_climb_spot(r,false)
	if down and g._blocked(entry,entry,0.0,.42,"",false):
		g._say("Подход к лестнице перекрыт")
		return true
	var pos:Vector2=g.position_xz
	climb={"id":r.id,"start":pos,"from_y":g.ground(pos)+g.air,"down":down,"t":.0,"duration":height(r)/2.75+.48}
	g.jump_buffer=0
	g.lift_velocity=0
	g.pace=Vector2.ZERO
	g.floor_id=""
	return true

func climb_step(dt:float) -> bool:
	if climb.is_empty(): return false
	var r:=_row(climb.id)
	if r.is_empty() or g.hp<=0:
		climb.clear()
		g.floor_id=""
		return false
	climb.t=float(climb.t)+dt
	var t:=clampf(float(climb.t)/float(climb.duration),0,1)
	var enter:=_climb_spot(r,false)
	var deck:=_climb_spot(r,true)
	var ladder_low:=point(r)+facing(r)*1.69
	var ladder_high:=point(r)+facing(r)*1.20
	var pos:=Vector2.ZERO
	var y:=.0
	var up:=not bool(climb.down)
	if t<.14:
		var approach:=smoothstep(.0,.14,t)
		var first:=ladder_low if up else ladder_high
		pos=Vector2(climb.start).lerp(first,approach)
		y=lerpf(float(climb.from_y),g.ground(enter) if up else _deck_y(r),approach)
	elif t<.84:
		var lift:=smoothstep(.14,.84,t)
		if not up: lift=1.0-lift
		pos=ladder_low.lerp(ladder_high,lift)
		y=lerpf(g.ground(enter),_deck_y(r),lift)
	else:
		var exit:=smoothstep(.84,1.0,t)
		pos=(ladder_high if up else ladder_low).lerp(deck if up else enter,exit)
		y=_deck_y(r) if up else g.ground(enter)
	g.position_xz=pos
	g.air=maxf(.0,y-g.ground(pos))
	g.pace=Vector2.ZERO
	g.lift_velocity=0
	if t>=1:
		g.floor_id=r.id if up else ""
		climb.clear()
		g.events.append({"kind":"watchtower_ladder","tower":r.id,"up":up,"height":y})
	return true

func platform(at:Vector2, from_y:float, to_y:float, floor:String) -> Array:
	for r:Dictionary in g.build.nearby(at):
		if r.type!=TYPE or r.hp<=0: continue
		var d:Vector2=(at-point(r)).rotated(-float(r.yaw))
		if absf(d.x)>.95 or absf(d.y)>.94: continue
		var y:=_deck_y(r)
		if floor==r.id or (from_y>=y-.01 and to_y<=y+.01 and to_y<=from_y):
			return [r.id,y]
	return []

func decorate_climb() -> void:
	if climb.is_empty(): return
	var r:=_row(climb.id)
	if r.is_empty(): return
	var keep:=facing(r)
	var towards:=atan2(keep.x,keep.y)
	g.actor.rotation.y=towards
	g.actor.rotation.z=0.0
	var t:=float(climb.t)*10.8
	for key in ["HandL","HandR","FootL","FootR"]:
		if not g.motion_keys.has(key): continue
		var joint:Node3D=g.motion_keys[key][0]
		var beat:=sin(t+(PI if key.ends_with("R") else 0)+(.9 if key.begins_with("Foot") else 0))
		joint.position.y+=beat*(.17 if key.begins_with("Hand") else .13)
		joint.position.z-=.16 if key.begins_with("Hand") else .05

func _terrain_visible(a:Vector3,b:Vector3) -> bool:
	var range2d:=Vector2(a.x-b.x,a.z-b.z).length()
	var back:=maxi(2,ceili(range2d/.86))
	var north:Vector2=Vector2(a.x,a.z)
	var south:Vector2=Vector2(b.x,b.z)
	for i in range(1,back):
		var t:=float(i)/float(back)
		var sample:=a.lerp(b,t)
		var pt:=Vector2(sample.x,sample.z)
		var floor:float=g.ground(pt)
		if sample.y<=floor+.13: return false
		var tile:=Vector2i((pt/5.0).floor())
		for r:Array in g.buckets.get(tile,[]):
			if r[6]!=null and int(g.resources[r[6]].hp)<=0: continue
			if g._gap(pt,r)>float(r[4])+.19: continue
			var anchor:=Vector2(r[0],r[1])
			var h:=float(r[5])
			if h>=90.0:
				if not static_heights.has(anchor):
					var label:=str(r[7]).to_lower()
					static_heights[anchor]=4.85 if "tree" in label or "spruce" in label or "oak" in label else 2.45
				h=static_heights[anchor]
			if sample.y<g.ground(anchor)+h: return false
	for r:Dictionary in g.build.along(north,south):
		if r.type==TYPE or r.hp<=0 or g.build.is_passable(r): continue
		var s:Array=g.build.shape(r)
		if g.build._gap_line(north,south,Vector2(s[0],s[1]),Vector2(s[2],s[3]))>float(s[4])+.10: continue
		var mid:=point(r)
		var t:=clampf((mid-north).dot(south-north)/maxf(.001,north.distance_squared_to(south)),0,1)
		var sight:=lerpf(a.y,b.y,t)
		var base:float=r.get("mount_y",r.get("bottom",g.ground(mid)))
		if sight>base-.1 and sight<base+minf(float(s[5]),2.35): return false
	return true

func scan() -> void:
	marks.clear()
	sources.clear()
	if g.siege.phase!="wave": return
	for r:Dictionary in g.build.records.values():
		if r.type!=TYPE or r.hp<=0: continue
		var id:String=r.id
		sources.append(id)
		var centre:=point(r)
		var range_max:float=TIERS[tier(r)-1].look
		var origins:=Vector3(centre.x,_deck_y(r)+1.61,centre.y)
		var candidates:Array[Dictionary]=[]
		for f:Dictionary in g.siege.enemies:
			if int(f.hp)<=0 or centre.distance_squared_to(f.at)>range_max*range_max: continue
			var p:Vector2=f.at
			candidates.append({"foe":f,"priority":p.length_squared()+.17*centre.distance_squared_to(p)})
		candidates.sort_custom(func(a:Dictionary,b:Dictionary): return a.priority<b.priority)
		for i in mini(MAX_LOS,candidates.size()):
			var f:Dictionary=candidates[i].foe
			var p:Vector2=f.at
			if not _terrain_visible(origins,Vector3(p.x,g.ground(p)+float(f.get("lift",0))+.92,p.y)): continue
			if marks.has(f.id):
				marks[f.id].observers.append(id)
			elif marks.size()<MAX_CONTACTS:
				marks[f.id]={"at":p,"observers":[id],"heavy":f.get("family","")=="champion"}

func tick(dt:float) -> void:
	# Invalidate on collapse or trial reset immediately, even between scans.
	for id in sources:
		if g.siege.phase!="wave" or _row(id).is_empty():
			countdown=0
			break
	countdown-=dt
	if countdown<=0:
		countdown=SCAN
		scan()
		if is_instance_valid(minis): minis.queue_redraw()
