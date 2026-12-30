extends RefCounted
## Surface distances in metres, measured on the animated skin, including
## follow-through. X = capsule of a standing Viking, Y = flat wall, Z = tower.
## The target radius is added separately. Never inflate a navigation capsule
## to the length of an extended tongue, staff or axe.
const MAIN = preload("res://scenes/main_mode.gd")
const HERO := MAIN.HERO_BODY
const HEARTH := 1.15
const STEP := .012
const BACKSTEP := 5.2
# Positions in the profile are rounded to the nearest centimetre.
const CLEARANCE := .012
const SPAN := {
	"01-drummer":      Vector3(1.49,1.49,1.49),
	"02-horn":         Vector3(1.78,1.78,1.78),
	"03-sapper":       Vector3(1.48,1.48,1.48),
	"04-trapper":      Vector3(1.89,1.89,1.89),
	"05-cook":         Vector3(1.81,1.82,1.81),
	"06-climber":      Vector3(1.40,1.40,1.40),
	"07-ironmaw":      Vector3(1.89,1.93,1.91),
	"08-reaver":       Vector3(2.01,2.02,2.02),
	"09-abyss":        Vector3(1.34,1.39,1.36),
	"10-troll":        Vector3(2.74,2.77,2.75),
	"11-stinger":      Vector3(1.66,1.66,1.66),
	"12-hexer":        Vector3(1.96,1.96,1.96),
	"13-stump":        Vector3(1.77,1.77,1.77),
	"14-toad":         Vector3(2.64,2.64,2.64),
	"15-cap":          Vector3(1.19,1.19,1.19),
	"16-snail":        Vector3(2.49,2.57,2.49),
	"17-serpent":      Vector3(1.45,1.47,1.46),
	"18-briar":        Vector3(0.96,1.02,0.99),
	"19-hornet":       Vector3(1.03,1.03,1.03),
	"20-gargoyle":     Vector3(1.53,1.55,1.54),
	"21-wyvern":       Vector3(2.12,2.13,2.12),
	"22-moth":         Vector3(1.37,1.70,1.52),
	"23-ray":          Vector3(1.30,1.34,1.31),
	"24-bomber":       Vector3(0.88,0.88,0.88),
	"25-wraith":       Vector3(1.30,1.30,1.30),
	"26-mimic":        Vector3(1.03,1.06,1.03),
	"27-reaper":       Vector3(1.95,2.04,1.96),
	"28-bell":         Vector3(1.40,1.48,1.40),
	"29-ram":          Vector3(2.46,2.51,2.46),
	"30-kiln":         Vector3(1.82,1.83,1.83),
	"31-mummy":        Vector3(1.30,1.31,1.30),
	"32-banshee":      Vector3(1.29,1.32,1.30),
	"33-draugr":       Vector3(1.97,1.97,1.97),
	"34-skull":        Vector3(0.76,0.78,0.77),
	"35-casket":       Vector3(1.83,1.83,1.83),
	"36-vampire":      Vector3(1.49,1.50,1.49),
	"37-glacier":      Vector3(1.74,1.76,1.75),
	"38-magma":        Vector3(2.28,2.50,2.38),
	"39-oak":          Vector3(2.11,2.11,2.11),
	"40-sand":         Vector3(1.40,1.44,1.41),
	"41-copper":       Vector3(2.13,2.13,2.13),
	"42-church":       Vector3(2.11,2.11,2.11),
	"43-pyro":         Vector3(1.73,1.73,1.73),
	"44-frost":        Vector3(2.09,2.10,2.09),
	"45-necro":        Vector3(2.22,2.22,2.22),
	"46-storm":        Vector3(1.89,1.89,1.89),
	"47-plague":       Vector3(1.49,1.49,1.49),
	"48-time":         Vector3(1.89,1.89,1.89),
	"49-hydra":        Vector3(2.20,2.20,2.20),
	"50-worm":         Vector3(2.28,2.36,2.32),
	"51-cyclops":      Vector3(2.68,2.78,2.71),
	"52-slime":        Vector3(1.06,1.07,1.06),
	"53-imp":          Vector3(1.30,1.30,1.30),
	"54-gorgon":       Vector3(1.95,1.96,1.95),
	"55-grinder":      Vector3(1.62,1.62,1.62),
	"56-ballista":     Vector3(1.90,1.90,1.90),
	"57-cauldron":     Vector3(1.36,1.48,1.36),
	"58-book":         Vector3(1.05,1.05,1.05),
	"59-flail":        Vector3(1.09,1.10,1.09),
	"60-throne":       Vector3(1.96,1.96,1.96),
	"B01-gorr":        Vector3(3.56,3.56,3.56),
	"B02-matriarch":   Vector3(3.29,3.30,3.29),
	"B03-lich":        Vector3(4.05,4.11,4.07),
	"B04-crab":        Vector3(3.27,3.44,3.27),
	"B05-elder":       Vector3(2.51,2.53,2.51),
	"B06-eclipse":     Vector3(2.48,2.52,2.49),
	"B07-kraken":      Vector3(3.25,3.26,3.25),
	"B08-minotaur":    Vector3(3.61,3.90,3.63),
	"B09-glacier":     Vector3(4.16,4.16,4.16),
	"B10-dragon":      Vector3(3.11,3.23,3.22),
}

