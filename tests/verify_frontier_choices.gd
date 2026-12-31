extends "res://tests/verify_tower_levels.gd"
## Combat uses real input for placement/confirmation. Exercise draft boundaries
## and late projectiles separately, without requiring a 30-minute playthrough.
const MAIN=preload("res://scenes/main_mode.gd")
const ADVICE=preload("res://scenes/reward_advice.gd")
const PROFILE=preload("res://scenes/forge_balance.gd")
const RECORD=preload("res://scenes/defense_record.gd")
const SIGNALS=preload("res://scenes/field_signals.gd")
var forge: Node
var xp: Node
var mode: Node
var checks:=0

func check(ok: bool, message: String) -> void:
	checks+=1
	_check(ok,message)

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	fort._open_live(MAIN.MAP_ID,MAIN.ID)
	g=fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.tick(.025,Vector2.ZERO)
	forge=g.battle_forge
	xp=g.experience
	mode=g.arcade_horde
	mode.auto_spawn=false
	g.siege.begin()
	var rig:=_placement()
	if not rig.is_empty():
		_previews(rig)
		_breaches()
		_contacts(rig)
		_threats(rig)
		_final_level(rig)
	_milestone()
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	print("FRONTIER CHOICES checks=",checks," errors=",errors)
	quit(1 if errors else 0)

func _placement() -> Dictionary:
	forge.clear_hand()
	forge.grant_card(1)
	forge.grant_boost({"stat":"damage","percent":15})
	_view(AT+Vector2.DOWN*3)
	_key(KEY_3)
	_key(KEY_X)
	check(forge.pending.get("branch","")=="control" and forge.card_count(1)==1,"select branch without paying")
	_key(KEY_X)
	check(not forge.pending.has("branch"),"same key clears branch")
	_key(KEY_Z)
	check(forge.pending.get("branch","")=="power","switch to power")
	_key(KEY_4)
	check(forge.pending.is_empty() and g.build.selected=="" and forge.cards.size()==2,"invalid ground boost cancels the old blueprint")
	_key(KEY_3)
	_key(KEY_X)
	forge.place(Vector2.ZERO,0.0)
	check(g.build.records.is_empty() and forge.card_count(1)==1 and forge.pending.get("branch","")=="control","blocked placement keeps branch and card")
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(g.build.records.size()==1,"one placement"): return {}
	var row: Dictionary=g.build.records.values().front()
	check(forge.card_count(1)==0 and row.get("branch","")=="control" and forge.pending.is_empty(),"commit branch and debit once")
	check(not mode.apply_branch(row,"power"),"no second free branch")
	_view(AIM)
	return row

