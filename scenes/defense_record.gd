extends RefCounted
## Per-run results outlive individual structures and the bounded combat log.
## Contact counts include support applications. They are never labelled DPS.
const LANG = preload("res://scenes/language.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const SIGNALS = preload("res://scenes/field_signals.gd")
const ADVICE = preload("res://scenes/reward_advice.gd")
const QUIET := 2.5
const LIFE := 1.05
var towers := 0
var walls := 0
var breaches := [0,0,0,0]
var _recent_losses := [[],[],[],[]]
var hits := {}
var combined := {}
var built := {}
var missed := {}
var _sources := {}
var cue := {}
var _serial := 0
var _cue_targets := {}

func breach(row: Dictionary, now: float) -> String:
	if row.type=="wall": walls+=1
	else: towers+=1
	var side:=SIGNALS.side(Vector2(row.x,row.z))
	breaches[side]+=1
	var recent: Array=_recent_losses[side]
	while not recent.is_empty() and now-recent.front()>15.0: recent.pop_front()
	recent.append(now)
	var road:=SIGNALS.road(side)
	if recent.size()>1: return LANG.t("%s · Потери за 15 с · %d")%[road,recent.size()]
	return LANG.t("%s · Пролом в стене")%road if row.type=="wall" else LANG.t("%s · Башня разрушена")%road

func changed(row: Dictionary, reason: String, previous_id := 0) -> void:
	_serial+=1
	row.revision=_serial
	row.reveal=true
	row.erase("show_shatter")
	var id: int=row.get("forge_id",0)
	if reason=="fusion":
		row.combined=true
		if previous_id: _sources[id]=previous_id
	if id: built[id]=true

func declined(forge: Node, choices: Array[Dictionary], picked: Array[int]) -> void:
	for i in choices.size():
		if i in picked or choices[i].stat!="base" or choices[i].tower not in RECIPES.BASES: continue
		if forge.card_count(choices[i].tower)>0: continue
		var idea:=ADVICE.describe(forge,choices[i])
		if idea.is_empty() or idea.blocked or built.has(idea.result): continue
		missed[idea.result]=true
		_sources[idea.result]=idea.installed

# Track by the launch identity, including shells still in flight when a
# different weapon takes over the emplacement. Only the current revision
# can light up the model. A stale shot never consumes the new reveal.
func hit(g: Node3D, shot: Dictionary, at: Vector2, effect := "hit", count := 1, victim: Variant=null) -> void:
	if count<=0 or shot.get("revision",0)<=0: return
	var id: int=shot.get("id",0)
	if not id: return
	hits[id]=int(hits.get(id,0))+count
	if shot.get("combined",false): combined[id]=int(combined.get(id,0))+count
	var revision: int=shot.revision
	if not cue.is_empty() and cue.revision==revision and cue.time==g.now:
		# A lightning cannon can arc back into its original blast. Count
		# every contact in the ledger, but only distinct targets on screen.
		if victim!=null:
			if _cue_targets.has(victim): return
			_cue_targets[victim]=true
		cue.count+=count
		if effect=="chain":
			cue.effect=effect
			cue.at=at
		return
	var source: String=shot.get("source",shot.get("rig",""))
	var row: Dictionary=g.build.records.get(source,{})
	if row.get("hp",0)<=0 or row.get("revision",-1)!=revision or not row.get("reveal",false): return
	# If two newly changed towers fire together, defer the second cue to
	# that weapon's next real hit instead of dropping its reveal forever.
	if not cue.is_empty() and g.now-cue.time<QUIET: return
	row.reveal=false
	if effect=="ice": row.show_shatter=true
	_signal(g,row,at,effect,count)
	if not cue.is_empty() and cue.revision==revision and victim!=null: _cue_targets[victim]=true

func shatter(g: Node3D, foe: Dictionary) -> void:
	var row: Dictionary=g.build.records.get(foe.get("combo_frost_source",""),{})
	if not row.get("show_shatter",false) or row.hp<=0 or row.revision!=foe.get("frost_revision",-1): return
	row.erase("show_shatter")
	_signal(g,row,foe.at,"shatter",1)

func _signal(g: Node3D, row: Dictionary, at: Vector2, effect: String, count: int) -> void:
	if not cue.is_empty() and g.now-cue.time<QUIET:
		if effect=="shatter" and cue.revision==row.revision and g.now-cue.time<LIFE:
			cue.effect=effect
			cue.at=at
			cue.count=1
		return
	_cue_targets.clear()
	cue={"kind":"upgradeContact","source":row.id,"origin":Vector2(row.x,row.z),
		"tower":row.forge_id,"revision":row.revision,"time":g.now,"at":at,"effect":effect,"count":count}
	g.events.append(cue)

func recipe(catalog: Dictionary, result: int) -> String:
	var source: int=_sources.get(result,RECIPES.PAIRS[result][0])
	var component:=RECIPES.ingredient(source,result)
	return "%s + %s → %s"%[catalog[source].name,catalog[component].name,catalog[result].name]

func highlight(catalog: Dictionary) -> String:
	var pool:=combined if not combined.is_empty() else hits
	if pool.is_empty(): return ""
	var leader: int=pool.keys().front()
	for id in pool:
		if pool[id]>pool[leader]: leader=id
	var title: String=recipe(catalog,leader) if combined.has(leader) else catalog[leader].name
	return title+"   ·   "+LANG.t("Попаданий · %d")%pool[leader]

func next_run(catalog: Dictionary) -> String:
	for result in missed:
		if not built.has(result):
			return LANG.t("В следующий раз · %s")%recipe(catalog,result)
	var most: int=breaches.max()
	if most>0: return LANG.t("Укрепи фланг · %s · Потеряно построек · %d")%[SIGNALS.road(breaches.find(most)),most]
	return ""
