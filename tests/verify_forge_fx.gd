extends SceneTree
## Tests pooled 3D geometry without a GPU, using actual forge launches.
## In graphical runs pass -- --captures=<absolute folder> to save the frames.
const AIM = preload("res://tests/aim_fixture.gd")
const MOTION = preload("res://scenes/forge_motion.gd")
const PLATFORM = preload("res://scenes/forge_platform.gd")
var errors: Array[String] = []
var output := ""
var peak := 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures=") and DisplayServer.get_name() != "headless":
			output = arg.trim_prefix("--captures=")
			DirAccess.make_dir_recursive_absolute(output)
	_run.call_deferred()

func _check(ok: bool,what: String) -> void:
	if not ok:
		errors.append(what)
		push_error(what)

func _run() -> void:
	var game: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var checked := 0
	for map in [preload("res://scenes/main_mode.gd").MAP_ID]:
		game._open_live(map)
		var g: Node3D = game.session
		g.updating = false
		var b: Node3D = g.siege
		var f: Node = g.battle_forge
		var combat: Node3D = f.combat
		var fx: Node3D = combat.fx
		if not fx.visible_fx: fx.setup(combat,true)
		b.begin()
		g.canvas.hide()
		var base := Vector2(-4,4)
		g.position_xz = base+Vector2(-2.2,-.25)
		g._update_view(.1,true)
		var center: Vector3 = b._world(base+Vector2(3.9,0),1.5)
		var cam: Camera3D = g.cam
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 9.0
		cam.position = center+Vector3(-1,7,11)
		cam.look_at(center)
		for recipe in combat.rules.patterns:
			var id := int(recipe.row.id)
			cam.size = 12.5 if id>=94 else 9.0
			var key := str(id)+("a" if recipe.alternate else "")
			_check(preload("res://tests/tower_fixture.gd").deploy(f,id,base,recipe.alternate)!="", "tower "+key)
			_check(not g.build.records.is_empty(),"place "+key+" "+map)
			if g.build.records.is_empty(): continue
			var rig: Dictionary = g.build.records.values()[0]
			var platforms: Array = rig.node.find_children("TimberPlatform*","MeshInstance3D",true,false)
			_check(platforms.size()==1,"missing or doubled platform "+key)
			if not platforms.is_empty():
				var deck: MeshInstance3D = platforms[0]
				var plane: float = g.build.mounts.datum(rig)
				_check(is_equal_approx(deck.global_position.y,plane),"floating foundation "+key)
				_check(deck.global_basis.get_scale().is_equal_approx(Vector3.ONE*.70),"field scale of platform "+key)
				_check(is_equal_approx(rig.node.position.y,plane+PLATFORM.HEIGHT),"bad mount offset "+key)
				var bounds: AABB = deck.get_aabb()
				bounds = Transform3D(Basis.from_scale(deck.global_basis.get_scale()),Vector3.ZERO)*bounds
				_check(is_equal_approx(rig.node.position.y-plane,1.842+.34*.70),"wall-height stone and timber deck "+key)
				_check(bounds.position.y<=0 and bounds.end.y>=PLATFORM.HEIGHT,"foundation does not support rig "+key)
				_check(bounds.size.x<=1.4 and bounds.size.z<=1.4,"platform overhang "+key)
			var motion := MOTION.fit(rig)
			_check(motion.has("fittings") and motion.fittings.instance_count==2,"no runic fittings "+key)
			b.elapsed = 3.0
			rig.forge_cycle = 1
			for i in 4:
				b.spawn_index = i
				var p := base+Vector2(6+i*.97,0 if i==0 else .63*(1 if i%2 else -1))
				b._spawn({"portal":0,"type":"orc","x":p.x,"z":p.y,"hp":1000})
			_check(AIM.face(rig,b.enemies[0]),"initial aim "+key)
			if id == 1: b._shot(rig,b.enemies[0],false)
			elif id <= 3: b.heavy.launch(rig,b.heavy.plan(rig,b.enemies[0].at))
			else: combat.launch(rig,b.enemies[0])
			_check(not fx.clips[fx.Layer.DEBRIS].is_empty(),"no release "+key)
			rig.last_shot = 9999
			var shown := 0
			var inscribed := false
			var detached := id in [51,52,53,54,55,56,61,62]
			var loaded: Node3D = rig.node.find_child("Payload",true,false)
			if id == 63:
				var horn: Dictionary = fx.clips[fx.Layer.FLIGHT][0]
				_check(horn.wave_end.is_equal_approx(b._world(combat.pending[0].aim,.68)),"wrong horn front "+map)
				_check(horn.fault[-1].is_equal_approx(b._world(combat.pending[1].aim,.11)),"wrong fissure end "+map)
				_check(is_equal_approx(horn.delay,.58) and is_equal_approx(combat.pending[1].at-b.elapsed,1.06),"horn timing "+map)
			# Latest possible expiry is the monolith's collapse and dust,
			# after a .58 s throw, 3 seconds upright and .38 s of debris.
			for i in 88:
				b.elapsed += .05
				g.now += .05
				g.hit_flash.advance(g.now)
				if id == 1:
					b.arcade_volley.tick(.05)
					MOTION.tick(rig,b.elapsed)
				elif id <= 3: b.heavy.tick(.05)
				combat.tick()
				fx._process(.05)
				var size := 0
				for pool: MultiMesh in fx.batches:
					size += pool.visible_instance_count
				peak = maxi(peak,size)
				if size > 0: shown += 1
				inscribed = inscribed or fx.count[fx.Shape.RUNES] > 0
				if i == 0:
					_check(fx.count[fx.Shape.STREAK]>0,"missing light stroke "+key)
					var flash: OmniLight3D = fx.lights[fx.LightSlot.MUZZLE]
					_check(flash.visible and flash.light_energy > 0 and not flash.shadow_enabled,"no local flash "+key)
					var brightness := flash.light_energy
					var count: PackedInt32Array = fx.count.duplicate()
					var pose: Transform3D = fx.batches[fx.Shape.STREAK].get_instance_transform(0)
					fx._process(.5)
					_check(flash.light_energy==brightness and fx.count==count and pose==fx.batches[fx.Shape.STREAK].get_instance_transform(0),"paused trail drift "+key)
				if id>=94 and i==0:
					var carrier: Dictionary = fx.clips[fx.Layer.FLIGHT][0]
					_check(carrier.has("model") and carrier.model.visible,"no flying figure "+key)
					_check(carrier.model.get_child_count()==(1 if id==94 else 3),"missing articulated part "+key)
				if detached and i == 0:
					_check(loaded != null and not loaded.visible,"loaded + flying "+key)
					var copy: MeshInstance3D = fx.get_node_or_null("FlyingPayload")
					_check(copy != null and copy.visible,"missing payload "+key)
					if copy and id in [61,62]:
						_check(copy.global_basis.get_scale().is_equal_approx(loaded.global_basis.get_scale()*(.8/.70)),"scale "+key)
				if id == 61 and i == 13:
					_check(fx.count[fx.Shape.RUNES]>0,"one hammer lost its impact ring "+key)
				if id == 56 and i in [3,5]:
					var snow: Dictionary = fx.clips[fx.Layer.FLIGHT][0]
					var ball: Vector3 = snow.model.position
					var lane: Vector2 = snow.shot.origin.lerp(snow.shot.aim,((i+1)*.05)/.48)
					_check(Vector2(ball.x,ball.z).is_equal_approx(lane),"snowball drift "+map)
					# At 11.2 m range the ball reaches its first rider at 0.257 s.
					if i == 3:
						_check(snow.shot.has("rider") and is_equal_approx(snow.shot.rider.at.distance_to(base),6.0),"premature pickup "+map)
					else:
						_check(snow.shot.has("rider") and snow.shot.rider.at.distance_to(lane) < 1.13,"passenger timing "+map)
				if not output.is_empty():
					var frame := 1
					if rig.type == "catapult" or id in [24,32,42,45,56,61,62]: frame = 5
					if id in [17,19,27,30,31,41,43,47,55,57,58,63,64,65]: frame = 7
					if id >= 66: frame = 14 if id >= 87 else 8
					if id >= 66 and i == (6 if id >= 87 else 3):
						await RenderingServer.frame_post_draw
						root.get_texture().get_image().save_jpg(output.path_join(map+key+"-flight.jpg"),.93)
					if id>=94 and i==30:
						await RenderingServer.frame_post_draw
						root.get_texture().get_image().save_jpg(output.path_join(map+key+"-burst.jpg"),.93)
					if i == frame:
						await RenderingServer.frame_post_draw
						root.get_texture().get_image().save_jpg(output.path_join(map+key+".jpg"),.93)
			_check(shown >= 2,"no visible sequence "+key)
			_check(fx.skipped == 0,"saturated "+key)
			if id in [44,45,58,60,61]:
				_check(inscribed,"missing runes "+key)
			for lamp in fx.lights: _check(not lamp.visible,"stale light "+key)
			if id == 18:
				# Missed blades persist until the next volley or dismantling.
				_check(fx.is_processing(),"blade vanished in a quiet lane "+key)
				rig.hp = 0
				for i in 2:
					b.elapsed += .11
					combat.tick()
					fx._process(.11)
			_check(not fx.is_processing(),"effect outlived strike "+key)
			if detached: _check(loaded.visible,"reload "+key)
			if id == 35:
				# Twelve simultaneous meteor showers leave 36 persistent fields.
				_check(AIM.face(rig,b.enemies[0]),"meteor aim "+key)
				for volley in 12:
					combat.launch(rig,b.enemies[0])
				for step in 90:
					b.elapsed += .05
					combat.tick()
					fx._process(.05)
				_check(fx.skipped==0 and not fx.is_processing(),"overlapping meteor fields")
			if id in MOTION.BURSTS or id in MOTION.HOLD_BEARING or id==43:
				_fast_reload(combat,rig,base)
			combat.reset()
			g.hit_flash.advance(INF)
			_check(not fx.shade or not fx.shade.visible,"stale eclipse")
			for foe in b.enemies: foe.node.queue_free()
			b.enemies.clear()
			rig.node.queue_free()
			g.build.records.clear()
			g.build.invalidate_index()
			checked += 1
			await process_frame
		_check(checked == 98,"expected 95 rigs plus three alternate attacks")
		_test_release_shapes(b,fx)
		_test_impacts(b,fx)
		_test_blast_light(b,fx)
		for legend in [63,64,65]:
			_stress(b,fx,map,legend)
		game._leave_live()
		await process_frame
	await game.menu.stop_music_for_exit()
	print("FORGE FX checked=",checked," peak=",peak," failures=",errors.size())
	quit(0 if errors.is_empty() else 1)

