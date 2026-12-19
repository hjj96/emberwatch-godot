extends Node3D
## Ground opening for Normal. One validation path is shared by the chalk,
## ghost and the click, and failed actions never spend resources.

const NAMES := {"fence":"Забор","wall":"Каменная стена","turret":"Баллиста","catapult":"Катапульта","cannon":"Тяжёлая пушка","spikes":"Шипы","gustplate":"Вихревая плита","gate":"Ворота","parapet":"Парапет","snare":"Колючий ковёр","stoneBasket":"Корзина","watchtower":"Дозорная башня","rollstone":"Валун","salute":"Салют Вальхаллы","waspJarl":"Осиный ярл","thunderKettle":"Громовой котёл"}
const SPECS := {"fence":[100,.15,1.05,2],"wall":[220,.27,1.89,1],"turret":[140,.92,100.0,1],"catapult":[146,1.04,100.0,1],"cannon":[230,1.10,100.0,1],"spikes":[80,.82,0.0,1],"gustplate":[82,.83,0.0,1],"rollstone":[126,.79,1.55,1],"stoneBasket":[72,.63,.58,1],"watchtower":[185,1.23,4.1,1],"salute":[160,1.04,1.87,1],"waspJarl":[154,.89,2.18,1],"thunderKettle":[210,1.26,2.17,1]}
const MATERIALS := ["wood","stone","shard"]
var game: Node3D
var db: Dictionary
var map_data: Dictionary
var items: Dictionary
var records := {}
var blueprints := {}
var blueprint_sequence := 1
var blueprint_retry := 0.0
const BLUEPRINT_RANGE := 2.6
const BLUEPRINT_CAP := 24
const BILL_KEYS := ["wood","stone","shard","coins"]
const BILL_NAMES := {"wood":"дерево","stone":"камень","shard":"осколки","coins":"монеты"}
var plan_paint := StandardMaterial3D.new()
# Each query cell holds all record centers within 3m of its bounds.
# Rebuilt on topology edits; HP and gate state remain live in the dictionaries.
const CELL := 5.0
const QUERY_PAD := 3.0
var _nearby := {}
var _center_tiles := {}
var _ranks := {}
var _indexed_size := -1

func invalidate_index() -> void:
	_indexed_size=-1

func _tile(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x/CELL),floori(at.y/CELL))

func _refresh_index() -> void:
	if _indexed_size==records.size(): return
	_nearby.clear()
	_center_tiles.clear()
	_ranks.clear()
	var i:=0
	for row in records.values():
		var at:=_at(row)
		_ranks[row.id]=i
		i+=1
		var cell:=_tile(at)
		if not _center_tiles.has(cell): _center_tiles[cell]=[]
		_center_tiles[cell].append(row)
		var lo:=_tile(at-Vector2.ONE*QUERY_PAD)
		var hi:=_tile(at+Vector2.ONE*QUERY_PAD)
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var tile:=Vector2i(x,y)
				if not _nearby.has(tile): _nearby[tile]=[]
				_nearby[tile].append(row)
	_indexed_size=records.size()

func nearby(at: Vector2) -> Array:
	_refresh_index()
	return _nearby.get(_tile(at),[])

func along(from: Vector2,to: Vector2) -> Array:
	_refresh_index()
	# 1.9m center corridor in projectile_clear, and <=1m half-length
	# plus <=1.10m collider radius in the ground LOS check.
	var lo:=_tile(from.min(to)-Vector2.ONE*QUERY_PAD)
	var hi:=_tile(from.max(to)+Vector2.ONE*QUERY_PAD)
	# If the ray AABB covers more cells than there are populated tiles,
	# the original ordered list is already the cheaper broad phase.
	if (hi.x-lo.x+1)*(hi.y-lo.y+1)>=_center_tiles.size(): return records.values()
	var found: Array=[]
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			found.append_array(_center_tiles.get(Vector2i(x,y),[]))
	found.sort_custom(func(a,b): return _ranks[a.id]<_ranks[b.id])
	return found
var models := {}
var sequence := 1
var selected := ""
var rotation_index := 0
var cursor := Vector2.ZERO
var last_hint := ""
var overlay := MeshInstance3D.new()
var ghost: Node3D
var ghost_key := ""
var last_grid := ""
var ghost_paint := -1
var valid_paint := StandardMaterial3D.new()
var invalid_paint := StandardMaterial3D.new()
var boardwalk := {}
var storeys: Node3D
var mounts: Node
var upgrades: Node
var traps: Dictionary
var boulder_spec: Dictionary
var boulder_ammo := {}
var field_data: Dictionary
var field_model: Node3D

const SALUTE=preload("res://scenes/valhalla_salute.gd")
var great:Node3D
const WASP=preload("res://scenes/wasp_jarl.gd")
const THUNDER=preload("res://scenes/thunder_kettle.gd")
var kettle:Node3D
const ALTERNATES:={"cannon":"thunderKettle","thunderKettle":"cannon","catapult":"waspJarl","waspJarl":"catapult"}
var hive:Node3D
func variant_tip() -> String:
	return "Shift+R / Y · Вариант: "+str(NAMES[ALTERNATES[selected]]) if ALTERNATES.has(selected) else ""

func switch_variant() -> bool:
	if not ALTERNATES.has(selected): return false
	choose(ALTERNATES[selected])
	last_grid=""
	return true

func host_variant(event:InputEvent,devices:PackedInt32Array) -> bool:
	if not (event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_Y): return false
	if devices.is_empty() or event.device!=devices[0] or game.crew.local_player: return false
	return switch_variant()

const WATCHTOWER=preload("res://scenes/watchtower.gd")

