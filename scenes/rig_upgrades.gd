extends Node
## Committed choices, scoped to the one reachable rig.
const BALANCE = preload("res://scenes/forge_balance.gd")
const LANG = preload("res://scenes/language.gd")
const COMBAT = preload("res://scenes/forge_combat.gd")
var b: Node3D
var g: Node3D
var config: Dictionary

func setup(builder: Node3D,game: Node3D) -> void:
	b=builder
	g=game
	refresh_language()

func refresh_language() -> void:
	config=BALANCE.artillery()
	LANG.localize_rows(config)
	for kind in ["turret","cannon"]:
		var power: Dictionary = config[kind].power
		power.description = power.description % base_damage(power.damage)

func profile(kind: String,path := "") -> Dictionary:
	return config[kind].get(path,config[kind].base)

# Against ten bodies, double the previous cadence and quintuple each
# damaging impact. Durations and the shared card budget stay independent.
const TOWER_DAMAGE_SCALE := 1.08 * 5.0
const TOWER_FIRE_RATE := 2.0 * 2.0
const TOWER_RANGE_SCALE := .70
# Damage and rate multiply, so they share one x3 budget. Calculate in
# percentage points and round the ceiling DOWN to a legal five-point step.
const BOOST_CAP := {"damage":200,"rate":200,"range":200,"size":100}
const DPS_BUDGET := 300 * 100
const LIMIT_HINT := "Достигнут лимит улучшений"

static func boost_limit(bonuses: Dictionary, stat: String) -> int:
	if stat not in ["damage","rate"]: return BOOST_CAP[stat]
	var other := "rate" if stat=="damage" else "damage"
	var factor := 100 + clampi(int(bonuses.get(other,0)),0,BOOST_CAP[other])
	return 5 * floori(float(DPS_BUDGET) / (5 * factor)) - 100

static func boost_gain(bonuses: Dictionary, card: Dictionary) -> int:
	var current := int(bonuses.get(card.stat,0))
	var limit := boost_limit(bonuses,card.stat)
	var room := limit-current
	if room<=0: return 0
	if card.stat=="size" or current==0: return mini(room,card.percent)
	# Repeated cards taper as the remaining space shrinks.
	var gain := int(card.percent)*maxf(.25,float(room)/limit)
	return mini(room, maxi(5, 5*roundi(gain/5.0)))

# A malformed or old bonus pair must not bypass the cap in live combat.
func run_multiplier(row: Dictionary, stat: String) -> float:
	if not row.has("boosts"): return 1.0
	var limit: int=boost_limit(row.boosts,stat) if stat=="rate" else BOOST_CAP[stat]
	return 1.0 + clampi(int(row.boosts.get(stat,0)),0,limit) * .01

# Apply once at launch, before rounding each hit. Support towers use the
# card multiplier alone because their damage stat controls effect duration.
func damage_multiplier(row: Dictionary) -> float:
	var bonus := run_multiplier(row,"damage")
	var id := int(row.get("forge_id",0))
	if id in COMBAT.ICE_TOWERS or id in COMBAT.FIRE_TOWERS: return bonus
	return TOWER_DAMAGE_SCALE * bonus

static func base_damage(raw: int) -> int:
	return roundi(raw*TOWER_DAMAGE_SCALE)

# Art and footprint are deliberately separate. Shrinking the original mesh
# must not change the existing blast, path, firing range or direct hit.
const PROJECTILE_SCALE := .8

func projectile_scale(row: Dictionary) -> float:
	return PROJECTILE_SCALE * run_multiplier(row,"size")

static func base_interval(authored: float) -> float:
	return authored/TOWER_FIRE_RATE

func firing_interval(row: Dictionary, authored: float) -> float:
	return base_interval(authored)/run_multiplier(row,"rate")

static func base_range(authored: float) -> float:
	return authored*TOWER_RANGE_SCALE

func firing_range(row: Dictionary, authored: float) -> float:
	return base_range(authored)*run_multiplier(row,"range")

func bolt_range(row: Dictionary, cycle: Dictionary) -> float:
	return firing_range(row,cycle.range)

# Runner resistance is applied before the tower and card multipliers.
static func runner_damage(damage: int) -> int:
	return roundi(damage*.65)