func _previews(row: Dictionary) -> void:
	forge.clear_hand()
	var level_card:={"stat":"level"}
	var next_id:int=forge.LEVELS.next(1)
	var names:Dictionary=forge.combat.rules.catalog
	check(ADVICE.describe(forge,xp.tower_card(1)).is_empty(),"base cards only place new towers")
	var clear:=ADVICE.describe(forge,level_card)
	check(clear.result==next_id and clear.usage==names[1].name+" → "+names[next_id].name and clear.effect.contains("УР. 2"),"next level and target")
	# A second copy can be too close to a neighbour. Keep one actually
	# attainable choice on the draft without redirecting a locked card.
	var cramped:=row.duplicate()
	cramped.id="cramped"
	cramped.x+=10
	var neighbour:=cramped.duplicate()
	neighbour.id="neighbour"
	neighbour.x+=.3
	g.build.records[cramped.id]=cramped
	g.build.records[neighbour.id]=neighbour
	var blocked:=ADVICE.describe(forge,level_card,cramped)
	check(blocked.blocked and blocked.result==next_id and blocked.warning,"no room can block one upgrade")
	check(ADVICE.describe(forge,level_card).source==row.id,"one viable copy among blocked towers")
	g.build.records.erase(cramped.id)
	g.build.records.erase(neighbour.id)
	var charged:=row.duplicate()
	charged.branch="power"
	charged.boosts={"damage":50}
	var volley:=ADVICE.describe(forge,level_card,charged)
	var damage:int=roundi(forge.COMBAT.shot_power(next_id,"power")*g.build.upgrades.damage_multiplier(charged))
	check(volley.stats.contains("3 × %d"%damage) and volley.stats!=clear.stats,"burst preview keeps branch and damage card")
	charged.type="catapult"
	charged.forge_id=11
	charged.boosts={"range":50,"rate":50}
	var fire:=ADVICE.describe(forge,level_card,charged)
	var floor_hit:=PROFILE.support_minimum(fire.result,charged.boosts)
	check(fire.effect.contains("+%d%%"%PROFILE.FIRE[fire.result]) and not fire.stats.contains("Урон"),"support shows vulnerability without direct damage")
	check(floor_hit>0 and fire.note.contains("+%d"%floor_hit),"rate scales the guaranteed fire bonus")
	charged.type="turret"
	charged.forge_id=51
	var ice:=ADVICE.describe(forge,level_card,charged)
	check(ice.effect.contains("%d%%"%PROFILE.ICE[ice.result]) and ice.note.contains("+%d%%"%PROFILE.SHATTER[ice.result]),"slow and shatter are distinct")
	charged.forge_id=fire.result
	charged.boosts={"damage":20}
	var advice:=ADVICE.describe(forge,{"stat":"rate","percent":40},charged)
	var before_hit:=PROFILE.support_minimum(fire.result,charged.boosts)
	var after_hit:=PROFILE.support_minimum(fire.result,{"damage":20,"rate":40})
	check(advice.note.contains("+%d → +%d"%[before_hit,after_hit]),"direct bonus preview when upgrading fire support")
	var boost:={"stat":"range","percent":40}
	row.boosts={"range":190}
	forge.grant_boost(boost)
	var old: float=g.hero_kit.dash_ready
	_key(KEY_3)
	g.build.update_focus()
	var ring: Node3D=g.build.tower_range
	var info: Dictionary=forge.armed.get("info",{})
	check(info.get("gain",0)==10 and info.get("total",0)==200 and row.boosts.range==190,"actual +10 preview before cap")
	check(ring.visible and ring.previous_reach>0 and is_equal_approx(ring.reach,ring.previous_reach*3.0/2.90),"real before and after reach")
	_mouse(MOUSE_BUTTON_RIGHT)
	check(forge.armed.is_empty() and forge.cards.has(boost) and g.hero_kit.dash_ready==old,"cancel is not a dash")
	_key(KEY_3)
	_view(AIM,.53,PI*.5)
	_mouse(MOUSE_BUTTON_LEFT)
	check(forge.armed.is_empty() and forge.cards.has(boost) and row.boosts.range==190 and not g.melee_held,"a stale confirmation spends nothing and never starts a swing")
	_view(AIM)
	_key(KEY_3)
	_mouse(MOUSE_BUTTON_LEFT)
	check(row.boosts.range==200 and forge.cards.is_empty() and ADVICE.describe(forge,boost).blocked,"exact cap committed")
	var size_boost:={"stat":"size","percent":60}
	forge.grant_boost(size_boost)
	_key(KEY_3)
	g.build.update_focus()
	check(ring.footprints.x==0 and is_equal_approx(ring.footprints.y,g.siege.arcade_volley.graze_radius(1.6)),"size adds a real graze to a single-target bolt")
	_mouse(MOUSE_BUTTON_RIGHT)
	forge.clear_hand()
	# The chosen card is stored in the hand. No upgrade happens in the draft.
	xp.pending=1
	xp.choices.assign([level_card,xp.tower_card(1),xp.tower_card(2),xp.tower_card(3)])
	check(xp.choose(0) and xp.choose(1) and row.forge_id==1 and forge.cards==[level_card,1],"pick and hold a level card")
	_key(KEY_3)
	var before: int=row.revision
	check(forge.armed.get("target","")==row.id and row.forge_id==1 and xp.boosts.size()==1,"aimed preview without spending")
	check(forge.action_hint().contains(ADVICE.stats(forge,row,next_id)),"preview keeps range boost and shows the new hit")
	_key(KEY_3)
	check(row.forge_id==next_id and row.revision!=before and row.boosts.range==200,"confirm one level with upgrades retained")
	check(xp.boosts.is_empty() and forge.cards==[1],"base card stays in hand")
	forge.clear_hand()

