extends RefCounted
## Events may change the species, but never its threat band or ranged quota.
const THREATS = preload("res://scenes/bestiary/threat_roster.gd")
const ROSTER = preload("res://scenes/enemy_roster.gd")
const INTRO := {3:"bats",5:"rush",6:"siege",8:"armor",12:"rush",14:"siege",16:"armor",18:"wings",20:"rush",22:"siege"}
const ROTATION := ["wings","rush","siege","armor"]
const TITLES := {"bats":"Стая летучих мышей","wings":"Налёт горгулий и виверн","rush":"Быстрый натиск","siege":"Осадный отряд","armor":"Железная гвардия"}
const HASTE := 1.28
const SIEGE := {2:"03-sapper",3:"55-grinder",4:"30-kiln",5:"29-ram"}
const WINGS := ["20-gargoyle","21-wyvern"]

static func kind(wave: int, endless: bool, step: int) -> String:
	if not endless: return INTRO.get(wave,"")
	# Named bosses occupy the alternating endless waves.
	return ROTATION[(step/2)%ROTATION.size()] if step%2==0 else ""

static func apply(actors: Array[Dictionary], event: String) -> void:
	if event.is_empty(): return
	var eligible:=0
	for i in actors.size():
		var actor:=actors[i]
		if actor.get("warlord",false) or actor.threat==6: continue
		var ranged:=THREATS.shoots(actor)
		match event:
			"armor":
				if actor.threat in [4,5] and not ranged: actor.plate=ceili(actor.hp*.20)
			"rush":
				if ranged or actor.type=="flyer" or actor.get("bone",false): continue
				if actor.type=="runner" or (actor.threat>=3 and eligible%3==0): actor.haste=true
				eligible+=1
			"bats":
				if actor.threat!=1 or ranged or i<4: continue
				if eligible%2==0: actors[i]=_specialist(ROSTER.FLYER.duplicate())
				eligible+=1
			"wings":
				if actor.threat!=4: continue
				if eligible%2==0: actors[i]=_skin(WINGS[int(ranged)])
				eligible+=1
			"siege":
				if ranged or not SIEGE.has(actor.threat): continue
				if eligible%3==0: actors[i]=_skin(SIEGE[actor.threat])
				eligible+=1

static func _skin(id: String) -> Dictionary:
	var actor: Dictionary={}
	THREATS.assign(actor,id)
	return _specialist(actor)

static func _specialist(actor: Dictionary) -> Dictionary:
	actor.threat=THREATS.level(actor)
	actor.hp=THREATS.health(actor)
	return actor

# A separate, visible non-regenerating pool. Neither heals nor revives can
# bring back the plate, and overflow reaches the usual damage entry once.
static func equip(foe: Dictionary, plate: int, height: float) -> void:
	foe.plate=plate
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

static func absorb(foe: Dictionary, damage: int) -> int:
	var spent:=mini(damage,foe.plate)
	foe.plate-=spent
	if foe.plate==0:
		foe.erase("plate")
		if foe.has("plate_badge"):
			foe.plate_badge.queue_free()
			foe.erase("plate_badge")
	return damage-spent
