extends Node3D
## Orthogonal 2m grid; elevation is the top of a storey, not a local terrain offset.
const HEIGHT := 1.89
const STAIR_MODEL_HEIGHT := 1.84
const KITS := {"frame":[220,2,1,"Опора"],"edge_wall":[220,2,2,"Стена этажа"],"deck":[166,2,1,"Помост"],"stairs":[112,1,0,"Лестница"]}
const DIR := [Vector2(0,-1),Vector2(1,0),Vector2(0,1),Vector2(-1,0)]
var game: Node3D
var builder: Node3D
var datum := 0.0
var story := 1
var slots := {}
var _local_slots := {}
var _local_count := -1

func clear_slots() -> void:
	slots.clear()
	_local_count=-1

func _around(at: Vector2) -> Array:
	if _local_count!=slots.size():
		_local_slots.clear()
		for row in slots.values():
			var center:=point(row)
			var lo:=builder._tile(center-Vector2.ONE*3.0) as Vector2i
			var hi:=builder._tile(center+Vector2.ONE*3.0) as Vector2i
			for y in range(lo.y,hi.y+1):
				for x in range(lo.x,hi.x+1):
					var tile:=Vector2i(x,y)
					if not _local_slots.has(tile): _local_slots[tile]=[]
					_local_slots[tile].append(row)
		_local_count=slots.size()
	return _local_slots.get(builder._tile(at),[])
var models := {}

func setup(g: Node3D,b: Node3D) -> void:
	game=g
	builder=b
	datum=g.ground(Vector2.ZERO)
	var stash: Node3D=load("res://assets/storey-v430.glb").instantiate()
	add_child(stash)
	stash.hide()
	for key in KITS:
		models[key]=stash.find_child("Storey_"+("wall" if key=="edge_wall" else key),true,false)

func snap(kind: String,p: Vector2,turn: int) -> Dictionary:
	var angle := posmod(turn,4)
	var shift := Vector2.ZERO if kind!="edge_wall" else Vector2(0,1) if angle%2==0 else Vector2(1,0)
	var at := ((p-shift)/2+Vector2(.5,.5)).floor()*2+shift
	return {"type":kind,"x":at.x,"z":at.y,"yaw":angle*PI*.5,"turn":angle,"story":story}