func setup(session: Node3D) -> void:
	game = session
	db = JSON.parse_string(FileAccess.get_file_as_string("res://data/live-build.json"))
	map_data = db.maps[game.map_id]
	items = game.data.meta.players.host.items.duplicate()
	for coords in map_data.boardwalk:
		boardwalk[Vector2i(coords[0],coords[1])] = true
	var stash: Node3D = load("res://assets/live-kits.glb").instantiate()
	add_child(stash)
	stash.hide()
	for id in ["fence","wall","turret"]:
		models[id] = stash.find_child("Kit_"+id,true,false)
	var heavy: Node3D = load("res://assets/artillery-v430.glb").instantiate()
	add_child(heavy)
	heavy.hide()
	for id in ["turret","catapult","cannon"]:
		models[id]=heavy.find_child("Artillery_"+id,true,false)
		items[id]=0
	items.slingstones=0
	traps=JSON.parse_string(FileAccess.get_file_as_string("res://data/traps-v430.json")).specs
	var trap_stash: Node3D=load("res://assets/traps-v430.glb").instantiate()
	add_child(trap_stash)
	trap_stash.hide()
	for id in traps:
		models[id]=trap_stash.find_child("Trap_"+id,true,false)
		items[id]=0
		for prefix in ["TrapTeeth","TrapRails","TrapHalo","TrapFunnel"]:
			var v: Node3D=models[id].find_child(prefix+"*",true,false)
			if v: v.hide()
	boulder_spec=JSON.parse_string(FileAccess.get_file_as_string("res://data/boulder-v430.json"))
	var boulder: Node3D=load("res://assets/boulder-v430.glb").instantiate()
	add_child(boulder)
	boulder.hide()
	models.rollstone=boulder.find_child("RollModel",true,false)
	for branch in ["base","power","control"]:
		boulder_ammo[branch]=boulder.find_child("RollAmmo_"+branch,true,false)
	items.rollstone=0
	items.watchtower=0
	items[SALUTE.KIND]=0
	great=SALUTE.new()
	add_child(great)
	great.setup(self,game)
	var gallery:=Node3D.new()
	add_child(gallery)
	gallery.hide()
	var salute:Node3D=preload("res://scenes/valhalla_salute_art.gd").new().make()
	gallery.add_child(salute)
	models[SALUTE.KIND]=salute
	hive=WASP.new()
	add_child(hive)
	hive.setup(self,game)
	var hive_model:=preload("res://scenes/wasp_jarl_art.gd").new().make()
	gallery.add_child(hive_model)
	models[WASP.KIND]=hive_model
	items[WASP.KIND]=0
	kettle=THUNDER.new()
	add_child(kettle)
	kettle.setup(self,game)
	var kettle_model:=preload("res://scenes/thunder_kettle_art.gd").new().make()
	gallery.add_child(kettle_model)
	models[THUNDER.KIND]=kettle_model
	items[THUNDER.KIND]=0
	field_data=JSON.parse_string(FileAccess.get_file_as_string("res://data/field-stones-v430.json"))
	var field: Node3D=load("res://assets/field-stones-v430.glb").instantiate()
	add_child(field)
	field.hide()
	field_model=field.find_child("FieldStone*",true,false)
	models.stoneBasket=field.find_child("FieldBasket*",true,false)
	items.stoneBasket=0
	upgrades=preload("res://scenes/rig_upgrades.gd").new()
	upgrades.setup(self,game)
	add_child(upgrades)
	for id in ["turret","catapult","cannon"]:
		upgrades.set_visual({"node":models[id]})
	mounts=preload("res://scenes/mounts.gd").new()
	mounts.g=game
	mounts.b=self
	add_child(mounts)
	add_child(overlay)
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for pair in [[valid_paint,Color(.42,.93,.70,.42)],[invalid_paint,Color(1.0,.37,.31,.44)]]:
		var paint: StandardMaterial3D = pair[0]
		paint.albedo_color=pair[1]
		paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.no_depth_test=false
	storeys=preload("res://scenes/storeys.gd").new()
	add_child(storeys)
	storeys.setup(game,self)
	plan_paint.albedo_color=Color("#68d0f9")
	plan_paint.albedo_color.a=.30
	plan_paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	plan_paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	hide_selection()

func hide_selection() -> void:
	selected=""
	overlay.hide()
	if is_instance_valid(ghost): ghost.hide()

func choose(key: String) -> void:
	selected=key if (SPECS.has(key) or storeys.KITS.has(key)) else ""
	if selected=="": hide_selection()
	last_grid=""

func rotate_piece() -> void:
	rotation_index=(rotation_index+1)%4
	last_grid=""

func is_panel(type: String) -> bool:
	return type in ["wall","fence","edge_wall","gate","parapet"]

func _at(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

func _point(raw: Dictionary) -> Vector2:
	return Vector2(raw.x,raw.z)

func snap(type: String, p: Vector2, turns: int) -> Dictionary:
	if storeys.KITS.has(type): return storeys.snap(type,p,turns)
	var quarter := posmod(turns,2 if is_panel(type) else 4)
	var shift := Vector2(1,0) if is_panel(type) and quarter==0 else Vector2(0,1) if is_panel(type) else Vector2.ZERO
	var raw := (p-shift)/2+Vector2(.5,.5)
	var at := Vector2(floorf(raw.x),floorf(raw.y))*2+shift
	var row:Dictionary={"type":type,"x":at.x,"z":at.y,"yaw":float(-1 if quarter==3 else quarter)*PI*.5}
	if type==WATCHTOWER.TYPE: row.story=storeys.story
	return row

func is_passable(row: Dictionary) -> bool:
	return (row.type=="rollstone" and game.siege and int(row.get("rolled_wave",-1))==int(game.siege.wave)) or traps.has(row.type) or row.type in ["snare","stoneBasket"] or (row.type=="gate" and row.get("open",false))

func shape(row: Dictionary) -> Array:
	var p := _at(row)
	var q: Vector2 = Vector2.ZERO
	if is_panel(row.type):
		q = Vector2.RIGHT if absf(cos(row.yaw))>=absf(sin(row.yaw)) else Vector2.DOWN
	if storeys.KITS.has(row.type):
		return [p.x-q.x,p.y-q.y,p.x+q.x,p.y+q.y,.21 if row.type=="edge_wall" else .92,2.0]
	if row.type==WATCHTOWER.TYPE: return [p.x,p.y,p.x,p.y,1.23,WATCHTOWER.height(row)]
	var spec: Array = SPECS.get(row.type,{"gate":[155,.26,1.89],"parapet":[105,.16,.85],"snare":[72,.82,0.0],"stoneBasket":[72,.55,.72],"rollstone":[126,.78,1.53]}.get(row.type,[100,.5,1.0]))
	return [p.x-q.x,p.y-q.y,p.x+q.x,p.y+q.y,spec[1],spec[2]]

func _gap_line(a: Vector2,b: Vector2,c: Vector2,d: Vector2) -> float:
	if a==b: return _point_gap(a,c,d)
	if c==d: return _point_gap(c,a,b)
	if Geometry2D.segment_intersects_segment(a,b,c,d)!=null: return 0
	return minf(minf(_point_gap(a,c,d),_point_gap(b,c,d)),minf(_point_gap(c,a,b),_point_gap(d,a,b)))

func _point_gap(p: Vector2,a: Vector2,b: Vector2) -> float:
	if a==b: return p.distance_to(a)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))

