extends SceneTree
## Run against live actors and towers on Frontier. Advance the siege clock
## manually to isolate one launch, including enemy shots and delayed effects.
const AIM = preload("res://tests/aim_fixture.gd")
const HP := 2000
const STEP := .025
const HOME := Vector2(4,4)
var fort: Node3D
var g: Node3D
var raid: Node3D
var c: Node3D
var rig: Dictionary
var axis: Vector2
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,what:String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("%s / %s / %s"%[g.map_id,rig.get("forge_id","?"),what])

func point(x:float,y:=0.0) -> Vector2:
	return HOME+axis*x+axis.orthogonal()*y

func tower(at:Vector2,id:int,alt:=false) -> Dictionary:
	for recipe in c.rules.patterns:
		if int(recipe.row.id) != id or recipe.alternate != alt: continue
		var grid: String = recipe.row.grid.replace("*","P")
		var base: String = g.battle_forge.BASES[grid[4]]
		var row := {"x":at.x,"z":at.y,"yaw":0.0,"planned_mount":false,"type":base,
			"forge_id":id,"forge_board":grid,"forge_alternate":alt,"last_shot":9000.0}
		g.build._finish_ground(row,false)
		c.fit_model(row)
		return row
	return {}

func reset(id:int,alt:=false) -> void:
	for foe in raid.enemies:
		if is_instance_valid(foe.node): foe.node.queue_free()
	for row in g.build.records.values(): row.node.queue_free()
	g.build.records.clear()
	g.build.invalidate_index()
	raid.enemies.clear()
	raid.spawn_index = 0
	raid.elapsed = 3.0
	raid.fire = 5000
	raid.phase = "wave"
	raid.opening.queue = []
	raid.throwers.reset()
	raid.heavy.reset()
	raid.arcade_volley.reset()
	c.reset()
	g.events.clear()
	rig = tower(HOME,id,alt)

func enemy(x:float,y:=0.0,family:="orc",hp:=HP) -> Dictionary:
	var p := point(x,y)
	raid._spawn({"portal":0,"type":family,"x":p.x,"z":p.y,"hp":hp})
	raid.spawn_index += 1
	var foe: Dictionary = raid.enemies.back()
	foe.goal = Vector2.ZERO
	return foe

func fire(target:Dictionary) -> void:
	AIM.MOTION.tick(rig,raid.elapsed)
	check(AIM.face(rig,target),"failed to aim before isolated launch")
	c.launch(rig,target)
	rig.last_shot = 9000.0

func advance(seconds:float) -> void:
	for i in ceili(seconds/STEP):
		raid.elapsed += STEP
		raid.throwers.tick()
		c.tick()

func impacts(mode:String) -> int:
	var total := 0
	for event in g.events:
		if event.kind == "forgeImpact" and event.mode == mode: total += 1
	return total

func boulder(foe:Dictionary,slot:String) -> Dictionary:
	var model := Node3D.new()
	raid.throwers.add_child(model)
	model.position = raid._world(foe.at,1.8)
	var shot := {"model":model,"from":model.position,"to":raid._world(point(3.0),.3),
		"source":foe.id,"mark":null,"age":0.0,"start":raid.elapsed,"wall":{},"slot":slot,"hero":true}
	raid.throwers.reservations[slot] = foe.id
	raid.throwers.shots.append(shot)
	return shot

