extends MeshInstance3D
## Ground coverage for one live rig or placement ghost. The masks use the
## standing infantry profile. Flying targets may clear a wall that infantry
## cannot. Preview queries never install moving parts on the visible ghost.
const PAINT = preload("res://scenes/tower_range.gdshader")
const DANGER = preload("res://scenes/danger_zone.gd")
const MAX_DANGER := 16 # Keep in sync with tower_range.gdshader.
const MOTION = preload("res://scenes/forge_motion.gd")
# Same non-travelling attacks as forge_targeting._visible. Their sight test
# uses the obstacle itself rather than a projectile's scenery hit height.
const SIGHT_ONLY := [17,24,27,31,41,42,43,47]
const TEXELS := 6
const TOP_OFFSET := 16.0 # Empty texels must remain zero below the river.
var paint := ShaderMaterial.new()
var reach := 0.0
var previous_reach := 0.0
var footprints := Vector2.ZERO
# The preview shows a single hit, beam or first pulse, never a promise
# about the number of enemies a full volley will find.
enum Sample { CIRCLE, STRIP, PULSE }
var sample_shape := Sample.CIRCLE
var minimum := 0.0
var indirect := false
var arc := 0.0
var target_height := 0.0
var _terrain: ImageTexture
var _zones := PackedVector3Array()
var _arcs := PackedVector3Array()
var field: ImageTexture
var heights := PackedFloat32Array()
var width := 0
var span := 0
var center := Vector2.INF
var muzzle := Vector3.ZERO
var _ports := {}
var _identity := 0
var _kind := 0
var _cursor := -1
var _last_event: Dictionary
var _count := -1
var _renewing := -1

func _init() -> void:
	name="TowerRange"
	hide()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.shader=PAINT
	paint.render_priority=-2 # Keep the translucent placement model above the field.
	material_override=paint
	# Collect this frame's locked areas after the projectile batch.
	process_priority=5

func ground_texture(game: Node3D) -> ImageTexture:
	if not _terrain:
		var terrain:=PackedFloat32Array(game.data.ground)
		var side:=roundi(sqrt(terrain.size()))
		var image:=Image.create_from_data(side,side,false,Image.FORMAT_RF,terrain.to_byte_array())
		_terrain=ImageTexture.create_from_image(image)
	return _terrain

func _process(_delta: float) -> void:
	if not visible: return
	var game: Node3D=get_parent().game
	var active:=PackedVector3Array()
	var arcs:=PackedVector3Array()
	for mark: DANGER in get_tree().get_nodes_in_group(DANGER.GROUP):
		if not mark.is_visible_in_tree() or mark.is_queued_for_deletion(): continue
		var p:=mark.global_position
		if center.distance_squared_to(Vector2(p.x,p.z))>pow(reach+mark.radius+.6,2.): continue
		active.append(Vector3(p.x,p.z,mark.radius))
		if mark.aperture<PI:
			var heading:=mark.global_basis.z.normalized()
			arcs.append(Vector3(heading.x,heading.z,cos(mark.aperture)))
		else: arcs.append(Vector3.ZERO)
		if active.size()==MAX_DANGER: break
	var fx: Node3D=game.battle_forge.combat.fx
	for zone: Vector3 in fx.danger_spots:
		if active.size()==MAX_DANGER: break
		if center.distance_squared_to(Vector2(zone.x,zone.y))<=pow(reach+zone.z+.6,2.):
			active.append(zone)
	if _zones==active and _arcs==arcs: return
	_arcs=arcs.duplicate()
	_zones=active.duplicate()
	paint.set_shader_parameter("zone_count",active.size())
	if not active.is_empty():
		arcs.resize(MAX_DANGER)
		paint.set_shader_parameter("arcs",arcs)
		active.resize(MAX_DANGER)
		paint.set_shader_parameter("zones",active)

func invalidate() -> void:
	_count=-1

func _profile(b: Node3D, row: Dictionary, id: int) -> void:
	var game: Node3D=b.game
	var combat: Node3D=game.battle_forge.combat
	arc=0.0
	indirect=id in combat.INDIRECT
	if id==1:
		var cycle: Dictionary=b.upgrades.profile(row.type,row.get("branch",""))
		reach=b.upgrades.bolt_range(row,cycle)
		if game.siege.elapsed<float(row.get("eclipse_until",0.0)): reach*=.75
		minimum=0.0
		target_height=.93*game.siege.ThreatRoster.FIELD_SCALE
		arc=game.siege.arcade_volley.MAX_RISE
	elif id<=3:
		var p: Dictionary=game.siege.heavy.CONFIG[row.type]
		reach=b.upgrades.firing_range(row,p.range)
		minimum=p.min
		target_height=.21 if row.type=="catapult" else .55
		arc=p.arc
	else:
		reach=combat.reach(row,id)
		minimum=.35
		target_height=.8*game.siege.ThreatRoster.FIELD_SCALE
		if id in combat.AIM.LOBBED: arc=2.8
		if id in combat.RESONANCE.LOBBED: arc=2.0
		if id in combat.AIM.OPTIONAL_ARC:
			arc=combat.AIM.HIGH_ARC
			target_height=combat.AIM.OPTIONAL_ARC[id]
			if id!=62: target_height*=game.siege.ThreatRoster.FIELD_SCALE

