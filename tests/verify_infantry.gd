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
	var row: Dictionary=raid.opening.queue.front()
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
	for i in 9: positions.append(Vector2(4.+i,4.))
	b.formation=positions
	var before:=int(b.hp)
	raid.axe(0.)
	check(b.hp<before and raid.last_axe_impacts.front().at==Vector2(4,4),"rear rank in melee")
	# A lone boss absorbs the same sustained artillery pressure as before.
	var boss:={"threat":6}
	var sum:=0
	for i in 10: sum+=raid.tower_impact(boss,49,true)
	check(sum==49 and raid.tower_impact(boss,99)==9 and boss.volley_carry==0,"carry / targeting reservations")
	fort._leave_live()
	await process_frame
	print("INFANTRY Frontier per-body damage, spillover, melee, XP and boss protection errors=",errors)
	quit(0 if errors==0 else 1)