# Check the real second launch, not just the interval reported by the card.
# A locked bearing, a stale target scan or an unscaled return used to skip it.
func _fast_reload(combat: Node3D, rig: Dictionary, base: Vector2) -> void:
	var b: Node3D = combat.battle
	var fx: Node3D = combat.fx
	var id: int = rig.forge_id
	var key := " at +200% rate, #"+str(id)
	combat.reset()
	for foe in b.enemies: foe.node.queue_free()
	b.enemies.clear()
	b._spawn({"portal":0,"type":"orc","x":base.x+6,"z":base.y,"hp":100000})
	var target: Dictionary = b.enemies[0]
	rig.boosts = {"rate":200}
	rig.last_shot = -100.0
	_check(AIM.face(rig,target),"failed initial turn"+key)
	var start: float = b.elapsed
	combat.tick()
	_check(rig.last_shot==start,"missing first cast"+key)
	if rig.last_shot!=start: return
	var cycle: float = combat._cooldown(rig,id)
	var flight: Array = fx.clips[fx.Layer.FLIGHT]
	if id in MOTION.BURSTS or id in [29,50]:
		var count: int = MOTION.BURSTS.get(id,2 if id==29 else 5)
		_check(combat.pending.size()==count and flight.size()==count,"lost rounds"+key)
		for i in mini(count,mini(combat.pending.size(),flight.size())):
			var release: float = combat.pending[i].flight[0].start
			_check(release<=start+cycle+.00001,"round after reload"+key)
			_check(is_equal_approx(release,flight[i].start),"model and hit out of sync"+key)
			if id==50:
				_check(flight[i].model.mesh==MOTION.fit(rig)["Rocket%d"%i].mesh,"wrong rocket"+key)
	elif id==61:
		_check(is_equal_approx(flight[0].life,cycle),"hammer still returning"+key)
	elif id in [63,64,65]:
		var delay: float = flight[0].delay
		_check(delay<=cycle and is_equal_approx(combat.pending[0].at-start,delay),"late warning"+key)
		_check(is_equal_approx(combat.pending[1].at-start,delay*1.06/.58),"late aftershock"+key)
	for step in range(1,21):
		b.elapsed = start+cycle*step/20.+.000001
		combat.tick()
		fx._process(cycle/20.)
		if step<20: _check(rig.last_shot==start,"early second cast"+key)
	_check(rig.last_shot==b.elapsed,"reload lost to motion or scan"+key)

