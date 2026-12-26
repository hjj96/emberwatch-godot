extends Node
## A session-local arcade economy. Nothing here touches campaign inventories.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const SCOUT = preload("res://scenes/wave_scout.gd")
const PRICES := {"fence": 5, "wall": 9, "turret": 12, "catapult": 19, "cannon": 26}
const PICKUP_RADIUS:=.95
const MAGNET_RADIUS := 5.0
const MAGNET_ACCELERATION := 60.0
const MAGNET_SPEED := 18.0
const SPEED := 1.28
const CAMP_MAX := 420
const UPGRADE := {"turret": 14, "catapult": 18, "cannon": 22}
const INTRO := 1.0
const EVENT_LIMIT := 8192
var warlord := preload("res://scenes/arcade_warlord.gd").new()
var g: Node3D
var targets=preload("res://scenes/arcade_targets.gd").new(self)
var due := INTRO
var total_kills := 0
var last_bonus := 0
var break_left := 0.0
var skipped_breaks := 0.0
var forecast := {}
var next_plan := {}
var scout: Control
var infinite_gold := false
var auto_spawn := true
var approaches: Control
var minimap: Control
var defeat_shown := false
var updated := -10.0
var light_backup: Dictionary={}
var scrap: Dictionary={}
var coin_lifetime:=20.0
var drops:Array[Dictionary]=[]
var coin_mesh:CylinderMesh

func setup(live: Node3D, ui: bool, key: DirectionalLight3D, light: Environment) -> void:
	g=live
	g.progress.coins=18
	g.progress.camp_level=3 # internal artillery unlock; not purchased or shown
	g.siege.fire=CAMP_MAX
	# First prep must describe the actual Arcade opening rather than the campaign table.
	g.siege.opening=plan(g.siege.wave)
	if is_instance_valid(key) and is_instance_valid(light):
		# Warm rims and cool shadow fill; retain the world's single shadow caster.
		light_backup={ "sun":key, "world":light, "rotation":key.rotation_degrees, "key":key.light_color,
			"energy":key.light_energy, "shadow":key.shadow_opacity,
			"ambient":light.ambient_light_color, "fill":light.ambient_light_energy }
		key.rotation_degrees=Vector3(-35.5,-47,0)
		key.light_color=Color("#ffcf9e")
		key.light_energy=.85
		key.shadow_opacity=.79
		light.ambient_light_color=Color("#bac9eb")
		light.ambient_light_energy=.66
	for k in ["wood","stone","shard"]:
		g.stock[k]=0
		g.bag[k]=0
	if not ui: return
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
	g.preview.text = "\n".join([
		LANG.t("УПРАВЛЕНИЕ     ·     F1"),
		LANG.t("WASD   Движение      Shift   Бег"),
		LANG.t("Пробел   Прыжок      Левая кнопка   Удар"),
		LANG.t("3–9, 0   Карты над шкалой опыта"),
		LANG.t("На земле   Выбери карту башни для установки"),
		LANG.t("На башне   Нажми цифру сияющей карты для улучшения"),
		LANG.t("Колесо   Страницы карт     Shift + колесо   Камера"),
		LANG.t("1   Забор     2   Стена · удерживай левую кнопку 3 секунды"),
		LANG.t("Колесо   Поворот   ·   Shift + колесо   Точно   ·   R   90°"),
		LANG.t("Левая кнопка   Поставить     Правая   Отмена"),
		LANG.t("У (E)   Удерживай для ремонта · 20% прочности в секунду"),
		LANG.t("Й (Q)   Разобрать · держать 0,5 с"),
		LANG.t("Z   Мощь      X   Контроль"),
		LANG.t("Tab   Журнал рецептов      F3   Инженерное меню"),
		LANG.t("V   Вид камеры     F2   Второй игрок     F5   Звук"),
		LANG.t("Backspace   Начать заново     Esc   Пауза"),
		LANG.t("Enter   Начать волну досрочно и получить монеты"),
		LANG.t("Монеты притягиваются с %d м и исчезают через %s") % [int(MAGNET_RADIUS),UI.seconds(int(coin_lifetime))],
	])

func restore_light() -> void:
	if light_backup.is_empty(): return
	var key: DirectionalLight3D=light_backup.sun
	var light: Environment=light_backup.world
	if is_instance_valid(key):
		key.rotation_degrees=light_backup.rotation
		key.light_color=light_backup.key
		key.light_energy=light_backup.energy
		key.shadow_opacity=light_backup.shadow
	if is_instance_valid(light):
		light.ambient_light_color=light_backup.ambient
		light.ambient_light_energy=light_backup.fill
	light_backup.clear()

