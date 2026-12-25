extends Node
## A session-local arcade economy. Nothing here touches campaign inventories.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const SCOUT = preload("res://scenes/wave_scout.gd")
const PRICES := {"fence": 5, "wall": 9, "turret": 12, "catapult": 19, "cannon": 26}
const PICKUP_RADIUS:=.95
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
var common_credit := 0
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
var banner: Label
var emblem: Label
var prior_cue := ""
var cue_animation: Tween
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
	banner = _top_label(18, 21, UI.MINT)
	banner.add_theme_font_override("font", UI.heading())
	emblem = _top_label(45, 15, UI.TEXT)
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
		LANG.t("1   Забор     2   Стена"),
		LANG.t("Колесо   Поворот   ·   Shift + колесо   Точно   ·   R   90°"),
		LANG.t("Левая кнопка   Поставить     Правая   Отмена"),
		LANG.t("У (E)   Починить      Й (Q)   Разобрать"),
		LANG.t("Для разборки удерживай 0,5 секунды"),
		LANG.t("Z   Мощь      X   Контроль"),
		LANG.t("Tab   Журнал рецептов      F3   Инженерное меню"),
		LANG.t("F2   Второй игрок      F5   Звук"),
		LANG.t("Backspace   Начать заново     Esc   Пауза"),
		LANG.t("Enter   Начать волну досрочно и получить монеты"),
		LANG.t("Монеты лежат на земле ") + UI.seconds(int(coin_lifetime)),
	])

func _top_label(top: int, px: int, tint: Color) -> Label:
	var line := Label.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.field_hud.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	line.offset_top = top
	line.offset_bottom = top + (26 if px > 15 else 21)
	line.offset_left = -148
	line.offset_right = 148
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_theme_font_override("font", UI.body())
	line.add_theme_color_override("font_shadow_color", Color("#160b08"))
	line.add_theme_constant_override("shadow_offset_y", 2)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", px)
	line.add_theme_color_override("font_color", tint)
	return line

