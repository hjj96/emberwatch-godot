extends RefCounted
## Adapt the finished roster before scaling HP. Never change packet order,
## scheduled arrivals, reserved opponents, marksmen or encounter bosses.
const THREATS = preload("res://scenes/bestiary/threat_roster.gd")
const ROSTER = preload("res://scenes/enemy_roster.gd")
const INTRO := {3:"bats",5:"rush",6:"siege",8:"armor",12:"rush",14:"siege",16:"armor",18:"bats",20:"rush",22:"siege"}
const ROTATION := ["bats","rush","siege","armor"]
const TITLES := {"bats":"Стая летучих мышей","rush":"Быстрый натиск","siege":"Осадный отряд","armor":"Железная гвардия"}
const HASTE := 1.28

static func kind(wave: int, endless: bool, step: int) -> String:
	if not endless: return INTRO.get(wave,"")
	# Named bosses occupy the alternating endless waves.
	return ROTATION[(step/2)%ROTATION.size()] if step%2==0 else ""

static func apply(queue: Array, reserved: int, event: String) -> void:
	if event.is_empty(): return
	for i in queue.size():
		var row: Dictionary=queue[i]
		if row.get("warlord",false) or THREATS.shoots(row): continue
		if event=="armor":
			if row.threat in [4,5]: row.armored=true
			continue
		if i<reserved: continue
		if not row.has("bestiary") and not row.get("bone",false) and row.type in ["orc","runner"]:
			match event:
				"bats":
					row.merge(ROSTER.FLYER,true)
					row.erase("palette")
				"rush": row.type="runner"
				"siege": THREATS.assign(row,"03-sapper")
			row.threat=THREATS.level(row)
		if event=="rush" and row.type=="runner" and not row.get("bone",false):
			row.haste=true

# Plate adds a visible, non-regenerating outer layer. Damage, overkill,
# killing blows and loot still go through the normal hit exactly once.
static func equip(foe: Dictionary, plate: int, height: float) -> void:
	foe.plate_floor=foe.hp-plate
	if DisplayServer.get_name()=="headless": return
	var badge:=Sprite3D.new()
	badge.texture=preload("res://assets/oak/iron_guard.svg")
	badge.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	badge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scale_y:=maxf(.01,foe.node.scale.y)
	badge.pixel_size=.007/scale_y
	badge.position=Vector3.UP*(height+.16)/scale_y
	foe.node.add_child(badge)
	foe.plate_badge=badge

static func check_plate(foe: Dictionary) -> void:
	if foe.hp>foe.plate_floor: return
	foe.erase("plate_floor")
	if foe.has("plate_badge"):
		foe.plate_badge.queue_free()
		foe.erase("plate_badge")