func _breaches() -> void:
	var record: RefCounted=mode.record
	var wall:={"type":"wall","x":6,"z":0}
	record.breach(wall,1.0)
	check(record.walls==1 and record.towers==0 and record.next_run().contains(SIGNALS.road(2)),"real loss fallback")
	check(record.breach(wall,14.0).ends_with("2"),"warn about a collapsing flank")
	check(not record.breach(wall,30.0).ends_with("3"),"old losses expire")

func _contacts(row: Dictionary) -> void:
	var record:=RECORD.new()
	var catalog: Dictionary=forge.combat.rules.catalog
	var target:=Vector2(1,-4)
	var shot:={"source":row.id,"revision":row.revision,"id":row.forge_id}
	record.hit(g,shot,target,"hit",0)
	check(record.cue.is_empty() and record.hits.is_empty(),"miss does not light the tower")
	var stale:=shot.duplicate()
	stale.revision-=1
	record.hit(g,stale,target)
	check(record.cue.is_empty() and row.reveal,"flying round from old revision cannot reveal a new one")
	record.hit(g,shot,target,"hit",1,"a")
	record.hit(g,shot,target,"chain",1,"a")
	check(record.cue.effect=="hit" and record.cue.count==1,"arc hitting the same unit is not a chain")
	record.hit(g,shot,target+Vector2.RIGHT,"chain",1,"b")
	check(record.cue.effect=="chain" and record.cue.count==2 and not row.reveal,"one real chain")
	check(record.highlight(catalog).contains(catalog[row.forge_id].name) and record.hits[row.forge_id]==4,"launch attribution survives an upgrade")
	var previous: int=row.revision
	g.now+=.3
	record.changed(row)
	shot.revision=row.revision
	record.hit(g,shot,target)
	check(record.cue.revision==previous and row.reveal,"a quiet period protects other combat cues")
	g.now+=record.QUIET
	record.hit(g,shot,target)
	check(record.cue.revision==row.revision and not row.reveal,"next actual hit gets a deferred signal")
	g.now+=record.QUIET
	record.changed(row)
	shot.revision=row.revision
	record.hit(g,shot,target,"ice")
	var frost:={"combo_frost_source":row.id,"frost_revision":previous,"at":target}
	record.shatter(g,frost)
	check(record.cue.effect=="ice","stale frost cannot shatter")
	frost.frost_revision=row.revision
	record.shatter(g,frost)
	check(record.cue.effect=="shatter" and not row.has("show_shatter"),"one actual frost reaction")
	g.now+=record.QUIET
	record.changed(row)
	shot.revision=row.revision
	var hp: int=row.hp
	row.hp=0
	record.hit(g,shot,target)
	row.hp=hp
	check(record.cue.effect=="shatter" and row.reveal,"no flash for a destroyed source")

