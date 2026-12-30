extends Node3D
## Original Mjolnir model, native contact and two swept flight passes.
const LANG = preload("res://scenes/language.gd")
var g: Node3D
var cfg: Dictionary
var equipped := false
var made := false
var rune := false
var carried: Node3D
var thrown: Node3D
var axe_mesh: Node3D
var palm: Node3D
var flight := {}
var charge := 0
var thunder_end := -1.0
var throw_at := -5.0
var catch_at := -5.0
var next_fx := 0.0
var light: OmniLight3D
var rng := RandomNumberGenerator.new()
var core: StandardMaterial3D
var ink: StandardMaterial3D
var feedback: Node3D

func setup(live: Node3D) -> void:
	g=live
	cfg=g.progress.rules
	palm=g.actor.find_child("PalmR*",true,false)
	axe_mesh=g.actor.find_child("Floating axe*",true,false)
	var packed: PackedScene=load("res://assets/rune-hammer.glb")
	carried=packed.instantiate()
	palm.add_child(carried)
	carried.position=Vector3(0,.15,-.068)
	carried.rotation=Vector3(-.25,PI-.29,.07)
	carried.scale=Vector3.ONE*1.05
	thrown=packed.instantiate()
	add_child(thrown)
	carried.hide()
	thrown.hide()
	feedback=preload("res://scenes/hammer_feedback.gd").new()
	add_child(feedback)
	rng.seed=430197
	if DisplayServer.get_name()!="headless":
		feedback.make_visuals()
		core=_color(Color("#e6feff"))
		ink=_color(Color("#38b6ff"))
		light=OmniLight3D.new()
		light.light_color=Color("#72c8ff")
		light.omni_range=3.1
		light.light_energy=0.0
		add_child(light)