# Compare actual reach and a sample impact footprint without mutating
# the aiming profile. The small gold ring is the current boundary.
func _compare(b: Node3D, row: Dictionary, id: int) -> void:
	previous_reach=0.0
	footprints=Vector2.ZERO
	sample_shape=Sample.CIRCLE
	var intent: Dictionary=b.game.battle_forge.armed
	if intent.is_empty() or intent.target!=row.get("id","") or not intent.card is Dictionary: return
	var stat: String=intent.card.stat
	if stat not in ["range","size"]: return
	var before: float=b.upgrades.run_multiplier(row,stat)
	var after: float=1.0+intent.info.total*.01
	if stat=="range":
		previous_reach=reach
		reach*=after/before
	elif stat=="size":
		_sample_size(b,row,id,before,after)

func _sample_size(b: Node3D, row: Dictionary, id: int, before: float, after: float) -> void:
	var combat: Node3D=b.game.battle_forge.combat
	var radius:=0.0
	# Show contacts at impact. The lightning arc's search distance stays fixed.
	if id in [2,3]:
		radius=b.upgrades.profile(row.type,row.get("branch","")).radius
	elif id>3 and id not in [6,16,39,40]:
		radius=combat.ATTACKS[id][4]
		if id==57:
			sample_shape=Sample.PULSE
			radius=combat.LANES.volcano_radius(reach,0)
		elif id in [17,18,19,24,27,30,31,32,41,42,47,54,55,56,62,63,64,65,66,68]:
			sample_shape=Sample.STRIP
			if id==19: radius=combat.FIELDS.TESLA_HALF_WIDTH
			elif id in combat.LANES.FAN_HALF_WIDTH: radius=combat.LANES.FAN_HALF_WIDTH[id]
	if radius>0.0:
		footprints=Vector2(radius*before,radius*after)
	else:
		var volley: Node3D=b.game.siege.arcade_volley
		footprints=Vector2(volley.graze_radius(before,id),volley.graze_radius(after,id))

func _port(model: Node3D,id: int) -> Vector3:
	if not _ports.has(id):
		var rig: Dictionary=model.get_meta(MOTION.KEY,{})
		if not rig.is_empty():
			_ports[id]=rig.port
		elif MOTION.PORTS.has(id):
			_ports[id]=MOTION.PORTS[id]
		else:
			# Catapult cups and carried rounds use their actual imported pivot.
			var copy := model.duplicate(0) as Node3D
			_ports[id]=MOTION._port(MOTION.PARTS.install(copy,id))
			copy.free()
	var value: Vector3=_ports[id]
	value=(value*model.scale).rotated(Vector3.UP,MOTION._bias(id))
	value.y+=model.global_position.y
	return value

func _changed(b: Node3D) -> bool:
	var g: Node3D=b.game
	var events: Array=g.events
	var growing: int=g.raid_forest.depleted_at.size() if g.raid_forest else 0
	var dirty: bool=_count!=b.records.size() or _renewing!=growing or _cursor<0 or _cursor>events.size()
	# The event log can be compacted while no tower is in focus.
	if not dirty and _cursor>0: dirty=not is_same(_last_event,events[_cursor-1])
	if not dirty:
		for i in range(_cursor,events.size()):
			var e: Dictionary=events[i]
			if e.kind in ["breach","dismantled","place","mountCollapse","rebuildBreach"] or (e.kind=="sceneryHit" and e.hp<=0):
				dirty=true
				break
	_cursor=events.size()
	if _cursor>0: _last_event=events.back()
	_count=b.records.size()
	_renewing=growing
	return dirty