func harvest_obstruction(a: Vector2,b: Vector2,radius: float) -> String:
	# The 5m solid buckets keep a dense forest out of the preview hot loop.
	# Every live resource has a matching solid ID, stumps do not block plans.
	var lo:=_tile(Vector2(minf(a.x,b.x),minf(a.y,b.y))-Vector2.ONE*(radius+1.02))
	var hi:=_tile(Vector2(maxf(a.x,b.x),maxf(a.y,b.y))+Vector2.ONE*(radius+1.02))
	var checked:Dictionary={}
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			for solid: Array in game.buckets.get(Vector2i(x,y),[]):
				if solid[6]==null: continue
				var id: String=solid[6]
				if checked.has(id): continue
				checked[id]=true
				var resource:Dictionary=game.resources.get(id,{})
				if resource.is_empty() or resource.hp<=0: continue
				var tree: bool=resource.type=="tree"
				if _point_gap(_point(resource),a,b)>=radius+(.78 if tree else .95): continue
				if resource.get("clearing",false): return "Сруби ель, чтобы расчистить место"
				return "Сначала убери дерево или камень"
	return ""

func _placement(row: Dictionary, except := "", needs_kit := true, for_crew := false, ignore_reach := false, own_plan := "") -> String:
	var type := str(row.type)
	var restoring: bool=game.creator and game.creator.restoring_layout
	if game.creator:
		if game.siege.phase!="prep": return "В Creator строй между испытаниями"
		if records.size()>=game.creator.LIMIT: return "Предел: 144 детали"
	if storeys.KITS.has(type): return storeys.reason(row,needs_kit,ignore_reach)
	if not SPECS.has(type): return "Неизвестный чертёж"
	if type==THUNDER.KIND:
		if game.siege.phase!="prep":return "Только между волнами"
		if not game.creator and game.progress.camp_level<3:return "Нужен костёр уровня 3 (P)"
	if type==WASP.KIND:
		if game.siege.phase!="prep": return "Улей строится между волнами"
		if not game.creator and game.progress.camp_level<mounts.level(WASP.BASE): return "Нужен костёр уровня %d (P)"%mounts.level(WASP.BASE)
	if type==SALUTE.KIND and game.siege.phase!="prep": return "Салют строится между волнами"
	if type==WATCHTOWER.TYPE:
		var reason: String=game.watchtower.reason(row)
		if reason!="": return reason
	if mounts.RIGS.has(type):
		if game.progress.camp_level<mounts.level(type): return "Нужен костёр уровня %d (P)"%mounts.level(type)
		if row.get("planned_mount",mounts.enabled): return mounts.reason(row,mounts.deck(row),needs_kit,ignore_reach)
	if traps.has(type):
		if game.progress.camp_level<int(traps[type].camp): return "Нужен костёр уровня %d (P)"%int(traps[type].camp)
		if game.siege.phase!="prep": return "Ловушки ставятся между волнами"
	if type=="stoneBasket":
		var restriction := basket_reason(own_plan)
		if restriction!="": return restriction
	if type=="rollstone":
		var restriction := boulder_reason()
		if restriction!="": return restriction
	var p := _at(row)
	var s := shape(row)
	var a := Vector2(s[0],s[1])
	var b := Vector2(s[2],s[3])
	var radius: float = s[4]
	var limit: float = game.data.meta.limit
	if needs_kit and not game.creator and int(items[type])<=0: return "Сначала сделай комплект у верстака (F)"
	if absf(p.x)>limit-2 or absf(p.y)>limit-2: return "Слишком близко к краю карты"
	if not restoring and not ignore_reach and p.distance_to(game.crew.at if for_crew else game.position_xz)>12.0: return "Подойди ближе"
	if game.map_id=="frontier":
		if game._surface(p,game.data.wet)>.25 or boardwalk.has(Vector2i(p)): return "Оставь ручей и мост свободными"
		if _point_gap(_point(db.tower),a,b)<1.76+radius: return "Оставь место вокруг башни"
		for v in db.village:
			if _gap_line(a,b,_point(v.a),_point(v.b))<radius+float(v.radius)+.25: return "Оставь место у форта викингов"
		for v in db.gallery:
			if _point_gap(_point(v),a,b)<radius+1: return "Оставь галерею свободной"
	for key in ["camp","chest","workbench"]:
		var minimum := 3.0 if key=="camp" else 1.45
		if _point_gap(_point(game.data.meta[key]),a,b)<minimum+radius: return "Оставь место у костра, верстака и сундука"
	if _point_gap(_point(db.ruin),a,b)<float(db.ruin.radius)+radius: return "Оставь руины в покое"
	for f in map_data.finds:
		if _point_gap(Vector2(f[0],f[1]),a,b)<.86+radius: return "Здесь старый тайник"
	for portal in game.data.meta.portals:
		if _point_gap(_point(portal),a,b)<4.3+radius: return "Слишком близко к порталу"
	for anchor in db.landmarks:
		if _point_gap(_point(anchor),a,b)<float(anchor.radius)+radius+.11: return "Оставь место у путевого камня"
	for other in records.values():
		if other.id==except or other.hp<=0 or other.has("mount") or (storeys.KITS.has(other.type) and other.bottom>storeys.datum+.1) or p.distance_to(_at(other))>3.5: continue
		if is_panel(type) and is_panel(other.type):
			if _at(other)==p: return "Эта грань уже занята"
		else:
			var o := shape(other)
			if _gap_line(a,b,Vector2(o[0],o[1]),Vector2(o[2],o[3]))<radius+float(o[4])+.14: return "Мешает другая постройка"
	var obstruction:=harvest_obstruction(a,b,radius)
	if obstruction!="": return obstruction
	if not restoring and _point_gap(game.position_xz,a,b)<radius+.48: return "Отойди от места постройки"
	var partner: Node3D = game.companion
	if not restoring and is_instance_valid(partner) and _point_gap(game.crew.at if for_crew else Vector2(partner.position.x,partner.position.z),a,b)<radius+.48:
		return "Напарник стоит на месте стройки"
	var spacing := radius if mounts.RIGS.has(type) or type in [WATCHTOWER.TYPE,SALUTE.KIND,WASP.KIND,THUNDER.KIND] else .28
	var heights: Array = []
	for v in [a,b,p,p+Vector2.RIGHT*spacing,p+Vector2.LEFT*spacing,p+Vector2.UP*spacing,p+Vector2.DOWN*spacing]:
		heights.append(game.ground(v))
	if heights.max()-heights.min()>(.52 if mounts.RIGS.has(type) else .65): return "Слишком крутой склон"
	return ""

func _apply_cost(cost: Dictionary) -> void:
	if game.creator: return
	for key in MATERIALS:
		game.stock[key]-=int(cost.get(key,0))

func _affords(cost: Dictionary) -> bool:
	if game.creator: return true
	for key in MATERIALS:
		if int(game.stock[key])<int(cost.get(key,0)): return false
	return true

func boulder_reason() -> String:
	if game.siege.phase!="prep": return "Валун готовят и ставят между волнами"
	var required: int=boulder_spec.warfront.camp if game.fort_test else boulder_spec.normal.camp
	if game.progress.camp_level<required: return "Для валуна нужен костёр %d уровня"%required
	if not game.creator and not game.fort_test:
		var count:=0
		for row in records.values():
			if row.type=="rollstone" and row.hp>0: count+=1
		if count>=int(boulder_spec.normal.cap): return "Не больше двух валунов на форт"
	return ""

