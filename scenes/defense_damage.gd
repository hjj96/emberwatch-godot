extends Node3D
## The renderer owns the debris, not the building. A breach releases its
## sockets and collision immediately, even while the stones are in flight.
const MASONRY = preload("res://scenes/masonry.gd")
const DEBRIS = preload("res://scenes/masonry_debris.gd")
const WEAR = preload("res://scenes/defense_wear.gdshader")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const ALERT_TIME := 1.35
const PUFFS := 9
const INK := Color("#240f0c")
const WARN := Color("#ffda56")
const BREAK := Color("#ff613c")
const FALL := .42
var game: Node3D
var breaches := {}
var critical := PackedVector2Array()
var outlets := PackedVector3Array()
var smoke: MultiMesh
var debris := DEBRIS.new()
var _falling: Array[Dictionary] = []
var attacked := {}
var _last_hits := {}
var _alarm := ShaderMaterial.new()
var _sequence := -1

func setup(live: Node3D) -> void:
	game=live
	name="DefenseDamage"
	MASONRY.prepare()
	_alarm.shader=WEAR
	_alarm.set_shader_parameter("height",PLATFORM.STONE_HEIGHT)
	add_child(debris)
	debris.setup(game)
	set_process(false)

# Called only from the hostile breach path. Dismantling uses the same
# collapse animation but is never a breach.
func breach(row: Dictionary, now: float) -> void:
	if not game.arcade_horde.STRUCTURES.has(row.type): return
	breaches[Vector2(row.x,row.z)]=now

func _sealed(at: Vector2) -> bool:
	for row: Dictionary in game.build.nearby(at):
		if row.hp<=0 or not game.arcade_horde.STRUCTURES.has(row.type): continue
		var p := Vector2(row.x,row.z)
		if game.build.is_barrier(row.type):
			var axis := Vector2.RIGHT.rotated(row.yaw)
			if game.build._point_gap(at,p-axis,p+axis)<.35: return true
		elif p.distance_squared_to(at)<1.02: return true
	return false

# Orders light the target during wind-up. Contact extends the same cue
# past the swing, including projectiles whose shooter has already died.
func struck(id: String) -> void:
	_last_hits[id] = game.now

func sample() -> void:
	critical.clear()
	outlets.clear()
	attacked.clear()
	for id in _last_hits.keys():
		if game.now-_last_hits[id]>=ALERT_TIME or not game.build.records.has(id):
			_last_hits.erase(id)
	var playing: bool = game.siege.phase in ["prep","wave"]
	if not playing:
		breaches.clear()
		_last_hits.clear()
	elif _sequence!=game.build.sequence:
		_sequence=game.build.sequence
		for at: Vector2 in breaches.keys():
			if _sealed(at): breaches.erase(at)
	for row: Dictionary in game.build.records.values():
		if row.hp<=0 or not is_instance_valid(row.get("node")): continue
		if not row.node.has_meta(MASONRY.LEVEL): continue
		sync_stones(row)
		if not MASONRY.wall(row):
			var alarm: bool=playing and (game.arcade_horde.signals.tower_orders.has(row.id) or _last_hits.has(row.id))
			if alarm: attacked[Vector2(row.x,row.z)] = true
			var base: MeshInstance3D=row.node.get_node("TimberPlatform")
			if alarm!=(base.material_overlay==_alarm):
				base.material_overlay=_alarm if alarm else null
		if not playing or row.hp*10>row.max_hp*3: continue
		critical.append(Vector2(row.x,row.z))
		if game.build.mounts.RIGS.has(row.type):
			var side := Vector2(.53,.49).rotated(row.yaw)
			outlets.append(Vector3(row.x+side.x,row.node.position.y+.12,row.z+side.y))
	if not attacked.is_empty(): _alarm.set_shader_parameter(&"alarm",.5+.5*sin(game.now*6.0))
	if outlets.is_empty():
		if smoke: smoke.visible_instance_count=0
	else:
		if not smoke: _make_smoke()
		if smoke.instance_count<outlets.size()*PUFFS:
			smoke.instance_count=maxi(PUFFS*4,outlets.size()*PUFFS*2)
	var active := not outlets.is_empty() or not _falling.is_empty()
	if active and not is_processing(): _process(0.0)
	set_process(active)

