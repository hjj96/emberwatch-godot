extends Node3D
## Short, interruptible secondary attacks. Lock a position once, then simulate
## each projectile independently of its shooter, on the battle clock.
# Element, reach in metres, recharge in seconds, fraction of melee damage.
const PROFILES := {
	"08-reaver":   ["venom", 6.4, 6.5, .76],
	"09-abyss":    ["void",  8.6, 5.2, .78],
	"12-hexer":    ["shard", 8.8, 5.7, .74],
	"17-serpent":  ["venom", 6.8, 5.8, .82],
	"21-wyvern":   ["fire",  8.2, 5.8, .80],
	"23-ray":      ["storm", 7.6, 5.4, .76],
	"24-bomber":   ["bomb",  8.5, 6.8, .95],
	"34-skull":    ["fire",  6.9, 5.2, .76],
	"43-pyro":     ["fire",  8.6, 4.8, .82],
	"44-frost":    ["ice",   8.3, 5.2, .80],
	"45-necro":    ["soul",  8.1, 5.7, .78],
	"46-storm":    ["storm", 9.0, 5.4, .76],
	"47-plague":   ["flask", 7.5, 6.0, .85],
	"48-time":     ["time",  8.0, 5.6, .75],
	"49-hydra":    ["venom", 7.5, 6.2, .80],
	"56-ballista": ["bolt", 10.0, 6.4, .96],
	"57-cauldron": ["flask", 7.3, 5.8, .85],
	"58-book":     ["rune",  7.9, 5.1, .78],
}
const COLORS := {
	"venom":Color("#a1ef48"), "void":Color("#ec62ff"), "shard":Color("#ae97ff"),
	"fire":Color("#ff742c"), "storm":Color("#6af8ff"), "bomb":Color("#ffae38"),
	"ice":Color("#78caff"), "soul":Color("#3fffbc"), "flask":Color("#68e142"),
	"time":Color("#ffdc6b"), "bolt":Color("#eebc74"), "rune":Color("#fc84cf"),
}
const TOWERS := ["turret", "catapult", "cannon"]
const MIN_RANGE := 2.4
const MAX_DRAWS := 3
var battle: Node3D
var draws := {}
var shots: Array[Dictionary] = []
var poison := {}
var _meshes := {}

func _visual(kind: String, marker := false) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless": return null
	var key := kind + ("_ring" if marker else "")
	if not _meshes.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = COLORS[kind]
		var mesh: PrimitiveMesh
		if marker:
			var ring := TorusMesh.new()
			ring.inner_radius = .48
			ring.outer_radius = .53
			ring.rings = 24
			ring.ring_segments = 5
			mesh = ring
		elif kind in ["bolt", "shard", "ice", "storm"]:
			var dart := CylinderMesh.new()
			dart.top_radius = .01
			dart.bottom_radius = .07
			dart.height = .77
			dart.radial_segments = 5
			mesh = dart
		else:
			var orb := SphereMesh.new()
			orb.radius = .145
			orb.height = .29
			orb.radial_segments = 8
			orb.rings = 4
			mesh = orb
		mesh.material = mat
		_meshes[key] = mesh
	var node := MeshInstance3D.new()
	node.mesh = _meshes[key]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _source(foe: Dictionary, direction: Vector2) -> Vector3:
	var actor: Node3D = foe.node
	if actor.cast_bone >= 0:
		var rig: Skeleton3D = actor.rig
		var point := rig.to_global(rig.get_bone_global_pose(actor.cast_bone).origin)
		if foe.bestiary == "08-reaver":
			point += Vector3(direction.x * .21, -.13, direction.y * .21)
		return point
	return battle._world(foe.at + direction * .43, actor.crown_height * .64)

func _target(foe: Dictionary, reach: float) -> Dictionary:
	var g: Node3D = battle.g
	var at: Vector2 = foe.at
	var gap := at.distance_to(g.position_xz)
	if gap < MIN_RANGE or (g.crew.local_player and at.distance_to(g.crew.at) < MIN_RANGE):
		return {}
	if g.hp > 0 and g.now >= g.recover_at and gap <= reach:
		return {"id":"", "to":battle._world(g.position_xz, g.air + .96)}
	var closest := {}
	for row in g.build.records.values():
		if row.type not in TOWERS or row.hp <= 0: continue
		var d := at.distance_to(Vector2(row.x, row.z))
		if d < MIN_RANGE or d > reach: continue
		reach = d
		closest = {"id":row.id, "to":battle._muzzle(row, 1.0)}
	return closest

