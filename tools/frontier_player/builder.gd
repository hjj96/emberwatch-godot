extends RefCounted
## One job at a time. Progress is owned by Build, never by this state machine.
const Plan = preload("res://tools/frontier_player/fort_plan.gd")
const Controls = preload("res://tools/frontier_player/controls.gd")
enum { WALK, AIM, PREVIEW, HOLD }

var plan := Plan.new()
var controls: Controls
var g: Node3D
var job := {}
var failed := {}
var stage := WALK
var until := 0.0
var started := 0.0
var next_check := 0.0
var delay := 0.0
var sections := 0
var built := 0

func _init(input: Controls) -> void:
	controls = input
	g = controls.g

func danger(radius := 3.2) -> bool:
	for foe: Dictionary in g.siege.enemies:
		if foe.hp <= 0: continue
		var p: Vector2 = foe.at
		if p.length_squared() < 3.0*3.0: return true
		if p.distance_squared_to(g.position_xz) < radius*radius and g.siege._line_clear(g.position_xz,p,"",.78):
			return true
	return false

func _done(ok: bool, why := "") -> void:
	controls.release()
	if (g.build.selected != "" or not g.battle_forge.armed.is_empty()) and not g.get_tree().paused: controls.mouse(MOUSE_BUTTON_RIGHT)
	controls.walk()
	if ok:
		failed.erase(job.site)
		if job.kind == "wall": built += 1
	else:
		failed[job.site] = g.now + (1.0 if why=="danger" else 4.0)
	print("JOB ",snappedf(g.now,.01)," ",job.kind," ",job.site," ",ok," ",why," stock=",g.arcade_horde.sections," placed=",built)
	job = {}
	next_check = g.now + (.38 if ok else .2)

func _snapped() -> bool:
	var b: Node = g.build
	if b.selected == "": return false
	var p: Vector2 = b.aim_point()
	if not p.is_finite(): return false
	var row: Dictionary = b.snap(b.selected,p,b.rotation_index)
	if not job.site.is_equal_approx(Vector2(row.x,row.z)): return false
	if job.kind == "wall":
		return b.selected == "wall" and roundi(b.rotation_index)%2 == Plan.turns(job.site) and g.arcade_horde.reason(row) == ""
	return not g.battle_forge.pending.is_empty() and g.battle_forge.deployment_reason(row) == ""

func _start() -> void:
	var f: Node = g.battle_forge
	var b: Node = g.build
	if job.has("slot"):
		if job.slot >= f.cards.size():
			_done(false,"missing card")
			return
		if f.page != floori(float(job.slot)/f.HOTKEYS.size()):
			controls.mouse(MOUSE_BUTTON_WHEEL_DOWN,true,true)
			delay = .12
			return
	match job.kind:
		"wall":
			if g.arcade_horde.sections < 1:
				_done(false,"empty")
				return
			controls.key(KEY_2)
			if roundi(b.rotation_index)%2 != Plan.turns(job.site): controls.key(KEY_R)
		"build":
			var target: Dictionary = b._center_target()
			if not target.is_empty() and target.type != "wall":
				_done(false,"occupied")
				return
			controls.key(f.HOTKEYS[job.slot % f.HOTKEYS.size()])
			# Pick the same power branch during preview, saving a return trip.
			if not f.pending.is_empty(): controls.key(KEY_Z)
		_:
			var row: Dictionary = b.records.get(job.id,{})
			if row.get("hp",0) <= 0 or b.focused_id != job.id:
				_done(false,"lost focus")
				return
			if job.kind == "upgrade":
				controls.key(KEY_Z)
				_done(row.get("branch","") != "")
			else:
				var before: int = f.cards.size()
				controls.key(f.HOTKEYS[job.slot % f.HOTKEYS.size()])
				if f.armed.get("target","")==job.id: controls.mouse(MOUSE_BUTTON_LEFT)
				_done(f.cards.size() < before)
			return
	stage = PREVIEW
	until = g.now + .38

func _confirm() -> void:
	if not _snapped():
		_done(false,"preview")
		return
	if job.kind == "wall":
		sections = g.arcade_horde.sections
		controls.mouse(MOUSE_BUTTON_LEFT)
		stage = HOLD
		started = g.now
	else:
		var before: int = g.battle_forge.cards.size()
		controls.mouse(MOUSE_BUTTON_LEFT)
		_done(g.battle_forge.cards.size() < before)

func _hold() -> void:
	var b: Node = g.build
	if b.wall_site.is_empty():
		var row: Dictionary = b.records.get(b.last_wall_id,{})
		var placed: bool = not row.is_empty() and job.site.is_equal_approx(Vector2(row.x,row.z))
		if placed and sections-g.arcade_horde.sections != 1:
			push_error("Unexpected wall cost")
		_done(placed,"" if placed else "interrupted")
	elif g.now > started+b.wall_duration+.5:
		_done(false,"hold timeout")
	elif b.wall_elapsed < b.wall_duration-.6 and danger(1.95):
		_done(false,"danger")

func step(dt: float) -> bool:
	if job.is_empty():
		if g.build.selected != "": controls.mouse(MOUSE_BUTTON_RIGHT)
		if g.now < next_check or danger(): return false
		next_check = g.now+.35
		job = plan.next(g,failed)
		if job.is_empty(): return false
		controls.release()
		started = g.now
		stage = WALK
		delay = .15
		job.goal = Plan.station(job.site,job.has("id"),g.position_xz)
	if stage == HOLD:
		_hold()
		return true
	if g.now-started > 6.0 or danger(2.65):
		_done(false,"danger" if g.now-started<=6.0 else "timeout")
		return false
	var dist: float = g.position_xz.distance_to(job.goal)
	if stage == WALK and dist > .32:
		controls.walk(controls.towards(job.goal),dist > 4)
		return true
	controls.walk()
	if stage == WALK: stage = AIM
	if stage == AIM:
		if g.pace.length() > .1: return true
		if not controls.face(job.site,1.18 if job.has("id") else 0.0,dt): return true
		delay -= dt
		if delay <= 0.0: _start()
	elif stage == PREVIEW and g.now >= until:
		_confirm()
	return true
