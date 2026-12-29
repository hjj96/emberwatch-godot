extends "res://tests/verify_tower_balance.gd"
## Two occupied sites versus the actual ordered fusion at the first site.
## Both runs of a recipe involving support include an identical Rift Cannon.
## It can benefit from fire and consume frost. Measure the marginal damage
## after subtracting its solo run. No assumed conversion of slow into DPS.
## Append -- power or -- control to compare both ingredients with a branch.
## Add --allies to repeat support results with a basic and a tier II cannon.
const SECONDS := 32.0
const PACK := [Vector2(6,0),Vector2(5.2,.25),Vector2(6.6,-.65),Vector2(6.25,1.1)]
const RANKS := [
	Vector2(5.2,0),Vector2(5.2,-1.4),Vector2(5.2,1.4),Vector2(6.7,0),
	Vector2(6.7,-2.1),Vector2(6.7,2.1),Vector2(8.2,-.7),Vector2(8.2,.7)]
var partner: Dictionary
var ally: Dictionary
var forge: Node

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live(MAIN.MAP_ID,MAIN.ID)
	g=fort.session
	g.updating=false
	siege=g.siege
	siege.phase="wave"
	forge=g.battle_forge
	combat=forge.combat
	g.position_xz=AT+Vector2.DOWN*2
	forge.clear_hand()
	rig=_place(1,AT)
	partner=_place(1,AT+Vector2.UP*4)
	ally=_place(30,AT+Vector2.DOWN*4)
	if rig.is_empty() or partner.is_empty() or ally.is_empty():
		push_error("Missing test sites")
		quit(1)
		return
	var args:=OS.get_cmdline_user_args()
	var branch:=args[0] if args.size() and args[0] in ["power","control"] else ""
	if branch!="":
		args.remove_at(0)
		rig.branch=branch
		partner.branch=branch
	var allies:=args.has("--allies")
	args.erase("--allies")
	var total:=0
	var extra:=0
	for id in RECIPES.PAIRS:
		if args.size() and str(id) not in args: continue
		var pair: Array=RECIPES.PAIRS[id]
		var support: bool=[id,pair[0],pair[1]].any(func(tower): return not _status_key(tower).is_empty())
		_compare_pair(id,30 if support else 0)
		if allies and not _status_key(id).is_empty():
			for helper in [3,12]:
				_compare_pair(id,helper)
				extra+=1
		total+=1
		if total%4==0: await process_frame
	_reset()
	fort._leave_live()
	await process_frame
	print("FIELD PAIRS branch=",branch," count=",total," errors=",failures.size()," companions=",extra)
	quit(0 if failures.is_empty() and total>0 else 1)

func _compare_pair(id: int, helper: int) -> void:
	var pair: Array=RECIPES.PAIRS[id]
	var points:=RANKS if id==62 else PACK
	ally.hp=ally.max_hp if helper else 0
	if helper and ally.forge_id!=helper: _install(ally,helper)
	partner.hp=0
	rig.hp=0
	var reference:=_shoot(points) if helper else 0.0
	rig.hp=rig.max_hp
	partner.hp=partner.max_hp
	_install(rig,pair[0])
	_install(partner,pair[1])
	var before:=_shoot(points)
	partner.hp=0
	forge.grant_card(pair[1])
	check(forge.fuse(rig.id,pair[1]) and rig.forge_id==id,"failed to fuse into %d"%id)
	var after:=_shoot(points)
	check(before>reference,"pair %d contributed no damage"%id)
	var ratio:=(after-reference)/maxf(.1,before-reference)
	var label:="PAIR" if helper in [0,30] else "ALLY"+str(helper)
	print(label," ",id," ",snappedf(before,.1)," ",snappedf(after,.1)," ",snappedf(reference,.1)," ",snappedf(ratio,.001))
	check(ratio>=1.2,"fusion %d gained less than 20%% on the pair (ally %d)"%[id,helper])

func _place(id: int, point: Vector2) -> Dictionary:
	forge.grant_card(id)
	return g.build.records.get(forge.place_card(id,point),{})

func _install(row: Dictionary, id: int) -> void:
	var kit: Dictionary=forge._kit(id)
	row.type=kit.type
	forge._install(row,kit)

func _shoot(points: Array) -> float:
	_reset()
	siege.spawn_index=0
	for p: Vector2 in points: _spawn(AT+p,HEALTH)
	for row in [rig,partner,ally]:
		if row.hp<=0: continue
		row.last_shot=-100.0
		row.ammo=6
		for key in ["aim_again","bolt_tracking","heavy_tracking"]: row.erase(key)
		check(AIM.face(row,siege.enemies[0]),"alignment")
	for i in roundi(SECONDS/STEP):
		siege.elapsed+=STEP
		siege._turrets(STEP)
		siege.arcade_volley.tick(STEP)
		siege.heavy.tick(STEP)
		combat.tick()
		for j in points.size(): siege.enemies[j].at=AT+points[j]
	var dealt:=0
	for foe in siege.enemies:
		check(foe.hp>0,"dummy defeated")
		dealt+=HEALTH-int(foe.hp)
	return dealt/SECONDS