func _threats(row: Dictionary) -> void:
	var signaler:=SIGNALS.new()
	var raid: Node3D=g.siege
	var foe:={"hp":22,"at":Vector2(5,6),"threat":2,"id":"foe","bestiary":"03-sapper","siege_target":row.id}
	var boss:={"hp":2,"at":Vector2(5,6),"threat":6,"id":"boss","bestiary":"B09-glacier","wall_order":{"target":row.id}}
	raid.enemies.append(foe)
	raid.enemies.append(boss)
	signaler.sample(g)
	check(signaler.alive==2 and signaler.priority.get("id","")=="boss" and signaler.priority.enemy==SIGNALS.BOSS[boss.bestiary],"one real priority")
	foe.heavy_order={"target":"hearth","panel":{}}
	foe.at=Vector2(-1,0)
	signaler.sample(g)
	check(signaler.priority.get("target","")=="hearth" and signaler.priority.side==1 and signaler.priority.site==Vector2.ZERO,"real hearth strike preempts a tower and indicates the incoming side")
	foe.erase("heavy_order")
	boss.hp=0
	signaler.sample(g)
	check(signaler.alive==1 and signaler.priority.get("target","")==row.id and signaler.priority.enemy==SIGNALS.CREATURES[foe.bestiary],"retarget after death")
	foe.hero_swing={}
	signaler.sample(g)
	check(signaler.priority.is_empty(),"no stale building alarm while attacking the hero")
	raid.enemies.erase(boss)
	foe.erase("hero_swing")
	for cast in ["hex_order","throw_order"]:
		foe[cast]={"wall":{"id":"west"}}
		check(SIGNALS.ordered_target(foe)=="west","caster or boulder points to its actual wall")
		foe.erase(cast)
	foe.ranged_order={"target":""}
	check(SIGNALS.ordered_target(foe).is_empty(),"ranged hero target overrides remembered tower")
	foe.ranged_order.target="other"
	check(SIGNALS.ordered_target(foe)=="other","ranged threat follows its chosen tower")
	foe.erase("ranged_order")
	foe.bow_order={}
	check(SIGNALS.ordered_target(foe).is_empty(),"archer aimed at hero")
	raid.enemies.erase(foe)
	signaler.record(1,g.now-2.0)
	signaler.record(1,g.now-.2)
	signaler.record(1,g.now)
	check(signaler.pulse.is_empty(),"old casualties expire")
	signaler.record(1,g.now)
	signaler.record(1,g.now)
	check(signaler.pulse.side==1 and signaler.pulse.count==4,"group a burst on one road")
	g.now+=2.0
	signaler.sample(g)
	for i in 5: signaler.record(2,g.now)
	check(signaler.pulse.is_empty(),"other directions obey the shared cooldown")

func _final_level(row: Dictionary) -> void:
	var path:Array=forge.LEVELS.line(1)
	for i in range(2,path.size()):
		var card:={"stat":"level"}
		forge.grant_boost(card)
		check(forge.apply_boost(row.id,card) and row.forge_id==path[i],"each card grants exactly one level")
	var spare:={"stat":"level"}
	forge.grant_boost(spare)
	var limit:=ADVICE.describe(forge,spare,row)
	check(limit.blocked and limit.warning and not limit.result and limit.effect==ADVICE.MAX_HINT,"level V cap distinct from no room")
	check(not forge.apply_boost(row.id,spare) and forge.cards==[spare] and xp.boosts==[spare],"no charge past the cap")
	check(ADVICE.describe(forge,spare).is_empty(),"no target suggested when all towers are capped")

func _milestone() -> void:
	# A hand-edited draft cannot bypass the level progression.
	xp.pending=1
	xp.choices.assign([xp.tower_card(forge.LEVELS.next(1)),{"stat":"level","percent":2}])
	check(not xp.choose(0) and not xp.choose(1) and xp.picked.is_empty(),"no direct advanced tower or multi-level reward")
	var outcomes:={}
	var tower_counts:={}
	for run_seed in 240:
		xp._rng.seed=run_seed
		xp.level=[80,81,82,101,1001][run_seed%5]
		xp.pending=2 # queued rewards, both sides of 80 and endless play
		xp.choices.clear()
		xp._deal()
		var distinct:={}
		for card: Dictionary in xp.choices:
			if card.stat!="base": continue
			check(not distinct.has(card.tower),"distinct towers")
			distinct[card.tower]=true
			check(forge.LEVELS.level(card.tower)==1,"only new towers can be drawn")
			outcomes[card.tower]=true
		check(xp.choices.size()==4 and distinct.size()>=1,"at least one tower per hand")
		tower_counts[distinct.size()]=true
	check(tower_counts.has_all([1,2,3,4]),"one through four towers even at high levels")
	check(outcomes.size()==19 and outcomes.has_all(forge.LEVELS.BASES),"all 19 bases remain possible")