func draw_basket(row: Dictionary) -> void:
	for i in range(int(field_data.basketCapacity)):
		var slot: Node3D=row.node.find_child("BasketSlot%d*"%i,true,false)
		if slot: slot.visible=i<int(row.ammo)

func basket_reason(own_plan := "") -> String:
	if game.siege.phase!="prep": return "Корзины ставят между волнами"
	var count:=0
	for row in records.values():
		if row.type=="stoneBasket" and row.hp>0: count+=1
	for id in blueprints:
		if id!=own_plan and blueprints[id].type=="stoneBasket": count+=1
	if count>=int(field_data.maxBaskets): return "Не больше четырёх корзин на форт"
	return ""

func price(type: String, story := 0) -> Dictionary:
	if type==THUNDER.KIND:return THUNDER.COST
	if type==WASP.KIND: return WASP.COST
	if type==SALUTE.KIND: return SALUTE.COST
	if type==WATCHTOWER.TYPE: return WATCHTOWER.cost(storeys.story if story==0 else story)
	if type=="stoneBasket": return field_data.basketCost
	if type=="rollstone":
		return boulder_spec.warfront.cost if game.fort_test else boulder_spec.normal.late if game.siege.wave>=4 else boulder_spec.normal.initial
	if traps.has(type): return traps[type].cost
	return mounts.INFO[type].cost if mounts.INFO.has(type) else map_data.prices[type]

func craft(type: String) -> bool:
	if type==WATCHTOWER.TYPE: return false
	if not SPECS.has(type): return false
	if game.creator:
		game._say("Комплекты уже доступны. ЛКМ — поставить")
		return false
	if game.position_xz.distance_to(_point(game.data.meta.workbench))>4.5:
		game._say("Подойди к верстаку")
		return false
	if type=="stoneBasket":
		var restriction:=basket_reason()
		if restriction!="":
			game._say(restriction)
			return false
	if type=="rollstone":
		var restriction:=boulder_reason()
		if restriction!="":
			game._say(restriction)
			return false
	var level: int=3 if type==THUNDER.KIND else traps[type].camp if traps.has(type) else mounts.level(WASP.BASE if type==WASP.KIND else type)
	if traps.has(type) and game.siege.phase!="prep":
		game._say("Ловушки готовятся между волнами")
		return false
	if game.progress.camp_level<level:
		game._say("Нужен костёр уровня %d (P)"%level)
		return false
	var cost: Dictionary = price(type)
	if int(cost.get("coins",0))>int(game.progress.coins):
		game._say("Не хватает монет")
		return false
	if not _affords(cost):
		game._say("В сундуке мало материалов")
		return false
	_apply_cost(cost)
	game.progress.coins-=int(cost.get("coins",0))
	items[type]+=int(SPECS[type][3])
	game.events.append({"kind":"craft","item":type})
	game._say("Комплект готов: "+NAMES[type])
	last_grid=""
	return true

func place(type: String, p: Vector2, turns: int) -> String:
	var row := snap(type,p,turns)
	if storeys.KITS.has(type): return storeys.place(row)
	var reason:=_creator_ground_reason(row) if game.creator else _placement(row)
	if reason!="":
		game._say(reason)
		return ""
	return _finish_ground(row,not game.creator)

func _creator_ground_reason(row:Dictionary) -> String:
	if row.type==WATCHTOWER.TYPE:
		var cap: String=game.watchtower.cap_reason()
		if cap!="": return cap
	return _placement(row)

func _finish_ground(row: Dictionary, spend_kit: bool) -> String:
	var type := str(row.type)
	if not is_instance_valid(template_for(row)): return ""
	var id := "build-%d"%sequence
	sequence+=1
	row.merge({"id":id,"hp":int(SPECS[type][0]),"max_hp":int(SPECS[type][0]),"ammo":6 if type=="turret" else mounts.INFO[type].start if mounts.INFO.has(type) else 0})
	if row.get("planned_mount",mounts.enabled) and mounts.RIGS.has(type):
		var seat: Dictionary=mounts.deck(row)
		row.mount=seat.id
		row.mount_y=seat.top
	row.node=_create_model(row)
	if type=="stoneBasket":
		row.ammo=int(field_data.basketBuildStock)
		draw_basket(row)
	records[id]=row
	if spend_kit: items[type]-=1
	game.events.append({"kind":"place","type":type,"id":id,"x":row.x,"z":row.z,"mount":row.get("mount","")})
	game._say("Построено: "+NAMES[type])
	last_grid=""
	return id

func fortify(id: String) -> bool:
	var original: Dictionary = records.get(id,{})
	if original.is_empty() or original.type!="fence" or original.hp<=0 or _at(original).distance_to(game.position_xz)>3.5:
		game._say("Подойди к своему забору")
		return false
	var use_kit := int(items.wall)>0
	var cost: Dictionary = map_data.reinforce
	if not use_kit and not _affords(cost):
		game._say("Для усиления нужно 2 дерева и 2 камня")
		return false
	var row := original.duplicate()
	row.type="wall"
	var reason := _placement(row,id,false)
	if reason!="":
		game._say(reason)
		return false
	if not is_instance_valid(models.get("wall")): return false
	if use_kit and not game.creator: items.wall-=1
	else: _apply_cost(cost)
	original.node.hide()
	original.node.queue_free()
	row.hp=220
	row.max_hp=220
	row.node=_create_model(row)
	records[id]=row
	invalidate_index()
	game.events.append({"kind":"fortify","type":"wall","id":id,"hp":220})
	game._say("Каменная стена готова")
	last_grid=""
	return true

func template_for(row:Dictionary) -> Node3D:
	if row.type==WATCHTOWER.TYPE: return game.watchtower.model(WATCHTOWER.tier(row))
	if storeys.KITS.has(row.type): return storeys.models.get(row.type)
	return models.get(row.type)

func _create_model(row: Dictionary) -> Node3D:
	var node: Node3D = template_for(row).duplicate(0)
	add_child(node)
	node.position = Vector3(row.x,mounts.datum(row),row.z)
	node.rotation.y = -float(row.yaw)
	return node

