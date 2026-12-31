extends Node3D
## Ground opening for Normal. One validation path is shared by the chalk,
## ghost and the click, and failed actions never spend resources.
const LANG = preload("res://scenes/language.gd")

const REPAIR = preload("res://scenes/building_repair.gd")
const UI = preload("res://scenes/ember_ui.gd")
const BEVELS = preload("res://scenes/structure_bevels.gd")
const SIGNALS = preload("res://scenes/field_signals.gd")
const MASONRY = preload("res://scenes/masonry.gd")
const JOINT = preload("res://scenes/barrier_joint.gd")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const NAMES := {"wall":"Каменная стена","turret":"Баллиста","catapult":"Катапульта","cannon":"Тяжёлая пушка","spikes":"Шипы","gustplate":"Вихревая плита","gate":"Ворота","parapet":"Парапет","snare":"Колючий ковёр","stoneBasket":"Корзина","watchtower":"Дозорная башня","rollstone":"Валун"}
const SPECS := {"wall":[220,.27*JOINT.WALL_DEPTH,1.89,1],"turret":[140,.92*PLATFORM.FIELD_SCALE,100.0,1],"catapult":[146,1.04*PLATFORM.FIELD_SCALE,100.0,1],"cannon":[230,1.10*PLATFORM.FIELD_SCALE,100.0,1],"spikes":[80,.82,0.0,1],"gustplate":[82,.83,0.0,1],"rollstone":[126,.79,1.55,1],"stoneBasket":[72,.63,.58,1],"watchtower":[185,1.23,4.1,1]}
const MATERIALS := ["wood","stone","shard"]
var game: Node3D
var db: Dictionary
var map_data: Dictionary
var items: Dictionary
var records := {}
var focused_id := ""
var repair := REPAIR.new()
var crew_repair := REPAIR.new(true)
var repair_id: String:
	get: return repair.id
const DISMANTLE_SECONDS := .5
const WALL_SECONDS := 3.0
const SAFE_SECONDS := 1.0
const DANGER_RANGE := 3.5
var wall_duration := SAFE_SECONDS
var drag_anchor := ""
const WALL_RISING := 2
var wall_site := {}
var last_wall_id := ""
var wall_elapsed := 0.0
var wall_paint := ShaderMaterial.new()
var dismantle_id := ""
var dismantle_elapsed := 0.0
var blueprints := {}
var blueprint_sequence := 1
var blueprint_retry := 0.0
const BLUEPRINT_RANGE := 2.6
const BLUEPRINT_CAP := 24
const BILL_KEYS := ["wood","stone","shard"]
const BILL_NAMES := {"wood":"дерево","stone":"камень","shard":"осколки"}
var plan_paint := StandardMaterial3D.new()
# Each query cell holds all record centers within interaction range of its bounds.
# Rebuilt on topology edits; HP and gate state remain live in the dictionaries.
const CELL := 5.0
const SERVICE_RANGE := 3.5
const QUERY_PAD := SERVICE_RANGE
var _nearby := {}
var _center_tiles := {}
var _ranks := {}
var _indexed_size := -1

func invalidate_index() -> void:
	_indexed_size=-1
	tower_range.invalidate()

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

const NO_NEIGHBORS := []

func nearby(at: Vector2) -> Array:
	_refresh_index()
	return _nearby.get(_tile(at),NO_NEIGHBORS)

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
# Preserve existing placement calls where 1.0 is a quarter turn. Accumulate
# input in whole degrees so reverse scrolling and a full revolution are exact.
var rotation_index := 0.0
var cursor := Vector2.ZERO
var last_hint := ""
var overlay := MeshInstance3D.new()
var tower_range := preload("res://scenes/tower_range.gd").new()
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

const WATCHTOWER=preload("res://scenes/watchtower.gd")

func setup(session: Node3D) -> void:
	game = session
	wall_paint.shader=preload("res://scenes/wall_construction.gdshader")
	db = JSON.parse_string(FileAccess.get_file_as_string("res://data/live-build.json"))
	map_data = db.maps[game.map_id]
	items = game.data.meta.players.host.items.duplicate()
	for coords in map_data.boardwalk:
		boardwalk[Vector2i(coords[0],coords[1])] = true
	var stash: Node3D = load("res://assets/live-kits.glb").instantiate()
	# Only the stone wall comes from this library. All three artillery
	# models are loaded together below.
	models.wall = stash.find_child("Kit_wall",true,false)
	for kit in stash.find_children("Kit_*","Node3D",true,false):
		if kit!=models.wall: kit.free()
	stash.hide()
	add_child(stash)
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
	add_child(tower_range)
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
	# Prototypes are hidden. Placements, repair copies and ghosts share their mesh.
	for kind in ["wall","gate","parapet","spikes","gustplate","snare","stoneBasket","rollstone"]:
		if models.has(kind): BEVELS.apply(models[kind], kind == "wall")
	JOINT.prepare_wall(models.wall)
	for kind in storeys.KITS:
		BEVELS.apply(storeys.models[kind], kind == "edge_wall")
	plan_paint.albedo_color=Color("#68d0f9")
	plan_paint.albedo_color.a=.30
	plan_paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	plan_paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	hide_selection()

func hide_selection() -> void:
	cancel_wall()
	last_wall_id=""
	if game.battle_forge:
		game.battle_forge.pending.clear()
		game.battle_forge.armed.clear()
	selected=""
	overlay.hide()
	tower_range.hide()
	if is_instance_valid(ghost): ghost.hide()

func choose(key: String) -> void:
	cancel_wall()
	last_wall_id=""
	cancel_repair()
	if game.battle_forge:
		game.battle_forge.pending.clear()
		game.battle_forge.armed.clear()
	game.cancel_melee_input()
	selected=key if (SPECS.has(key) or storeys.KITS.has(key)) else ""
	if selected=="": hide_selection()
	elif not _free_rotation(selected): rotation_index = posmod(roundi(rotation_index),4)
	last_grid=""

func _free_rotation(kind: String) -> bool:
	return kind=="wall" or mounts.RIGS.has(kind)

func rotate_piece(step: int = 1) -> void:
	_rotate_degrees(step * 90)

func rotate_wheel(step: int, fine: bool) -> void:
	var degrees := (1 if fine else 15) if _free_rotation(selected) else 90
	_rotate_degrees(degrees * step)

func _rotate_degrees(delta: int) -> void:
	if not wall_site.is_empty(): return
	last_wall_id=""
	rotation_index = posmod(roundi(rotation_index * 90.0) + delta, 360) / 90.0
	last_grid=""

func placement_hint(title: String, cost: String) -> String:
	if selected=="wall":
		if last_wall_id!="": return LANG.t("Стена построена  %d°   ·   Выбери следующий участок") % roundi(rotation_index*90.0)
		if not wall_site.is_empty():
			var percent:=floori(100.0*wall_elapsed/wall_duration+.000001)
			return LANG.t("Кладка стены  %d%%   ·   %s   ·   Отпусти для отмены") % [percent,cost]
		var instruction := last_hint
		if instruction=="":
			instruction=LANG.t("ЛКМ 3 с · Под угрозой · ПКМ отмена") if wall_duration==WALL_SECONDS else LANG.t("Веди ЛКМ вдоль стыков · 1 с · ПКМ отмена")
		return "%s  %d°   ·   %s   ·   %s" % [title,roundi(rotation_index*90.0),cost,instruction]
	var controls := LANG.t("Колесо 15° · Shift + колесо 1° · R 90°") if _free_rotation(selected) else LANG.t("Колесо мыши / R — поворот")
	var hint:="%s  %d°   ·   %s   ·   %s" % [title, roundi(rotation_index*90.0), controls, cost]
	if last_hint!="": hint+="   ·   "+last_hint
	return hint