# Hits and repairs update immediately. The HUD pass also catches direct
# HP changes, e.g. a restored state. No particles on repair or model swaps.
func sync_stones(row: Dictionary, impact := false) -> void:
	var model: Node3D=row.node
	var previous: int=model.get_meta(MASONRY.LEVEL,-1)
	if previous<0 or row.hp<=0: return
	var level := MASONRY.stage(row.hp,row.max_hp)
	if previous==level:
		# Further severe hits still knock grit off the remaining courses.
		if impact and row.hp*10<row.max_hp*3:
			var chips: Array=MASONRY.layout(row,level).broken
			var chip: Dictionary=chips[int(row.hp)%chips.size()].duplicate()
			chip.lost=false
			debris.burst(MASONRY.part(model,row).global_transform,[chip],false)
		return
	var body := MASONRY.part(model,row)
	body.mesh=MASONRY.layout(row,level).mesh
	model.set_meta(MASONRY.LEVEL,level)
	if level>previous:
		debris.burst(body.global_transform,MASONRY.layout(row,level).broken,false)
	else: debris.cancel(body.global_position)

func collapse(row: Dictionary) -> bool:
	var model: Node3D=row.node
	if not model.has_meta(MASONRY.LEVEL): return false
	var level: int=model.get_meta(MASONRY.LEVEL)
	var body := MASONRY.part(model,row)
	var frame := body.global_transform
	debris.burst(frame,MASONRY.layout(row,level).remaining,true)
	if MASONRY.wall(row):
		model.hide()
	else:
		# The heavy weapon pitches sideways, falls with its original deck,
		# and scatters timber at contact, before the normal retirement time.
		body.material_overlay=null
		body.mesh=PLATFORM.deck_mesh()
		for child: Node3D in body.get_children(): child.hide()
		var sign_x := 1. if MASONRY.bond(row)==1 else -1.
		var shift := frame.basis.x.normalized()*sign_x*.44
		var landing := frame.translated(shift)
		_falling.append({"model":model,"from":model.global_transform,"start":game.now,
			"axis":frame.basis.z.normalized()*sign_x,"shift":shift})
		debris.burst(landing,MASONRY.wreckage,true,FALL)
		set_process(true)
	return true

func _topple() -> void:
	for i in range(_falling.size()-1,-1,-1):
		var fall := _falling[i]
		var t := clampf((game.now-fall.start)/FALL,0.,1.)
		if not is_instance_valid(fall.model) or t>=1.:
			if is_instance_valid(fall.model): fall.model.hide()
			_falling.remove_at(i)
			continue
		var pose: Transform3D=fall.from
		pose.origin+=fall.shift*t+Vector3.DOWN*(PLATFORM.HEIGHT-.23)*t*t
		pose.basis=pose.basis.rotated(fall.axis,-.72*t*t)
		fall.model.global_transform=pose
	if _falling.is_empty() and outlets.is_empty(): set_process(false)

# All critical towers share one small low-poly smoke batch. No particles
# are allocated or simulated while the defences are in good condition.
func _make_smoke() -> void:
	var ball := QuadMesh.new()
	var paint := ShaderMaterial.new()
	paint.shader=preload("res://scenes/defense_smoke.gdshader")
	ball.material=paint
	smoke=MultiMesh.new()
	smoke.transform_format=MultiMesh.TRANSFORM_3D
	smoke.use_colors=true
	smoke.mesh=ball
	var batch := MultiMeshInstance3D.new()
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh=smoke
	add_child(batch)