# Every advanced weapon has a directional release. Under load the
# silhouette gives way to the shared flash without dropping the cast.
func _test_release_shapes(b: Node3D,fx: Node3D) -> void:
	const LEVELS = preload("res://scenes/tower_levels.gd")
	var p: Vector3 = b._world(Vector2(-4,4),2.3)
	var target := p+Vector3.RIGHT*6.
	var groups := [0,0,0,0,0,0]
	for id in range(1,96):
		var tier: int = LEVELS.level(id)
		if tier<3: continue
		groups[tier]+=1
		fx._release(p,target,id,fx.GOLD)
		var clip: Dictionary = fx.clips[fx.Layer.DEBRIS][0]
		_check(clip.tier==tier,"wrong launch tier "+str(id))
		b.elapsed+=.09
		fx._process(.09)
		var detail: PackedInt32Array = fx.count.duplicate()
		# Only the additional strokes differ. Compare the same frame.
		clip.tier=2
		fx.last_frame=-1.
		fx._process(.09)
		_check(fx.count!=detail,"missing launch silhouette "+str(id))
		fx.clear()
	_check(groups.slice(3)==[19,19,19],"unexpected high-tier coverage")
	for id in range(1,96):
		if LEVELS.level(id)>=3: fx._release(p,target,id,fx.GOLD)
	b.elapsed+=.09
	fx._process(.09)
	_check(fx.crowded and fx.skipped==0,"saturated release battery")
	_check(fx.clips[fx.Layer.DEBRIS].size()==57,"lost high-tier release")
	b.elapsed+=.5
	fx._process(.5)
	_check(not fx.is_processing(),"stale muzzle strokes")
	fx.clear()