func plan(number: int) -> Dictionary:
	return PRESSURE.plan(number,g.data.meta.portals,is_instance_valid(g.raid_forest),warlord.endless_from)

func reset_forecast() -> void:
	skipped_breaks=0.0
	break_left=0.0
	forecast={}
	next_plan={}

func rush_bonus() -> int:
	# A longer break should not increase the maximum early-call payout.
	return mini(5,ceili(break_left/5.0))

func _prepare_next() -> void:
	var number: int=g.siege.wave+1
	next_plan=plan(number)
	forecast=SCOUT.summarize(next_plan,number)
	updated=-10.0

func start_early() -> bool:
	var raid: Node3D=g.siege
	if break_left<=0.0 or not auto_spawn or not is_finite(due): return false
	if raid.phase!="wave" or raid.fire<=0 or g.hp<=0 or get_tree().paused: return false
	var gold:=rush_bonus()
	var saved:=break_left
	# Only move the dispatch cursor. Never fast-forward the live simulation.
	skipped_breaks=raid.wave*PRESSURE.STAGE_SECONDS-raid.assault_time()
	refresh_pressure()
	g.progress.coins+=gold
	g.events.append({"kind":"earlyWave","wave":raid.wave,"saved":saved,"bonus":gold})
	g._say(LANG.t("Досрочный старт   +")+UI.coins(gold))
	if is_instance_valid(g.field_hud): g._update_hud()
	return true

func tick(dt := 0.0) -> void:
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
	if not auto_spawn or not is_finite(due) or raid.fire<=0: return
	# Only the dispatch schedule rests. Combat, projectiles and the player
	# keep their live clocks, including while a surviving boss is on the map.
	var clock: float=raid.assault_time()+skipped_breaks+.000001
	var stage := 1+floori(clock/PRESSURE.STAGE_SECONDS)
	if stage>raid.wave:
		raid.wave=stage
		raid.kills=0
		raid.opening=next_plan if forecast.get("wave",0)==stage else plan(stage)
		forecast={}
		next_plan={}
		raid.spawn_index=0
		raid.departure_delay=raid.held_spawns-skipped_breaks
		raid.rifts.schedule_changed()
		_prune_sources()
		g.events.append({"kind":"arcadeStage","wave":stage,"bonus":last_bonus})
		break_left=0.0
		updated=-10.0
	var remaining := stage*PRESSURE.STAGE_SECONDS-clock
	if remaining<=PRESSURE.BREAK_SECONDS:
		if break_left<=0.0:
			_prepare_next()
			# Pay once on entry so the player can use the money immediately.
			last_bonus=5+mini(10,stage*2)
			g.progress.coins+=last_bonus
			raid.fire=mini(CAMP_MAX,int(raid.fire)+48)
			g.events.append({"kind":"arcadeBreak","wave":stage,"bonus":last_bonus})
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
	if UPGRADE.has(g.build.records[id].type):
		targets.destroyed(id)
		g.build.release_tower_ends(g.build.records[id])
	scrap[id]=g.now+.62

# Short readable hooks around an exposed fence end. A barricade with no
# close turn stays a valid target; the fort never becomes an A* maze.
func detour(foe: Dictionary) -> bool:
	var at: Vector2=foe.at
	var since: float=g.siege.elapsed
	if foe.has("arcade_detour"):
		if foe.point<foe.route.size() and since<float(foe.arcade_detour): return true
		foe.erase("arcade_detour")
		foe.route=PackedVector2Array()
		foe.point=0
	if foe.point<foe.route.size() or at.length_squared()>285.0 or since<float(foe.get("fence_probe",-.1)):
		return false
	foe.fence_probe=since+.49
	var ahead:=at.move_toward(foe.goal,3.55)
	var radius:=float(foe.stats.radius)
	for row in g.build.nearby(at):
		if row.type not in ["fence","wall"] or row.hp<=0: continue
		var shape: Array=g.build.shape(row)
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		if g.build._gap_line(at,ahead,a,b)>radius+float(shape[4])+.05: continue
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
			if not _fence_leg(at,pre,radius) or not _fence_leg(pre,post,radius): continue
			var into: Vector2=post.move_toward(foe.goal,1.75)
			if not _fence_leg(post,into,radius): continue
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
		g.events.append({"kind":"arcadeFenceDetour","foe":foe.id,"fence":row.id})
		return true
	return false

