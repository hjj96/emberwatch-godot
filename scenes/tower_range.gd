extends MeshInstance3D
## Ground coverage for one live rig or placement ghost. The masks use the
## standing infantry profile. Flying targets may clear a wall that infantry
## cannot. Preview queries never install moving parts on the visible ghost.
const PAINT = preload("res://scenes/tower_range.gdshader")
const MOTION = preload("res://scenes/forge_motion.gd")
# Same non-travelling attacks as forge_targeting._visible. Their sight test
# uses the obstacle itself rather than a projectile's scenery hit height.
const SIGHT_ONLY := [17,24,27,31,41,42,43,47]
const TEXELS := 6
const TOP_OFFSET := 16.0 # Empty texels must remain zero below the river.
var paint := ShaderMaterial.new()
var reach := 0.0
var minimum := 0.0
var indirect := false
var arc := 0.0
var target_height := 0.0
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
		target_height=.93
		arc=game.siege.arcade_volley.MAX_RISE
	elif id<=3:
		var p: Dictionary=game.siege.heavy.CONFIG[row.type]
		reach=float(p.range)*b.upgrades.run_multiplier(row,"range")
		minimum=p.min
		target_height=.21 if row.type=="catapult" else .55
		arc=p.arc
	else:
		reach=combat.reach(row,id)
		minimum=.35
		target_height=.8
		if row.type=="catapult" or id in [25,28,50]: arc=2.8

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
	_profile(b,row,id)
	var origin:=Vector2(row.x,row.z)
	var changed:=_changed(b)
	if before==reach and id==_kind and _identity==model.get_instance_id() and origin==center and not changed:
		show()
		return
	_kind=id
	_identity=model.get_instance_id()
	muzzle=_port(model,id)
	center=origin
	position=Vector3(center.x,0,center.y)
	if not mesh:
		var terrain:=PackedFloat32Array(b.game.data.ground)
		var side:=roundi(sqrt(terrain.size()))
		var image:=Image.create_from_data(side,side,false,Image.FORMAT_RF,terrain.to_byte_array())
		paint.set_shader_parameter("terrain",ImageTexture.create_from_image(image))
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
				var height:=top
				if row.has("sockets"): height+=b.panel_height(row,p)-float(s[5])
				heights[index]=maxf(heights[index],height+TOP_OFFSET)