func basics() -> void:
	for id in [5,9,13]:
		reset(id)
		var base := enemy(5)
		fire(base)
		advance(1.3)
		check(impacts("echo_minor")==0,"first shot is single")
		fire(base)
		advance(1.3)
		check(impacts("echo_minor")==1,"second shot repeats once")
	reset(6)
	var front := enemy(5)
	var outer := enemy(7.5)
	var closest := enemy(6)
	fire(front)
	advance(.4)
	check(front.hp < HP and closest.hp < HP and outer.hp == HP,"nearest secondary, no third arc")
	reset(10)
	front = enemy(5)
	outer = enemy(9.1)
	closest = enemy(8)
	fire(front)
	advance(.8)
	check(closest.hp < HP and outer.hp == HP,"nearest beyond blast")
	reset(14)
	front = enemy(5)
	fire(front)
	advance(.4)
	check(HP-front.hp > c.ATTACKS[14][1],"spark revisits the lone survivor")
	for id in [16,26,39,40]:
		reset(id)
		front = enemy(5)
		fire(front)
		advance(.85)
		var count := 3 if id in [16,40] else 5
		check(impacts("direct") == count,"burst shot count")
		if id == 40:
			check(impacts("venom_splash") == 1 and c.dots[front.id+"Y"].power >= 6,"two venom stacks, one splash")
		if id in [26,39]:
			rig.last_shot = raid.elapsed-.85
			fire(front)
			check(rig.forge_heat == 1,"aligned shot gains speed")
			advance(.55) # Finish the burst before requesting a different bearing.
			fire(enemy(0,5.0))
			check(rig.forge_heat == 0,"turn resets speed")
	reset(17)
	front = enemy(5)
	outer = enemy(-5)
	fire(front)
	advance(1.55)
	check(outer.hp < HP,"rotating blade covers rear")
	reset(18)
	front = enemy(5)
	fire(front)
	advance(.35)
	check(front.get("forge_poison",0.0) > raid.elapsed,"central poisoned knife")
	var trap: Dictionary = {}
	for queued in c.pending:
		if queued.mode=="trap": trap = queued
	check(not trap.is_empty(),"missed knife planted")
	if not trap.is_empty():
		outer = enemy(8)
		outer.at = trap.aim
		advance(.15)
		check(outer.hp < HP and outer.has("forge_poison"),"ground knife triggers on entry")
		closest = enemy(9)
		closest.at = trap.aim
		advance(.25)
		check(closest.hp == HP,"spent knife does not trigger again")
	reset(18,true)
	front = enemy(5)
	fire(front)
	advance(2.5)
	check(front.hp == HP,"ambush keeps the axis clear")
	check(c._target(rig,18).is_empty(),"preserve an armed ambush")
	outer = enemy(5,1.62)
	closest = enemy(5,-1.62)
	advance(.25)
	check(outer.has("forge_poison") and closest.has("forge_poison"),"both knives wait for their own target")
	check(not c._target(rig,18).is_empty(),"re-arm a spent ambush")
	reset(19)
	front = enemy(5)
	fire(front)
	advance(.5)
	check(front.hp == HP,"tesla charges first")
	outer = enemy(0,5)
	advance(.2)
	check(front.hp < HP and outer.hp < HP,"second arrival discharges across tower circle")
	reset(19)
	front = enemy(5)
	fire(front)
	advance(1.5)
	check(front.hp < HP,"solo tesla fallback")
	reset(20)
	front = enemy(5)
	boulder(front,"first")
	boulder(front,"second")
	advance(.1)
	check(raid.throwers.shots.size()==1 and raid.throwers.reservations.size()==1,"one independent raven interception")
	advance(.36)
	check(front.hp < HP,"returned stone hits thrower")
	reset(22,true)
	front = enemy(5)
	check(c._target(rig,22).is_empty(),"no split meteor on a lone target in the gap")
	outer = enemy(5,1.62)
	closest = enemy(5,-1.62)
	check(c._target(rig,22).get("id","") == front.id,"use an occupied flank")
	fire(front)
	advance(1.2)
	check(front.hp == HP and outer.hp < HP and closest.hp < HP,"split impact keeps center clear")
	reset(28,true)
	front = enemy(5)
	fire(front)
	advance(.8)
	check(impacts("trap")==1 and HP-front.hp == c.ATTACKS[28][1],"single poison tripwire")
	outer = enemy(5,1.62)
	advance(.5)
	check(outer.hp == HP,"no second trigger")