func _fence_leg(from: Vector2,to: Vector2,radius: float) -> bool:
	var steps:=maxi(1,ceili(from.distance_to(to)/.38))
	var prev:=from
	for i in range(1,steps+1):
		var p:=from.lerp(to,float(i)/float(steps))
		if g._blocked(prev,p,0.0,radius): return false
		prev=p
	return true

func award(foe: Dictionary) -> void:
	total_kills+=1
	if foe.get("arcade_elite",false) and warlord.defeat(g,foe,CAMP_MAX):
		if break_left>0: _prepare_next()
		updated=-10.0
	# Some bestiary enemies use the orc rig. Only plain infantry gets the orc price.
	var threat: int = foe.threat if foe.has("threat") else PRESSURE.THREATS.level(foe)
	var plain_orc: bool = not foe.has("bestiary") and foe.family in ["orc","runner"] and threat<=2
	var value := 1 if plain_orc else clampi(threat,1,5)
	var at:Vector2=foe.at
	var drop:={"at":at,"value":value,"expires":g.now+coin_lifetime}
	if DisplayServer.get_name()!="headless":
		drop.node=_coin(at,value)
	drops.append(drop)
	g.events.append({"kind":"arcadeDrop","value":value,"at":at,"source":foe.id})

func _coin(at:Vector2,value:int) -> MeshInstance3D:
	if not coin_mesh:
		coin_mesh=CylinderMesh.new()
		coin_mesh.top_radius=.24
		coin_mesh.bottom_radius=.24
		coin_mesh.height=.09
		coin_mesh.radial_segments=16
		var gold:=StandardMaterial3D.new()
		gold.albedo_color=Color("#ffe278")
		gold.metallic=.55
		gold.emission_enabled=true
		gold.emission=Color("#ffb01d")
		coin_mesh.material=gold
	var coin:=MeshInstance3D.new()
	coin.mesh=coin_mesh
	coin.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(coin)
	coin.position=Vector3(at.x,g.ground(at)+.49,at.y)
	coin.rotation.x=1.05
	coin.scale*=1.0+.12*(value-1)
	return coin

# Keep following a sprinting hero once in range. Only moving coins need a
# terrain sample. Integrate their speed on the same clock as expiration.
func _pull_coin(drop: Dictionary, hero: Vector2, dt: float, can_collect: bool) -> bool:
	var at: Vector2 = drop.at
	var distance_sq := at.distance_squared_to(hero)
	if distance_sq>MAGNET_RADIUS*MAGNET_RADIUS and not drop.has("pull_speed"): return false
	# Release after a jump, death or teleport instead of chasing across the map.
	if not can_collect or distance_sq>4.0*MAGNET_RADIUS*MAGNET_RADIUS:
		if drop.erase("pull_speed") and drop.has("node"):
			drop.node.position.y = g.ground(at)+.49
		return false
	if distance_sq <= PICKUP_RADIUS*PICKUP_RADIUS: return true
	if dt<=0.0: return false
	var speed: float = drop.get("pull_speed",0.0)
	var next := minf(speed+MAGNET_ACCELERATION*dt,MAGNET_SPEED)
	at = at.move_toward(hero,(speed+next)*.5*dt)
	drop.at = at
	drop.pull_speed = next
	if drop.has("node"):
		var lift := .32*smoothstep(0.0,MAGNET_SPEED,next)
		drop.node.position = Vector3(at.x,g.ground(at)+.49+lift,at.y)
	return at.distance_squared_to(hero)<=PICKUP_RADIUS*PICKUP_RADIUS

func collect(dt := 0.0) -> void:
	var ended:bool=g.siege.phase=="lose" or g.siege.fire<=0
	var can_collect: bool = g.hp>0 and g.air<.85
	for i in range(drops.size()-1,-1,-1):
		var drop:=drops[i]
		if not ended and g.now<drop.expires:
			if not _pull_coin(drop,g.position_xz,dt,can_collect):
				if drop.has("node"):
					drop.node.rotation.y=g.now*3.0
					drop.node.visible=drop.has("pull_speed") or drop.expires-g.now>3.0 or fmod(g.now,.4)<.28
				continue
			g.progress.coins+=drop.value
			updated=-10.0
			g.events.append({"kind":"arcadeCoin","value":drop.value,"cash":g.progress.coins,"at":drop.at})
		if drop.has("node"):
			drop.node.hide()
			drop.node.queue_free()
		drops.remove_at(i)

