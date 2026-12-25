extends Node
## A rig has exactly one deck. A deck may lose one support without losing a rig.
const LANG = preload("res://scenes/language.gd")
const RIGS := ["turret","catapult","cannon"]
const INFO := {"catapult":{"cost":{"wood":4,"stone":3,"shard":0},"camp":2,"capacity":7,"start":3},
	"cannon":{"cost":{"wood":5,"stone":5,"shard":0},"camp":3,"capacity":8,"start":4}}
var b: Node3D
var g: Node3D
var enabled := false

func deck(row: Dictionary) -> Dictionary:
	return b.storeys.slots.get(b.storeys.key("deck",Vector2(row.x,row.z),int(row.get("mount_story",b.storeys.story))),{})

func datum(row: Dictionary) -> float:
	return float(row.get("mount_y",g.ground(Vector2(row.x,row.z))))

func on_landing(id: String) -> bool:
	for stair in b.storeys.slots.values():
		if stair.type=="stairs" and (stair.landing==id or stair.get("lower","")==id): return true
	return false

func has_rig(id: String) -> bool:
	if id=="": return false
	for row in b.records.values():
		if row.hp>0 and row.get("mount","")==id: return true
	return false

func level(kind: String) -> int:
	return int(INFO.get(kind,{}).get("camp",1))

func reason(row: Dictionary,seat: Dictionary, needs_kit := true, ignore_reach := false) -> String:
	if g.siege.phase!="prep": return LANG.t("Устанавливай орудия между волнами")
	if seat.is_empty(): return LANG.t("Выбери помост на этом этаже (V)")
	if not ignore_reach and Vector2(row.x,row.z).distance_to(g.position_xz)>12: return LANG.t("Подойди к помосту")
	if has_rig(seat.id): return LANG.t("На помосте уже стоит орудие")
	if g.battle_forge:
		var placed := row.duplicate()
		placed.mount_y = seat.top
		if not g.battle_forge.swing_clear(placed,placed.get("forge_id",g.battle_forge.CHASSIS[row.type])):
			return LANG.t("Не хватает места для поворота орудий")
	if on_landing(seat.id): return LANG.t("Оставь лестничную площадку свободной")
	var at := Vector2(row.x,row.z)
	if at.distance_to(g.position_xz)<1.01 and absf(g.ground(g.position_xz)+g.air-float(seat.top))<.43:
		return LANG.t("Отойди от точки крепления")
	if g.progress.camp_level<level(row.type): return LANG.t("Нужен костёр уровня %d (P)")%level(row.type)
	if needs_kit and int(b.items[row.type])<=0: return LANG.t("Сделай комплект у верстака (F)")
	return ""

func collapse() -> void:
	for row in b.records.values():
		var seat_id: String=row.get("mount","")
		if row.hp<=0 or seat_id=="": continue
		var seat: Dictionary=b.records.get(seat_id,{})
		if not seat.is_empty() and seat.hp>0: continue
		row.hp=0
		g.siege._collapse_model(row)
		g.events.append({"kind":"mountCollapse","target":row.id,"deck":seat_id})
