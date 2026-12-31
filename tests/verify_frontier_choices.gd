extends "res://tests/verify_tower_fusion.gd"
## Combat uses real input for placement/confirmation. Exercise draft boundaries
## and late projectiles separately, without requiring a 30-minute playthrough.
const MAIN=preload("res://scenes/main_mode.gd")
const ADVICE=preload("res://scenes/reward_advice.gd")
const PATH=preload("res://scenes/reward_path.gd")
const RECIPES=preload("res://scenes/fusion_recipes.gd")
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
		_guide(rig)
		_contacts(rig)
		_threats(rig)
		_final_fusion(rig)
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
	check(ADVICE.closest_iv(forge).ends_with(" IV"),"show a real path from the first tower")
	# A second copy can be too close to a neighbour. Keep the first,
	# actually usable site when looking for a route to tier IV.
	var cramped:=row.duplicate()
	cramped.id="cramped"
	cramped.x+=10
	var neighbour:=cramped.duplicate()
	neighbour.id="neighbour"
	neighbour.x+=.3
	g.build.records[cramped.id]=cramped
	g.build.records[neighbour.id]=neighbour
	check(not forge.swing_clear(cramped,7) and ADVICE.closest_iv(forge).ends_with(" IV"),"one viable copy among blocked towers")
	g.build.records.erase(cramped.id)
	g.build.records.erase(neighbour.id)
	var names: Dictionary=forge.combat.rules.catalog
	var artillery:=row.duplicate()
	artillery.id="artillery"
	artillery.x+=10
	artillery.type="catapult"
	artillery.forge_id=2
	g.build.records[artillery.id]=artillery
	check(ADVICE.closest_iv(forge,[PATH.tower_card(51)]).begins_with(names[2].name+" + "+names[51].name),"a reachable ingredient on offer wins a tie")
	g.build.records.erase(artillery.id)
	var support:=ADVICE.describe(forge,PATH.tower_card(11))
	check(support.result==7 and support.warning,"fire removes direct damage")
	check(support.effect.contains("УР. 2") and support.effect.contains("+70%"),"result tier and actual vulnerability")
	check(support.note.contains("+50"),"direct hit minimum")
	check(support.stats=="0,26 с · 12,6 м","support shows the control cycle and reach without a damage stat")
	var volley:=ADVICE.describe(forge,PATH.tower_card(1),row)
	check(volley.stats.contains("3 × 120") and volley.stats.contains("0,42"),"burst and control interval")
	var charged:=row.duplicate()
	charged.branch="power"
	charged.boosts={"damage":50}
	volley=ADVICE.describe(forge,PATH.tower_card(1),charged)
	check(volley.stats.contains("3 × 210") and volley.stats.contains("0,48"),"preview keeps power and damage card")
	charged.boosts={"range":50,"rate":50}
	support=ADVICE.describe(forge,PATH.tower_card(11),charged)
	check(support.stats=="0,19 с · 18,9 м" and support.warning,"support inherits rate and range without losing the warning")
	check(support.note.contains("+75"),"rate scales the guaranteed fire bonus on fusion")
	var ice:=ADVICE.describe(forge,PATH.tower_card(51),artillery)
	check(ice.result==52 and ice.effect.contains("50%") and ice.note.contains("+70%"),"slow and shatter are distinct")
	charged.forge_id=7
	charged.boosts={"damage":20}
	var advice:=ADVICE.describe(forge,{"stat":"rate","percent":40},charged)
	check(advice.note.contains("+60 → +84"),"direct bonus preview when upgrading fire support")
	check(ADVICE.describe(forge,PATH.tower_card(2)).is_empty(),"incompatible tower is not a recipe")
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
	forge.grant_card(14)
	_key(KEY_3)
	var before: int=row.revision
	check(forge.armed.get("target","")==row.id and row.forge_id==1 and forge.card_count(14)==1,"aimed fusion preview")
	check(forge.action_hint().contains("37,8") and forge.action_hint().contains("Урон 170"),"preview keeps range boost and shows the new hit")
	_key(KEY_3)
	check(row.forge_id==6 and row.revision!=before and row.combined and xp.path.target==row.id,"explicit fusion starts guidance")

