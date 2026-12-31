extends "res://tests/verify_tower_balance.gd"
## Two occupied sites versus the actual ordered fusion at the first site.
## Both runs of a recipe involving support include an identical Rift Cannon.
## It can benefit from fire and consume frost. Measure the marginal damage
## after subtracting its solo run. No assumed conversion of slow into DPS.
## Use --alternatives to measure only the additional routes.
## Append -- power or -- control to compare both ingredients with a branch.
## Add --allies to repeat support results with a basic and a tier II cannon.
## Add --size=30, --size=60, --size=90 or --size=100 to simulate an invested site.
## --early and --late invest one real card of each stat before the fusion.
const LOADOUTS := {
	"--early":{"damage":20,"rate":40,"range":20,"size":30},
	"--late":{"damage":40,"rate":80,"range":60,"size":100},
}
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
	for preset in LOADOUTS:
		if not args.has(preset): continue
		for stat in LOADOUTS[preset]:
			var boost:={"stat":stat,"percent":LOADOUTS[preset][stat]}
			forge.grant_boost(boost)
			check(forge.apply_boost(rig.id,boost),"failed to invest in "+stat)
		check(rig.boosts==LOADOUTS[preset],"wrong baseline for "+preset)
		print("UPGRADES ",preset," ",rig.boosts)
		args.erase(preset)
	for percent in SHOT_BOOSTS:
		var option:="--size="+str(percent)
		if args.has(option):
			for step in ([30,60] if percent==90 else [percent]):
				var card:={"stat":"size","percent":step}
				forge.grant_boost(card)
				check(forge.apply_boost(rig.id,card),"failed to invest in size")
			args.erase(option)
	var total:=0
	var extra:=0
	var routes: Array[Array]=[]
	if not args.has("--alternatives"):
		for id in RECIPES.PAIRS:
			routes.append([id,RECIPES.PAIRS[id]])
	args.erase("--alternatives")
	for source in RECIPES.EXTRA:
		var link: Array=RECIPES.EXTRA[source]
		routes.append([link[1],[source,link[0]]])
	for route in routes:
		var id: int=route[0]
		if args.size() and str(id) not in args: continue
		var pair: Array=route[1]
		var support: bool=[id,pair[0],pair[1]].any(func(tower): return not _status_key(tower).is_empty())
		_compare_pair(id,pair,30 if support else 0)
		if allies and not _status_key(id).is_empty():
			for helper in [3,12]:
				_compare_pair(id,pair,helper)
				extra+=1
		total+=1
		if total%4==0: await process_frame
	_reset()
	fort._leave_live()
	await process_frame
	print("FIELD PAIRS branch=",branch," count=",total," errors=",failures.size()," companions=",extra)
	quit(0 if failures.is_empty() and total>0 else 1)

func _compare_pair(id: int, pair: Array, helper: int) -> void:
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
	var invested: Dictionary=rig.get("boosts",{}).duplicate()
	var before:=_shoot(points)
	partner.hp=0
	forge.grant_card(pair[1])
	check(forge.fuse(rig.id,pair[1]) and rig.forge_id==id,"failed to fuse into %d"%id)
	check(invested==rig.get("boosts",{}),"lost bonuses for %d"%id)
	var after:=_shoot(points)
	check(before>reference,"pair %d contributed no damage"%id)
	var ratio:=(after-reference)/maxf(.1,before-reference)
	var label:="PAIR" if helper in [0,30] else "ALLY"+str(helper)
	if pair!=RECIPES.PAIRS[id]: label+="-%d+%d"%pair
	print(label," ",id," ",snappedf(before,.1)," ",snappedf(after,.1)," ",snappedf(reference,.1)," ",snappedf(ratio,.001))
	check(ratio>=1.2,"%d+%d fusion %d gained less than 20%% on the pair (ally %d)"%[pair[0],pair[1],id,helper])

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