func coin_cost(price: int) -> int:
	return 0 if infinite_gold else price

func coin_label(price: int) -> String:
	return LANG.t("бесплатно") if infinite_gold else UI.coins(price)

func gold_text(amount: float) -> String:
	return LANG.decimal(("%.1f" % amount).trim_suffix(".0"))

func dismantle_refund(row: Dictionary) -> float:
	# A forged weapon keeps the price of its base, even after refits.
	return float(PRICES.get(row.type, 0)) * .5

func reason(row: Dictionary) -> String:
	if g.hp<=0 or g.siege.phase=="lose": return LANG.t("Забег окончен")
	var kind: String=row.type
	if not PRICES.has(kind): return LANG.t("Недоступно в этом режиме")
	if not g.build.is_barrier(kind): return g.battle_forge.NO_CARD
	if g.progress.coins<coin_cost(PRICES[kind]): return LANG.t("Не хватает монет")
	return g.build._placement(row,"",false)

func place(kind: String, p: Vector2, turns := 0.0) -> String:
	if not PRICES.has(kind) or not p.is_finite(): return ""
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
		var paid:=coin_cost(PRICES[kind])
		g.progress.coins-=paid
		updated=-10.0 # Refresh the wallet alongside the next section's preview.
		g.events.append({"kind":"arcadeBuild","type":kind,"id":id,"cost":paid})
	return id

func upgrade(path: String) -> bool:
	if path not in ["power","control"] or g.hp<=0 or g.siege.phase=="lose": return false
	g.build.cancel_dismantle()
	g.build.cancel_repair()
	var row: Dictionary=g.build._selected_target()
	if row.is_empty() or not UPGRADE.has(row.type):
		g._say(LANG.t("Подойди и наведи точку на орудие"))
		return false
	if row.get("branch","")!="":
		g._say(LANG.t("Ветка этого орудия уже выбрана"))
		return false
	var fee:=coin_cost(UPGRADE[row.type])
	if g.progress.coins<fee:
		g._say(LANG.t("Нужно ") + UI.coins(fee))
		return false
	row.branch=path
	g.progress.coins-=fee
	updated=-10.0
	g.build.upgrades.set_visual(row)
	g.build.update_focus()
	var profile: Dictionary=g.build.upgrades.offer(row,path)
	g._say(str(profile.name)+": "+str(profile.description))
	g.events.append({"kind":"arcadeUpgrade","target":row.id,"branch":path,"cost":fee})
	return true

func hud() -> void:
	var battle: Node3D=g.siege
	var lost: bool=battle.phase=="lose"
	if is_instance_valid(scout):
		if battle.phase=="wave" and auto_spawn and break_left>0 and is_finite(due):
			scout.show_wave(forecast,rush_bonus() if g.hp>0 else 0,ceili(break_left))
		elif scout.visible:
			scout.show_wave({},0)
	if g.now-updated>=.09 or g.now<updated or lost!=defeat_shown:
		updated=g.now
		defeat_shown=lost
		if is_instance_valid(approaches):
			approaches.sample()
			minimap.sample(approaches.cues)
		g.readout.text = LANG.t("∞ монет") if infinite_gold else UI.coins(g.progress.coins)
		if is_instance_valid(g.field_hud): g.field_hud.refresh()
	if lost:
		var result := LANG.t("ПОВЕРЖЕНО  %d") % total_kills
		g.prompt.text=LANG.t("КОСТЁР ПОГАС   ·   %s") % result + "\n" + LANG.t("Backspace — новый забег   ·   Esc — пауза")
		return
	if g.hp<=0:
		g.prompt.text=g.revive_hint()
		return
	if g.battle_forge and not g.battle_forge.pending.is_empty():
		g.prompt.text=g.battle_forge.placement_hint()
		return
	var kind: String=g.build.selected
	if g.build.is_barrier(kind):
		g.prompt.text=g.build.placement_hint(LANG.t(g.build.NAMES[kind]), coin_label(PRICES[kind]))
	else:
		if g.now<g.message_until:
			g.prompt.text=g.message
			return
		g.prompt.text=""