func cooperation() -> void:
	reset(23)
	var partner := tower(point(1.0,2.1),1)
	var front := enemy(5,0,"orc",800)
	var back := enemy(8)
	fire(c._target(rig,23))
	advance(1.1)
	check(front.hp==800 and HP-back.hp>=3*c.ATTACKS[23][1],"all three beetles bite strongest")
	check(raid._target(partner).get("id","")==back.id,"basic ballista follows hive")
	raid._damage(back,HP,HOME,false)
	advance(.1)
	check(front.get("forge_mark",0.0)>raid.elapsed,"hive transfers on death")
	for id in [28,29]:
		reset(id)
		front = enemy(5)
		back = enemy(8)
		back.thrower = true
		check(c._target(rig,id).get("id","")==back.id,"thrower priority")
		if id == 29:
			partner = tower(point(1.0,2.1),1)
			fire(back)
			advance(.75)
			check(raid._target(partner).get("id","")==back.id and impacts("sparks")==1,"signal and second rocket")
			check(AIM.face(partner,back),"failed to aim support tower")
			raid._shot(partner,back,false)
			check(c.marked_target(partner,18).is_empty(),"signal consumed after one volley")
	reset(27)
	front = enemy(5)
	fire(front)
	advance(.6)
	back = enemy(8)
	advance(.25)
	check(back.hp < HP and back.has("forge_burn"),"late arrival burns in tar")
	advance(3)
	var late := enemy(8)
	advance(.3)
	check(late.hp == HP,"tar expires")
	for count in [2,3,6]:
		reset(31)
		front = enemy(4)
		for j in range(1,count): enemy(4+j)
		back = enemy(6,2.1)
		late = enemy(9,2.1)
		fire(front)
		advance(.5)
		check((back.hp < HP)==(count>=3) and (late.hp < HP)==(count>=6),"one branch per three pierced")
	reset(32)
	front = enemy(5)
	back = enemy(8,0,"brute")
	fire(front)
	advance(1.0)
	check(impacts("line")==2 and front.has("forge_burn"),"burning wheel rebounds exactly once")
	reset(33)
	front = enemy(5,0,"orc",1)
	back = enemy(5,1.2)
	fire(front)
	advance(1.0)
	check(front.hp <= 0 and HP-back.hp >= c.ATTACKS[33][1]*2,"snakes redirect after a kill")
	reset(34)
	front = enemy(5)
	back = enemy(6,0,"champion")
	fire(front)
	advance(.8)
	check(front.has("forge_sheep") and back.has("forge_horns") and not back.has("forge_sheep"),"sheep and champion horns")
	var before:Vector2 = front.at
	raid._flee_as_sheep(front,.05)
	check(front.at.length()>before.length(),"sheep runs away from hearth")
	reset(35)
	front = enemy(5)
	fire(front)
	advance(1.3)
	back = enemy(5,1.0)
	advance(.25)
	check(back.hp < HP and back.has("forge_burn"),"late arrival steps inside meteor crater")
	reset(36)
	front = enemy(5)
	fire(front)
	advance(.7)
	for i in 5: raid._damage(enemy(5,.1*i),HP,HOME,false)
	check(c.fields.plague[rig.id].steps==3,"pool expands once per death up to three steps")
	reset(38)
	front = enemy(5)
	var at: Vector2 = front.at
	fire(front)
	advance(.75)
	check(g._blocked(at,at,0.0,.4,"",false),"monolith blocks path")
	var rock: Dictionary = c.blocking_stone(at,.4)
	if rock.is_empty(): return
	back = enemy(6.23)
	var hp: int = rock.hp
	check(raid._stone_contact(back,-axis,STEP) and rock.hp<hp,"orc damages monolith")
	rock.hp = 0
	advance(.1)
	check(c.stones.is_empty() and impacts("area")==1,"broken stone falls once")