func present(b: Node3D,row: Dictionary,model: Node3D) -> void:
	var id:=MOTION._id(row)
	if id<=0 or not b.game.battle_forge or b.game.siege.phase not in ["prep","wave"] or b.game.hp<=0:
		hide()
		return
	var before:=reach
	var prior:=previous_reach
	var sample:=footprints
	_profile(b,row,id)
	_compare(b,row,id)
	var origin:=Vector2(row.x,row.z)
	var changed:=_changed(b)
	if before==reach and prior==previous_reach and sample==footprints and id==_kind and _identity==model.get_instance_id() and origin==center and not changed:
		show()
		return
	_kind=id
	_identity=model.get_instance_id()
	muzzle=_port(model,id)
	center=origin
	position=Vector3(center.x,0,center.y)
	if not mesh: paint.set_shader_parameter("terrain",ground_texture(b.game))
	var size: int=2*ceili(reach+.4)
	if size!=span:
		span=size
		width=span*TEXELS
		var grid:=PlaneMesh.new()
		grid.size=Vector2.ONE*span
		# About three vertices per metre, capped for late-game boosts.
		grid.subdivide_width=mini(191,span*3-1)
		grid.subdivide_depth=grid.subdivide_width
		mesh=grid
		custom_aabb=AABB(Vector3(-span*.5,-2,-span*.5),Vector3(span,14,span))
		paint.set_shader_parameter("span",float(span))
	paint.set_shader_parameter("reach",reach)
	paint.set_shader_parameter("previous_reach",previous_reach)
	paint.set_shader_parameter("footprints",footprints)
	paint.set_shader_parameter("sample_shape",sample_shape)
	paint.set_shader_parameter("minimum",minimum)
	paint.set_shader_parameter("indirect",indirect)
	paint.set_shader_parameter("arc",arc)
	paint.set_shader_parameter("bolt_rise",b.game.siege.arcade_volley.RISE_PER_METRE if id==1 else 0.0)
	paint.set_shader_parameter("muzzle",muzzle)
	paint.set_shader_parameter("target_height",target_height)
	if not indirect: _cover(b,row)
	show()

# Rasterize only the selected rig's neighbourhood. Living scenery intercepts
# rounds before their target, even when it can be aimed through. Zero HP
# scenery stops masking the instant it is felled.
func _cover(b: Node3D,row: Dictionary) -> void:
	heights.resize(width*width)
	heights.fill(0.)
	var g: Node3D=b.game
	var seen:={}
	var lo:=Vector2i(((center-Vector2.ONE*reach)/5.).floor())
	var hi:=Vector2i(((center+Vector2.ONE*reach)/5.).floor())
	for z in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			for s: Array in g.buckets.get(Vector2i(x,z),[]):
				if seen.has(s) or (s.size()>7 and s[7]=="campfire"): continue
				seen[s]=true
				if g._gap(center,s)>reach+float(s[4]): continue
				var prop: Dictionary=g.resources[s[6]] if s[6]!=null else {}
				if not prop.is_empty() and prop.hp<=0: continue
				var top: float=s[5] if _kind in SIGHT_ONLY else prop.get("hit_height",s[5])
				_stamp(b,s,float(s[4])+.04,top,{})
	for obstacle: Dictionary in b.records.values():
		if obstacle.hp<=0 or obstacle.id==row.get("id","") or obstacle.id==row.get("mount","") or b.is_passable(obstacle): continue
		if center.distance_squared_to(b._at(obstacle))>pow(reach+1.9,2): continue
		var s: Array=b.shape(obstacle)
		var base: float=obstacle.bottom if obstacle.has("bottom") else b.mounts.datum(obstacle)
		var top: float=obstacle.get("top",base+(b.PLATFORM.BLOCK_HEIGHT if b.mounts.RIGS.has(obstacle.type) else float(s[5])))
		_stamp(b,s,b.PLATFORM.MOUNT_RADIUS+.03 if obstacle.has("mount") else float(s[4])+.04,top+.03,obstacle)
	var image:=Image.create_from_data(width,width,false,Image.FORMAT_RF,heights.to_byte_array())
	if field and field.get_width()==width: field.update(image)
	else:
		field=ImageTexture.create_from_image(image)
		paint.set_shader_parameter("cover",field)

func _stamp(b: Node3D,s: Array,radius: float,top: float,row: Dictionary) -> void:
	var a:=Vector2(s[0],s[1])
	var c:=Vector2(s[2],s[3])
	var first:=center-Vector2.ONE*(span*.5-.5/TEXELS)
	var lo:=Vector2i(((a.min(c)-Vector2.ONE*radius-first)*TEXELS).ceil()).max(Vector2i.ZERO)
	var hi:=Vector2i(((a.max(c)+Vector2.ONE*radius-first)*TEXELS).floor()).min(Vector2i.ONE*(width-1))
	for z in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var p:=first+Vector2(x,z)/TEXELS
			var foot:=a if a==c else Geometry2D.get_closest_point_to_segment(p,a,c)
			if p.distance_squared_to(foot)>radius*radius: continue
			var index:=z*width+x
			# Negative samples are relative to the terrain. The GPU already
			# has the heightfield, so avoid thousands of ground() calls here.
			if row.is_empty():
				heights[index]=minf(heights[index],-top)
			else:
				heights[index]=maxf(heights[index],top+TOP_OFFSET)
