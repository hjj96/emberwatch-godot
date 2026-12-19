extends SceneTree
# Normal menu -> blocked wall/foundation -> real axe swings and camera reveal
# -> deposit via E -> completed frame and deck -> persistent widening.
const FORT=preload("res://scenes/fort.tscn")
const CHOP_HINT:="Сруби ель, чтобы расчистить место"
var failures: Array[String]=[]
var out:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
var capture:=not out.is_empty() and DisplayServer.get_name()!="headless"

func _initialize()->void:
	_run.call_deferred()

func _expect(condition:bool, message:String)->void:
	if not condition: failures.append(message)

func _key(g:Node3D,key:Key,shift:=false)->void:
	var press:=InputEventKey.new()
	press.physical_keycode=key
	press.pressed=true
	press.shift_pressed=shift
	var frame_updates:bool=g.updating
	g.updating=true
	g._unhandled_input(press)
	g.updating=frame_updates

func _run()->void:
	var menu: Node3D=FORT.instantiate()
	root.add_child(menu)
	await process_frame
	for map in ["compact","frontier"]:
		var button: Button=menu.menu.find_child("normal_"+map,true,false)
		button.pressed.emit()
		var g:Node3D=menu.session
		g.updating=false
		g.play_focused=true
		await _test(g,map)
		menu._leave_live()
		await process_frame
	for failure in failures: push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _test(g:Node3D,map:String)->void:
	var forest:Node3D=g.raid_forest
	_expect(forest.clearing.size()>=45,map+" clearing should begin with a true woodland, not scattered props")
	var north_clear:=true
	for i in range(10,30):
		if not forest._clear(Vector2(0,-i),.53): north_clear=false
	_expect(north_clear,map+" woodland blocked the original northern approach")
	var reserved:=true
	var limit:float=forest.BUILD_EDGE
	for id in forest.clearing:
		var row: Dictionary=g.resources[id]
		var at:=Vector2(row.x,row.z)
		if at.length()<forest.FOREST_MIN or forest._edge_reserved(at) or forest.renewable.has(id): reserved=false
	_expect(reserved,map+" new woods touch paths, reserves or the starting clearing")
	var spent:Dictionary=g.stock.duplicate()
	g.position_xz=Vector2.ZERO
	g.progress.coins=1 # the normal first-wave reward; do not alter any upgrade costs.
	_key(g,KEY_P)
	_expect(g.progress.camp_level==2 and g.stock.wood==spent.wood-2,map+" ordinary camp upgrade invalid")
	var work:=_find_job(g)
	if work.is_empty():
		failures.append(map+" could not find a terrain-valid, obstructed woodland extension cell")
		return
	var at:Vector2=work.tile
	var host:Vector2=work.stand
	var tree:Dictionary=work.tree
	var timber: Array=work.cut
	var view:Vector2=work.view
	var before_num:int=g.resources.size()
	g.position_xz=host
	g.crew.at=Vector2.ZERO
	g.bag.wood=0
	g.bag.stone=2 # fixed material fixture; the frame/roof wood must come from the felled trees.
	var frame:Dictionary=g.build.snap("frame",at,0)
	var tree_at:=Vector2(tree.x,tree.z)
	var preview:String=g.build._blueprint_reason(frame)
	_expect(preview==CHOP_HINT and g.build.stake_blueprint("frame",at,0)=="",map+" live tree didn't block a real blueprint with the correct message: "+preview)
	_expect(g._blocked(tree_at,tree_at,0.0,.07,"",false),map+" standing tree collision missing")
	var look_a:=_world(g,host,1.39)
	var look_b:=_world(g,view,1.39)
	_expect(not g.siege.projectile_clear(look_a,look_b,""),map+" standing timber didn't stop the existing LOS query")
	await _take(g,map,"01-before",work)
	var blocked_ids:=PackedStringArray()
	for row in timber:
		var from:=_find_stance(g,row,host)
		if not from.is_finite(): continue
		g.position_xz=from
		for i in range(int(row.maxHp)):
			if not g.attack(row.id): break
			for t in 21: g.tick(.025,Vector2.ZERO)
		if row.hp==0: blocked_ids.append(row.id)
	_expect(tree.hp==0 and blocked_ids.size()==timber.size() and g.bag.wood>=4,map+" actual axe strikes did not clear the working patch")
	_expect(g.siege.projectile_clear(look_a,look_b,""),map+" LOS did not open after felling")
	_expect(not g._blocked(tree_at,tree_at,0.0,.07,"",false),map+" felled trunk retained an invisible collision")
	g.position_xz=host
	await _take(g,map,"02-cleared",work)
	_expect(g.build._blueprint_reason(frame)=="",map+" cleared terrain still has false no-build: "+str(g.build._blueprint_reason(frame)))
	var draft:String=g.build.stake_blueprint("frame",at,0)
	_expect(not draft.is_empty(),map+" could not stake a real foundation on the clearing")
	await _take(g,map,"03-blueprint",work)
	var frame_id:=_deposit(g,draft,host)
	_expect(not frame_id.is_empty() and g.build.records[frame_id].type=="frame",map+" E failed to complete the frame")
	var deck:String=g.build.stake_blueprint("deck",at,0)
	_expect(not deck.is_empty(),map+" real frame could not support the storey deck")
	var deck_id:=_deposit(g,deck,host)
	_expect(not deck_id.is_empty() and g.build.records[deck_id].type=="deck",map+" normal E failed to complete deck")
	if g.build.records.has(deck_id):
		var deck_row:Dictionary=g.build.records[deck_id]
		var surface:float=g.build.storeys.surface(deck_row,at)
		_expect(is_equal_approx(surface,g.build.storeys.datum+g.build.storeys.HEIGHT),map+" deck geometry not produced at real story height")
	await _take(g,map,"04-built",work)
	# Exercise the stock refresh and go through a real wave transition,
	# not a visual-only clear. The unrelated peripheral resources still regrow.
	var chest:Dictionary=g.data.meta.chest
	g.position_xz=Vector2(chest.x,chest.z)
	g.crew.at=g.position_xz
	g.now+=180.0
	for i in 12: g.tick(.025,Vector2.ZERO)
	var started:bool=g.siege.begin()
	if started:
		for i in 400:
			g.tick(.025,Vector2.ZERO)
			if not g.siege.enemies.is_empty(): break
	_expect(started and not g.siege.enemies.is_empty() and tree.hp==0 and not forest.depleted_at.has(tree.id),map+" inner clearing didn't survive the prep timer or real wave start")
	_expect(g.build.records.has(frame_id) and g.build.records.has(deck_id) and g.resources.size()==before_num,map+" clearing destroyed structure/resource identity")
	var distant:=at.normalized()*(limit+4.0)
	g.position_xz=distant-Vector2(1.7,0)
	var outside: Dictionary=g.build.snap("frame",distant,0)
	_expect(g.build.storeys.reason(outside,false).contains("заканчивается"),map+" structure limit leaked across the entire map")
	print("CLEARING ",map," clearing trees=",forest.clearing.size()," total batch trees=",forest.trees.size(),
		" cleared=",blocked_ids.size()," site=",at," distance=",snappedf(at.length(),.1),
		" LOS=false->true deck=",deck_id," pass=",not frame_id.is_empty() and not deck_id.is_empty())