func blocking(from: Vector2,to: Vector2,height: float,pad: float,escape: bool) -> bool:
	if storeys.blocking(from,to,game.ground(from)+height,pad,1.39 if escape else .06): return true
	# Dynamic colliders never exceed this radius in live character calls.
	var local: Array=nearby(to) if .58+pad<=QUERY_PAD else records.values()
	for row in local:
		if row.has("mount"):
			if row.hp<=0 or to.distance_to(_at(row))>=.58+pad: continue
			var foot: float=game.ground(from)+height
			if foot>=float(row.mount_y)-.24 and foot<float(row.mount_y)+1.48 and to.distance_to(_at(row))<=from.distance_to(_at(row))+.0001: return true
			continue
		if is_passable(row) or storeys.KITS.has(row.type) or row.hp<=0 or to.distance_squared_to(_at(row))>9: continue
		var s := shape(row)
		if row.type=="parapet":
			var y: float=game.ground(from)+height
			if y<float(row.bottom)-.20 or y>=float(row.top): continue
		elif height>=float(s[5]): continue
		var a := Vector2(s[0],s[1])
		var b := Vector2(s[2],s[3])
		var gap := _point_gap(to,a,b)
		if gap<float(s[4])+pad and (not escape or gap<=_point_gap(from,a,b)+.0001): return true
	return false

func nearest_fence() -> String:
	var near := 3.5
	var id := ""
	for row in records.values():
		var d: float = _at(row).distance_to(game.position_xz)
		if row.type=="fence" and row.hp>0 and d<=near:
			id=row.id
			near=d
	return id

func aim_point(pixel := Vector2.INF) -> Vector2:
	var cam: Camera3D = game.cam
	var center: Vector2=game.aim_pixel() if not pixel.is_finite() else pixel
	var from := cam.project_ray_origin(center)
	var ray := cam.project_ray_normal(center)
	if game.tactical_siege():
		var result:=Vector2(from.x,from.z)
		var mount_mode: bool=mounts.enabled and mounts.RIGS.has(selected)
		var storey_plane: float=storeys.datum+(storeys.story-(0 if mount_mode else 1))*storeys.HEIGHT
		for i in range(3):
			var surface: float=game.ground(result)
			if storeys.KITS.has(selected) or mount_mode: surface=maxf(surface,storey_plane)
			var world:=from+ray*((surface-from.y)/ray.y)
			result=Vector2(world.x,world.z)
		return result
	var reach := 22.0
	for i in range(1,90):
		var length := i*.25
		var v := from+ray*length
		var ground_y: float=game.ground(Vector2(v.x,v.z))
		var mount_mode: bool=mounts.enabled and mounts.RIGS.has(selected)
		var storey_plane: float=storeys.datum+(storeys.story-(0 if mount_mode else 1))*storeys.HEIGHT
		if (storeys.KITS.has(selected) or mount_mode) and from.y>storey_plane+.2:
			ground_y=maxf(ground_y,storey_plane)
		if v.y<=ground_y:
			reach=length
			break
	var world := from+ray*reach
	var p := Vector2(world.x,world.z)
	# Look across the clearing to aim farther; horizontal views still
	# provide a reachable pointer rather than a ghost at the horizon.
	if p.distance_to(game.position_xz)<1.8:
		p=game.position_xz+Vector2(0,-3.2).rotated(-game.yaw)
	return p

func confirm() -> bool:
	if selected=="": return false
	if game.creator:
		place(selected,aim_point(),rotation_index)
	else:
		stake_blueprint(selected,aim_point(),rotation_index)
	return true

func _line(mesh: ImmediateMesh,a: Vector2,b: Vector2) -> void:
	var mounted: bool=mounts.enabled and mounts.RIGS.has(selected)
	var raised: bool=storeys.KITS.has(selected) or mounted
	var y: float=storeys.datum+(storeys.story-(0 if mounted else 1))*storeys.HEIGHT+.045
	mesh.surface_add_vertex(Vector3(a.x,y if raised else game.ground(a)+.045,a.y))
	mesh.surface_add_vertex(Vector3(b.x,y if raised else game.ground(b)+.045,b.y))

func preview() -> void:
	if selected=="": return
	cursor=aim_point()
	var row := snap(selected,cursor,rotation_index)
	last_hint=_creator_ground_reason(row) if game.creator else _blueprint_reason(row)
	var key:=selected+"/"+str(row.get("story",0)) if selected==WATCHTOWER.TYPE else selected
	if not is_instance_valid(ghost) or ghost_key!=key:
		if is_instance_valid(ghost): ghost.queue_free()
		var template: Node3D=template_for(row)
		ghost=template.duplicate(0)
		add_child(ghost)
		ghost_key=key
		ghost_paint=-1
		for child in ghost.find_children("*","MeshInstance3D",true,false):
			child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.position=Vector3(row.x,game.ground(_at(row)),row.z)
	ghost.rotation.y=-float(row.yaw)
	var mounted: bool=mounts.enabled and mounts.RIGS.has(selected)
	if mounted: ghost.position.y=storeys.datum+storeys.story*storeys.HEIGHT
	if storeys.KITS.has(selected): storeys.pose(ghost,row)
	ghost.show()
	var valid := last_hint==""
	if ghost_paint!=int(valid):
		ghost_paint=int(valid)
		for child in ghost.find_children("*","MeshInstance3D",true,false):
			child.material_override=valid_paint if valid else invalid_paint
	var hash_key := "%s/%s/%s/%s/%s/%s/%s/%s" % [selected,row.x,row.z,row.yaw,valid,game.events.size(),floori(game.position_xz.x),floori(game.position_xz.y)] + str(storeys.story)+str(mounted)
	if hash_key==last_grid: return
	last_grid=hash_key
	var p := _at(row)
	var span := 4
	var grid := ImmediateMesh.new()
	var chalk := StandardMaterial3D.new()
	chalk.albedo_color=Color("#ecd5a2")
	chalk.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	grid.surface_begin(Mesh.PRIMITIVE_LINES,chalk)
	var cell := (p/2.0).floor()*2.0
	for x in range(-span,span+1,2):
		for z in range(-span,span,1):
			_line(grid,cell+Vector2(x,z),cell+Vector2(x,z+1))
	for z in range(-span,span+1,2):
		for x in range(-span,span,1):
			_line(grid,cell+Vector2(x,z),cell+Vector2(x+1,z))
	grid.surface_end()
	for allowed in [true,false]:
		var begun := false
		for x in range(-4,5,2):
			for z in range(-4,5,2):
				var slot := snap(selected,p+Vector2(x,z),rotation_index)
				if mounted and mounts.deck(slot).is_empty(): continue
				if ((_placement(slot) if game.creator else _blueprint_reason(slot))=="")!=allowed: continue
				if not begun:
					grid.surface_begin(Mesh.PRIMITIVE_LINES,valid_paint if allowed else invalid_paint)
					begun=true
				var at := _at(slot)
				if is_panel(selected):
					var axis := Vector2.RIGHT if absf(cos(slot.yaw))>=absf(sin(slot.yaw)) else Vector2.DOWN
					_line(grid,at-axis*.38,at+axis*.38)
				else:
					for signs in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
						var corner: Vector2 = at+signs*.35
						_line(grid,corner,corner-Vector2(signs.x,0)*.20)
						_line(grid,corner,corner-Vector2(0,signs.y)*.20)
		if begun: grid.surface_end()
	if selected==SALUTE.KIND and valid:
		var axis:=Vector2.UP.rotated(float(row.yaw))
		var side:=axis.orthogonal()
		grid.surface_begin(Mesh.PRIMITIVE_LINES,chalk)
		for distance:float in SALUTE.RANGE:
			var mark:=p+axis*distance
			_line(grid,mark-side*.67-axis*.26,mark+axis*.27)
			_line(grid,mark+axis*.27,mark+side*.67-axis*.26)
		grid.surface_end()
	if selected=="rollstone" and valid:
		var paint := StandardMaterial3D.new()
		paint.albedo_color=Color("#f5d399")
		paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		var facing:=Vector2.UP.rotated(float(row.yaw))
		var drawn:=false
		var old:=p
		for i in range(1,64):
			var at:=p+facing*i*.22
			if game.siege.roller.obstruction(old,at,.77)!="": break
			if i%4==0:
				if not drawn:
					grid.surface_begin(Mesh.PRIMITIVE_LINES,paint)
					drawn=true
				_line(grid,at-facing*.07,at+facing*.16)
			old=at
		if drawn: grid.surface_end()
	overlay.mesh=grid
	overlay.show()