# The rigid kits share pivots. Their individual scale is applied after the
# equipment has been chosen, including raid variants and both warlords.
static func _rigid(foe: Dictionary) -> Vector3:
	match foe.family:
		"brute": return Vector3(2.08,2.10,2.09)
		"guardian": return Vector3(1.81,2.06,1.91)
		"flyer": return Vector3(.45,.49,.46)
		"mage": return Vector3(2.,2.01,2.)
		"bone": return Vector3(1.65,1.70,1.67)
		"champion": return Vector3(1.58,1.61,1.59)
	if foe.thrower: return Vector3(1.43,1.48,1.46)
	if foe.carries_bow: return Vector3(1.29,1.31,1.3)
	var plane:=1.59 if foe.family=="orc" else 1.57
	return Vector3(1.55,plane,1.55 if foe.get("short_blade",false) else 1.56)

static func bind(foe: Dictionary) -> void:
	# Bestiary rigs scale below the actor so their world-space spells stay put.
	# Rigid kits carry the same factor on the root itself.
	var front: Vector3 = SPAN[foe.bestiary]*MAIN.ACTOR_SCALE if foe.has("bestiary") else _rigid(foe)
	front = (front*foe.node.scale.y).max(Vector3.ONE*foe.body_radius)+Vector3.ONE*CLEARANCE
	foe.melee_reach=front.x+HERO
	foe.wall_reach=front.y
	foe.tower_reach=front.z
	foe.hearth_reach=front.z+HEARTH
	foe.hearth_limit2=pow(float(foe.hearth_reach)+STEP,2)
	foe.panel_span=maxf(front.y,front.z)
	foe.windup={"bone":.29,"brute":.5,"guardian":.60,"champion":.48,"mage":.34}.get(foe.family,.37)
	if foe.has("bestiary"):
		foe.windup=lerpf(.31,.56,smoothstep(1.,6.,foe.threat))
		if foe.bestiary.begins_with("B"): foe.windup=.66
	elif foe.warlord: foe.windup=.56

static func foot(shape: Array, at: Vector2) -> Vector2:
	var a := Vector2(shape[0],shape[1])
	var b := Vector2(shape[2],shape[3])
	return a if a==b else Geometry2D.get_closest_point_to_segment(at,a,b)

static func edge(foe: Dictionary, shape: Array) -> float:
	return foe.tower_reach if shape[0]==shape[2] and shape[1]==shape[3] else foe.wall_reach