func _guide(row: Dictionary) -> void:
	var path: RefCounted=xp.path
	var offer: Array[Dictionary]=[PATH.tower_card(34),{"stat":"walls","count":10},{"stat":"range","percent":35},PATH.tower_card(4)]
	var before:=offer.duplicate(true)
	path.guide(forge,offer,29)
	check(path.misses==0 and path.component==14,"no early guidance")
	path.guide(forge,offer,30)
	path.guide(forge,offer,31)
	check(offer==before and path.misses==2,"two unmodified rolls")
	var rare:=offer.duplicate(true)
	rare[3]=PATH.tower_card(6)
	path.guide(forge,rare,32)
	check(rare[3].tower==6 and path.component==14,"do not replace an advanced tower")
	path.guide(forge,offer,33)
	check(offer.slice(0,3)==before.slice(0,3) and offer[3].tower==14 and path.target.is_empty(),"only one base slot replaced")
	path.watch(row)
	path.guide(forge,offer,34)
	check(path.target.is_empty(),"natural offer consumes the hint")
	path.watch(row)
	forge.grant_card(14)
	path.guide(forge,before,35)
	check(path.target.is_empty() and before[3].tower==4,"component in hand cancels help")
	forge.clear_hand()
	path.watch(row)
	var hp: int=row.hp
	row.hp=0
	path.guide(forge,before,36)
	row.hp=hp
	check(path.target.is_empty(),"destroyed tower cancels help")
	path.watch({"id":"fork","forge_id":8})
	check(path.target.is_empty(),"no forced decision at fork")
	var choices: Array[Dictionary]=[PATH.tower_card(14),PATH.tower_card(2),{"stat":"walls","count":10},{"stat":"rate","percent":20}]
	var picked: Array[int]=[1,2]
	var record: RefCounted=mode.record
	var catalog: Dictionary=forge.combat.rules.catalog
	forge.grant_card(14)
	record.declined(forge,choices,picked)
	check(record.missed.is_empty(),"not declined if the ingredient is already owned")
	forge.clear_hand()
	record.declined(forge,choices,picked)
	check(record.missed.has(19) and record.next_run(catalog).contains(catalog[19].name),"only an available declined recipe")
	check(ADVICE.closest_iv(forge).contains(catalog[94].name),"lightning route continues from Tesla to Tide Whale")
	forge.grant_card(14)
	check(forge.fuse(row.id,14) and record.next_run(catalog).is_empty(),"suppress alternative once built")
	var wall:={"type":"wall","x":6,"z":0}
	record.breach(wall,1.0)
	check(record.walls==1 and record.towers==0 and record.next_run(catalog).contains(SIGNALS.road(2)),"real loss fallback")
	check(record.breach(wall,14.0).ends_with("2"),"warn about a collapsing flank")
	check(not record.breach(wall,30.0).ends_with("3"),"old losses expire")

func _contacts(row: Dictionary) -> void:
	var record:=RECORD.new()
	var catalog: Dictionary=forge.combat.rules.catalog
	var target:=Vector2(1,-4)
	var shot:={"source":row.id,"revision":row.revision,"id":row.forge_id,"combined":true}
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
	record.changed(row,"damage")
	shot.revision=row.revision
	record.hit(g,shot,target)
	check(record.cue.revision==previous and row.reveal,"a quiet period protects other combat cues")
	g.now+=record.QUIET
	record.hit(g,shot,target)
	check(record.cue.revision==row.revision and not row.reveal,"next actual hit gets a deferred signal")
	g.now+=record.QUIET
	record.changed(row,"branch")
	shot.revision=row.revision
	record.hit(g,shot,target,"ice")
	var frost:={"combo_frost_source":row.id,"frost_revision":previous,"at":target}
	record.shatter(g,frost)
	check(record.cue.effect=="ice","stale frost cannot shatter")
	frost.frost_revision=row.revision
	record.shatter(g,frost)
	check(record.cue.effect=="shatter" and not row.has("show_shatter"),"one actual frost reaction")
	g.now+=record.QUIET
	record.changed(row,"damage")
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

func _final_fusion(row: Dictionary) -> void:
	# Fire Ballista -> Fire Mill -> Surtr's Wheel. The level-80 hint
	# supplies a missing ingredient, never the finished weapon.
	forge.clear_hand()
	forge._install(row,forge._kit(7))
	forge.grant_card(1)
	check(forge.fuse(row.id,1) and row.forge_id==17,"prepare a tier III tower")
	check(xp.path.component==11 and xp.path.target==row.id,"guide the final merge")
	var offer: Array[Dictionary]=[PATH.tower_card(2),PATH.tower_card(19),{"stat":"walls","count":20},{"stat":"range","percent":35}]
	for level in [78,79,80]:
		xp.path.guide(forge,offer,level)
	check(offer[0].tower==11 and offer[1].tower==19,"level 80 keeps the ingredient hint")
	# The only tower slot can still offer a recipe. Do not consume an
	# enhancement or the walls to provide a second weapon.
	xp.path.watch(row)
	offer=[PATH.tower_card(2),{"stat":"damage","percent":40},{"stat":"walls","count":20},{"stat":"range","percent":75}]
	var rest:=offer.slice(1).duplicate(true)
	for level in [78,79,80]:
		xp.path.guide(forge,offer,level)
	check(offer[0].tower==11 and offer.slice(1)==rest,"single slot recipe preserves all other rewards")
	var names: Dictionary=forge.combat.rules.catalog
	var route: String=ADVICE.closest_iv(forge,offer)
	check(route==names[17].name+" + "+names[11].name+" → "+names[32].name+" IV","show final recipe on the draft")
	forge.grant_card(offer[0].tower)
	check(forge.fuse(row.id,11) and row.forge_id==32 and row.fusion_depth==3,"tier IV earned by fusion")
	check(forge.card_count(11)==0 and xp.path.target.is_empty(),"final merge consumes the ingredient and ends guidance")

func _milestone() -> void:
	var pool: Array=xp.tower_pool(1000)
	for id in RECIPES.PAIRS:
		if RECIPES.chain(id).size()!=4: continue
		var ingredients: Array=RECIPES.PAIRS[id]
		check(id not in pool and ingredients[0] in pool and ingredients[1] in pool and RECIPES.result(ingredients[0],ingredients[1])==id,"tier IV by recipe only: "+str(id))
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
			var tier:=RECIPES.chain(card.tower).size()
			check(tier<=3,"tier IV granted without fusion")
			if tier==3: outcomes[card.tower]=true
		check(xp.choices.size()==4 and distinct.size()>=1,"at least one tower per hand")
		tower_counts[distinct.size()]=true
	check(tower_counts.has_all([1,2,3,4]),"one through four towers even at high levels")
	check(outcomes.size()>4,"advanced ingredients still available")