# A draft reserves a footprint, not materials or a collider. Built pieces
# still go through the same construction helpers used by the Creator.
func _draft_is_mounted(row: Dictionary) -> bool:
	return mounts.RIGS.has(row.type) and row.get("planned_mount",mounts.enabled)

func _draft_level(row: Dictionary) -> int:
	return int(row.get("mount_story",storeys.story)) if _draft_is_mounted(row) else int(row.get("story",1))

func _draft_label(row: Dictionary) -> String:
	if row.type==WATCHTOWER.TYPE: return game.watchtower.name_for(WATCHTOWER.tier(row))
	return str(storeys.KITS[row.type][3]) if storeys.KITS.has(row.type) else str(NAMES.get(row.type,row.type))

func blueprint_bill(type: String, story := 0) -> Dictionary:
	if storeys.KITS.has(type):
		var bill: Array=storeys.KITS[type]
		return {"wood":bill[1],"stone":bill[2]}
	return price(type,story).duplicate()

func blueprint_bill_label(cost: Dictionary) -> String:
	var bits := PackedStringArray()
	for key in BILL_KEYS:
		var n := int(cost.get(key,0))
		if n>0: bits.append("%s %d"%[BILL_NAMES[key],n])
	return " · ".join(bits)

func _blueprint_reason(row: Dictionary, own_id := "", finishing := false) -> String:
	if own_id=="" and blueprints.size()>=BLUEPRINT_CAP: return "Сначала закончи другие чертежи (предел 24)"
	if row.type==WATCHTOWER.TYPE:
		var cap: String=game.watchtower.cap_reason(own_id)
		if cap!="": return cap
	var reason := _placement(row,"",false,false,finishing,own_id)
	if reason!="": return reason
	var mounted := _draft_is_mounted(row)
	var level := _draft_level(row)
	var s := shape(row)
	var a := Vector2(s[0],s[1])
	var b := Vector2(s[2],s[3])
	for id in blueprints:
		if id==own_id: continue
		var other: Dictionary=blueprints[id]
		var other_mounted := _draft_is_mounted(other)
		if _at(row).distance_squared_to(_at(other))>16.0 or level!=_draft_level(other) or mounted!=other_mounted: continue
		if mounted:
			if _at(row)==_at(other): return "Место на помосте занято чертежом"
			continue
		if storeys.KITS.has(row.type) and storeys.KITS.has(other.type):
			if _at(row)==_at(other) and (row.type==other.type or (row.type in ["deck","stairs"] and other.type in ["deck","stairs"])):
				return "Место уже занято чертежом"
			continue
		if is_panel(row.type) and is_panel(other.type):
			if _at(row)==_at(other): return "Эта грань уже занята чертежом"
			continue
		var o := shape(other)
		if _gap_line(a,b,Vector2(o[0],o[1]),Vector2(o[2],o[3]))<float(s[4])+float(o[4])+.14:
			return "Мешает другой чертёж"
	if not mounted and not storeys.KITS.has(row.type):
		for tile in [_tile(a),_tile(b),_tile(_at(row))]:
			for block: Array in game.buckets.get(tile,[]):
				if block[6]!=null: continue
				if _gap_line(a,b,Vector2(block[0],block[1]),Vector2(block[2],block[3]))<float(s[4])+float(block[4])+.08:
					return "Здесь уже стоит объект карты"
	return ""

func stake_blueprint(type: String, p: Vector2, turns: int) -> String:
	var row := snap(type,p,turns)
	row.planned_mount=mounts.enabled and mounts.RIGS.has(type)
	if row.planned_mount: row.mount_story=storeys.story
	var reason := _blueprint_reason(row)
	if reason!="":
		game._say(reason)
		return ""
	var template: Node3D=template_for(row)
	if not is_instance_valid(template): return ""
	var id := "plan-%d"%blueprint_sequence
	blueprint_sequence+=1
	var node: Node3D=template.duplicate(0)
	add_child(node)
	node.position=Vector3(row.x,game.ground(_at(row)),row.z)
	node.rotation.y=-float(row.yaw)
	if row.planned_mount: node.position.y=float(mounts.deck(row).top)
	if storeys.KITS.has(type): storeys.pose(node,row)
	var paint := plan_paint.duplicate() as StandardMaterial3D
	var bounds: AABB=AABB(Vector3.ZERO,Vector3.ZERO)
	for child: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		child.material_override=paint
		if child.is_visible_in_tree() and child.mesh:
			bounds=bounds.merge((node.global_transform.affine_inverse()*child.global_transform)*child.get_aabb())
	var label := Label3D.new()
	label.name="BlueprintReadout"
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.007
	label.font_size=28
	label.outline_size=8
	label.modulate=Color("#def8ff")
	node.add_child(label)
	label.position.y=maxf(.8,bounds.end.y)+.23
	label.visibility_range_end=13.0
	row.merge({"id":id,"cost":blueprint_bill(type,int(row.get("story",0))),"paid":{},"node":node,"label":label,"paint":paint})
	blueprints[id]=row
	_update_blueprint(row)
	game.events.append({"kind":"blueprint","id":id,"type":type})
	game._say("Чертёж: "+_draft_label(row)+" · Подойди и добавь материалы (E)")
	last_grid=""
	return id

func blueprint_remaining(id: String) -> Dictionary:
	var row: Dictionary=blueprints.get(id,{})
	var rest := {}
	if row.is_empty(): return rest
	for key in BILL_KEYS:
		var n := int(row.cost.get(key,0))-int(row.paid.get(key,0))
		if n>0: rest[key]=n
	return rest