func _deposit(g:Node3D,id:String,host:Vector2)->String:
	if id.is_empty(): return ""
	g.position_xz=host
	for i in 6:
		if not g.build.blueprints.has(id): break
		_key(g,KEY_F)
	for event in g.events:
		if event.kind=="blueprintComplete" and event.id==id: return event.built
	return ""

func _world(g:Node3D,at:Vector2,height:float)->Vector3:
	return Vector3(at.x,g.ground(at)+height,at.y)

func _find_stance(g:Node3D,row:Dictionary,wanted:Vector2)->Vector2:
	var tree:=Vector2(row.x,row.z)
	var base:=tree.direction_to(wanted)
	for angle in [0.0,-.5,.5,-1.0,1.0,-1.5,1.5,PI]:
		var place:=tree+base.rotated(angle)*2.22
		if g._blocked(place,place,0.0,.30,"",false): continue
		g.position_xz=place
		if g._line_clear(tree,row.id): return place
	return Vector2.INF

func _find_job(g:Node3D)->Dictionary:
	# Find a natural buildable location, where a true standing tree is in
	# a normal footprint and cuts a real engine sightline. Never zero fixtures.
	var forest:Node3D=g.raid_forest
	var candidate:Array=forest.clearing.duplicate()
	candidate.sort_custom(func(a,b):
		var e:Dictionary=g.resources[a]
		var f:Dictionary=g.resources[b]
		return Vector2(e.x,e.z).length_squared()<Vector2(f.x,f.z).length_squared())
	for id in candidate:
		var tree:Dictionary=g.resources[id]
		var at:=Vector2(tree.x,tree.z)
		var frame:Dictionary=g.build.snap("frame",at,0)
		var tile:=Vector2(frame.x,frame.z)
		if tile.length()<=14.2 or not forest.extension_allowed(tile) or tile.distance_to(at)>1.17: continue
		var known_conflict:=false
		for fixed: Array in g.data.solids:
			if fixed[6]!=null: continue
			if g._gap(tile,fixed)<.97+float(fixed[4]): known_conflict=true
		if known_conflict: continue
		var low := false
		for d in [Vector2.ZERO,Vector2(.77,.77),Vector2(.77,-.77),Vector2(-.77,.77),Vector2(-.77,-.77)]:
			if absf(g.ground(tile+d)-g.build.storeys.datum)>.30 or g._surface(tile+d,g.data.wet)>.20: low=true
		if low: continue
		var away:=Vector2.ZERO.direction_to(at)
		for angle in [0.0,-.4,.4,-.9,.9]:
			var face:=away.rotated(angle)
			var stand:=at-face*2.35
			if tile.distance_to(stand)>2.58 or tile.distance_to(stand)<1.70 or g._blocked(stand,stand,0.0,.34,"",false): continue
			var view:=at+face*4.85
			var lop:Array=[]
			var mixed:=false
			for row in g.resources.values():
				if row.hp<=0: continue
				var p:=Vector2(row.x,row.z)
				if p.distance_to(tile)>=1.69 and Geometry2D.get_closest_point_to_segment(p,stand,view).distance_to(p)>=.51: continue
				if row.get("clearing",false): lop.append(row)
				else: mixed=true
			if mixed or not tree in lop or lop.size()<2 or lop.size()>4: continue
			g.position_xz=stand
			if g.build._blueprint_reason(frame)!=CHOP_HINT: continue
			if g.siege.projectile_clear(_world(g,stand,1.39),_world(g,view,1.39),""): continue
			return {"stand":stand,"tile":tile,"tree":tree,"cut":lop,"view":view}
	return {}

func _take(g:Node3D,map:String,label:String,work:Dictionary)->void:
	if not capture: return
	await create_timer(.76).timeout
	var tile:Vector2=work.tile
	var stand:Vector2=work.stand
	g.position_xz=stand
	var direction:=stand.direction_to(tile)
	g.yaw=atan2(-direction.x,-direction.y)
	g.pitch=.50
	g.distance=7.8
	g._update_view(0.0,true)
	g._update_hud()
	for i in 3: await RenderingServer.frame_post_draw
	var filename:=out.path_join(map+"-"+label+".jpg")
	g.get_viewport().get_texture().get_image().save_jpg(filename,.96)
	print("CAPTURE ",filename," eye=",g.cam.position," draws=",
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" primitives=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
