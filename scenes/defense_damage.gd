extends Node3D
## Damage is sampled with the HUD. A model change or repair is reflected
## without touching the siege clock, collision, targeting or shared GLBs.
const WEAR = preload("res://scenes/defense_wear.gdshader")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const ALERT_TIME := 1.35
const PUFFS := 9
const SHARDS := 6
const INK := Color("#240f0c")
const WARN := Color("#ffda56")
const BREAK := Color("#ff613c")
const STRUCK_BIT := 4
const LEVEL := &"defense_wear"
var game: Node3D
var breaches := {}
var critical := PackedVector2Array()
var outlets := PackedVector3Array()
var smoke: MultiMesh
var rubble: MultiMesh
var _crumbling: Array[Dictionary] = []
var attacked := {}
var _last_hits := {}
var _materials := {}
var _sequence := -1

func setup(live: Node3D) -> void:
	game=live
	name="DefenseDamage"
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
	_crumbling.clear()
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
		if not game.arcade_horde.STRUCTURES.has(row.type) or not is_instance_valid(row.node): continue
		var stage := 0
		if playing and row.hp>0 and row.hp<row.max_hp:
			stage=3 if row.hp*10<=row.max_hp*3 else (2 if row.hp*10<=row.max_hp*6 else 1)
		var alarm: bool = playing and row.hp>0 and (game.arcade_horde.signals.tower_orders.has(row.id) or _last_hits.has(row.id))
		if alarm: attacked[Vector2(row.x,row.z)] = true
		var state := stage | (STRUCK_BIT if alarm else 0)
		if row.node.get_meta(LEVEL,0)!=state: _dress(row,stage,alarm)
		if stage!=3: continue
		critical.append(Vector2(row.x,row.z))
		if row.hp*10<row.max_hp*3: _crumbling.append(row)
		if game.build.mounts.RIGS.has(row.type):
			var side := Vector2(.53,.49).rotated(row.yaw)
			outlets.append(Vector3(row.x+side.x,row.node.position.y+.12,row.z+side.y))
	if not attacked.is_empty():
		var pulse := .5+.5*sin(game.now*6.0)
		for key: Vector3i in _materials:
			if key.z==1: _materials[key].set_shader_parameter(&"alarm",pulse)
	if _crumbling.is_empty():
		if rubble: rubble.visible_instance_count=0
	else:
		if not rubble: _make_rubble()
		if rubble.instance_count<_crumbling.size()*SHARDS:
			rubble.instance_count=maxi(32,_crumbling.size()*SHARDS*2)
	if outlets.is_empty():
		if smoke: smoke.visible_instance_count=0
	else:
		if not smoke: _make_smoke()
		if smoke.instance_count<outlets.size()*PUFFS:
			smoke.instance_count=maxi(PUFFS*4,outlets.size()*PUFFS*2)
	var active := not outlets.is_empty() or not _crumbling.is_empty()
	if active and not is_processing(): _process(0.0)
	set_process(active)

func _finish(kind: String, stage: int, alarm: bool) -> ShaderMaterial:
	var key := Vector3i(int(kind!="wall"),stage,int(alarm))
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader=WEAR
		mat.set_shader_parameter("severity",stage)
		mat.set_shader_parameter("platform",key.x==1)
		mat.set_shader_parameter("height",PLATFORM.STONE_HEIGHT if key.x==1 else PLATFORM.WALL_TOP)
		_materials[key]=mat
	return _materials[key]

func _dress(row: Dictionary, stage: int, alarm: bool) -> void:
	var state := stage | (STRUCK_BIT if alarm else 0)
	var model: Node3D=row.node
	var paint := _finish(row.type,stage,alarm) if state>0 else null
	# All mounted weapons share a stationary, full-scale plinth.
	if game.build.mounts.RIGS.has(row.type):
		var base := model.get_node_or_null("TimberPlatform") as MeshInstance3D
		if base: base.material_overlay=paint
	else:
		for piece: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if piece.mesh and piece.get_aabb().size.y>.01: piece.material_overlay=paint
	if state>0: model.set_meta(LEVEL,state)
	else: model.remove_meta(LEVEL)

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

func _make_rubble() -> void:
	var clay := StandardMaterial3D.new()
	clay.vertex_color_use_as_albedo=true
	clay.roughness=.95
	var stone := PrismMesh.new()
	stone.left_to_right=.34
	stone.material=clay
	rubble=MultiMesh.new()
	rubble.mesh=stone
	rubble.transform_format=MultiMesh.TRANSFORM_3D
	rubble.use_colors=true
	var batch := MultiMeshInstance3D.new()
	batch.name="Spalling"
	batch.multimesh=rubble
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)

# Chips follow the faces of the section and fall under gravity. Their phase
# comes from the game clock, independent of the gameplay RNG and frame rate.
func _falling_stone() -> void:
	var count := 0
	for row in _crumbling:
		if row.hp<=0 or not is_instance_valid(row.node): continue
		var tower: bool = row.type!="wall"
		var base: Vector3 = row.node.position
		if tower: base.y-=PLATFORM.HEIGHT
		var seed := base.x*.71+base.z*.31
		var cycle := fposmod(game.now+seed,2.25)
		if cycle>1.47: continue
		for i in SHARDS:
			var t := cycle-.10*i
			if t<0. or t>.95: continue
			var face := float(row.yaw) + (i%4*PI*.5 if tower else i%2*PI)
			var out := Vector2.DOWN.rotated(face)
			var offset := out*(.67 if tower else .24)+out.orthogonal()*sin(seed+2.1*i)*(.47 if tower else .82)
			var start := 1.34+.33*sin(seed+i*5.3)
			var fall := (.48+sqrt(.48*.48+19.62*start))/9.81
			var bounce := maxf(t-fall,0.)
			offset+=out*(.44+.23*cos(i*4.1+seed))*minf(t,fall+.12)
			var y := start+.48*t-4.905*t*t if t<fall else maxf(0.,bounce*(1.26-4.905*bounce))
			var scale := (.12+.043*sin(seed+i*3.4))*(1.-smoothstep(.72,.95,t))
			var basis := Basis.from_euler(Vector3(seed+t*7.,face+i,t*5.)).scaled_local(Vector3(1,.74,1.3)*scale)
			rubble.set_instance_transform(count,Transform3D(basis,base+Vector3(offset.x,y+scale*.42,offset.y)))
			rubble.set_instance_color(count,Color(PLATFORM.SLATE[i%PLATFORM.SLATE.size()]).lightened(.26))
			count+=1
	rubble.visible_instance_count=count

func _process(_dt: float) -> void:
	if not _crumbling.is_empty(): _falling_stone()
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