func _color(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color=c
	return m

func _bench() -> bool:
	var w: Dictionary=g.data.meta.workbench
	return g.position_xz.distance_to(Vector2(w.x,w.z))<=4.5

func choose(want: bool) -> bool:
	if not flight.is_empty(): return false
	if want and not made:
		if g.siege.wave<2 or g.progress.camp_level<2 or not _bench():
			g._say(LANG.t("Мьёльнир: переживи первую волну, улучши костёр (P), подойди к верстаку"))
			return false
		var quote: Dictionary=cfg.costs.mjolnir
		if not g.build._affords(quote):
			g._say(LANG.t("Мьёльнир: 2 дерева, 3 камня, 1 осколок"))
			return false
		g.build._apply_cost(quote)
		made=true
		g.events.append({"kind":"forgeMjolnir","cost":quote})
		g._say(LANG.t("Мьёльнир готов. C — бросить или вернуть"))
	equipped=want
	_sync_mesh()
	return true

func engrave() -> bool:
	if rune: return false
	if not made or not _bench() or g.progress.camp_level<2:
		g._say(LANG.t("Руна: сначала выкуй Мьёльнир и подойди к верстаку"))
		return false
	var price: Dictionary=cfg.costs.upgradeMjolnir
	if not g.build._affords(price):
		g._say(LANG.t("Для руны нужен 1 камень"))
		return false
	g.build._apply_cost(price)
	rune=true
	g.events.append({"kind":"forgeStormRune","cost":price})
	g._say(LANG.t("Руна грозы: попадай молотом. H — когда заряд полон"))
	return true

func empowered() -> bool:
	return rune and g.siege.phase=="wave" and g.now<thunder_end

func activate() -> bool:
	if not rune or not equipped or not flight.is_empty() or g.siege.phase!="wave" or empowered() or charge<int(cfg.thunder.max) or g.build.selected!="": return false
	charge=0
	thunder_end=g.now+float(cfg.thunder.seconds)
	next_fx=g.now
	var at: Vector2=g.position_xz
	var feet := _world(at,.04)
	_arc_vfx(feet+Vector3(0,3.8,0),feet+Vector3(0,.25,0),.24)
	for i in 5:
		var a := float(i)*TAU/5.0
		_arc_vfx(feet+Vector3(0,.24,0),feet+Vector3(cos(a)*1.95,.07,sin(a)*1.95),.22)
	g.events.append({"kind":"thunderBegin","until":thunder_end})
	g._say(LANG.t("Режим бога · 7 секунд"))
	return true

func speed() -> float:
	return float(cfg.thunder.speed) if empowered() else 1.0

func _sync_mesh() -> void:
	carried.visible=made and equipped and flight.is_empty()
	thrown.visible=not flight.is_empty() and flight.get("phase","")!="reform"
	if axe_mesh: axe_mesh.visible=not equipped

func _world(at: Vector2,lift: float) -> Vector3:
	return Vector3(at.x,g.ground(at)+lift,at.y)

func _xz(at: Vector3) -> Vector2:
	return Vector2(at.x,at.z)

func _hand() -> Vector3:
	# Hand/contact altitude is authoritative even in headless mode, where
	# the avatar's render transform need not be updated each physics slice.
	return _world(g.position_xz,1.08+float(g.air))

func _clear(a: Vector3,b: Vector3) -> bool:
	var x := _xz(a)
	var y := _xz(b)
	var lift := minf(a.y-g.ground(x),b.y-g.ground(y))
	return not g._blocked(x,y,lift,.047) and g.siege._line_clear(x,y,"",lift)

func _return(manual: bool) -> void:
	flight.phase="back"
	flight.marked=[]
	flight.return_gap=maxf(.7,_hand().distance_to(flight.at))
	g.events.append({"kind":"runeTurn","manual":manual,"at":_xz(flight.at)})

func _catch(reform: bool) -> void:
	flight={}
	catch_at=g.now
	g.attack_at=maxf(float(g.attack_at),g.now+.12)
	_sync_mesh()
	g.events.append({"kind":"runeCatch","at":g.position_xz,"reform":reform})
	var hand := _hand()
	feedback.clear_path()
	feedback.cue("catch",hand,Vector3.UP,g.now)
	if rune: _arc_vfx(hand+Vector3(.32,.45,.17),hand,.14)

func cancel_trial_motion() -> void:
	flight.clear()
	thunder_end=-1.0
	throw_at=-5.0
	catch_at=-5.0
	next_fx=0.0
	feedback.clear_cues()
	if light: light.light_energy=0.0
	for child in get_children():
		if child.has_meta("trial_arc"):
			child.hide()
			child.queue_free()
	_sync_mesh()

func throw_key() -> bool:
	if not equipped or g.build.selected!="" or g.siege.phase=="lose": return false
	var f: Dictionary=cfg.flight
	if not flight.is_empty():
		if flight.phase=="out" and g.now-float(flight.born)>=float(f.recallAfter):
			_return(true)
			return true
		return false
	if g.now<float(g.attack_at): return false
	var aim := Vector2.UP.rotated(-g.yaw)
	flight={"at":_hand(),"dir":aim,"phase":"out","born":g.now,"travel":0.0,"spin":0.0,"marked":[],"arced":[],"charged":false,"arc_used":false}
	g.attack_at=g.now+float(f.rest)
	g.contact_at=-1.0
	throw_at=g.now
	_sync_mesh()
	g.events.append({"kind":"runeLaunch","at":g.position_xz})
	return true

func _hit(foe: Dictionary, damage: int, from: Vector2, gain: bool, tag: String) -> int:
	if foe.hp<=0: return 0
	var dealt: int=roundi(float(damage)*float(cfg.thunder.damage)) if empowered() and tag!="arc" else damage
	var mark:=&"heavy" if tag=="melee" or (empowered() and tag=="out") else &"support" if tag=="arc" else &"strike"
	if tag!="arc" and dealt>0: g.siege.boss_combat.disrupt(g.siege,foe)
	var actual: int=g.siege._damage(foe,dealt*foe.get("initial_units",1),from,true,&"",0,mark)
	if rune and gain and not empowered() and g.siege.phase=="wave" and actual>0:
		charge=mini(int(cfg.thunder.max),charge+mini(int(cfg.thunder.maxPerHit),roundi(float(actual)*float(cfg.thunder.chargeRate))))
	g.events.append({"kind":"runeHit","tag":tag,"target":foe.id,"amount":actual,"requested":dealt,"charge":charge})
	return actual

func _conduct(initial: Dictionary, ignore: Array) -> Array:
	var struck := []
	if not rune or initial.family=="flyer": return struck
	var from := initial
	var seen := ignore.duplicate()
	seen.append(initial.id)
	for damage in cfg.arc.damage:
		var best := float(cfg.arc.reach)
		var next := {}
		for foe in g.siege.enemies:
			if foe.hp<=0 or foe.family=="flyer" or seen.has(foe.id): continue
			var distance: float=from.at.distance_to(foe.at)
			if distance<=best and g.siege._line_clear(from.at,foe.at,"",.73):
				best=distance
				next=foe
		if next.is_empty(): break
		_hit(next,int(damage),from.at,false,"arc")
		_arc_vfx(_world(from.at,.76),_world(next.at,.76),.14)
		seen.append(next.id)
		struck.append(next.id)
		from=next
	return struck

func melee(heading: float) -> int:
	if not equipped or not flight.is_empty() or g.siege.phase!="wave": return 0
	var from: Vector2=g.position_xz
	var dir := Vector2.UP.rotated(-heading)
	var top := {}
	var nearest := float(cfg.melee.range)
	for foe in g.siege.enemies:
		if foe.hp<=0 or (foe.family=="flyer" and foe.lift>.58+g.air): continue
		var delta: Vector2=foe.at-from
		var distance := delta.length()
		if distance<=nearest and delta.normalized().dot(dir)>.50 and g.siege._line_clear(from,foe.at,"",.78+float(g.air)):
			top=foe
			nearest=distance
	if top.is_empty(): return 0
	var caught := [top.id]
	_hit(top,int(cfg.melee.damage)+4,from,true,"melee")
	for other in g.siege.enemies:
		if caught.size()>=3: break
		if other.hp<=0 or other.family=="flyer" or caught.has(other.id): continue
		if top.at.distance_to(other.at)<=float(cfg.melee.splash) and g.siege._line_clear(top.at,other.at,"",.75):
			caught.append(other.id)
			_hit(other,int(cfg.melee.side),from,false,"splash")
	_conduct(top,caught)
	var point := _world(top.at,.76)
	feedback.cue("melee",point,Vector3(dir.x,0,dir.y),g.now)
	if rune: _arc_vfx(_world(from,1.05),point,.12)
	return caught.size()

func _sweep(a: Vector3,b: Vector3,out: bool) -> void:
	if g.siege.phase!="wave": return
	var f: Dictionary=cfg.flight
	var cap: int=f.capOut if out else f.capBack
	if flight.marked.size()>=cap: return
	var from := _xz(a)
	var delta := _xz(b)-from
	if delta.length_squared()<.0016: return
	var candidates := []
	for foe in g.siege.enemies:
		if foe.hp<=0 or foe.family=="flyer" or flight.marked.has(foe.id) or flight.arced.has(foe.id): continue
		var t := clampf((foe.at-from).dot(delta)/delta.length_squared(),0.0,1.0)
		var hit := a.lerp(b,t)
		var touch := _world(foe.at,1.28 if foe.family=="champion" else .76)
		if _xz(hit).distance_to(foe.at)>=float(f.radius)+float(foe.stats.radius)*.62 or absf(hit.y-touch.y)>=float(f.reachY): continue
		if _clear(hit,touch): candidates.append({"foe":foe,"t":t})
	candidates.sort_custom(func(x,y): return float(x.t)<float(y.t))
	var primary := {}
	for item in candidates:
		if flight.marked.size()>=cap: break
		var foe: Dictionary=item.foe
		flight.marked.append(foe.id)
		var actual := _hit(foe,int(f.damage if out else f.returnDamage),from,out and not flight.charged,"out" if out else "back")
		if out and actual>0: flight.charged=true
		if primary.is_empty() and actual>0: primary=foe
	if not primary.is_empty():
		if float(g.now)-float(feedback.cue_start)>.052:
			feedback.cue("out" if out else "back",_world(primary.at,.82),b-a,g.now)
		if rune and not flight.arc_used:
			flight.arc_used=true
			flight.arced=_conduct(primary,flight.marked)

func _return_step(from: Vector3, hand: Vector3, dt: float, curve := true) -> Vector3:
	var d := hand-from
	var gap := d.length()
	if gap<.0001: return hand
	var u:=1.0-clampf(gap/maxf(.7,float(flight.return_gap)),0.0,1.0)
	var bend:=.43*smoothstep(0,2.5,gap)*cos(PI*u*1.72) if curve else 0.0
	var bent := d+Vector3(d.z*bend,0.0,-d.x*bend)
	var pace := float(cfg.flight.back)*(.81+.19*smoothstep(0,.36,u) if curve else 1.0)
	return from+bent.normalized()*minf(gap,dt*pace)

func _flight_tick(dt: float) -> void:
	if flight.is_empty(): return
	var f: Dictionary=cfg.flight
	var hand := _hand()
	if flight.phase=="reform":
		if g.now>=float(flight.wait): _catch(true)
		return
	if g.now-float(flight.born)>float(f.timeout):
		flight.phase="reform"
		flight.wait=g.now+float(f.wait)
		_sync_mesh()
		return
	var out: bool=flight.phase=="out"
	var start: Vector3=flight.at
	if not out and start.distance_to(hand)<=float(f.catchRadius) and _clear(start,hand):
		_catch(false)
		return
	var distance := minf(float(f.reach)-float(flight.travel),float(f.out)*dt) if out else 0.0
	var dir: Vector2=flight.dir
	var want := start+Vector3(dir.x,0,dir.y)*distance if out else _return_step(start,hand,dt)
	var passable := _clear(start,want)
	if not out and not passable:
		var direct := _return_step(start,hand,dt,false)
		if _clear(start,direct):
			want=direct
			passable=true
	var stop := start
	if passable: stop=want
	else:
		var high := 1.0
		var low := 0.0
		for i in 7:
			var u: float=(low+high)*.5
			var probe := start.lerp(want,u)
			if _clear(start,probe):
				stop=probe
				low=u
			else: high=u
	_sweep(start,stop,out)
	flight.at=stop
	flight.travel+=_xz(start).distance_to(_xz(stop))
	flight.spin+=dt*(19.0 if out else 15.0)
	thrown.position=stop
	feedback.sample(start,stop,"out" if out else "back",g.now)
	var delta := stop-start
	if delta.length_squared()>.0001: thrown.rotation.y=atan2(-delta.x,-delta.z)
	thrown.rotation.x=float(flight.spin)
	if out and (not passable or float(flight.travel)>=float(f.reach)-.022): _return(false)
	elif not out and not passable:
		flight.phase="reform"
		flight.wait=g.now+float(f.wait)
		_sync_mesh()
	elif not out and stop.distance_to(hand)<=float(f.catchRadius) and _clear(stop,hand): _catch(false)

func _stroke(parent: Node3D, a: Vector3,b: Vector3,width: float,material: StandardMaterial3D) -> void:
	if a.distance_squared_to(b)<.00001: return
	var beam := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size=Vector3(width,width,a.distance_to(b)*1.065)
	shape.material=material
	beam.mesh=shape
	parent.add_child(beam)
	beam.position=a.lerp(b,.5)
	beam.look_at(b,Vector3.FORWARD if absf(a.direction_to(b).y)>.98 else Vector3.UP)

func _arc_vfx(a: Vector3,b: Vector3,life: float) -> void:
	if not core: return
	var root := Node3D.new()
	root.set_meta("trial_arc",true)
	add_child(root)
	var ray := a.direction_to(b)
	var side := ray.cross(Vector3.UP).normalized()
	if side.is_zero_approx(): side=Vector3.RIGHT
	var old := a
	for i in range(1,7):
		var t := float(i)/6.0
		var step := a.lerp(b,t)+side*rng.randf_range(-.25,.25)*sin(t*PI)
		_stroke(root,old,step,.079,ink)
		_stroke(root,old,step,.027,core)
		old=step
	create_tween().tween_interval(life).finished.connect(root.queue_free)

func tick(dt: float) -> void:
	_flight_tick(dt)
	if g.siege.phase!="wave": thunder_end=-1.0
	feedback.refresh(g.now)
	if not light: return
	if empowered():
		var at: Vector2=g.position_xz
		light.position=_world(at,1.0+float(g.air))
		light.light_energy=1.65+.21*sin(g.now*17.0)
		if g.now>=next_fx:
			next_fx=g.now+.12
			var a := rng.randf_range(0,TAU)
			var n := Vector3(cos(a),0,sin(a))
			_arc_vfx(light.position+n*.29+Vector3(0,.33,0),light.position+n*.96+Vector3(0,-.8,0),.13)
	else: light.light_energy=0.0

func pose() -> void:
	if not equipped: return
	var swing := clampf(float(g.now-g.last_attack)*g.hero_motion.MELEE_RATE/float(cfg.melee.finish),0,1)
	var loadup := sin(PI*swing)*float(swing<.43)
	var contact := sin(PI*swing)*float(swing>=.43)
	var snap: float=feedback.pose_cue(g.now)
	carried.rotation=Vector3(-.25-loadup*.46+contact*.64-snap*.27,PI-.29+loadup*.4-contact*.52,.07+loadup*.28-contact*.33)
	carried.position=Vector3(0,.15-snap*.038,-.068+snap*.045)

func status() -> String:
	if not made: return LANG.t("Костёр %s · P улучшить · 5 Мьёльнир")%["I" if g.progress.camp_level==1 else "II"]
	if empowered(): return LANG.t("Режим бога  ·  ") + g.UI.seconds(ceili(thunder_end-g.now))
	if not flight.is_empty(): return LANG.t("Мьёльнир: C вернуть") if flight.phase=="out" else LANG.t("Мьёльнир возвращается")
	if not rune: return LANG.t("Мьёльнир · C бросок · U руна у верстака")
	return LANG.t("Гром: %d%%  ·  %s")%[charge,LANG.t("H активировать") if charge>=100 else LANG.t("C бросок")]