# Hit the near face. A particle burst at the centre of a tower can be
# completely hidden by the masonry.
static func face(shape: Array, from: Vector2) -> Vector2:
	var point:=foot(shape,from)
	return point+point.direction_to(from)*(float(shape[4])+.035)

static func entry(from: Vector3, to: Vector3, center: Vector3, radius: float) -> Vector3:
	var hit:=Geometry3D.segment_intersects_sphere(from,to,center,radius)
	return from if hit.is_empty() else hit[0]

# A push, teleport or target switch can leave the target *inside* the
# resting silhouette. Stay in locomotion on the first step back. The
# clock field then stretches both the plant and the actual swing together.
static func preparation(foe: Dictionary, gap: float, reach: float, duration: float) -> float:
	# The rigid weapon clips already begin by drawing the wrist away.
	# Only the integrated body attacks need a separate locomotion phase.
	if not foe.has("bestiary"): return 0.
	return clampf((.72*reach-gap)/BACKSTEP,0.,duration*.46)

# Spend the beginning of a normal tell on the step, preserving attack
# cadence. Only extend it if the full retreat and strike would not fit.
static func wind_time(foe: Dictionary, gap: float, reach: float) -> float:
	return maxf(foe.windup,(reach-gap)/BACKSTEP+.12)

# If a tower prevents a straight retreat, plant beside the base before
# winding up. Pick a point on the attack circle once, so the hero is
# still free to dodge the committed swing.
static func side_plant(battle: Node3D, foe: Dictionary, mark: Vector2, aim: Vector2) -> Vector2:
	var at: Vector2=foe.at
	var radius: float=foe.melee_reach
	var rear: float=foe.silhouette_radius
	if foe.get("bestiary","")=="41-copper":
		# Leave space for both the winding key and the cocked spring glove.
		rear=maxf(rear,1.55*MAIN.ACTOR_SCALE*foe.node.scale.y)
	var end:=mark-aim*radius
	if not battle.g._blocked(end,end,0.,rear): return Vector2.INF
	for angle in [-.24,.24,-.40,.40,-.57,.57,-.72,.72]:
		var site:=mark-aim.rotated(angle)*radius
		if battle.g._blocked(site,site,0.,rear): continue
		if battle.g._blocked(at,at.lerp(site,.5),0.,foe.stats.radius): continue
		if battle.projectile_clear(battle._world(site,.58),battle._world(mark,.56),""): return site
	return Vector2.INF

# If a target walks in, or a crowd compresses the line during the wind-up,
# take a short, collision-checked settling step. Never chase a dodging target.
static func brace(battle: Node3D, foe: Dictionary, dt: float) -> void:
	var order: Dictionary
	var target: Vector2
	var aim: Vector2
	var radius: float
	if foe.has("hero_swing"):
		order=foe.hero_swing
		target=battle.g.crew.at if order.guest else battle.g.position_xz
		aim=order.aim
		radius=foe.melee_reach
	elif foe.has("wall_order"):
		order=foe.wall_order
		target=order.point
		aim=order.look
		radius=order.reach
	elif foe.has("heavy_order"):
		order=foe.heavy_order
		aim=order.aim
		target=order.mark
		radius=order.reach
	else:
		return
	var at: Vector2=foe.at
	if order.has("plant") and not at.is_equal_approx(order.plant):
		battle._move(foe,at.move_toward(order.plant,dt*BACKSTEP))
		foe.hero_aim=Vector2(foe.at).direction_to(order.mark)
		return
	var delta:=target-at
	var gap:=delta.length()
	if gap>=radius-.0005 or delta.dot(aim)<gap*.85: return
	# Plant the feet before accelerating the weapon. Leave the last third
	# of the tell for the stroke when the target has stayed still.
	var plant: float=lerpf(order.start,order.contact,.64)
	var speed:=BACKSTEP if battle.elapsed<=order.start else minf(BACKSTEP,(radius-gap)/maxf(dt,plant-battle.elapsed))
	var step:=minf(radius-gap,dt*speed)
	battle._move(foe,at-aim*step)