func control() -> void:
	reset(41)
	fire(enemy(5))
	var first_ray: Vector2 = c.pending.front().direction
	var last_ray: Vector2 = c.pending.back().direction
	check(absf(first_ray.angle_to(last_ray))>.4,"dragon sweeps through the sector")
	reset(43)
	var front := enemy(5)
	check(c._target(rig,43).is_empty(),"preserve charge until two enemies approach")
	var back := enemy(6)
	fire(front)
	advance(.65)
	check(not front.has("forge_poison") and not back.has("forge_poison"),"slack loop holds venom")
	back.at = point(8.5)
	advance(.2)
	check(front.has("forge_poison") and back.has("forge_poison"),"taut loop bites both")
	reset(44)
	front = enemy(5)
	var at: Vector2 = front.at
	fire(front)
	advance(.4)
	check(front.at == at and not front.has("forge_banished"),"last orc only delayed")
	for id in [24,44,45,56,59]:
		reset(id)
		front = enemy(5)
		back = enemy(6,0,"champion")
		at = back.at
		fire(front)
		advance(1.7)
		check(back.at==at and not back.has("gust"),"champion cannot be displaced")
	reset(47)
	front = enemy(5)
	back = enemy(9,0,"champion")
	check(c._target(rig,47).get("id","")==back.id,"hydra locks onto champion")
	fire(back)
	check(c.pending.size()==3 and c.pending.all(func(shot): return shot.direction.dot(axis)>.999),"three aligned heads")
	reset(48)
	front = enemy(5)
	c._element(front,"Y",32,HOME)
	var poison: Dictionary = c.dots[front.id+"Y"]
	fire(front)
	advance(.4)
	check(front.forge_poison==0.0 and HP-front.hp==c.ATTACKS[48][1]+poison.power*4,"consume other tower's poison")
	reset(49)
	front = enemy(2)
	back = enemy(8)
	fire(back)
	advance(.7)
	check(front.stun>0 and back.get("slow_until",0)>raid.elapsed,"roots and ranged sap")
	reset(50)
	front = enemy(5)
	fire(front)
	advance(.6)
	check(front.has("gust"),"first rocket lifts")
	reset(51)
	front = enemy(5)
	back = enemy(7)
	fire(front)
	advance(.3)
	check(c._target(rig,51).get("id","")==back.id,"next frost bolt changes targets")
	reset(52)
	front = enemy(5)
	fire(front)
	advance(.8)
	check(raid._skip_melee(front) and not raid._skip_melee(front),"ice skips one melee")
	advance(.5)
	check(not raid._skip_melee(front),"same rink cannot reset skip")
	reset(53)
	front = enemy(5)
	fire(front)
	advance(.3)
	raid._damage(front,1,HOME,false,&"",0,&"support",false)
	check(front.get("forge_shell",0)>raid.elapsed,"indirect hit preserves shell")
	var prior: int = front.hp
	raid._damage(front,1,HOME,false)
	raid._damage(front,1,HOME,false)
	check(prior-front.hp==21,"direct hit from outside forge breaks shell only once")
	reset(54)
	front = enemy(5)
	back = enemy(7)
	var before := enemy(3)
	fire(front)
	advance(.65)
	check(front.hp < HP and back.hp < HP and before.hp == HP and not front.has("slow_until"),"shards behind, no root")
	reset(55)
	front = enemy(5)
	back = enemy(6.6)
	fire(front)
	advance(1.3)
	check(HP-back.hp == c.ATTACKS[55][1],"adjacent ridge segments never double-hit")
	reset(56)
	front = enemy(4)
	back = enemy(8,0,"brute")
	fire(front)
	advance(.34)
	check(front.at.distance_to(point(4))>.45 and front.at.distance_to(point(8))>.45,"rider travels with snowball")
	advance(.26)
	check(front.has("gust") and back.hp < HP,"rider launches on heavy collision")
	reset(57)
	front = enemy(7.5)
	check(c._target(rig,57).is_empty(),"volcano ignores unreachable target")
	front.at = point(7.1)
	fire(front)
	advance(1.3)
	check(front.hp < HP,"final eruption reaches limit")
	reset(58)
	front = enemy(5)
	fire(front)
	advance(.4)
	var first: int = HP-front.hp
	advance(.4)
	check(HP-front.hp>first*2,"beam ramps with lock")
	reset(60)
	front = enemy(5)
	fire(front)
	advance(.3)
	check(c.time_frozen(front.at) and front.get("forge_time",0)>raid.elapsed,"time field activates")
	front.next = raid.elapsed+1.0
	var normal: float = front.next
	raid._slow_attack(front,.05)
	check(front.next > normal,"time field delays attacks")
	var rock := boulder(front,"time")
	advance(1.0)
	check(rock.age == 0.0 and raid.throwers.shots.size()==1,"enemy projectile suspended")
	advance(1.5)
	check(rock.age > 0.0 and c.time_fields.is_empty(),"enemy projectile resumes")
	reset(61)
	front = enemy(5)
	fire(front)
	advance(1.3)
	check(front.has("forge_skip") and HP-front.hp>c.ATTACKS[61][1],"returning hammer disarms")
	reset(63)
	front = enemy(5)
	back = enemy(14)
	fire(front)
	advance(.7)
	check(front.hp < HP and back.hp == HP,"near sound wave")
	advance(.5)
	check(back.hp < HP and back.has("gust"),"full fault breaks second")
	reset(65)
	front = enemy(5)
	fire(front)
	advance(1.1)
	var solo: int = HP-front.hp
	reset(65)
	front = enemy(5)
	enemy(7)
	fire(front)
	advance(1.1)
	check(HP-front.hp>solo and impacts("line")==2,"column bonus, exactly two strikes")
	c.reset()
	check(c.pending.is_empty() and c.stones.is_empty() and c.dots.is_empty() and c.aim_rules.marks.is_empty(),"wave cleanup")

func run() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map in [preload("res://scenes/main_mode.gd").MAP_ID]:
		fort._open_live(map,"arcade_horde")
		g = fort.session
		g.updating = false
		g.position_xz = Vector2(-2,1)
		raid = g.siege
		c = g.battle_forge.combat
		raid.begin()
		axis = Vector2(1,1).normalized()
		basics()
		await process_frame
		cooperation()
		await process_frame
		control()
		print("FORGE ABILITIES ",map," checks=",checks," errors=",failures)
		fort._leave_live()
		await process_frame
	quit(0 if failures==0 else 1)