func is_barrier(type: String) -> bool:
	return type=="wall"

func is_panel(type: String) -> bool:
	return is_barrier(type) or type in ["edge_wall","gate","parapet"]

func _at(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

func _point(raw: Dictionary) -> Vector2:
	return Vector2(raw.x,raw.z)

func snap(type: String, p: Vector2, turns: float) -> Dictionary:
	if storeys.KITS.has(type): return storeys.snap(type,p,roundi(turns))
	var panel := is_panel(type)
	var quarter := posmod(roundi(turns),2 if panel and not is_barrier(type) else 4)
	var degrees := posmod(roundi(turns*90.0),360) if _free_rotation(type) else quarter*90
	var yaw := deg_to_rad(degrees - 360 if degrees > 180 else degrees)
	# Opposite faces of a wall occupy the same edge of the grid.
	var shift := Vector2.ZERO
	if panel: shift=Vector2(1,0) if quarter%2==0 else Vector2(0,1)
	var raw := (p-shift)/2+Vector2(.5,.5)
	var at := Vector2(floorf(raw.x),floorf(raw.y))*2+shift
	if is_barrier(type):
		at = _wall_center(p,at,yaw,degrees % 90 != 0,type=="wall")
	elif mounts.RIGS.has(type) and not mounts.enabled:
		at = _tower_center(p,at,yaw)
	var row:Dictionary={"type":type,"x":at.x,"z":at.y,"yaw":yaw}
	if type==WATCHTOWER.TYPE: row.story=storeys.story
	return row

func _wall_center(aim: Vector2, grid: Vector2, yaw: float, angled: bool, wall: bool) -> Vector2:
	# Keep the axis-aligned grid. Off grid the nearest matching endpoint
	# takes priority, including when returning to a cardinal heading.
	var center := aim.snapped(Vector2(.25,.25)) if angled else grid
	var axis := Vector2.RIGHT.rotated(yaw)
	var best := JOINT.SNAP_RANGE * JOINT.SNAP_RANGE
	for other: Dictionary in nearby(aim):
		if other.hp<=0 or other.has("mount"): continue
		var anchor := _at(other)
		if mounts.RIGS.has(other.type):
			var towards := axis if (aim-anchor).dot(axis)>=0 else -axis
			var socket := anchor+towards*JOINT.spacing(yaw,other.yaw,wall)
			var gap := socket.distance_squared_to(aim)
			if gap<best:
				center=socket
				best=gap
			continue
		if not is_barrier(other.type) or anchor.distance_squared_to(aim)>10.0: continue
		var tangent := Vector2.RIGHT.rotated(other.yaw)
		var start := anchor-tangent
		var on_grid:=not angled and is_zero_approx(sin(other.yaw*2.0)) and start.is_equal_approx(start.snapped(Vector2(2,2)))
		for end in [anchor-tangent,anchor+tangent]:
			for candidate: Vector2 in [end-axis,end+axis]:
				# A grid join competes with a tower socket for the same aim.
				# Don't pull a wider wall off a matching end and leave a gap.
				if on_grid and not candidate.is_equal_approx(grid): continue
				if candidate.distance_to(anchor)<float(SPECS.wall[1])*2.: continue
				var d := candidate.distance_squared_to(aim)
				if d < best:
					center = candidate
					best = d
	return center

func _tower_center(aim: Vector2, grid: Vector2, yaw: float) -> Vector2:
	var center := grid
	var best := INF
	for section: Dictionary in nearby(aim):
		if section.hp<=0 or section.has("mount") or not is_barrier(section.type): continue
		var anchor := _at(section)
		var axis := Vector2.RIGHT.rotated(section.yaw)
		var side := 1 if (aim-anchor).dot(axis)>=0 else 0
		var toward := axis if side==1 else -axis
		var tip := anchor+toward
		var socket := anchor+toward*JOINT.spacing(section.yaw,yaw,section.type=="wall")
		var gap := socket.distance_squared_to(aim)
		if gap>=best: continue
		# At 45 degrees the base centre can lie beyond the normal snap
		# range of the post. Aiming at the post itself should still work.
		if gap>JOINT.SNAP_RANGE*JOINT.SNAP_RANGE and tip.distance_squared_to(aim)>.40*.40: continue
		if not _free_end(section,side,tip): continue
		best=gap
		center=socket
	return center

func _free_end(section: Dictionary, side: int, tip: Vector2) -> bool:
	# Socket geometry may outlive a demolished tower. Check live neighbours.
	for other: Dictionary in nearby(tip):
		if other.id==section.id or other.hp<=0 or other.has("mount"): continue
		if mounts.RIGS.has(other.type) and JOINT.side(section,other)==side: return false
		if is_barrier(other.type):
			var axis := Vector2.RIGHT.rotated(other.yaw)
			var delta := tip-_at(other)
			if minf((delta-axis).length_squared(),(delta+axis).length_squared())<.0001: return false
	return true

func panel_height(row: Dictionary,_at_point: Vector2) -> float:
	return SPECS[row.type][2]

func is_passable(row: Dictionary) -> bool:
	return (row.type=="rollstone" and game.siege and int(row.get("rolled_wave",-1))==int(game.siege.wave)) or traps.has(row.type) or row.type in ["snare","stoneBasket"] or (row.type=="gate" and row.get("open",false))

func shape(row: Dictionary) -> Array:
	var p := _at(row)
	var q: Vector2 = Vector2.ZERO
	if is_panel(row.type):
		q = Vector2.RIGHT.rotated(row.yaw)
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

func harvest_obstruction(a: Vector2,b: Vector2,radius: float, use_collider := false) -> String:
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
				if use_collider:
					# Match the trunk or rock used by movement, without a work area around it.
					var gap:=_gap_line(a,b,Vector2(solid[0],solid[1]),Vector2(solid[2],solid[3]))
					if gap<radius+float(solid[4]): return LANG.t("Мешает дерево") if tree else LANG.t("Мешает камень")
					continue
				if _point_gap(_point(resource),a,b)>=radius+(.78 if tree else .95): continue
				if resource.get("clearing",false): return LANG.t("Сруби ель, чтобы расчистить место")
				return LANG.t("Сначала убери дерево или камень")
	return ""

func _placement(row: Dictionary, except := "", needs_kit := true, for_crew := false, ignore_reach := false, own_plan := "", from_cards := false) -> String:
	var type := str(row.type)
	if storeys.KITS.has(type): return storeys.reason(row,needs_kit,ignore_reach)
	if not SPECS.has(type): return LANG.t("Неизвестный чертёж")
	if type==WATCHTOWER.TYPE:
		var reason: String=game.watchtower.reason(row)
		if reason!="": return reason
	if mounts.RIGS.has(type):
		if not from_cards and game.progress.camp_level<mounts.level(type): return LANG.t("Нужен костёр уровня %d (P)")%mounts.level(type)
		if row.get("planned_mount",mounts.enabled): return mounts.reason(row,mounts.deck(row),needs_kit,ignore_reach)
		if game.battle_forge and not game.battle_forge.swing_clear(row,int(row.get("forge_id",game.battle_forge.CHASSIS[type]))):
			return LANG.t("Не хватает места для поворота орудий")
	if traps.has(type):
		if game.progress.camp_level<int(traps[type].camp): return LANG.t("Нужен костёр уровня %d (P)")%int(traps[type].camp)
		if game.siege.phase!="prep": return LANG.t("Ловушки ставятся между волнами")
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
	if needs_kit and int(items[type])<=0: return LANG.t("Сначала сделай комплект у верстака (F)")
	if absf(p.x)>limit-2 or absf(p.y)>limit-2: return LANG.t("Слишком близко к краю карты")
	var barrier:=is_barrier(type)
	if not ignore_reach:
		var hero: Vector2=game.crew.at if for_crew else game.position_xz
		var reach:=_point_gap(hero,a,b) if barrier else p.distance_to(hero)
		if reach>12.0: return LANG.t("Подойди ближе · до участка не больше 12 метров") if barrier else LANG.t("Подойди ближе")
	if game.map_id=="frontier":
		if game._surface(p,game.data.wet)>.25 or boardwalk.has(Vector2i(p)): return LANG.t("Оставь ручей и мост свободными")
		if _point_gap(_point(db.tower),a,b)<1.76+radius: return LANG.t("Оставь место вокруг башни")
		for v in db.village:
			if _gap_line(a,b,_point(v.a),_point(v.b))<radius+float(v.radius)+.25: return LANG.t("Оставь место у форта викингов")
		for v in db.gallery:
			if _point_gap(_point(v),a,b)<radius+1: return LANG.t("Оставь галерею свободной")
	if _point_gap(_point(game.data.meta.camp),a,b)<3.0+radius: return LANG.t("Оставь место вокруг костра")
	if _point_gap(_point(db.ruin),a,b)<float(db.ruin.radius)+radius: return LANG.t("Оставь руины в покое")
	for portal in game.data.meta.portals:
		if _point_gap(_point(portal),a,b)<4.3+radius: return LANG.t("Слишком близко к порталу")
	for anchor in db.landmarks:
		if _point_gap(_point(anchor),a,b)<float(anchor.radius)+radius+.11: return LANG.t("Оставь место у путевого камня")
	# Checking a two-metre section only needs the neighbours of its midpoint.
	for other in (nearby(p) if barrier else records.values()):
		if other.id==except or other.hp<=0 or other.has("mount") or (storeys.KITS.has(other.type) and other.bottom>storeys.datum+.1) or p.distance_to(_at(other))>3.5: continue
		if (barrier and mounts.RIGS.has(other.type)) or (mounts.RIGS.has(type) and is_barrier(other.type)):
			var section: Dictionary = row if barrier else other
			var tower: Dictionary = other if barrier else row
			var end := JOINT.side(section,tower)
			if end>=0:
				var rise: float = game.ground(_at(tower))-game.ground(_at(section))
				if absf(rise)>.56: return LANG.t("Слишком крутой склон")
				if barrier: JOINT.fit(section,end,rise,tower.yaw)
				continue
			# Keep unrelated sections out of the platform and gun envelope.
			var axis := Vector2.RIGHT.rotated(section.yaw)
			if _point_gap(_at(tower),_at(section)-axis,_at(section)+axis)<(1.99 if section.type=="wall" else 1.59):
				return LANG.t("Мешает другая постройка")
		if is_panel(type) and is_panel(other.type):
			if _at(other).is_equal_approx(p): return LANG.t("Эта грань уже занята")
			var o := shape(other)
			var c := Vector2(o[0],o[1])
			var d := Vector2(o[2],o[3])
			var joined := minf(minf(a.distance_squared_to(c),a.distance_squared_to(d)),
					minf(b.distance_squared_to(c),b.distance_squared_to(d))) < .0001
			# Shared posts are legal. Crossing segments and near-duplicates are not.
			if (_at(other).distance_to(p) if joined else _gap_line(a,b,c,d)) < radius+float(o[4]):
				return LANG.t("Мешает другая постройка")
		else:
			var o := shape(other)
			if _gap_line(a,b,Vector2(o[0],o[1]),Vector2(o[2],o[3]))<radius+float(o[4])+.14: return LANG.t("Мешает другая постройка")
	var obstruction:=harvest_obstruction(a,b,radius,barrier)
	if obstruction!="": return obstruction
	if type=="wall" and game.siege:
		for foe: Dictionary in game.siege.enemies:
			if foe.hp<=0 or foe.get("family","")=="flyer": continue
			if _point_gap(foe.at,a,b)<radius+float(foe.get("stats",{}).get("radius",.42)):
				return LANG.t("Враг на месте стены")
	if _point_gap(game.position_xz,a,b)<radius+game.MAIN.HERO_BODY+.02: return LANG.t("Отойди от места постройки")
	var partner: Node3D = game.companion
	if is_instance_valid(partner) and _point_gap(game.crew.at if for_crew else Vector2(partner.position.x,partner.position.z),a,b)<radius+game.MAIN.HERO_BODY+.02:
		return LANG.t("Второй игрок стоит на месте стройки")
	var spacing := radius if barrier or mounts.RIGS.has(type) or type==WATCHTOWER.TYPE else .28
	var heights: Array = []
	for v in [a,b,p,p+Vector2.RIGHT*spacing,p+Vector2.LEFT*spacing,p+Vector2.UP*spacing,p+Vector2.DOWN*spacing]:
		heights.append(game.ground(v))
	if heights.max()-heights.min()>(.52 if mounts.RIGS.has(type) else .65): return LANG.t("Слишком крутой склон")
	return ""

func _apply_cost(cost: Dictionary) -> void:
	for key in MATERIALS:
		game.stock[key]-=int(cost.get(key,0))

func _affords(cost: Dictionary) -> bool:
	for key in MATERIALS:
		if int(game.stock[key])<int(cost.get(key,0)): return false
	return true

func boulder_reason() -> String:
	if game.siege.phase!="prep": return LANG.t("Валун готовят и ставят между волнами")
	var required: int=boulder_spec.normal.camp
	if game.progress.camp_level<required: return LANG.t("Для валуна нужен костёр %d уровня")%required
	var count:=0
	for row in records.values():
		if row.type=="rollstone" and row.hp>0: count+=1
	if count>=int(boulder_spec.normal.cap): return LANG.t("Не больше двух валунов на форт")
	return ""

func draw_basket(row: Dictionary) -> void:
	for i in range(int(field_data.basketCapacity)):
		var slot: Node3D=row.node.find_child("BasketSlot%d*"%i,true,false)
		if slot: slot.visible=i<int(row.ammo)

func basket_reason(own_plan := "") -> String:
	if game.siege.phase!="prep": return LANG.t("Корзины ставят между волнами")
	var count:=0
	for row in records.values():
		if row.type=="stoneBasket" and row.hp>0: count+=1
	for id in blueprints:
		if id!=own_plan and blueprints[id].type=="stoneBasket": count+=1
	if count>=int(field_data.maxBaskets): return LANG.t("Не больше четырёх корзин на форт")
	return ""

func price(type: String, story := 0) -> Dictionary:
	if type==WATCHTOWER.TYPE: return WATCHTOWER.cost(storeys.story if story==0 else story)
	if type=="stoneBasket": return field_data.basketCost
	if type=="rollstone":
		return boulder_spec.normal.late if game.siege.wave>=4 else boulder_spec.normal.initial
	if traps.has(type): return traps[type].cost
	return mounts.INFO[type].cost if mounts.INFO.has(type) else map_data.prices[type]

func craft(type: String) -> bool:
	if type==WATCHTOWER.TYPE: return false
	if not SPECS.has(type): return false
	if game.position_xz.distance_to(_point(game.data.meta.workbench))>4.5:
		game._say(LANG.t("Подойди к верстаку"))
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
	var level: int=traps[type].camp if traps.has(type) else mounts.level(type)
	if traps.has(type) and game.siege.phase!="prep":
		game._say(LANG.t("Ловушки готовятся между волнами"))
		return false
	if game.progress.camp_level<level:
		game._say(LANG.t("Нужен костёр уровня %d (P)")%level)
		return false
	var cost: Dictionary = price(type)
	if not _affords(cost):
		game._say(LANG.t("В сундуке мало материалов"))
		return false
	_apply_cost(cost)
	items[type]+=int(SPECS[type][3])
	game.events.append({"kind":"craft","item":type})
	game._say(LANG.t("Комплект готов: ")+LANG.t(NAMES[type]))
	last_grid=""
	return true

func place(type: String, p: Vector2, turns: float) -> String:
	if game.arcade_horde and mounts.RIGS.has(type):
		return game.battle_forge.place_base(type,p,turns)
	var row := snap(type,p,turns)
	if storeys.KITS.has(type): return storeys.place(row)
	var reason:=_placement(row)
	if reason!="":
		game._say(reason)
		return ""
	return _finish_ground(row,true)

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
	if mounts.RIGS.has(type) and not row.has("mount"):
		# Rebuilding a tower between existing ends is a commit-time change.
		# A red preview must never alter another building's mesh.
		for section: Dictionary in nearby(_at(row)):
			if section.hp<=0 or not is_barrier(section.type): continue
			var end := JOINT.side(section,row)
			if end<0: continue
			JOINT.fit(section,end,game.ground(_at(row))-game.ground(_at(section)),row.yaw)
			JOINT.apply(section.node,section)
	if type=="stoneBasket":
		row.ammo=int(field_data.basketBuildStock)
		draw_basket(row)
	records[id]=row
	if spend_kit: items[type]-=1
	game.events.append({"kind":"place","type":type,"id":id,"x":row.x,"z":row.z,"mount":row.get("mount","")})
	game._say(LANG.t("Построено: ")+LANG.t(NAMES[type]))
	last_grid=""
	return id

func release_tower_ends(tower: Dictionary) -> void:
	if tower.has("mount"): return
	for section: Dictionary in nearby(_at(tower)):
		if section.hp<=0 or not section.has("sockets"): continue
		var end := JOINT.side(section,tower)
		if end>=0: JOINT.release(section,end)

func template_for(row:Dictionary) -> Node3D:
	if row.type==WATCHTOWER.TYPE: return game.watchtower.model(WATCHTOWER.tier(row))
	if storeys.KITS.has(row.type): return storeys.models.get(row.type)
	return models.get(row.type)

func _create_model(row: Dictionary) -> Node3D:
	var node: Node3D = template_for(row).duplicate(0)
	if is_barrier(row.type): MASONRY.install(node,row)
	JOINT.apply(node,row)
	add_child(node)
	node.position = Vector3(row.x,mounts.datum(row),row.z)
	if mounts.RIGS.has(row.type):
		PLATFORM.attach(node)
		MASONRY.install(node,row)
		node.position.y += PLATFORM.HEIGHT
	node.rotation.y = -float(row.yaw)
	return node

func blocking(from: Vector2,to: Vector2,height: float,pad: float,escape: bool) -> bool:
	if height<1.8 and game.battle_forge and not game.battle_forge.combat.stones.is_empty():
		var stone: Dictionary=game.battle_forge.combat.blocking_stone(to,pad)
		if not stone.is_empty() and (not escape or to.distance_squared_to(stone.at)<=from.distance_squared_to(stone.at)):
			return true
	if not storeys.slots.is_empty() and storeys.blocking(from,to,game.ground(from)+height,pad,1.39 if escape else .06): return true
	# Dynamic colliders never exceed this radius in live character calls.
	var local: Array=nearby(to) if PLATFORM.MOUNT_RADIUS+pad<=QUERY_PAD else records.values()
	for row in local:
		if row.has("mount"):
			if row.hp<=0 or to.distance_to(_at(row))>=PLATFORM.MOUNT_RADIUS+pad: continue
			var foot: float=game.ground(from)+height
			if foot>=float(row.mount_y)-.24 and foot<float(row.mount_y)+1.48*PLATFORM.FIELD_SCALE+PLATFORM.HEIGHT and to.distance_to(_at(row))<=from.distance_to(_at(row))+.0001: return true
			continue
		if to.distance_squared_to(_at(row))>9 or row.hp<=0 or is_passable(row) or storeys.KITS.has(row.type): continue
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

func aim_point(pixel := Vector2.INF, ground_only := false) -> Vector2:
	var cam: Camera3D = game.cam
	var center: Vector2=game.aim_pixel() if not pixel.is_finite() else pixel
	var from := cam.project_ray_origin(center)
	var ray := cam.project_ray_normal(center)
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		# The camera can back away arbitrarily without changing the ray.
		# Keep the ground sampling interval fixed relative to the player.
		var player := Vector3(game.position_xz.x,game.ground(game.position_xz)+game.air,game.position_xz.y)
		from += ray*maxf(0.0,ray.dot(player-from)-8.0)
	var reach := INF if ground_only else 22.0
	var mount_mode: bool=mounts.enabled and mounts.RIGS.has(selected)
	var use_storey: bool=not ground_only and (storeys.KITS.has(selected) or mount_mode)
	var storey_plane: float=storeys.datum+(storeys.story-(0 if mount_mode else 1))*storeys.HEIGHT
	for i in range(1,90):
		var length := i*.25
		var v := from+ray*length
		var ground_y: float=game.ground(Vector2(v.x,v.z))
		if use_storey and from.y>storey_plane+.2:
			ground_y=maxf(ground_y,storey_plane)
		if v.y<=ground_y:
			reach=length
			break
	if not is_finite(reach): return Vector2.INF
	var world := from+ray*reach
	var p := Vector2(world.x,world.z)
	if ground_only: return p
	# Look across the clearing to aim farther; horizontal views still
	# provide a reachable pointer rather than a ghost at the horizon.
	if p.distance_to(game.position_xz)<1.8:
		p=game.position_xz+Vector2(0,-3.2).rotated(-game.yaw)
	return p

func confirm() -> bool:
	if selected=="": return false
	if selected=="wall":
		if not wall_site.is_empty(): return true
		last_wall_id=""
		var target:=aim_point()
		if not target.is_finite(): return true
		var site:=snap("wall",target,rotation_index)
		# Placement checks can attach temporary tower socket data.
		var why: String=game.arcade_horde.reason(site.duplicate())
		if why!="":
			game._say(why)
			return true
		begin_wall(site)
		preview()
		return true
	game.arcade_horde.place(selected,aim_point(),rotation_index)
	return true

# Freeze the quoted cost when work begins. Revalidate the footprint and
# inventory on completion even if an enemy moved in during the hold.
func wall_seconds_at(site: Dictionary) -> float:
	var center := _at(site)
	var axis := Vector2.RIGHT.rotated(site.yaw)
	for foe: Dictionary in game.siege.enemies:
		if foe.hp<=0: continue
		if _point_gap(foe.at,center-axis,center+axis)<=DANGER_RANGE: return WALL_SECONDS
		var target := SIGNALS.ordered_target(foe)
		var row: Dictionary=records.get(target,{})
		if row.get("hp",0)>0 and _at(row).distance_squared_to(center)<=DANGER_RANGE*DANGER_RANGE:
			return WALL_SECONDS
	return SAFE_SECONDS

func begin_wall(site: Dictionary) -> void:
	cancel_dismantle()
	cancel_repair()
	drag_anchor=""
	last_wall_id=""
	wall_site=site
	wall_duration=wall_seconds_at(site)
	wall_elapsed=0.0

func _continue_wall(site: Dictionary) -> void:
	var last: Dictionary=records.get(drag_anchor,{})
	if last.get("hp",0)<=0 or not game.play_focused or get_tree().paused:
		drag_anchor=""
		return
	var axis_last:=Vector2.RIGHT.rotated(last.yaw)
	var center:=_at(last)
	if _at(site).is_equal_approx(center): return
	# Angled walls use quarter-metre snapping. A slow drag traverses
	# blocked previews over the segment just laid before reaching its end.
	if last_hint!="" and _point_gap(cursor,center-axis_last,center+axis_last)<=SPECS.wall[1]: return
	for sign_x in [-1.0,1.0]:
		var end := center+axis_last*float(sign_x)
		if absf(end.distance_to(_at(site))-1.0)>.001: continue
		var axis := Vector2.RIGHT.rotated(site.yaw)
		if _point_gap(end,_at(site)-axis,_at(site)+axis)<.001 and last_hint=="":
			begin_wall(site)
			return
	# Never skip a broken joint, an occupied segment or a gap in the row.
	drag_anchor=""

func cancel_wall() -> void:
	drag_anchor=""
	if wall_site.is_empty(): return
	wall_site={}
	wall_elapsed=0.0
	if is_instance_valid(game.crosshair): game.crosshair.set_hold(0.0)
	if ghost_paint==WALL_RISING:
		ghost_paint=-1
		for part: MeshInstance3D in ghost.find_children("*","MeshInstance3D",true,false):
			part.material_override=valid_paint

func tick_wall(dt: float) -> void:
	if wall_site.is_empty(): return
	if selected!="wall" or not game.play_focused or game.hp<=0 or game.siege.phase not in ["prep","wave"] or get_tree().paused:
		cancel_wall()
		return
	wall_elapsed+=dt
	if wall_elapsed+.000001<wall_duration:
		var fraction:=wall_elapsed/wall_duration
		if is_instance_valid(game.crosshair): game.crosshair.set_hold(fraction)
		wall_paint.set_shader_parameter("progress",fraction)
		return
	var site:=wall_site
	cancel_wall()
	last_wall_id=game.arcade_horde.place_section(site)
	drag_anchor=last_wall_id

func _line(mesh: ImmediateMesh,a: Vector2,b: Vector2) -> void:
	var mounted: bool=mounts.enabled and mounts.RIGS.has(selected)
	var raised: bool=storeys.KITS.has(selected) or mounted
	var y: float=storeys.datum+(storeys.story-(0 if mounted else 1))*storeys.HEIGHT+.045
	mesh.surface_add_vertex(Vector3(a.x,y if raised else game.ground(a)+.045,a.y))
	mesh.surface_add_vertex(Vector3(b.x,y if raised else game.ground(b)+.045,b.y))

func _preview_reason(row: Dictionary, _grid_slot := false) -> String:
	if game.battle_forge and not game.battle_forge.pending.is_empty():
		return game.battle_forge.deployment_reason(row)
	return game.arcade_horde.reason(row)

func preview() -> void:
	if selected=="": return
	cursor=aim_point() if wall_site.is_empty() else _at(wall_site)
	var row := snap(selected,cursor,rotation_index) if wall_site.is_empty() else wall_site.duplicate()
	last_hint=_preview_reason(row)
	if not wall_site.is_empty() and last_hint!="": cancel_wall()
	if selected=="wall" and wall_site.is_empty():
		if drag_anchor!="": _continue_wall(row)
		if wall_site.is_empty() and last_hint=="": wall_duration=wall_seconds_at(row)
	# Don't draw a red duplicate on top of the section that just finished.
	if last_wall_id!="":
		var placed: Dictionary=records.get(last_wall_id,{})
		if placed.get("hp",0)>0 and (drag_anchor==last_wall_id or _at(placed).is_equal_approx(_at(row))):
			ghost.hide()
			overlay.hide()
			last_grid=""
			return
		last_wall_id=""
	var key:=selected+"/"+str(row.get("story",0)) if selected==WATCHTOWER.TYPE else selected
	if row.has("sockets"): key += str(row.sockets,row.joint_profiles)
	var forged := 0
	if game.battle_forge and not game.battle_forge.pending.is_empty():
		forged = int(game.battle_forge.pending.id)
		key += "/forge/%d" % forged
	if not is_instance_valid(ghost) or ghost_key!=key:
		if is_instance_valid(ghost): ghost.queue_free()
		var template: Node3D=template_for(row)
		if forged>3:
			ghost=load("res://assets/forge/preview/%d.glb" % forged).instantiate()
			ghost.scale = Vector3.ONE*.88
		else:
			ghost=template.duplicate(0)
		JOINT.apply(ghost,row)
		add_child(ghost)
		if mounts.RIGS.has(selected): PLATFORM.attach(ghost)
		ghost_key=key
		ghost_paint=-1
		for child in ghost.find_children("*","MeshInstance3D",true,false):
			child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.position=Vector3(row.x,game.ground(_at(row)),row.z)
	ghost.rotation.y=-float(row.yaw)
	var mounted: bool=mounts.enabled and mounts.RIGS.has(selected) and row.get("planned_mount",true)
	if mounted: ghost.position.y=storeys.datum+storeys.story*storeys.HEIGHT
	if mounts.RIGS.has(selected): ghost.position.y+=PLATFORM.HEIGHT
	if storeys.KITS.has(selected): storeys.pose(ghost,row)
	ghost.show()
	if mounts.RIGS.has(selected):
		if forged>0: row.forge_id=forged
		tower_range.present(self,row,ghost)
	else:
		tower_range.hide()
	var valid := last_hint==""
	var paint_mode:=int(valid) if wall_site.is_empty() else WALL_RISING
	if ghost_paint!=paint_mode:
		ghost_paint=paint_mode
		for child: MeshInstance3D in ghost.find_children("*","MeshInstance3D",true,false):
			var bounds:=child.get_aabb()
			if paint_mode==WALL_RISING and bounds.size.y>.01:
				wall_paint.set_shader_parameter("height",bounds.end.y)
				wall_paint.set_shader_parameter("progress",wall_elapsed/wall_duration)
				child.material_override=wall_paint
			else:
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
	var endpoint := p-Vector2.RIGHT.rotated(row.yaw)
	var off_grid := is_barrier(selected) and (not is_equal_approx(rotation_index,roundf(rotation_index)) or not endpoint.is_equal_approx(endpoint.snapped(Vector2(2,2))))
	var joined_base: bool = mounts.RIGS.has(selected) and not p.is_equal_approx(p.snapped(Vector2(2,2)))
	if not off_grid and not joined_base:
		var cell := (p/2.0).floor()*2.0
		for x in range(-span,span+1,2):
			for z in range(-span,span,1):
				_line(grid,cell+Vector2(x,z),cell+Vector2(x,z+1))
		for z in range(-span,span+1,2):
			for x in range(-span,span,1):
				_line(grid,cell+Vector2(x,z),cell+Vector2(x+1,z))
	if is_barrier(selected) or mounts.RIGS.has(selected):
		# Keep the marker outside the footprint, including symmetric forge bases.
		var front:=Vector2.UP.rotated(float(row.yaw))
		var wing:=front.orthogonal()*.24
		var tip:=p+front*(.92 if is_barrier(selected) else 1.53)
		_line(grid,tip-front*.28-wing,tip)
		_line(grid,tip-front*.28+wing,tip)
	grid.surface_end()
	if joined_base:
		# The old cell markers are misleading between grid lines. Mark
		# the actual corners of the rotated stone footprint instead.
		grid.surface_begin(Mesh.PRIMITIVE_LINES,valid_paint if valid else invalid_paint)
		for signs: Vector2 in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
			var corner := p+(signs*(JOINT.STONE+.06)).rotated(row.yaw)
			_line(grid,corner,corner-Vector2(signs.x*.32,0).rotated(row.yaw))
			_line(grid,corner,corner-Vector2(0,signs.y*.32).rotated(row.yaw))
		grid.surface_end()
	elif off_grid:
		# A square grid gives false attachment points for an angled wall.
		# Draw the continuation from both ends of this exact section instead.
		var along_wall := Vector2.RIGHT.rotated(row.yaw)
		var tick := along_wall.orthogonal()*.32
		for direction: Vector2 in [along_wall,-along_wall]:
			var start := p + direction
			var next := p + direction*2.0
			var possible := _preview_reason({"type":selected,"x":next.x,"z":next.y,"yaw":row.yaw},true)==""
			grid.surface_begin(Mesh.PRIMITIVE_LINES,valid_paint if possible else invalid_paint)
			for i in 6:
				var dash := start + direction*(i+.1)/3.0
				_line(grid,dash,dash+direction*.22)
			_line(grid,start-tick,start+tick)
			_line(grid,next+direction-tick,next+direction+tick)
			grid.surface_end()
	if joined_base or off_grid:
		overlay.mesh=grid
		overlay.show()
		return
	for allowed in [true,false]:
		var begun := false
		for x in range(-4,5,2):
			for z in range(-4,5,2):
				var slot := snap(selected,p+Vector2(x,z),rotation_index)
				if mounted and mounts.deck(slot).is_empty(): continue
				if (_preview_reason(slot,true)=="")!=allowed: continue
				if not begun:
					grid.surface_begin(Mesh.PRIMITIVE_LINES,valid_paint if allowed else invalid_paint)
					begun=true
				var at := _at(slot)
				if is_panel(selected):
					var axis := Vector2.RIGHT.rotated(slot.yaw)
					_line(grid,at-axis*.38,at+axis*.38)
				else:
					for signs in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
						var corner: Vector2 = at+signs*.35
						_line(grid,corner,corner-Vector2(signs.x,0)*.20)
						_line(grid,corner,corner-Vector2(0,signs.y)*.20)
		if begun: grid.surface_end()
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
# still use the standard construction helpers.
func _draft_is_mounted(row: Dictionary) -> bool:
	return mounts.RIGS.has(row.type) and row.get("planned_mount",mounts.enabled)

func _draft_level(row: Dictionary) -> int:
	return int(row.get("mount_story",storeys.story)) if _draft_is_mounted(row) else int(row.get("story",1))

func _draft_label(row: Dictionary) -> String:
	if row.type==WATCHTOWER.TYPE: return game.watchtower.name_for(WATCHTOWER.tier(row))
	return LANG.t(storeys.KITS[row.type][3]) if storeys.KITS.has(row.type) else LANG.t(NAMES.get(row.type,row.type))

func blueprint_bill(type: String, story := 0) -> Dictionary:
	if storeys.KITS.has(type):
		var bill: Array=storeys.KITS[type]
		return {"wood":bill[1],"stone":bill[2]}
	return price(type,story).duplicate()

func blueprint_bill_label(cost: Dictionary) -> String:
	var bits := PackedStringArray()
	for key in BILL_KEYS:
		var n := int(cost.get(key,0))
		if n>0: bits.append("%s %d"%[LANG.t(BILL_NAMES[key]),n])
	return " · ".join(bits)

func _blueprint_reason(row: Dictionary, own_id := "", finishing := false) -> String:
	if game.arcade_horde and mounts.RIGS.has(row.type): return LANG.t("Для установки орудия нужна карта")
	if own_id=="" and blueprints.size()>=BLUEPRINT_CAP: return LANG.t("Сначала закончи другие чертежи (предел 24)")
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
			if _at(row)==_at(other): return LANG.t("Место на помосте занято чертежом")
			continue
		if storeys.KITS.has(row.type) and storeys.KITS.has(other.type):
			if _at(row)==_at(other) and (row.type==other.type or (row.type in ["deck","stairs"] and other.type in ["deck","stairs"])):
				return LANG.t("Место уже занято чертежом")
			continue
		if is_panel(row.type) and is_panel(other.type):
			if _at(row)==_at(other): return LANG.t("Эта грань уже занята чертежом")
			continue
		var o := shape(other)
		if _gap_line(a,b,Vector2(o[0],o[1]),Vector2(o[2],o[3]))<float(s[4])+float(o[4])+.14:
			return LANG.t("Мешает другой чертёж")
	if not mounted and not storeys.KITS.has(row.type):
		for tile in [_tile(a),_tile(b),_tile(_at(row))]:
			for block: Array in game.buckets.get(tile,[]):
				if block[6]!=null: continue
				if _gap_line(a,b,Vector2(block[0],block[1]),Vector2(block[2],block[3]))<float(s[4])+float(block[4])+.08:
					return LANG.t("Здесь уже стоит объект карты")
	return ""

func stake_blueprint(type: String, p: Vector2, turns: float) -> String:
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
	if mounts.RIGS.has(type):
		PLATFORM.attach(node)
		node.position.y+=PLATFORM.HEIGHT
	if storeys.KITS.has(type): storeys.pose(node,row)
	var paint := plan_paint.duplicate() as StandardMaterial3D
	var bounds: AABB=AABB(Vector3.ZERO,Vector3.ZERO)
	for child: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		child.material_override=paint
		if child.is_visible_in_tree() and child.mesh:
			bounds=bounds.merge((node.global_transform.affine_inverse()*child.global_transform)*BEVELS.bounds(child))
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
	game._say(LANG.t("Чертёж: ")+_draft_label(row)+LANG.t(" · Подойди и добавь материалы (F)"))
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
	row.label.text="%s  %d/%d\n%s"%[_draft_label(row),added,total,rest if rest!="" else LANG.t("Материалы собраны")]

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
		var available := int(inventory.get(key,0))
		var add := mini(maximum-count,mini(available,int(rest.get(key,0))))
		if add<=0: continue
		inventory[key]-=add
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
	if rest=="": return "%s · %s"%[_draft_label(row),row.get("blocked",LANG.t("Готово"))]
	return LANG.t("F · Добавить: %s · Нужно: %s · Del отменить")%[_draft_label(row),rest]

func blueprint_action(at: Vector2, inventory: Dictionary) -> bool:
	var row := _nearest_blueprint(at)
	if row.is_empty(): return false
	if contribute_blueprint(row.id,inventory)==0 and blueprints.has(row.id):
		var why: String=row.get("blocked","")
		game._say(why if why!="" else LANG.t("Нет подходящих материалов"))
	return true

func cancel_near_blueprint(at: Vector2) -> bool:
	var row := _nearest_blueprint(at)
	if row.is_empty(): return false
	for key in MATERIALS:
		game.stock[key]+=int(row.paid.get(key,0))
	blueprints.erase(row.id)
	row.node.hide()
	row.node.queue_free()
	last_grid=""
	game.events.append({"kind":"blueprintCancel","id":row.id})
	game._say(LANG.t("Чертёж снят · Внесённое возвращено в сундук"))
	return true

func _process(dt: float) -> void:
	if blueprints.is_empty(): return
	blueprint_retry+=dt
	if blueprint_retry<.25: return
	blueprint_retry=0.0
	for id in blueprints.keys():
		_complete_blueprint(id)

func _serviceable(kind: String) -> Dictionary:
	var best := SERVICE_RANGE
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
	game._say("%s: %d / %d"%[LANG.t(NAMES[rig.type]),rig.ammo,cap])
	return true

func bolts_action() -> bool:
	var rig := _serviceable("bolt")
	if not rig.is_empty():
		if _load_rig(rig): return true
		if rig.type!="turret":
			game._say(LANG.t("У верстака нажми T с выбранной пушкой или катапультой"))
			return false
		if int(rig.ammo)>=_rig_capacity(rig):
			game._say(LANG.t("Баллиста уже заряжена"))
			return false
	if _point(game.data.meta.workbench).distance_to(game.position_xz)>3.5:
		game._say(LANG.t("T — сделать 12 болтов у верстака, зарядить у баллисты"))
		return false
	if mounts.INFO.has(selected):
		var stones := {"stone":1}
		if game.progress.camp_level<2 or not _affords(stones): return false
		_apply_cost(stones)
		items.slingstones+=4
		game._say(LANG.t("Готово: 4 заряда. У орудия нажми T"))
		return true
	var cost: Dictionary=game.siege.campaign.bolts
	if not _affords(cost):
		game._say(LANG.t("Нужны %d дерева и %d камня")%[cost.wood,cost.stone])
		return false
	_apply_cost(cost)
	items.bolts+=12
	game._say(LANG.t("Готово: 12 болтов. У баллисты нажми T"))
	game.events.append({"kind":"craftBolts","count":12,"cost":cost})
	return true

func _rebuildable(row: Dictionary) -> bool:
	return row.hp<=0 and row.type=="wall" and not row.has("mount") and is_instance_valid(row.get("node"))

# Building placement and servicing use the same center ray. The closest
# intersection wins at corners and overlaps.
func _focus_hit(row: Dictionary, origin: Vector3, ray: Vector3) -> float:
	var model: Node3D = row.node
	if is_barrier(row.type):
		var radius: float = SPECS[row.type][1]
		var height: float = SPECS[row.type][2]
		var box := AABB(Vector3(-1, 0, -radius), Vector3(2, height, radius*2))
		if row.has("sockets"):
			if row.sockets.x:
				box.position.x-=JOINT.LIP
				box.size.x+=JOINT.LIP
			if row.sockets.y: box.size.x+=JOINT.LIP
		return _ray_distance(model, box, origin, ray)
	# Gun collision height is deliberately unbounded for navigation. Pick the
	# actual parts instead, including rotating heads and replacement forge models.
	if not model.has_meta("focus_parts"):
		var parts := model.find_children("*", "MeshInstance3D", true, false)
		if model is MeshInstance3D: parts.append(model)
		model.set_meta("focus_parts", parts)
	var nearest := INF
	# A spent round or transient effect can leave the model after caching.
	for part in model.get_meta("focus_parts"):
		if not is_instance_valid(part) or not part.is_visible_in_tree() or not part.mesh: continue
		nearest = minf(nearest, _ray_distance(part, BEVELS.bounds(part).grow(.05), origin, ray))
	return nearest

func _ray_distance(part: Node3D, box: AABB, origin: Vector3, ray: Vector3) -> float:
	if is_zero_approx(part.global_basis.determinant()): return INF
	var local := part.global_transform.affine_inverse()
	var hit = box.intersects_ray(local * origin, local.basis * ray)
	if hit == null: return INF
	return origin.distance_squared_to(part.global_transform * hit)

func _center_target() -> Dictionary:
	if not wall_site.is_empty(): return {}
	if game.hp <= 0 or not game.play_focused or game.siege.phase not in ["prep","wave"] or get_tree().paused:
		return {}
	var cam: Camera3D = game.cam
	var center: Vector2 = game.aim_pixel()
	var origin := cam.project_ray_origin(center)
	var ray := cam.project_ray_normal(center)
	var best := INF
	var target := {}
	for row in nearby(game.position_xz):
		if row.hp <= 0 or not game.arcade_horde.STRUCTURES.has(row.type): continue
		if _at(row).distance_squared_to(game.position_xz) > SERVICE_RANGE * SERVICE_RANGE: continue
		if not is_instance_valid(row.get("node")) or not row.node.is_visible_in_tree(): continue
		var distance := _focus_hit(row, origin, ray)
		if distance < best:
			best = distance
			target = row
	return target

func obstructs_placement(point: Vector2) -> bool:
	# A tower outside service reach is still a tower, even when the terrain
	# ray intersects an otherwise empty construction site behind its model.
	if records.is_empty(): return false
	var pixel: Vector2 = game.aim_pixel()
	var origin: Vector3 = game.cam.project_ray_origin(pixel)
	var ray: Vector3 = game.cam.project_ray_normal(pixel)
	var end := Vector3(point.x,game.ground(point),point.y)
	for row in along(game.position_xz,point):
		if row.hp <= 0 or not game.arcade_horde.STRUCTURES.has(row.type): continue
		var at := _at(row)
		if at.distance_squared_to(game.position_xz) <= SERVICE_RANGE * SERVICE_RANGE: continue
		if _point_gap(at,game.position_xz,point) > 2.0: continue
		if not is_instance_valid(row.get("node")) or not row.node.is_visible_in_tree(): continue
		if _focus_hit(row,origin,ray) < origin.distance_squared_to(end): return true
	return false

func update_focus() -> void:
	var row := _center_target()
	if selected=="":
		if mounts.RIGS.has(row.get("type","")): tower_range.present(self,row,row.node)
		else: tower_range.hide()
	focused_id = row.get("id","")
	if focused_id != dismantle_id: cancel_dismantle()
	if focused_id != repair.id: cancel_repair()
	show_focus(row)
	var action: String=""
	if not game.battle_forge.armed.is_empty():
		if game.battle_forge.armed.target!=focused_id: action=LANG.t("ПКМ · Отменить")
		elif game.battle_forge.armed.card is int: action=LANG.t("ЛКМ · Слить   ПКМ · Отменить")
		else: action=LANG.t("ЛКМ · Усилить   ПКМ · Отменить")
	elif selected=="wall":
		action=LANG.t("Зажми ЛКМ · Кладка") if wall_site.is_empty() else LANG.t("Отпусти для отмены")
	elif selected!="":
		action=LANG.t("ЛКМ · Поставить   ПКМ · Отменить")
	elif row.get("idle_reason","")!="":
		action=LANG.t(row.idle_reason)
	if row.get("fusion_depth",3)<3 and selected=="" and game.battle_forge.armed.is_empty():
		if not action.is_empty(): action+="   ·   "
		action+=LANG.t("C · Слияние")
	game.crosshair.set_action(action)

func show_focus(row: Dictionary) -> void:
	game.crosshair.show_target(_focus_hint(row),row.get("boosts",{}))

func _selected_target() -> Dictionary:
	# A disappearing target must never redirect an action to its neighbour.
	if focused_id == "" or not game.crosshair.hint.visible: return {}
	var row := _center_target()
	return row if row.get("id","") == focused_id else {}

func _focus_hint(row: Dictionary) -> String:
	if row.is_empty(): return ""
	var key_color := UI.GOLD if row.hp < row.max_hp else UI.MUTED
	var gold := UI.GOLD.to_html(false)
	return (LANG.t("[color=#%s]%s[/color]\nПрочность   %d / %d\n") +
		LANG.t("[color=#%s]У (E)[/color]    Ремонт · держать\n[color=#%s]Й (Q)[/color]    Разобрать")) % [
		gold, game.battle_forge._rig_name(row), row.hp, row.max_hp, key_color.to_html(false), gold] + ("\n"+LANG.t(row.idle_reason) if not row.get("idle_reason","").is_empty() else "")

func begin_dismantle() -> void:
	if not dismantle_id.is_empty(): return
	var row := _selected_target()
	if row.is_empty(): return
	cancel_repair()
	dismantle_id = row.id
	dismantle_elapsed = 0.0

func cancel_dismantle() -> void:
	if dismantle_id.is_empty(): return
	dismantle_id = ""
	dismantle_elapsed = 0.0
	if is_instance_valid(game.crosshair): game.crosshair.set_hold(0.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		cancel_wall()
		cancel_dismantle()
		cancel_repair()
		crew_repair.stop(game)

func tick_dismantle(dt: float) -> void:
	if dismantle_id.is_empty(): return
	var row := _selected_target()
	if row.get("id","") != dismantle_id:
		cancel_dismantle()
		return
	dismantle_elapsed += dt
	if dismantle_elapsed + 0.000001 < DISMANTLE_SECONDS:
		game.crosshair.set_hold(dismantle_elapsed / DISMANTLE_SECONDS)
		return
	# Consume the press before the collapse. A held key cannot reach the next piece.
	cancel_dismantle()
	if game.siege.dismantle(row):
		focused_id = ""
		game.crosshair.show_target("")

func _repair_target() -> Dictionary:
	if game.arcade_horde: return _selected_target()
	return _serviceable("repair")

func _rebuild_cost(row: Dictionary) -> Dictionary:
	return {"wood":1,"stone":2} if row.type=="wall" else {"wood":2,"stone":0}

func repair_hint() -> String:
	var row:=_repair_target()
	if game.arcade_horde: return _focus_hint(row)
	if row.is_empty(): return ""
	if _rebuildable(row):
		var cost:=_rebuild_cost(row)
		return LANG.t("У (E) · Закрыть пролом: %d дерева / %d камня%s")%[cost.wood,cost.stone,"" if _affords(cost) else LANG.t(" · Не хватает материалов")]
	return LANG.t("У (E) · Починить: %s (%d / %d)")%[LANG.t(NAMES.get(row.type,"постройка")),row.hp,row.max_hp]

func _rebuild_panel(row: Dictionary, for_crew := false) -> bool:
	var reason:=_placement(row,row.id,false,for_crew)
	if reason!="":
		game._say(reason)
		return false
	var cost:=_rebuild_cost(row)
	if not _affords(cost):
		game._say(LANG.t("Чтобы закрыть пролом: %d дерева / %d камня")%[cost.wood,cost.stone])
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
	game._chips(_at(row),"stone")
	game._say(LANG.t("Пролом закрыт"))
	last_grid=""
	return true

func repair_action() -> bool:
	cancel_dismantle()
	var row := _repair_target()
	if row.is_empty():
		if not game.arcade_horde: game._say(LANG.t("Подойди к повреждённой постройке"))
		return false
	if not game.arcade_horde: return _repair_row(row)
	if row.id==crew_repair.id or game.contact_at>=0 or game.now<game.hero_motion.strike_end: return false
	if not game.rune_hammer.flight.is_empty() or not game.field_stones.windup.is_empty(): return false
	if not repair.begin(row): return false
	game.cancel_melee_input()
	hide_selection()
	return true

func cancel_repair() -> void:
	repair.stop(game)

func tick_repair(dt: float) -> void:
	if repair.id!="":
		repair.advance(game,_selected_target(),dt)
	if crew_repair.id!="":
		crew_repair.advance(game,_crew_service_target(false,crew_repair.id),dt)

func _crew_service_target(reload: bool, target := "") -> Dictionary:
	if game.siege.phase not in ["prep","wave"] or not game.crew.local_player or game.crew.hp<=0: return {}
	if not game.play_focused or get_tree().paused or not game.crew.local_focus: return {}
	if not reload and not game.arcade_horde and game.siege.phase!="prep": return {}
	var at: Vector2=game.crew.at
	var floor_y: float=game.ground(at)
	var reach:=3.51
	var closest: Dictionary={}
	for row in nearby(at):
		if row.has("mount") or (target!="" and row.id!=target): continue
		if reload:
			if row.type not in mounts.RIGS or row.hp<=0 or int(row.ammo)>=_rig_capacity(row): continue
		elif game.arcade_horde:
			if row.id==repair.id or not game.arcade_horde.STRUCTURES.has(row.type) or row.hp<=0 or row.hp>=row.max_hp: continue
		else:
			if row.type not in ["wall","gate"] or row.hp>=row.max_hp: continue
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
	var damaged:=_crew_service_target(false)
	# Frontier towers have unlimited ammo. A healthy one should never
	# intercept the guest's repair command for a nearby damaged section.
	if game.arcade_horde: return damaged
	var reload:=_crew_service_target(true)
	if reload.is_empty(): return damaged
	if damaged.is_empty(): return reload
	var at: Vector2=game.crew.at
	return reload if at.distance_squared_to(_at(reload))<at.distance_squared_to(_at(damaged)) else damaged

func crew_service_hint() -> String:
	var row:=_crew_service_choice()
	if row.is_empty(): return ""
	if game.arcade_horde and row.hp<row.max_hp:
		return LANG.t(" · Удерживай / или X для ремонта")
	if row.type in mounts.RIGS:
		var supply:=_rig_supply(row)
		if int(items[supply])<=0:
			return LANG.t(" · Нет болтов в запасе") if supply=="bolts" else LANG.t(" · Нет зарядов в запасе")
		return LANG.t(" · / или X: зарядить (%d / %d)") % [row.ammo,_rig_capacity(row)]
	var label: String=LANG.t("закрыть пролом") if _rebuildable(row) else LANG.t("чинить %s") % LANG.t(NAMES.get(row.type,"стену")).to_lower()
	var cost:=_rebuild_cost(row) if _rebuildable(row) else _panel_repair_cost(row)
	if not _affords(cost) and (_rebuildable(row) or int(items.repair)<=0):
		return LANG.t(" · Не хватает материалов: %d дерева / %d камня") % [cost.wood,cost.stone]
	return LANG.t(" · / или X: %s") % label

func crew_service_action() -> bool:
	var row:=_crew_service_choice()
	if row.is_empty(): return false
	if game.arcade_horde and row.hp<row.max_hp:
		if row.id==repair.id or game.crew.impact_at>=0 or game.crew.local_strike: return false
		return crew_repair.begin(row)
	if row.type in mounts.RIGS: return _load_rig(row,true)
	return _repair_row(row,true)

func _panel_repair_cost(row: Dictionary) -> Dictionary:
	return {"wood":0 if row.type in ["wall","edge_wall"] else 1,"stone":1 if row.type in ["wall","edge_wall"] else 0,"shard":0}

func _repair_row(row: Dictionary, for_crew := false) -> bool:
	if _rebuildable(row): return _rebuild_panel(row,for_crew)
	var heal := 0
	if int(items.repair)>0:
		items.repair-=1
		heal=ceili(float(row.max_hp)*.35)
	elif game.siege.phase=="prep" and is_panel(row.type):
		var cost := _panel_repair_cost(row)
		if _affords(cost):
			_apply_cost(cost)
			heal=ceili(float(row.max_hp)*.40)
	if heal<=0:
		game._say(LANG.t("Нужен ремонтный набор или материалы между волнами"))
		return false
	row.hp=mini(int(row.max_hp),int(row.hp)+heal)
	game._say(LANG.t("Починено: %d / %d")%[row.hp,row.max_hp])
	game.events.append({"kind":"repaired","id":row.id,"hp":row.hp,"crew":for_crew})
	if for_crew: game._chips(_at(row),"stone" if row.type=="wall" else "wood")
	return true