func update(foe: Dictionary) -> bool:
	var now: float = battle.elapsed
	if foe.has("ranged_order"):
		var order: Dictionary = foe.ranged_order
		if now >= order.contact:
			_release(foe, order)
		elif is_instance_valid(order.orb):
			order.orb.position = _source(foe, foe.ranged_aim)
			order.orb.scale = Vector3.ONE * lerpf(.35, 1.23, inverse_lerp(order.start, order.contact, now))
		return true
	if not PROFILES.has(foe.bestiary) or foe.has("forest_edge") or foe.has("hex_order"): return false
	if now < maxf(foe.next, foe.get("ranged_ready", 0.0)) or draws.size() >= MAX_DRAWS or shots.size() >= 5: return false
	var profile: Array = PROFILES[foe.bestiary]
	foe.ranged_ready = now + .23
	var target := _target(foe, profile[1])
	if target.is_empty(): return false
	var at: Vector2 = foe.at
	var aim := at.direction_to(Vector2(target.to.x, target.to.z))
	var origin: Vector3 = battle._world(at + aim * .39, foe.node.crown_height * .64)
	var kind: String = profile[0]
	var arc := 1.45 if kind in ["flask", "bomb"] else .53 if kind == "venom" else .08
	if not battle.projectile_clear(origin, target.to, target.id, "", arc): return false
	var marker := _visual(kind, true)
	var orb := _visual(kind)
	if marker:
		marker.position = battle._world(Vector2(target.to.x, target.to.z), .085)
		orb.position = _source(foe, aim)
		orb.scale = Vector3.ONE * .35
	foe.ranged_aim = aim
	foe.ranged_order = {"start":now, "contact":now + .68 + .05 * (int(foe.march_id) % 4),
			"kind":kind, "arc":arc, "to":target.to, "target":target.id, "marker":marker, "orb":orb}
	draws[foe.id] = foe
	battle.g.events.append({"kind":"bestiaryAim", "source":foe.id, "element":kind, "at":target.to})
	return true

func _release(foe: Dictionary, order: Dictionary) -> void:
	var profile: Array = PROFILES[foe.bestiary]
	draws.erase(foe.id)
	foe.erase("ranged_order")
	foe.throw_released = battle.elapsed
	foe.ranged_ready = battle.elapsed + profile[2]
	foe.next = battle.elapsed + .65
	foe.hex_next = maxf(foe.hex_next, foe.ranged_ready)
	var origin := _source(foe, foe.ranged_aim)
	var speed := 16.0 if order.kind in ["bolt", "storm"] else 10.5
	order.merge({"from":origin, "last":origin, "source":foe.id, "launch":battle.elapsed,
			"damage":maxi(1, roundi(foe.stats.damage * profile[3])),
			"duration":maxf(.24, origin.distance_to(order.to) / speed)})
	shots.append(order)
	battle.g.events.append({"kind":"bestiaryLaunch", "source":foe.id, "element":order.kind, "at":order.to, "origin":foe.at})

func _dispose(order: Dictionary) -> void:
	for node in [order.marker, order.orb]:
		if is_instance_valid(node): node.queue_free()

func interrupt(foe: Dictionary) -> void:
	if not foe.has("ranged_order"): return
	_dispose(foe.ranged_order)
	draws.erase(foe.id)
	foe.erase("ranged_order")
	foe.ranged_ready = battle.elapsed + 1.25

func _hit(shot: Dictionary) -> bool:
	var g: Node3D = battle.g
	if not shot.target.is_empty():
		var tower: Dictionary = g.build.records.get(shot.target, {})
		if tower.is_empty() or tower.hp <= 0 or tower.type not in TOWERS: return false
		if Vector2(tower.x, tower.z).distance_to(Vector2(shot.to.x, shot.to.z)) > .2: return false
		battle._structure_hit(tower, {"id":shot.source}, int(shot.damage))
		return true
	var toxic: bool = shot.kind in ["venom", "flask"]
	var tick_damage := maxi(1, roundi(shot.damage * .20)) if toxic else 0
	if not g.hurt_hero(shot.damage - 2 * tick_damage, shot.source): return false
	# Refresh a single poison instead of stacking simultaneous spits.
	if toxic and g.hp > 0:
		poison = {"source":shot.source, "damage":tick_damage, "next":battle.elapsed + .6, "left":2}
	return true

func tick() -> void:
	if not poison.is_empty():
		if battle.g.hp <= 0 or battle.g.now < battle.g.recover_at:
			poison.clear()
		elif battle.elapsed >= poison.next:
			battle.g.hurt_hero(poison.damage, poison.source)
			poison.next += .6
			poison.left -= 1
			if poison.left == 0: poison.clear()
	if shots.is_empty(): return
	var center: Vector3 = battle._world(battle.g.position_xz, battle.g.air + .96)
	for i in range(shots.size() - 1, -1, -1):
		var shot := shots[i]
		var u := clampf((battle.elapsed - shot.launch) / shot.duration, 0.0, 1.0)
		var point: Vector3 = shot.from.lerp(shot.to, u)
		point.y += shot.arc * sin(PI * u)
		var closest := Geometry3D.get_closest_point_to_segment(center, shot.last, point)
		var touches: bool = shot.target.is_empty() and center.distance_to(closest) < .48
		var blocked: bool = not battle.projectile_clear(shot.last, closest if touches else point, shot.target)
		if blocked or touches or u >= 1.0:
			var hit: bool = not blocked and (touches or not shot.target.is_empty()) and _hit(shot)
			battle.g.events.append({"kind":"bestiaryImpact", "source":shot.source,
					"element":shot.kind, "hit":hit, "blocked":blocked, "at":Vector2(point.x,point.z)})
			if is_instance_valid(battle.tide_fx):
				battle.tide_fx.pulse(point, COLORS[shot.kind], .73)
			_dispose(shot)
			shots.remove_at(i)
		else:
			if is_instance_valid(shot.orb):
				shot.orb.position = point
				var direction := Vector3(shot.last).direction_to(point)
				if direction.length_squared() > .001:
					shot.orb.quaternion = Quaternion(Vector3.UP, direction)
			shot.last = point

func reset() -> void:
	for foe in draws.values(): interrupt(foe)
	for shot in shots: _dispose(shot)
	shots.clear()
	poison.clear()
