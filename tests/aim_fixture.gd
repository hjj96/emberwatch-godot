extends RefCounted
## Isolated impact tests prepare a firing line through the real traverse motor.
## Acquisition tests instead advance the normal tower loop until the first shot.

const MOTION = preload("res://scenes/forge_motion.gd")
const MAX_TURN_SECONDS := 1.5
const STEP := .025

static func face(row: Dictionary, target: Dictionary) -> bool:
	return turn(row,target.at - Vector2(row.x,row.z))

static func turn(row: Dictionary, heading: Vector2) -> bool:
	for step in ceili(MAX_TURN_SECONDS/STEP):
		if MOTION.track(row,heading,STEP):
			return MOTION.aligned(row,heading)
	return false

static func wait_for_shot(battle: Node3D, row: Dictionary, dt := STEP) -> bool:
	var previous: float = row.get("last_shot",-INF)
	for step in ceili(MAX_TURN_SECONDS/dt):
		battle.elapsed += dt
		if int(row.get("forge_id",0)) > 3:
			battle.g.battle_forge.combat.tick()
		elif row.type == "turret":
			battle._turrets(dt)
		else:
			battle.heavy.tick(dt)
		if float(row.get("last_shot",-INF)) != previous:
			return row.last_shot == battle.elapsed
	return false
