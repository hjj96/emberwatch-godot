extends Node
## Dispatch clock and construction stock for one Frontier run.
const LANG = preload("res://scenes/language.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const SCOUT = preload("res://scenes/wave_scout.gd")
const STRUCTURES := ["wall", "turret", "catapult", "cannon"]
const SPEED := 1.28
const CAMP_MAX := 420
const ARTILLERY := ["turret", "catapult", "cannon"]
const INTRO := 1.0
const EVENT_LIMIT := 8192
var record := preload("res://scenes/defense_record.gd").new()
var signals := preload("res://scenes/field_signals.gd").new()
var warlord := preload("res://scenes/arcade_warlord.gd").new()
var g: Node3D
var targets=preload("res://scenes/arcade_targets.gd").new(self)
var due := INTRO
var total_kills := 0
var cleared_groups := 0
var sections := 0
var break_left := 0.0
var skipped_breaks := 0.0
var forecast := {}
var next_plan := {}
var route_seed := 0
var scout: Control
var infinite_sections := false
var auto_spawn := true
var approaches: Control
var defense := preload("res://scenes/defense_damage.gd").new()
var minimap: Control
var defeat_shown := false
var updated := -10.0
var lighting := preload("res://scenes/frontier_light.gd").new()
var scrap: Dictionary={}

func setup(live: Node3D, ui: bool, key: DirectionalLight3D, light: Environment) -> void:
	g=live
	var roads:=RandomNumberGenerator.new()
	roads.randomize()
	route_seed=roads.randi()
	g.progress.camp_level=3 # internal artillery unlock; not purchased or shown
	g.siege.fire=CAMP_MAX
	# First prep must describe the actual Arcade opening rather than the campaign table.
	g.siege.opening=plan(g.siege.wave)
	lighting.setup(g,key,light)
	for k in ["wood","stone","shard"]:
		g.stock[k]=0
		g.bag[k]=0
	# The 3D structure renderer belongs to the world even in a HUD-less run.
	g.add_child(defense)
	defense.setup(g)
	if not ui: return
	var confirmation:=preload("res://scenes/contact_flash.gd").new()
	g.field_hud.add_child(confirmation)
	confirmation.setup(g)
	approaches=preload("res://scenes/arcade_approaches.gd").new()
	g.field_hud.add_child(approaches)
	approaches.setup(self)
	minimap=preload("res://scenes/scout_minimap.gd").new()
	g.field_hud.add_child(minimap)
	minimap.setup(g)
	scout=SCOUT.new()
	g.field_hud.add_child(scout)
	refresh_language()

func refresh_language() -> void:
	updated=-10.0
	if not forecast.is_empty():
		# Translate the already planned wave without touching its dispatch queue.
		forecast=SCOUT.summarize(next_plan,forecast.wave)
	g.preview.refresh_language()

func restore_light() -> void:
	lighting.restore()

func plan(number: int) -> Dictionary:
	return PRESSURE.plan(number,g.data.meta.portals,is_instance_valid(g.raid_forest),warlord.endless_from,route_seed)

func reset_forecast() -> void:
	skipped_breaks=0.0
	break_left=0.0
	forecast={}
	next_plan={}

func grant_sections(count: int) -> void:
	if count <= 0: return
	sections += count
	updated = -10.0

func stock_text() -> String:
	return "∞" if infinite_sections else str(sections)

func section_label() -> String:
	return LANG.t("Секции  ×%s") % stock_text()

func round_time() -> float:
	if g.siege.phase=="prep": return 0.0
	return g.siege.assault_time()+skipped_breaks

func round_clock() -> String:
	if warlord.endless_from > 0: return "∞"
	var left := ceili(maxf(0.0, PRESSURE.ROUND_SECONDS - round_time() - .000001))
	return "%02d:%02d" % [left / 60, left % 60]

func continue_endless() -> void:
	if g.siege.phase!="victory": return
	warlord.endless_from=PRESSURE.BOSS_WAVE+1
	g.siege.phase="wave"
	refresh_pressure()

func _prepare_next() -> void:
	var number: int=g.siege.wave+1
	next_plan=plan(number)
	forecast=SCOUT.summarize(next_plan,number)
	updated=-10.0

func start_early() -> bool:
	var raid: Node3D=g.siege
	if break_left<=0.0 or not auto_spawn or not is_finite(due): return false
	if raid.phase!="wave" or raid.fire<=0 or g.hp<=0 or get_tree().paused: return false
	var saved:=break_left
	# Only move the dispatch cursor. Never fast-forward the live simulation.
	skipped_breaks=raid.wave*PRESSURE.STAGE_SECONDS-raid.assault_time()
	refresh_pressure()
	g.events.append({"kind":"earlyWave","wave":raid.wave,"saved":saved})
	g._say(LANG.t("Волна началась досрочно"))
	if is_instance_valid(g.field_hud): g._update_hud()
	return true

func tick(dt := 0.0) -> void:
	if not minimap and g.now-updated>=.09:
		updated=g.now
		defense.sample()
	targets.budget=targets.DECISIONS
	for id in scrap.keys():
		if g.now<float(scrap[id]): continue
		var wreck: Dictionary=g.build.records.get(id,{})
		if not wreck.is_empty() and wreck.hp<=0:
			wreck.node.queue_free()
			g.build.records.erase(id)
			g.build.invalidate_index()
		scrap.erase(id)
	if not auto_spawn:
		if g.siege.phase=="prep": due+=dt
		return
	if g.siege.phase=="prep" and g.now>=due and g.hp>0: g.siege.begin()

func refresh_pressure() -> void:
	var raid: Node3D=g.siege
	if not auto_spawn or not is_finite(due) or raid.fire<=0 or raid.phase!="wave": return
	# Only the dispatch schedule rests. Combat, projectiles and the player
	# keep their live clocks, including while a surviving boss is on the map.
	var clock := round_time()+.000001
	if clock>=PRESSURE.ROUND_SECONDS and warlord.endless_from==0:
		g.hero_kit.award_through(PRESSURE.BOSS_WAVE)
		raid.phase="victory"
		g.events.append({"kind":"roundWon","kills":total_kills,"level":g.experience.level})
		return
	var stage := 1+floori(clock/PRESSURE.STAGE_SECONDS)
	if stage>raid.wave:
		g.hero_kit.award_through(stage-1)
		raid.wave=stage
		raid.kills=0
		raid.opening=next_plan if forecast.get("wave",0)==stage else plan(stage)
		forecast={}
		next_plan={}
		raid.spawn_index=0
		raid.departure_delay=raid.held_spawns-skipped_breaks
		raid.rifts.schedule_changed()
		_prune_sources()
		g.events.append({"kind":"arcadeStage","wave":stage})
		break_left=0.0
		updated=-10.0
	var remaining := stage*PRESSURE.STAGE_SECONDS-clock
	# No early start or wave 25 preview until the player chooses endless.
	if stage == PRESSURE.BOSS_WAVE:
		warlord.tick(g)
		return
	if remaining<=PRESSURE.BREAK_SECONDS:
		if break_left<=0.0:
			_prepare_next()
			g.hero_kit.award_through(stage,true)
			raid.fire=mini(CAMP_MAX,int(raid.fire)+48)
			g.events.append({"kind":"arcadeBreak","wave":stage})
		break_left=remaining
		return
	break_left=0.0
	warlord.tick(g)

func _prune_sources() -> void:
	var raid: Node3D=g.siege
	var active := {}
	for foe in raid.enemies:
		active[foe.id]=true
	for shots: Array in [raid.archers.shots,raid.throwers.shots,raid.hexes.shots,raid.ranged.shots]:
		for shot: Dictionary in shots:
			active[shot.source]=true
	if not raid.ranged.poison.is_empty(): active[raid.ranged.poison.source]=true
	for id in raid.damage_rates.keys():
		if not active.has(id): raid.damage_rates.erase(id)
	for key: String in raid.damage_remainders.keys():
		if key.begins_with("building:") and not g.build.records.has(key.trim_prefix("building:")):
			raid.damage_remainders.erase(key)

func compact_log() -> void:
	if not is_finite(due) or g.events.size()<=EVENT_LIMIT: return
	var removed: int=g.events.size()-EVENT_LIMIT/2
	g.events=g.events.slice(removed)
	g.siege_audio.cursor=maxi(0,g.siege_audio.cursor-removed)

func retire(id: String) -> void:
	if ARTILLERY.has(g.build.records[id].type):
		targets.destroyed(id)
		g.build.release_tower_ends(g.build.records[id])
	scrap[id]=g.now+.62

# Route through a fresh breach only from the outside and only while both
# legs remain passable. A replacement wall immediately closes this route.
func _breach_route(foe: Dictionary, at: Vector2, radius: float) -> bool:
	var gap: Dictionary=g.siege.latest_breach
	if gap.is_empty() or g.now-gap.time>6.0 or at.distance_squared_to(gap.at)>28.0: return false
	var hole: Vector2=gap.at
	if at.length()<hole.length()+.45: return false
	if at.distance_to(hole)+hole.length()>at.length()+2.5: return false
	var inside:=hole.move_toward(Vector2.ZERO,1.55)
	if not _wall_leg(at,hole,radius) or not _wall_leg(hole,inside,radius): return false
	foe.route=PackedVector2Array([hole,inside])
	foe.point=0
	foe.arcade_detour=g.siege.elapsed+(at.distance_to(hole)+1.55)/maxf(.5,foe.stats.speed*.83)+.35
	g.events.append({"kind":"breachRoute","foe":foe.id,"wall":gap.id})
	return true

# Short readable hooks around an exposed wall end. A barricade with no
# close turn stays a valid target; the fort never becomes an A* maze.
func detour(foe: Dictionary) -> bool:
	var at: Vector2=foe.at
	var since: float=g.siege.elapsed
	if foe.has("arcade_detour"):
		if foe.point<foe.route.size() and since<float(foe.arcade_detour): return true
		foe.erase("arcade_detour")
		foe.route=PackedVector2Array()
		foe.point=0
	if foe.point<foe.route.size() or at.length_squared()>285.0 or since<float(foe.get("wall_probe",-.1)):
		return false
	foe.wall_probe=since+.49
	var ahead:=at.move_toward(foe.goal,3.55)
	var radius:=float(foe.stats.radius)
	if _breach_route(foe,at,radius): return true
	for row in g.build.nearby(at):
		if row.type!="wall" or row.hp<=0: continue
		var shape: Array=g.build.shape(row)
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		if g.build._gap_line(at,ahead,a,b)>radius+float(shape[4])+.05: continue
		# A finishing blow is quicker than walking around the end.
		if row.hp<=float(foe.stats.damage)*.6: return false
		var lateral:=a.direction_to(b)
		var axis:=Vector2(-lateral.y,lateral.x)
		if axis.dot(at-(a+b)*.5)<0: axis=-axis
		var best:=INF
		var route:=PackedVector2Array()
		for side in [-1.0,1.0]:
			var edge:=a if side<0.0 else b
			var flank: Vector2=edge+lateral*side*(radius+.85)
			var pre: Vector2=flank+axis*(radius+.51)
			var post: Vector2=flank-axis*(radius+.55)
			if not _wall_leg(at,pre,radius) or not _wall_leg(pre,post,radius): continue
			var into: Vector2=post.move_toward(foe.goal,1.75)
			if not _wall_leg(post,into,radius): continue
			var score: float=at.distance_to(pre)+post.distance_to(foe.goal)+float(int(foe.march_id)%2)*(side*.20)
			if score>=best: continue
			best=score
			route=PackedVector2Array([pre,post,into])
		if route.is_empty(): return false
		foe.route=route
		foe.point=0
		# Let a slower orc clear the exposed end before trying to attack it.
		# Waypoint movement in Siege runs at 83% of walking speed.
		var travel := at.distance_to(route[0])+route[0].distance_to(route[1])+route[1].distance_to(route[2])
		foe.arcade_detour=since+maxf(2.35,travel/maxf(.5,float(foe.stats.speed)*.83)+.35)
		g.events.append({"kind":"arcadeWallDetour","foe":foe.id,"wall":row.id})
		return true
	return false

func _wall_leg(from: Vector2,to: Vector2,radius: float) -> bool:
	var steps:=maxi(1,ceili(from.distance_to(to)/.38))
	var prev:=from
	for i in range(1,steps+1):
		var p:=from.lerp(to,float(i)/float(steps))
		if g._blocked(prev,p,0.0,radius): return false
		prev=p
	return true

func award(foe: Dictionary) -> void:
	total_kills+=1
	cleared_groups+=1
	if is_instance_valid(minimap): signals.defeated(g,foe)
	if foe.get("arcade_elite",false) and warlord.defeat(g,foe,CAMP_MAX):
		if break_left>0: _prepare_next()
	updated=-10.0

func reason(row: Dictionary) -> String:
	if g.hp<=0 or g.siege.phase not in ["prep","wave","rehearsal"]: return LANG.t("Забег окончен")
	var kind: String=row.type
	if not STRUCTURES.has(kind): return LANG.t("Недоступно в этом режиме")
	if not g.build.is_barrier(kind): return g.battle_forge.NO_CARD
	if not infinite_sections and sections<=0: return LANG.t("Нет секций · Выбери набор при повышении уровня")
	return g.build._placement(row,"",false)

func place(kind: String, p: Vector2, turns := 0.0) -> String:
	if not STRUCTURES.has(kind) or not p.is_finite(): return ""
	return place_section(g.build.snap(kind,p,turns))

# A held wall already has a snapped site. Revalidate it without snapping to a
# different neighbour if a nearby tower was built or destroyed during the hold.
func place_section(row: Dictionary) -> String:
	var kind: String=row.type
	var why:=reason(row)
	if why!="":
		g._say(why)
		return ""
	var id: String=g.build._finish_ground(row,false)
	if id!="":
		if not infinite_sections: sections-=1
		g.build.records[id].spent_section=not infinite_sections
		updated=-10.0
		g.events.append({"kind":"arcadeBuild","type":kind,"id":id,"sections":int(not infinite_sections)})
	return id

func upgrade(path: String) -> bool:
	if path not in ["power","control"] or g.hp<=0 or g.siege.phase not in ["prep","wave"]: return false
	if g.battle_forge.select_branch(path): return true
	g.build.cancel_dismantle()
	g.build.cancel_repair()
	var row: Dictionary=g.build._selected_target()
	if row.is_empty() or not ARTILLERY.has(row.type):
		g._say(LANG.t("Подойди и наведи точку на орудие"))
		return false
	return apply_branch(row,path)

func apply_branch(row: Dictionary, path: String) -> bool:
	if path not in ["power","control"] or not ARTILLERY.has(row.get("type","")) or row.get("hp",0)<=0: return false
	if row.get("branch","")!="":
		g._say(LANG.t("Ветка этого орудия уже выбрана"))
		return false
	row.branch=path
	record.changed(row,"branch")
	updated=-10.0
	g.build.upgrades.set_visual(row)
	if is_instance_valid(g.crosshair): g.build.update_focus()
	var profile: Dictionary=g.build.upgrades.offer(row,path)
	g._say(str(profile.name)+": "+str(profile.description))
	g.events.append({"kind":"arcadeUpgrade","target":row.id,"branch":path})
	return true

func hud() -> void:
	var battle: Node3D=g.siege
	var lost: bool=battle.phase=="lose"
	var refresh: bool=g.now-updated>=.09 or g.now<updated or lost!=defeat_shown
	if is_instance_valid(scout):
		if refresh: signals.sample(g)
		if battle.phase=="wave" and auto_spawn and break_left>0 and is_finite(due):
			scout.show_wave(forecast,g.hp>0,ceili(break_left),signals.alive,signals.incoming)
		elif scout.visible:
			scout.show_wave({},false)
	if refresh:
		updated=g.now
		defeat_shown=lost
		if is_instance_valid(approaches):
			approaches.sample()
			minimap.sample(approaches.cues)
		g.readout.text = section_label()
		if is_instance_valid(g.field_hud): g.field_hud.refresh()
	if lost:
		var result := LANG.t("ПОВЕРЖЕНО  %d") % total_kills
		g.prompt.text=LANG.t("КОСТЁР ПОГАС   ·   %s") % result + "\n" + LANG.t("Backspace — новый забег   ·   Esc — пауза")
		return
	if g.hp<=0:
		g.prompt.text=g.revive_hint()
		return
	if g.battle_forge and not g.battle_forge.armed.is_empty():
		g.prompt.text=g.battle_forge.action_hint()
		return
	if g.battle_forge and not g.battle_forge.pending.is_empty():
		g.prompt.text=g.battle_forge.placement_hint()
		return
	var kind: String=g.build.selected
	if g.build.is_barrier(kind):
		g.prompt.text=g.build.placement_hint(LANG.t(g.build.NAMES[kind]), section_label())
	else:
		if g.now<g.message_until:
			g.prompt.text=g.message
			return
		g.prompt.text=""