func _update_blueprint(row: Dictionary) -> void:
	var rest := blueprint_bill_label(blueprint_remaining(row.id))
	var added := 0
	var total := 0
	for key in BILL_KEYS:
		added+=int(row.paid.get(key,0))
		total+=int(row.cost.get(key,0))
	var ratio := clampf(float(added)/maxf(1.0,float(total)),0,1)
	var tint := Color("#68d0f9").lerp(Color("#b1efbc"),ratio)
	tint.a=lerpf(.30,.61,ratio)
	row.paint.albedo_color=tint
	if row.type in [SALUTE.KIND,WASP.KIND,THUNDER.KIND]:
		# The coloured runners arrive before the horn fittings; the rest stays ghosted.
		for spec in [["Runners",.34],["Horns",.83]]:
			var piece:MeshInstance3D=row.node.get_node_or_null(spec[0])
			if piece and ratio>=spec[1]: piece.material_override=null
	row.label.text="%s  %d/%d\n%s"%[_draft_label(row),added,total,rest if rest!="" else "Материалы собраны"]

func _complete_blueprint(id: String) -> bool:
	var row: Dictionary=blueprints.get(id,{})
	if row.is_empty() or not blueprint_remaining(id).is_empty(): return false
	var reason := _blueprint_reason(row,id,true)
	row.blocked=reason
	if reason!="": return false
	# Keep placement data only. Material or node references must not leak
	# into saved records, the repair system, or enemy topology.
	var piece := {}
	for key in ["type","x","z","yaw","story","turn","planned_mount","mount_story"]:
		if row.has(key): piece[key]=row[key]
	var built: String=storeys.complete(piece,false) if storeys.KITS.has(piece.type) else _finish_ground(piece,false)
	if built=="": return false
	blueprints.erase(id)
	row.node.hide()
	row.node.queue_free()
	game.events.append({"kind":"blueprintComplete","id":id,"built":built})
	return true

func contribute_blueprint(id: String, inventory: Dictionary, maximum: int=1, for_crew: bool=false) -> int:
	var row: Dictionary=blueprints.get(id,{})
	if row.is_empty() or maximum<=0: return 0
	var count := 0
	var rest := blueprint_remaining(id)
	for key in BILL_KEYS:
		if key=="coins" and (for_crew or int(rest.get("wood",0))+int(rest.get("stone",0))+int(rest.get("shard",0))>count): continue
		var available: int=int(game.progress.coins) if key=="coins" else int(inventory.get(key,0))
		var add := mini(maximum-count,mini(available,int(rest.get(key,0))))
		if add<=0: continue
		if key=="coins": game.progress.coins-=add
		else: inventory[key]-=add
		row.paid[key]=int(row.paid.get(key,0))+add
		count+=add
	if count>0:
		game.events.append({"kind":"blueprintSupply","id":id,"units":count,"crew":for_crew})
		_update_blueprint(row)
	_complete_blueprint(id)
	return count

func _nearest_blueprint(at: Vector2) -> Dictionary:
	var best := BLUEPRINT_RANGE*BLUEPRINT_RANGE
	var match_row := {}
	for row: Dictionary in blueprints.values():
		var dist := _at(row).distance_squared_to(at)
		if dist>best: continue
		best=dist
		match_row=row
	return match_row

func blueprint_hint(at: Vector2) -> String:
	var row := _nearest_blueprint(at)
	if row.is_empty(): return ""
	var rest := blueprint_bill_label(blueprint_remaining(row.id))
	if rest=="": return "%s · %s"%[_draft_label(row),row.get("blocked","Готово")]
	return "E · Добавить: %s · Нужно: %s · Del отменить"%[_draft_label(row),rest]

func blueprint_action(at: Vector2, inventory: Dictionary) -> bool:
	var row := _nearest_blueprint(at)
	if row.is_empty(): return false
	if contribute_blueprint(row.id,inventory)==0 and blueprints.has(row.id):
		var why: String=row.get("blocked","")
		game._say(why if why!="" else "Нет подходящих материалов")
	return true

func cancel_near_blueprint(at: Vector2) -> bool:
	var row := _nearest_blueprint(at)
	if row.is_empty(): return false
	for key in MATERIALS:
		game.stock[key]+=int(row.paid.get(key,0))
	game.progress.coins+=int(row.paid.get("coins",0))
	blueprints.erase(row.id)
	row.node.hide()
	row.node.queue_free()
	last_grid=""
	game.events.append({"kind":"blueprintCancel","id":row.id})
	game._say("Чертёж снят · Внесённое возвращено в сундук")
	return true

func _process(dt: float) -> void:
	if blueprints.is_empty(): return
	blueprint_retry+=dt
	if blueprint_retry<.25: return
	blueprint_retry=0.0
	for id in blueprints.keys():
		_complete_blueprint(id)

func _serviceable(kind: String) -> Dictionary:
	var best := 3.5
	var match_row := {}
	for row in records.values():
		if row.hp<=0 or (not mounts.RIGS.has(row.type) if kind=="bolt" else row.hp>=row.max_hp): continue
		if row.has("mount") and absf(game.ground(game.position_xz)+game.air-float(row.mount_y))>.79: continue
		var distance := _at(row).distance_to(game.position_xz)
		if distance<=best:
			match_row=row
			best=distance
	return match_row

func _rig_capacity(rig: Dictionary) -> int:
	return 24 if rig.type=="turret" else int(upgrades.profile(rig.type,rig.get("branch","")).capacity)

func _rig_supply(rig: Dictionary) -> String:
	return "bolts" if rig.type=="turret" else "slingstones"

func _load_rig(rig: Dictionary, for_crew := false) -> bool:
	var cap:=_rig_capacity(rig)
	var supply:=_rig_supply(rig)
	var count:=mini(cap-int(rig.ammo),int(items[supply]))
	if count<=0: return false
	rig.ammo+=count
	items[supply]-=count
	game.events.append({"kind":"reloaded","target":rig.id,"count":count,"crew":for_crew})
	game._say("%s: %d / %d"%[NAMES[rig.type],rig.ammo,cap])
	return true

func bolts_action() -> bool:
	var rig := _serviceable("bolt")
	if game.creator and not rig.is_empty():
		rig.ammo=_rig_capacity(rig)
		game._say("Орудие заряжено")
		return true
	if not rig.is_empty():
		if _load_rig(rig): return true
		if rig.type!="turret":
			game._say("У верстака нажми T с выбранной пушкой или катапультой")
			return false
		if int(rig.ammo)>=_rig_capacity(rig):
			game._say("Баллиста уже заряжена")
			return false
	if _point(game.data.meta.workbench).distance_to(game.position_xz)>3.5:
		game._say("T — сделать 12 болтов у верстака, зарядить у баллисты")
		return false
	if mounts.INFO.has(selected):
		var stones := {"stone":1}
		if game.progress.camp_level<2 or not _affords(stones): return false
		_apply_cost(stones)
		items.slingstones+=4
		game._say("Готово: 4 заряда. У орудия нажми T")
		return true
	var cost: Dictionary=game.siege.campaign.bolts
	if not _affords(cost):
		game._say("Нужны %d дерева и %d камня"%[cost.wood,cost.stone])
		return false
	_apply_cost(cost)
	items.bolts+=12
	game._say("Готово: 12 болтов. У баллисты нажми T")
	game.events.append({"kind":"craftBolts","count":12,"cost":cost})
	return true