# Keep long phase names clear of the two carvings, including the 5% entry pulse.
func _fit_title(line: Label, normal: int) -> void:
	var face := line.get_theme_font("font")
	var px := normal
	while px > 11 and face.get_string_size(line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > 286:
		px -= 1
	if line.get_theme_font_size("font_size") != px:
		line.add_theme_font_size_override("font_size",px)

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
	return ceili(break_left/5.0)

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
	if is_instance_valid(banner): g._update_hud()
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
		if ceili(break_left)!=ceili(remaining): updated=-10.0
		break_left=remaining
		return
	break_left=0.0
	warlord.tick(g,self)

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

func _time_string(seconds: float) -> String:
	var stamp:=floori(seconds)
	return "%02d:%02d" % [floori(stamp/60.0),stamp%60]

func retire(id: String) -> void:
	if UPGRADE.has(g.build.records[id].type): targets.destroyed(id)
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
	var value:=0
	if foe.get("arcade_elite",false) and warlord.defeat(g,foe,CAMP_MAX):
		if break_left>0: _prepare_next()
		updated=-10.0
		value=warlord.LOOT
	elif foe.type=="champion": value=4
	elif foe.family=="mage": value=3
	else:
		common_credit+=1
		if common_credit>=3:
			common_credit-=3
			value=1
	if value>0:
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

func collect() -> void:
	var ended:bool=g.siege.phase=="lose" or g.siege.fire<=0
	for i in range(drops.size()-1,-1,-1):
		var drop:=drops[i]
		if not ended and g.now<drop.expires:
			var touching:bool=g.hp>0 and g.air<.85 and g.position_xz.distance_squared_to(drop.at)<=PICKUP_RADIUS*PICKUP_RADIUS
			if not touching:
				if drop.has("node"):
					drop.node.rotation.y=g.now*3.0
					drop.node.visible=drop.expires-g.now>3.0 or fmod(g.now,.4)<.28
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

func repair_cost(row:Dictionary) -> int:
	if row.is_empty() or not PRICES.has(row.type) or row.hp<=0 or row.hp>=row.max_hp: return 0
	return ceili(float(PRICES[row.type]) * (row.max_hp - row.hp) / (2.0 * row.max_hp))

func reason(row: Dictionary) -> String:
	if g.hp<=0 or g.siege.phase=="lose": return LANG.t("Забег окончен")
	var kind: String=row.type
	if not PRICES.has(kind): return LANG.t("Недоступно в этом режиме")
	if not g.build.is_barrier(kind): return g.battle_forge.NO_CARD
	if g.progress.coins<coin_cost(PRICES[kind]): return LANG.t("Не хватает монет")
	return g.build._placement(row,"",false)

func place(kind: String, p: Vector2, turns := 0.0) -> String:
	if not PRICES.has(kind) or not p.is_finite(): return ""
	var row: Dictionary=g.build.snap(kind,p,turns)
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
	if g.now-updated>=.09 or g.now<updated or (battle.phase=="lose" and not prior_cue.begins_with(battle.phase+"/")):
		updated=g.now
		if is_instance_valid(approaches):
			var scouting: bool=battle.phase=="wave" and auto_spawn and break_left>0 and is_finite(due)
			scout.show_wave(forecast if scouting else {},rush_bonus() if g.hp>0 else 0)
			approaches.sample()
			minimap.sample(approaches.cues)
		g.readout.text = LANG.t("∞ монет") if infinite_gold else UI.coins(g.progress.coins)
		if is_instance_valid(g.field_hud): g.field_hud.refresh()
		if is_instance_valid(banner):
			var cue:="%s/%d"%[battle.phase,battle.wave]
			if battle.phase=="wave" and break_left>0: cue+="/break"
			var prior_title := banner.text
			var prior_hint := emblem.text
			if cue!=prior_cue:
				prior_cue=cue
				banner.add_theme_color_override("font_color", UI.DANGER if battle.phase == "lose" else UI.MINT)
				if cue_animation: cue_animation.kill()
				banner.pivot_offset=banner.size*.5
				banner.scale=Vector2.ONE*1.05
				cue_animation=create_tween()
				cue_animation.tween_property(banner,"scale",Vector2.ONE,.48).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			match battle.phase:
				"prep":
					banner.text=LANG.t("ОРДА ПРИБЛИЖАЕТСЯ   ·   %d") % ceili(maxf(0.0,due-g.now))
					emblem.text=LANG.t("УКРЕПИ КОСТЁР")
				"wave":
					var stage := LANG.t("НАТИСК %02d") % battle.wave
					if warlord.endless_from>0: stage=LANG.t("БЕСКОНЕЧНАЯ ОРДА")
					elif not warlord.boss.is_empty(): stage=LANG.t("БИТВА С ВОЖДЁМ")
					elif battle.wave==PRESSURE.PEAK_WAVE: stage=LANG.t("ОБЩИЙ ШТУРМ")
					banner.text="%s   ·   %s" % [_time_string(battle.assault_time()),stage]
					emblem.text=warlord.hint(battle.assault_time()+skipped_breaks)
					var event: String=battle.opening.get("event","")
					if not event.is_empty():
						var title: String=LANG.t(PRESSURE.EVENTS.TITLES[event])
						emblem.text=title+"   ·   "+emblem.text if warlord.endless_from==0 else title
					if break_left>0:
						banner.text=LANG.t("ПЕРЕДЫШКА   ·   ")+_time_string(ceili(break_left))
						emblem.text=forecast.get("heading",LANG.t("ДО ВОЛНЫ %d") % (battle.wave+1))
						if not warlord.boss.is_empty(): emblem.text+="   ·   "+warlord.hint(battle.assault_time())
				"lose":
					banner.text=LANG.t("КОСТЁР ПОГАС   ·   %s") % _time_string(battle.assault_time())
					emblem.text=LANG.t("ПОВЕРЖЕНО  %d") % total_kills
			if battle.phase in ["prep","wave"] and not auto_spawn:
				if battle.phase=="prep": banner.text=LANG.t("ПОДГОТОВКА")
				emblem.text=LANG.t("Автоматические волны выключены  ·  F3")
			if prior_title != banner.text: _fit_title(banner,21)
			if prior_hint != emblem.text: _fit_title(emblem,15)
	if battle.phase=="lose":
		g.prompt.text=LANG.t("Backspace — новый забег   ·   Esc — пауза")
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
