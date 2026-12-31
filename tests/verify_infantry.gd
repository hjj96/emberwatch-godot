extends SceneTree
## Check combat inside a squad, independently of the schedule/count tests.
const MAIN = preload("res://scenes/main_mode.gd")
var errors:=0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		errors+=1

func _crossing() -> void:
	const Infantry = preload("res://scenes/infantry.gd")
	var nearby: Dictionary[Vector2i,Vector3]={Vector2i(1,0):Vector3(.85,0.,.50)}
	var wish:=Vector2(.21,.15)
	var small:=Infantry._avoid(Vector2.ZERO,wish,.34,nearby)
	var heavy:=Infantry._avoid(Vector2.ZERO,wish,.50,nearby)
	check(heavy.x<small.x and small.x<.01 and is_equal_approx(heavy.y,wish.y),"guard the occupied shoulder, keep sidestepping")
	check(Infantry._avoid(Vector2.ZERO,-wish,.50,nearby).is_equal_approx(-wish),"free exit")
	check(Infantry._avoid(Vector2.ZERO,Vector2.ONE,.50,nearby).length()<=Infantry.MAX_CORRECTION+.00001,"no jump across ranks")

func _run() -> void:
	_crossing()
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live(MAIN.MAP_ID,MAIN.ID)
	var g: Node3D=fort.session
	g.set_physics_process(false)
	var raid: Node3D=g.siege
	raid.begin()
	g.arcade_horde.auto_spawn=false
	var row: Dictionary=raid.opening.queue.front().duplicate()
	row.units=10 # Exercise full ranks independently of the smaller opening squads.
	check(raid._spawn(row),"deployment")
	var a: Dictionary=raid.enemies.front()
	check(a.hp==row.hp*10 and a.units==10 and a.formation.size()==9,"ten separate bodies")
	# The first shoulder of dispatch zero has no lateral jitter. Check
	# its intended slot even when a tree temporarily blocks that place.
	var pitch: float=a.squad.slots[0].x
	check(pitch>=1.51 and pitch<=1.57,"marching file interval")
	# The body shrank by 20%, but the lead fighter keeps its old spacing.
	check(is_equal_approx(a.crowd_radius*.80/a.silhouette_radius,pitch/1.15),"matching leader clearance")
	var taken: Dictionary[Vector2i,float]={}
	raid.Infantry.spread(raid,taken)
	check(taken.has(Vector2i((Vector2(a.at)/(pitch/1.15)).round())),"leader reserves space on the wider grid")
	var at: Vector2=a.formation[1]
	raid._damage(a,row.hp-1,at,false)
	check(a.squad.health[1]==1 and a.units==10 and g.experience.orbs.flights.is_empty(),"wounded flank")
	raid._damage(a,1,at,false)
	check(a.units==9 and a.formation.size()==8 and a.hp==9*row.hp,"one casualty")
	check(g.arcade_horde.total_kills==1 and g.arcade_horde.cleared_groups==0,"no full wave credit")
	check(g.experience.orbs.flights.size()==1,"one orb")
	var start: Vector3=g.experience.orbs.flights[0].origin
	check(Vector2(start.x,start.z).is_equal_approx(at),"orb came from the fallen fighter")
	# Regeneration can mend wounds but cannot respawn dead soldiers.
	a.sap_tick=raid.elapsed
	a.sap_left=1
	raid.RALLY.maintain(a,raid.elapsed)
	check(a.hp==9*row.hp and a.units==9,"no double rewards from healing")
	raid._damage(a,row.hp*2+1,a.formation[2],false)
	check(a.units==7 and a.hp==7*row.hp-1,"overflow penetrates ranks")
	raid._damage(a,a.hp,a.at,false)
	raid._damage(a,9999,a.at,false)
	check(a.units==0 and a.formation.is_empty() and raid.kills==10 and g.arcade_horde.total_kills==10,"final casualty")
	check(g.experience.xp==0 and g.experience.orbs.flights.size()==10,"only on arrival")
	g.experience.tick(1.1)
	check(g.experience.xp==row.reward+176 and g.arcade_horde.cleared_groups==1,"orb remainder and first-group bonus")
	# Strike the rear rank while the point fighter is beyond axe reach.
	raid.spawn_index+=1
	raid._spawn(raid.opening.queue[1])
	var b: Dictionary=raid.enemies.back()
	g.position_xz=Vector2(4,6)
	b.at=Vector2(4,1)
	var positions:=PackedVector2Array()
	for i in b.formation.size(): positions.append(Vector2(4.+i,4.))
	b.formation=positions
	var before:=int(b.hp)
	raid.axe(0.)
	check(b.hp<before and raid.last_axe_impacts.front().at==Vector2(4,4),"rear rank in melee")
	# Overkill must stop at the edge of the individual body, even on a
	# fully upgraded weapon. Include positions behind and beside the hero.
	const Forms = preload("res://scenes/hero/techniques.gd")
	raid.spawn_index+=1
	raid._spawn(row)
	var c: Dictionary=raid.enemies.back()
	var hp: int=c.squad.member_hp
	var point:=Vector2(4,5)
	var shoulder:=Vector2(4.6,4.9)
	c.at=point
	c.formation=PackedVector2Array([shoulder,Vector2(5.5,5.4),Vector2(4,6.7),Vector2(4,3.9),
		Vector2(5,2),Vector2(6,2),Vector2(7,2),Vector2(8,2),Vector2(9,2)])
	b.at=Vector2(10,1)
	for i in b.formation.size(): b.formation[i]=Vector2(11+i,1)
	var kills: int=raid.kills
	var orbs: int=g.experience.orbs.flights.size()
	var swing: Dictionary=Forms.STEPS[Forms.AXE][0].duplicate()
	swing.power=100.
	check(raid.axe(0.,&"side",swing)==2,"one contact per soldier, two in the arc")
	check(c.hp==8*hp and c.units==8 and c.squad.health.size()==7,"no spill after killing point and shoulder")
	check(raid.kills==kills+2 and g.experience.orbs.flights.size()==orbs+2,"one orb per struck body")
	check(raid.last_axe_impacts[0].at==point and raid.last_axe_impacts[1].at==shoulder,"positions before promotion")
	check(raid.axe(0.,&"side",swing)==0 and c.hp==8*hp,"outside arc, behind or out of reach")
	# A surviving point fighter and a wounded follower keep distinct HP.
	c.at=point
	c.formation[1]=shoulder
	c.formation[3]=Vector2(3.3,4.7)
	var light: Dictionary=swing.duplicate()
	light.damage=[7,3]
	light.power=1.
	g.enable_damage_type()
	g.damage_type.clear()
	g._update_view(.025,true)
	check(raid.axe(0.,&"side",light)==2 and c.hp==8*hp-10,"no scaling by formation size")
	check(c.squad.body_hp(c,-1)==hp-7 and c.squad.health[1]==hp-3 and c.squad.health[3]==hp,"wounds follow actual contact")
	check(g.damage_type.by_target.size()==2,"two separate damage numbers in one squad")
	light.damage=[hp]
	check(raid.axe(0.,&"side",light)==1 and c.at==shoulder and c.squad.body_hp(c,-1)==hp-3,"wounded soldier takes point")
	check(c.hp==7*hp-3 and raid.last_axe_impacts[0].actual_damage==hp-7,"remaining damage discarded")
	# Two ranks and a second squad share the same swing budget.
	b.at=point
	c.formation[2]=Vector2(4,4.4)
	kills=raid.kills
	check(raid.axe(0.,&"side",swing)==2 and raid.kills==kills+2,"global limit across overlapping squads")
	check(raid.last_axe_impacts[0].id==b.id and raid.last_axe_impacts[1].id==c.id,"nearest bodies across squads")
	# The second player and the rune hammer also strike a body, even
	# when the only soldier within reach is outside the front rank.
	b.at=Vector2(10,1)
	c.at=Vector2(4,1)
	for i in c.formation.size(): c.formation[i]=Vector2(6+i,1)
	c.formation[0]=point
	g.crew.at=g.position_xz
	g.crew.local_heading=Vector2.UP
	before=c.hp
	g.crew._local_hit()
	check(c.hp==before-23 and c.squad.health[0]==hp-23,"local hit on a follower")
	c.formation[1]=point
	c.formation[0]=Vector2(6,1)
	before=c.hp
	g.rune_hammer.equipped=true
	check(g.rune_hammer.melee(0.)==1 and c.hp==before-mini(hp,47),"rune hammer contact")
	g.rune_hammer.equipped=false
	# A lone boss absorbs the same sustained artillery pressure as before.
	var boss:={"threat":6}
	var sum:=0
	for i in 10: sum+=raid.tower_impact(boss,49,true)
	check(sum==49 and raid.tower_impact(boss,99)==9 and boss.volley_carry==0,"carry / targeting reservations")
	fort._leave_live()
	await process_frame
	print("INFANTRY Frontier per-body damage, spillover, melee, XP and boss protection errors=",errors)
	quit(0 if errors==0 else 1)
