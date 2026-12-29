extends RefCounted
## Frame both ends of a volley in the overhead view. Read existing target
## locks and shots, so framing never decides which enemies a tower can hit.
const BASE_HEIGHT := 13.5
const MAX_EXTRA := .38
const MAX_HEIGHT := BASE_HEIGHT * (1.0 + MAX_EXTRA)
const HOLD_SECONDS := 1.45

var _peak := 0.0
var _hold_until := 0.0

func _extent(cam: Camera3D, frame: Vector2, point: Vector3) -> float:
	# unproject_position accounts for pitch, slopes, aspect and the
	# offset between the reticle and the hero's feet. Leave room for HUD.
	var edge := (cam.unproject_position(point)/frame-Vector2(.5,.5)).abs()
	return cam.size*maxf(edge.x/.46,edge.y/.42)

func _pair(g: Node3D, frame: Vector2, tower: Vector2, target: Vector2) -> float:
	# A distant outpost fighting beyond the player shouldn't hold the
	# camera at maximum zoom for an entire wave.
	if tower.distance_squared_to(g.position_xz) > 20*20 and target.distance_squared_to(g.position_xz) > 20*20:
		return 0.0
	var a := Vector3(tower.x,g.ground(tower)+g.build.PLATFORM.HEIGHT+.5,tower.y)
	var b := Vector3(target.x,g.ground(target)+.8*g.siege.ThreatRoster.FIELD_SCALE,target.y)
	return maxf(_extent(g.cam,frame,a),_extent(g.cam,frame,b))

# The limit is often reached by the first tower in large fights. Avoid
# projecting the remaining weapons and every missile once the view is full.
func _required_height(g: Node3D, frame: Vector2) -> float:
	var height := 0.0
	for row: Dictionary in g.build.records.values():
		if row.hp <= 0 or not row.has("forge_id"): continue
		var lock: Dictionary = row.get("forge_tracking",row.get("bolt_tracking",{}))
		var group: Array = row.get("heavy_tracking",[])
		if not group.is_empty(): lock = group.front()
		if lock.get("hp",0) > 0:
			height = maxf(height,_pair(g,frame,Vector2(row.x,row.z),lock.at))
			if height >= MAX_HEIGHT: return MAX_HEIGHT
	# A weapon already facing the target can launch and release its lock
	# in a single physics tick. Keep these shots in the same calculation.
	for bolt: Dictionary in g.siege.arcade_volley.bolts:
		height = maxf(height,_pair(g,frame,bolt.from,Vector2(bolt.goal.x,bolt.goal.z)))
		if height >= MAX_HEIGHT: return MAX_HEIGHT
	for shot: Dictionary in g.siege.heavy.in_flight:
		height = maxf(height,_pair(g,frame,Vector2(shot.src.x,shot.src.z),shot.aim))
		if height >= MAX_HEIGHT: return MAX_HEIGHT
	for shot: Dictionary in g.battle_forge.combat.pending:
		if shot.has("origin") and shot.has("aim"):
			height = maxf(height,_pair(g,frame,shot.origin,shot.aim))
			if height >= MAX_HEIGHT: return MAX_HEIGHT
	return height

func sample(g: Node3D) -> float:
	var frame := g.get_viewport().get_visible_rect().size
	if frame.x < 1 or frame.y < 1: return 0.0
	var height := _required_height(g,frame)
	var needed := clampf(height/BASE_HEIGHT-1.0,0.0,MAX_EXTRA)
	if needed >= _peak or g.now >= _hold_until:
		_peak = needed
		_hold_until = g.now+HOLD_SECONDS
	return _peak