func starter_impact(foe: Dictionary, damage: int) -> int:
	if foe.family == "runner" and not foe.get("thrower",false) and not foe.get("archer",false):
		return runner_damage(damage)
	return damage

func offer(row: Dictionary, path: String) -> Dictionary:
	var info := profile(row.type,path)
	if int(row.get("forge_id",0)) <= 3: return info
	# Keep the cost and capacity of the chassis. Forged weapons have their
	# own fire cycle, so the base artillery's tooltip would be misleading.
	var forged := info.duplicate()
	forged.name = LANG.t("Мощь") if path == "power" else LANG.t("Контроль")
	if path == "power":
		forged.description = LANG.t("+%d к базовому урону")%BALANCE.power_bonus(COMBAT.ATTACKS[row.forge_id][1])
		if int(row.forge_id) in COMBAT.ICE_TOWERS: forged.description = LANG.t("+0,35 с замедления льдом")
		if int(row.forge_id) in COMBAT.FIRE_TOWERS: forged.description = LANG.t("+0,35 с уязвимости")
	else:
		forged.description = LANG.t("Перезарядка короче на 11 %")
	return forged

func _reason(row: Dictionary,info: Dictionary) -> String:
	if g.siege.phase!="prep": return LANG.t("Улучшай орудия между волнами")
	if row.get("branch","")!="": return LANG.t("У этого орудия уже выбрана ветка")
	if g.progress.camp_level<int(info.camp): return LANG.t("Сначала нужен костёр уровня %d (P)")%int(info.camp)
	if not b._affords(info.cost): return LANG.t("Не хватает материалов в сундуке")
	return ""

func set_visual(row: Dictionary) -> void:
	if int(row.get("forge_id",0)) > 3:
		_forge_badge(row.node, row.get("branch",""))
		return
	for path in ["power","control"]:
		var part: Node3D=row.node.find_child("Upgrade_"+path+"*",true,false)
		if is_instance_valid(part): part.visible=path==row.get("branch","")

func _forge_badge(model: Node3D, path: String) -> void:
	# A gold single band or twin ice-blue bands, readable from either camera.
	for kind in ["power","control"]:
		var badge: Node3D = model.get_node_or_null("Upgrade_"+kind)
		if badge:
			badge.visible = path == kind
			continue
		if path != kind: continue
		badge = Node3D.new()
		badge.name = "Upgrade_"+kind
		model.add_child(badge)
		var metal := StandardMaterial3D.new()
		metal.albedo_color = Color("#ffb03d") if kind=="power" else Color("#65e6fc")
		metal.metallic = .38
		metal.roughness = .33
		metal.emission_enabled = true
		metal.emission = metal.albedo_color * .55
		var ring := TorusMesh.new()
		ring.outer_radius = 1.14
		ring.inner_radius = 1.03 if kind=="power" else 1.08
		ring.rings = 12
		ring.ring_segments = 5
		ring.material = metal
		for i in (1 if kind=="power" else 2):
			var band := MeshInstance3D.new()
			band.mesh = ring
			band.position.y = .16 + .14*i
			band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			badge.add_child(band)

func buy(path: String) -> bool:
	if path not in ["power","control"]: return false
	var row: Dictionary=b._serviceable("bolt")
	if row.is_empty():
		g._say(LANG.t("Подойди к орудию на его уровне"))
		return false
	var info := offer(row,path)
	var why:=_reason(row,info)
	if why!="":
		g._say(why)
		return false
	b._apply_cost(info.cost)
	row.branch=path
	set_visual(row)
	g.events.append({"kind":"rigUpgrade","item":row.type,"target":row.id,"branch":path,"cost":info.cost})
	g._say("%s: %s"%[info.name,info.description])
	return true

func label(row: Dictionary) -> String:
	if row.is_empty(): return ""
	var path: String=row.get("branch","")
	if path!="":
		var chosen:=offer(row,path)
		return "%s  ·  %s"%[chosen.name,chosen.description]
	if g.siege.phase!="prep": return ""
	var text: Array[String]=[]
	for p in ["power","control"]:
		var info:=offer(row,p)
		text.append(LANG.t("%s %s (дерево ×%d / камень ×%d / осколки ×%d)")%["Z" if p=="power" else "X",info.name,int(info.cost.wood),int(info.cost.stone),int(info.cost.shard)])
	return "    ·    ".join(text)