func point(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

func key(kind: String,p: Vector2,level: int,axis := 0) -> String:
	return "%s:%d:%d:%d:%d"%[kind,level,roundi(p.x),roundi(p.y),axis%2 if kind=="edge_wall" else 0]

func _has(kind: String,p: Vector2,level: int,axis := 0) -> bool:
	return slots.has(key(kind,p,level,axis))

func _corner(c: Vector2,level: int) -> bool:
	for dx in [-1,1]:
		for dz in [-1,1]:
			if _has("frame",c+Vector2(dx,dz),level): return true
	return false

func layout(row: Dictionary) -> Dictionary:
	var kind: String=row.type
	var level: int=row.story
	var at := point(row)
	var axis: int=row.turn%2
	var top := datum+level*HEIGHT
	var bottom := top-HEIGHT
	if kind=="deck":
		var frame := _has("frame",at,level)
		var xx := _has("edge_wall",at+Vector2.DOWN,level,0) and _has("edge_wall",at+Vector2.UP,level,0)
		var zz := _has("edge_wall",at+Vector2.RIGHT,level,1) and _has("edge_wall",at+Vector2.LEFT,level,1)
		return {"bottom":top,"top":top} if frame or xx or zz else {}
	if kind=="stairs":
		var dir: Vector2=DIR[row.turn]
		var deck: Dictionary=slots.get(key("deck",at+dir*2,level),{})
		var lower: Dictionary=slots.get(key("deck",at-dir*2,level-1),{})
		if _has("deck",at,level) or deck.is_empty() or (level>1 and lower.is_empty()): return {}
		bottom=game.ground(at-dir) if level==1 else float(lower.top)
		if top-bottom<.35 or top-bottom>2.18: return {}
		return {"top":top,"bottom":bottom,"landing":deck.id,"lower":lower.get("id","")}
	if level>1 and not _has(kind,at,level-1,axis):
		var tangent := Vector2.RIGHT if axis==0 else Vector2.DOWN
		if kind=="frame" or not (_corner(at-tangent,level-1) and _corner(at+tangent,level-1)): return {}
	return {"top":top,"bottom":bottom}

func reason(row: Dictionary, needs_resources := true, ignore_reach := false) -> String:
	var kind: String=row.type
	var at := point(row)
	var level: int=row.story
	var restoring: bool=game.creator and game.creator.restoring_layout
	if at.length_squared()>14.0*14.0 and (not is_instance_valid(game.raid_forest) or not game.raid_forest.extension_allowed(at)):
		return "Здесь заканчивается участок для расширения форта"
	if not restoring and not ignore_reach and at.distance_to(game.position_xz)>8.5: return "Подойди ближе к месту стройки"
	if game.siege.phase!="prep": return "Форт строится между волнами"
	if game.progress.camp_level<level+1: return "Сначала улучши костёр до уровня %d (P)"%(level+1)
	var bill: Array=KITS[kind]
	if needs_resources and not builder._affords({"wood":bill[1],"stone":bill[2]}): return "Мало материалов в сундуке"
	if _has(kind,at,level,row.turn) or (kind=="deck" and _has("stairs",at,level)): return "Место занято"
	var geometry := layout(row)
	if kind=="stairs" and not geometry.is_empty() and (builder.mounts.has_rig(geometry.landing) or builder.mounts.has_rig(geometry.lower)): return "Перенеси орудие: тут выход с лестницы"
	if geometry.is_empty(): return "Нужны две площадки для лестницы" if kind=="stairs" and level==2 else "Нужна опора или площадка"
	if geometry.bottom<=datum+.08:
		var rad := .25 if kind=="edge_wall" else .87
		var tangent := (Vector2.RIGHT if row.turn%2==0 else Vector2.DOWN) if kind=="edge_wall" else Vector2.ZERO
		var a := at-tangent
		var b := at+tangent
		var camp: Dictionary=game.data.meta.camp
		if builder._point_gap(Vector2(camp.x,camp.z),a,b)<3+rad: return "Оставь место вокруг костра"
		for prop in [game.data.meta.chest,game.data.meta.workbench]:
			if builder._point_gap(Vector2(prop.x,prop.z),a,b)<.8+rad: return "Оставь место у верстака и сундука"
		var obstruction: String=builder.harvest_obstruction(a,b,rad)
		if obstruction!="": return obstruction
		for prop in game.data.solids:
			if prop[6]!=null: continue
			if at.distance_squared_to(Vector2(prop[0],prop[1]))>144 and at.distance_squared_to(Vector2(prop[2],prop[3]))>144: continue
			if builder._gap_line(a,b,Vector2(prop[0],prop[1]),Vector2(prop[2],prop[3]))<rad+float(prop[4])+.10: return "Здесь уже стоит объект карты"
		for other in builder.records.values():
			if other.hp<=0 or KITS.has(other.type): continue
			var shape: Array=builder.shape(other)
			if builder._gap_line(a,b,Vector2(shape[0],shape[1]),Vector2(shape[2],shape[3]))<rad+float(shape[4])+.10: return "Мешает нижняя постройка"
		var feet := [at,a,b]
		if kind=="frame":
			for dx in [-.77,.77]:
				for dz in [-.77,.77]: feet.append(at+Vector2(dx,dz))
		for q in feet:
			if absf(game.ground(q)-datum)>.31 or game._surface(q,game.data.wet)>.20: return "Нужен ровный сухой фундамент"
	if restoring: return ""
	var merged:=row.merged(geometry)
	if _body(merged,game.position_xz,game.position_xz,game.ground(game.position_xz)+game.air,.35): return "Отойди от детали"
	if game.crew.local_player:
		var buddy: Vector2=game.crew.at
		if _body(merged,buddy,buddy,game.ground(buddy),.35): return "Второй игрок стоит на месте стройки"
	if kind in ["deck","stairs"] and at.distance_to(game.position_xz)<1.02:
		var y: float=game.ground(game.position_xz)+game.air
		var plank: float=geometry.top if kind=="deck" else geometry.bottom+.3
		if y<plank+.16 and y+1.39>plank-.17: return "Отойди от детали"
	return ""

func place(row: Dictionary) -> String:
	var why := reason(row)
	if why!="":
		game._say(why)
		return ""
	return complete(row,true)

func complete(row: Dictionary, spend_stock: bool) -> String:
	var geometry := layout(row)
	if geometry.is_empty(): return ""
	row.merge(geometry)
	var spec: Array=KITS[row.type]
	var id := "build-%d"%builder.sequence
	builder.sequence+=1
	row.merge({"id":id,"hp":spec[0],"max_hp":spec[0],"ammo":0})
	var model: Node3D=models[row.type].duplicate(0)
	add_child(model)
	pose(model,row)
	row.node=model
	builder.records[id]=row
	slots[key(row.type,point(row),row.story,row.turn)]=row
	if spend_stock: builder._apply_cost({"wood":spec[1],"stone":spec[2]})
	game.events.append({"kind":"fortPlace","target":id,"type":row.type,"story":row.story,"top":row.top})
	game._say("%s, этаж %d"%[spec[3],row.story])
	return id

func pose(model: Node3D,row: Dictionary) -> void:
	var shape := layout(row)
	var fallback: float= datum+(row.story-1)*HEIGHT
	model.position=Vector3(row.x,shape.get("top" if row.type=="deck" else "bottom",fallback+(HEIGHT if row.type=="deck" else 0)),row.z)
	model.rotation.y=-row.yaw
	if row.type=="stairs":
		model.scale.y=(float(shape.get("top",fallback+HEIGHT))-model.position.y)/STAIR_MODEL_HEIGHT

func collapse() -> void:
	# Rebuild from ground upwards. At each height, bearing pieces precede slabs
	# and stairs, so alternative proofs remain valid after loss of one support.
	clear_slots()
	for level in [1,2]:
		for kind in ["frame","edge_wall","deck","stairs"]:
			for row in builder.records.values():
				if row.type!=kind or row.story!=level or row.hp<=0: continue
				var shape := layout(row)
				if shape.is_empty():
					row.hp=0
					game.siege._collapse_model(row)
					game.events.append({"kind":"fortCollapse","target":row.id,"story":row.story})
					continue
				slots[key(row.type,point(row),row.story,row.turn)]=row
	builder.mounts.collapse()

func surface(row: Dictionary,at: Vector2) -> float:
	var p := at-point(row)
	if row.type=="deck":
		return row.top if maxf(absf(p.x),absf(p.y))<=1.006 else -INF
	if row.type=="stairs":
		var dir: Vector2=DIR[row.turn]
		var along := p.dot(dir)
		if absf(along)<=1.006 and absf(p.cross(dir))<=.77:
			return lerpf(row.bottom,row.top,clampf((along+1)*.5,0,1))
	return -INF

func contact(at: Vector2,before: float,predicted: float,grounded: bool,previous: String) -> Array:
	var row_match := ""
	var best := -INF
	for row in _around(at):
		var y := surface(row,at)
		if y==-INF: continue
		if grounded and absf(y-before)<=.27:
			if previous==row.id: return [row.id,y]
			if row_match=="" or absf(y-before)<absf(best-before):
				row_match=row.id
				best=y
		elif row_match=="" or absf(before-best)>.27 or not grounded:
			if predicted<=before and y<=before+.06 and y>=predicted-.035 and y>best:
				row_match=row.id
				best=y
	return [row_match,best]

func ceiling(at: Vector2,before: float,target: float) -> float:
	if target<=before: return target
	for row in _around(at):
		if row.type=="deck" and surface(row,at)>-INF:
			var cap := float(row.top)-.17-1.39
			if before<=cap+.03 and cap<target: target=maxf(before,cap)
	return target

func _body(row: Dictionary,from: Vector2,to: Vector2,y: float,radius: float,body_height := 1.39) -> bool:
	if y>=float(row.top)-.03 or y+body_height<=float(row.bottom)+.06 or to.distance_squared_to(point(row))>5.2: return false
	var p:=point(row)
	if row.type=="frame":
		for dx in [-.78,.78]:
			for dz in [-.78,.78]:
				var foot := p+Vector2(dx,dz)
				if to.distance_to(foot)<radius+.16 and to.distance_to(foot)<=from.distance_to(foot)+.0001: return true
	elif row.type=="edge_wall":
		var line := Vector2.RIGHT if row.turn%2==0 else Vector2.DOWN
		var gap: float=builder._point_gap(to,p-line,p+line)
		if gap<radius+.19 and gap<=float(builder._point_gap(from,p-line,p+line))+.0001: return true
	return false

func blocking(from: Vector2,to: Vector2,y: float,radius: float,body_height := 1.39) -> bool:
	for row in (_around(to) if 1.006+radius<=3.0 else slots.values()):
		if _body(row,from,to,y,radius,body_height): return true
		if row.type!="deck" or y>=float(row.top)-.045 or y+body_height<=float(row.top)-.145: continue
		var p := point(row)
		var threshold := 1.006+radius
		var origin := maxf(absf(from.x-p.x),absf(from.y-p.y))
		var next := maxf(absf(to.x-p.x),absf(to.y-p.y))
		if next>=threshold or next>=origin-.000001 or origin<threshold-.04: continue
		var stair_seam := false
		for stair in _around(from):
			if stair.type=="stairs" and stair.landing==row.id and absf(surface(stair,from)-y)<.29 and float(row.top)-y<.59: stair_seam=true
		if not stair_seam: return true
	return false