func _stress(b: Node3D,fx: Node3D,map: String,legend: int) -> void:
	var kind := str(legend)+" "+map
	for i in 12:
		var dir := Vector2.RIGHT.rotated(TAU*i/12.0)
		fx.warning(dir*3.0,dir*22.0,Color.GOLD,.58,legend)
	for i in 33:
		b.elapsed += .05
		fx._process(.05)
		if i == 10:
			_check(fx.clips[fx.Layer.FLIGHT].size() == 12,"lost shot "+kind)
			if legend == 63: _check(fx.count[fx.Shape.ROD] >= 12*12,"lost fault geometry "+map)
			if legend == 64: _check(fx.count[fx.Shape.ORB] >= 12*17,"lost tentacles "+map)
			if legend == 65: _check(fx.shade.visible and fx.shade.color.a < .4,"stacked darkness "+map)
			var pause: PackedInt32Array = fx.count.duplicate()
			fx._process(.5)
			_check(fx.count == pause,"animated through pause "+map)
	_check(fx.skipped == 0,"capped 12 shots "+kind)
	_check(fx.lights.size()==3 and fx.batches.size()==fx.Shape.size(),"shared effects pool "+map)
	var expected: int = fx.Shape.size()+3+int(is_instance_valid(fx.shade))
	_check(fx.get_child_count()==expected,"unbounded nodes "+map)
	fx.clear()

