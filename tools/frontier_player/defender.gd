extends RefCounted
## Protect the hearth and intercept stragglers without chasing the wave
## to its spawn. Both combat and construction share the same movement.
const Controls = preload("res://tools/frontier_player/controls.gd")
const Forms = preload("res://scenes/hero/techniques.gd")
var controls: Controls
var g: Node3D
var target := ""
var next_weapon := 48.0
var quiet := 0.0

func _init(input: Controls) -> void:
	controls = input
	g = controls.g

func cast() -> bool:
	var call: Node = g.hearth_call
	if call.age >= 0: return call.age < .94
	if call.charge < 1: return false
	var camp := 0
	var hero := 0
	for foe: Dictionary in g.siege.enemies:
		if call.in_reach(foe,Vector2.ZERO): camp+=1
		if call.in_reach(foe,g.position_xz): hero+=1
	var away:=hero>=camp+2
	var close:=hero if away else camp
	if close>=3 or (close>=1 and g.hp<50):
		controls.key(KEY_G,away)
		return call.age >= 0
	return false

func _choose(radius: float) -> Dictionary:
	var best := INF
	var chosen := {}
	for foe: Dictionary in g.siege.enemies:
		if foe.hp <= 0: continue
		var p: Vector2 = foe.at
		if p.length_squared() > radius*radius: continue
		var score: float = p.length() + .68*p.distance_to(g.position_xz)
		if foe.id == target: score -= 2.4
		if foe.family == "flyer": score += 1.2
		if score < best:
			best = score
			chosen = foe
	return chosen

func _guard(dt: float) -> void:
	controls.release()
	target = ""
	var post := Vector2(-1.9 if g.position_xz.x < 0 else 1.9,1.3)
	if g.build.records.size() == 1:
		post = Vector2(-6.9,-1.3)
	if g.position_xz.distance_to(post) > .48:
		controls.walk(controls.towards(post))
	else:
		controls.walk()
		if g.build.records.size() == 1:
			controls.look(1.12,.68,dt*.38)
		else:
			controls.look(0,.93,dt*.39)
		if g.arcade_horde.break_left > 0 and g.siege.enemies.size() < 4:
			quiet += dt
			if quiet > 4:
				controls.key(KEY_ENTER)
				quiet = 0
		else:
			quiet = 0

# A straight approach can end inside the fire or on the opposite side of
# a wall. Find an accessible striking position with a clear line to the mob.
func _approach(p: Vector2, early: bool) -> Vector2:
	var origin: Vector2 = g.position_xz
	var back := p.direction_to(origin)
	# Stay inside reach even when the controller stops .42 m short.
	var gap:=float(Forms.STEPS[g.hero_kit.weapon][0].reach)-.55
	var goal := (p+back*gap).limit_length(10.8 if early else 8.8)
	if p.distance_to(origin) > 8: return goal
	var best := INF
	for turn in [0,1,-1,2,-2,3,-3,4]:
		var candidate := p+back.rotated(turn*PI*.25)*gap
		if candidate.length_squared() > 11*11 or g._blocked(candidate,candidate,0,.39,"",false): continue
		if not g.siege._line_clear(candidate,p,"",.78): continue
		var cost := origin.distance_to(candidate)
		if not controls.clear(origin,candidate): cost += 6
		elif turn == 0: return candidate
		if cost < best:
			best = cost
			goal = candidate
	return goal

func step(dt: float) -> void:
	if g.now > next_weapon and not g.melee_held:
		controls.key(KEY_F)
		next_weapon = g.now+66
	var early: bool = g.build.records.size() == 1
	var foe := _choose(34.0 if early else 15.0)
	if foe.is_empty():
		_guard(dt)
		return
	quiet = 0
	target = foe.id
	var p: Vector2 = foe.at
	var delta: Vector2 = p-g.position_xz
	var heading := -Vector2.UP.angle_to(delta)
	if absf(angle_difference(g.yaw,heading)) > .1:
		controls.look(heading,.84,dt*(.77 if delta.length() < 5 else .47))
	var reach := Forms.contains(Forms.STEPS[g.hero_kit.weapon][0],delta,Vector2.UP.rotated(-g.yaw))
	if reach and g.siege._line_clear(g.position_xz,p,"",.78):
		controls.walk()
		if not g.melee_held: controls.mouse(MOUSE_BUTTON_LEFT)
	else:
		controls.release()
		var goal := _approach(p,early)
		var gap: float = g.position_xz.distance_to(goal)
		controls.walk(controls.towards(goal) if gap > .42 else Vector2.ZERO, gap > 4.8)