func _rebuildable(row: Dictionary) -> bool:
	return row.hp<=0 and row.type in ["wall","fence"] and not row.has("mount") and is_instance_valid(row.get("node"))

func _repair_target() -> Dictionary:
	var live := _serviceable("repair")
	if game.creator or game.siege.phase!="prep": return live
	var best := _at(live).distance_to(game.position_xz) if not live.is_empty() else 3.51
	var target := live
	var elevation:float=game.ground(game.position_xz)+game.air
	for row in along(game.position_xz,game.position_xz):
		if not _rebuildable(row): continue
		var point:=_at(row)
		if absf(elevation-game.ground(point))>1.0: continue
		var distance:=point.distance_to(game.position_xz)
		if distance<best and distance<=3.5:
			target=row
			best=distance
	return target

func _rebuild_cost(row: Dictionary) -> Dictionary:
	return {"wood":1,"stone":2} if row.type=="wall" else {"wood":2,"stone":0}

func repair_hint() -> String:
	var row:=_repair_target()
	if row.is_empty(): return ""
	if _rebuildable(row):
		var cost:=_rebuild_cost(row)
		return "J · Закрыть пролом: %d дерева / %d камня%s"%[cost.wood,cost.stone,"" if _affords(cost) else " · Не хватает материалов"]
	return "J · Починить: %s (%d / %d)"%[NAMES.get(row.type,"постройка"),row.hp,row.max_hp]

func _rebuild_panel(row: Dictionary, for_crew := false) -> bool:
	var reason:=_placement(row,row.id,false,for_crew)
	if reason!="":
		game._say(reason)
		return false
	var cost:=_rebuild_cost(row)
	if not _affords(cost):
		game._say("Чтобы закрыть пролом: %d дерева / %d камня"%[cost.wood,cost.stone])
		return false
	var model:=_create_model(row)
	if not is_instance_valid(model): return false
	var old: Node3D=row.node
	old.hide()
	old.queue_free()
	row.node=model
	row.hp=int(row.max_hp)
	_apply_cost(cost)
	game.events.append({"kind":"rebuildBreach","id":row.id,"hp":row.hp,"cost":cost,"crew":for_crew})
	game._chips(_at(row),"wood" if row.type=="fence" else "stone")
	game._say("Пролом закрыт")
	last_grid=""
	return true

func repair_action() -> bool:
	var row := _repair_target()
	if row.is_empty():
		game._say("Подойди к повреждённой постройке")
		return false
	return _repair_row(row)

func _crew_service_target(reload: bool) -> Dictionary:
	if game.creator or game.siege.phase not in ["prep","wave"] or not game.crew.local_player or game.crew.hp<=0: return {}
	if not reload and game.siege.phase!="prep": return {}
	var at: Vector2=game.crew.at
	var floor_y: float=game.ground(at)
	var reach:=3.51
	var closest: Dictionary={}
	for row in nearby(at):
		if row.has("mount"): continue
		if reload:
			if row.type not in mounts.RIGS or row.hp<=0 or int(row.ammo)>=_rig_capacity(row): continue
		else:
			if row.type not in ["wall","fence","gate"] or row.hp>=row.max_hp: continue
			if row.hp<=0 and not _rebuildable(row): continue
		var point:=_at(row)
		var dist:=at.distance_to(point)
		var bottom: float=game.ground(point)
		if dist>=reach or absf(floor_y-bottom)>.85: continue
		if not game.siege.projectile_clear(Vector3(at.x,floor_y+.68,at.y),Vector3(point.x,bottom+.68,point.y),row.id): continue
		closest=row
		reach=dist
	return closest

func _crew_service_choice() -> Dictionary:
	var repair:=_crew_service_target(false)
	var reload:=_crew_service_target(true)
	if reload.is_empty(): return repair
	if repair.is_empty(): return reload
	var at: Vector2=game.crew.at
	return reload if at.distance_squared_to(_at(reload))<at.distance_squared_to(_at(repair)) else repair

func crew_service_hint() -> String:
	var row:=_crew_service_choice()
	if row.is_empty(): return ""
	if row.type in mounts.RIGS:
		var supply:=_rig_supply(row)
		if int(items[supply])<=0:
			return " · Нет болтов в запасе" if supply=="bolts" else " · Нет зарядов в запасе"
		return " · / или X: зарядить (%d / %d)" % [row.ammo,_rig_capacity(row)]
	var label: String="закрыть пролом" if _rebuildable(row) else "чинить %s" % NAMES.get(row.type,"стену").to_lower()
	var cost:=_rebuild_cost(row) if _rebuildable(row) else _panel_repair_cost(row)
	if not _affords(cost) and (_rebuildable(row) or int(items.repair)<=0):
		return " · Не хватает материалов: %d дерева / %d камня" % [cost.wood,cost.stone]
	return " · / или X: %s" % label

func crew_service_action() -> bool:
	var row:=_crew_service_choice()
	if row.is_empty(): return false
	if row.type in mounts.RIGS: return _load_rig(row,true)
	return _repair_row(row,true)

func _panel_repair_cost(row: Dictionary) -> Dictionary:
	return {"wood":0 if row.type in ["wall","edge_wall"] else 1,"stone":1 if row.type in ["wall","edge_wall"] else 0,"shard":0}

func _repair_row(row: Dictionary, for_crew := false) -> bool:
	if _rebuildable(row): return _rebuild_panel(row,for_crew)
	var heal := 0
	if game.creator:
		heal=int(row.max_hp)
	elif int(items.repair)>0:
		items.repair-=1
		heal=ceili(float(row.max_hp)*.35)
	elif game.siege.phase=="prep" and is_panel(row.type):
		var cost := _panel_repair_cost(row)
		if _affords(cost):
			_apply_cost(cost)
			heal=ceili(float(row.max_hp)*.40)
	if heal<=0:
		game._say("Нужен ремонтный набор или материалы между волнами")
		return false
	row.hp=mini(int(row.max_hp),int(row.hp)+heal)
	game._say("Починено: %d / %d"%[row.hp,row.max_hp])
	game.events.append({"kind":"repaired","id":row.id,"hp":row.hp,"crew":for_crew})
	if for_crew: game._chips(_at(row),"stone" if row.type=="wall" else "wood")
	return true