func _process(_dt: float) -> void:
	if not _falling.is_empty(): _topple()
	if outlets.is_empty(): return
	var count := 0
	var view: Basis=game.cam.global_basis.orthonormalized()
	for origin: Vector3 in outlets:
		var seed := origin.x*.823 + origin.z*.317
		for i in PUFFS:
			var u := fposmod(game.now*.45+float(i)/PUFFS+seed,1.0)
			var curl := seed + i*2.35 + u*2.2
			var drift := Vector3(u*.92+.08*sin(curl),u*2.78,.09*cos(curl))
			var size := (.55+1.00*u)*(.95+.12*sin(curl*2.0))
			var pose := view * Basis(Vector3.BACK,curl).scaled_local(Vector3(1,.9,1)*size)
			var tone := Color("#352820").lerp(Color("#99948c"),u)
			tone.a=.83*smoothstep(0,.084,u)*(1.0-smoothstep(.16,1.0,u))
			smoke.set_instance_transform(count,Transform3D(pose,origin+drift))
			smoke.set_instance_color(count,tone)
			count+=1
	smoke.visible_instance_count=count

# A two-metre wall is only four pixels on the radar. Preserve its exact
# position with a dot, then place the warning clear of the fire and player.
func _pin(map: Control, at: Vector2, tone: Color, busy: PackedVector2Array) -> Vector2:
	var mark: Vector2=map.to_map(at)
	var radial: Vector2=(mark-map.MID).normalized()
	for offset: Vector2 in [Vector2.ZERO,radial,radial.orthogonal(),-radial.orthogonal(),-radial]:
		var p := mark+offset*15
		if (p-map.MID).length()>map.RADIUS-4 or not _free(p,busy): continue
		if p!=mark:
			map.draw_line(mark,p,INK,2.5,true)
			map.draw_line(mark,p,tone,1.3,true)
			map.draw_circle(mark,2,tone)
		busy.append(p)
		return p
	map.draw_circle(mark,2.2,tone)
	return Vector2.INF

func _free(point: Vector2, busy: PackedVector2Array) -> bool:
	for p in busy:
		if p.distance_squared_to(point)<121: return false
	return true

func draw_marks(map: Control, pulse: float) -> void:
	if breaches.is_empty() and critical.is_empty() and attacked.is_empty(): return
	var busy := PackedVector2Array([map.MID,map.to_map(game.position_xz)])
	busy.append_array(map.chiefs)
	if map.nearest.is_finite(): busy.append(map.nearest)
	for at: Vector2 in breaches:
		var p := _pin(map,at,BREAK,busy)
		if not p.is_finite(): continue
		if game.now-breaches[at]<4.0:
			map.draw_circle(p,6.0+2.0*pulse,Color(BREAK,.82),false,1.3,true)
		var a := Vector2(3.2,3.2)
		var b := Vector2(-3.2,3.2)
		var cross_marks := PackedVector2Array([p-a,p+a,p-b,p+b])
		map.draw_multiline(cross_marks,INK,4.7,true)
		map.draw_multiline(cross_marks,BREAK.lerp(Color("#ffdfae"),pulse*.6),2.5,true)
	for at: Vector2 in attacked:
		var p := _pin(map,at,BREAK,busy)
		if not p.is_finite(): continue
		var size := 5.5+2.5*pulse
		map.draw_circle(p,size,INK,false,3.8,true)
		map.draw_circle(p,size,BREAK.lerp(WARN,pulse),false,2.0,true)
		map.draw_rect(Rect2(p-Vector2.ONE*3,Vector2.ONE*6),INK)
		map.draw_rect(Rect2(p-Vector2.ONE*2,Vector2.ONE*4),WARN if critical.has(at) else BREAK)
	for at in critical:
		if attacked.has(at): continue
		var p := _pin(map,at,WARN,busy)
		if not p.is_finite(): continue
		var pin := PackedVector2Array([p+Vector2(0,-6),p+Vector2(5,4),p+Vector2(-5,4),p+Vector2(0,-6)])
		map.draw_polyline(pin,INK,2.7,true)
		map.draw_colored_polygon(pin.slice(0,3),WARN)
		map.draw_line(p+Vector2.UP*2,p+Vector2.DOWN,INK,1.6,true)
		map.draw_circle(p+Vector2.DOWN*2.45,.85,INK)