# A muzzle drawn immediately after the blast shares the same buffers.
# The falloff belongs only to the blast, even on the same frame.
func _test_blast_light(b: Node3D,fx: Node3D) -> void:
	var at := Vector2(1,4)
	var p: Vector3 = b._world(at,1.4)
	for sample: Vector2 in [Vector2(2.2,1.),Vector2(2.875,.885),Vector2(3.5,.77),Vector2(7.6,.77)]:
		fx.standard_cast(p,p+Vector3.RIGHT*3.,"turret","")
		fx.burst(at,sample.x,fx.EMBER,true)
		fx._process(0.)
		var light: OmniLight3D = fx.lights[fx.LightSlot.IMPACT]
		var muzzle: OmniLight3D = fx.lights[fx.LightSlot.MUZZLE]
		_check(light.visible and is_equal_approx(light.light_energy,3.2*sample.y),"blast light "+str(sample.x))
		_check(muzzle.visible and is_equal_approx(muzzle.light_energy,2.1),"blast dimmed next muzzle")
		if DisplayServer.get_name()!="headless":
			var wave: Color = fx.batches[fx.Shape.WAVE].get_instance_color(0)
			_check(absf(wave.a-sample.y)<.005,"blast wave "+str(sample.x))
		fx.clear()

# Once the last projectile disappears, a full battery of forked bolts or
# lingering impact plumes must still fit in the shared geometry pools.
func _test_impacts(b: Node3D,fx: Node3D) -> void:
	var p: Vector3 = b._world(Vector2(4,4),2.4)
	var hit := {"id":48,"air_contact":p}
	var bat := {"at":Vector2(5,4),"hit_height":0.0,"lift":2.7}
	var victims: Array[Dictionary] = [bat]
	fx.hit(hit,Vector2(4,4),victims)
	var link: Dictionary = fx.clips[fx.Layer.AREA].back()
	_check(link.a.is_equal_approx(b.arcade_volley.aim_point(bat)) and link.b.is_equal_approx(p),"grounded poison link")
	_check(link.tone==fx.VENOM,"wrong poison link colour")
	fx.clear()
	for i in 12:
		var coil := p+Vector3.LEFT*6+Vector3.BACK*i
		fx.beam(p,p+Vector3.RIGHT,fx.ICE,.12,.36,{"id":19,"source":i,"muzzle":coil})
	b.elapsed += .08
	fx._process(.08)
	_check(fx.skipped==0 and fx.count[fx.Shape.ROD]>=12*4,"clipped Tesla volley")
	fx.clear()
	for i in 20:
		fx.burst(Vector2(4,4),2.8,fx.EMBER,true,{"id":57})
	b.elapsed += .15
	fx._process(.15)
	_check(fx.skipped==0 and fx.count[fx.Shape.POOL]>=20,"clipped eruptions")
	fx.clear()
	# Reuse one pool per material, including when a whole row lands together.
	for i in 12:
		fx.burst(Vector2(3,i-6),2.6,fx.ICE,true,{"id":52})
		fx.burst(Vector2(-3,i-6),2.1,fx.VENOM,true,{"id":36})
	b.elapsed+=.15
	fx._process(.15)
	_check(fx.skipped==0 and fx.count[fx.Shape.CRYSTAL]>=12 and fx.count[fx.Shape.DROPLET]>=12,"mixed element volley")
	fx.clear()
	_check(fx.batches[fx.Shape.DROPLET].visible_instance_count==0 and fx.batches[fx.Shape.CRYSTAL].visible_instance_count==0,"uncleared element pool")
