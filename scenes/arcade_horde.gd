extends Node
## A session-local arcade economy. Nothing here touches campaign inventories.
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const PRICES := {"fence": 5, "wall": 9, "turret": 12, "catapult": 19, "cannon": 26}
const PICKUP_RADIUS:=.95
const RIG_LIMIT := 12
const SPEED := 1.28
const CAMP_MAX := 420
const UPGRADE := {"turret": 14, "catapult": 18, "cannon": 22}
const INTRO := 5.0
const EVENT_LIMIT := 8192
var warlord := preload("res://scenes/arcade_warlord.gd").new()
var g: Node3D
var targets=preload("res://scenes/arcade_targets.gd").new(self)
var due := INTRO
var total_kills := 0
var common_credit := 0
var last_bonus := 0
var infinite_gold := false
var auto_spawn := false
var approaches: Control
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
	warlord.due=due+warlord.INTERVAL
	g.progress.coins=18
	g.progress.camp_level=3 # internal artillery unlock; not purchased or shown
	g.siege.fire=CAMP_MAX
	# First prep must describe the actual Arcade opening rather than the campaign table.
	g.siege.opening=plan(g.siege.wave)
	if is_instance_valid(key) and is_instance_valid(light):
		# Warm rims and cool shadow fill; retain the world's single shadow caster.
		light_backup={ "sun":key, "world":light, "rotation":key.rotation_degrees, "key":key.light_color,
			"energy":key.light_energy, "ambient":light.ambient_light_color, "fill":light.ambient_light_energy }
		key.rotation_degrees=Vector3(-39,-38,0)
		key.light_color=Color("#ffd0a1")
		key.light_energy=.77
		light.ambient_light_color=Color("#aebde4")
		light.ambient_light_energy=.61
	for k in ["wood","stone","shard"]:
		g.stock[k]=0
		g.bag[k]=0
	if not ui: return
	approaches=preload("res://scenes/arcade_approaches.gd").new()
	g.canvas.add_child(approaches)
	approaches.setup(self)
	g.preview.text="WASD движение · Space прыжок · ЛКМ топор\n2 забор · 3 стена · поворот колесом\n4 баллиста · 6 катапульта · 7 пушка\nСначала тратится карта, без неё — монеты\nЛКМ поставить · R поворот · ПКМ отмена\nF3 инженер и спавн · Tab карты и верстак\nТочка в центре · J ремонт · Del разобрать\nZ мощь / X контроль у орудия\nПодойди к монете за %d с, чтобы её забрать\nBackspace заново · Esc меню"%int(coin_lifetime)
	banner=Label.new()
	banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
	g.canvas.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.grow_horizontal=Control.GROW_DIRECTION_BOTH
	banner.offset_top=23
	banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size",29)
	banner.add_theme_color_override("font_color",Color("#ffe3a2"))
	banner.add_theme_color_override("font_outline_color",Color("#2b1721"))
	banner.add_theme_constant_override("outline_size",9)
	emblem=Label.new()
	emblem.mouse_filter=Control.MOUSE_FILTER_IGNORE
	g.canvas.add_child(emblem)
	emblem.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	emblem.grow_horizontal=Control.GROW_DIRECTION_BOTH
	emblem.offset_top=61
	emblem.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	emblem.add_theme_font_size_override("font_size",16)
	emblem.add_theme_color_override("font_outline_color",Color("#291a25"))
	emblem.add_theme_constant_override("outline_size",6)

func restore_light() -> void:
	if light_backup.is_empty(): return
	var key: DirectionalLight3D=light_backup.sun
	var light: Environment=light_backup.world
	if is_instance_valid(key):
		key.rotation_degrees=light_backup.rotation
		key.light_color=light_backup.key
		key.light_energy=light_backup.energy
	if is_instance_valid(light):
		light.ambient_light_color=light_backup.ambient
		light.ambient_light_energy=light_backup.fill
	light_backup.clear()

func plan(number: int) -> Dictionary:
	return PRESSURE.plan(number,g.data.meta.portals,is_instance_valid(g.raid_forest))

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
		warlord.due+=dt
		return
	if g.siege.phase=="prep" and g.now>=due and g.hp>0: g.siege.begin()

func refresh_pressure() -> void:
	var raid: Node3D=g.siege
	if not auto_spawn or not is_finite(due) or raid.fire<=0: return
	var stage := 1+floori(raid.assault_time()/PRESSURE.STAGE_SECONDS)
	if stage>raid.wave:
		raid.wave=stage
		raid.kills=0
		raid.opening=plan(stage)
		raid.spawn_index=0
		raid.departure_delay=raid.held_spawns
		raid.rifts.schedule_changed()
		_prune_sources()
		last_bonus=5+mini(10,(stage-1)*2)
		g.progress.coins+=last_bonus
		raid.fire=mini(CAMP_MAX,int(raid.fire)+48)
		g.events.append({"kind":"arcadeStage","wave":stage,"bonus":last_bonus})
	warlord.tick(g,self)

func _prune_sources() -> void:
	var raid: Node3D=g.siege
	var active := {}
	for foe in raid.enemies:
		active[foe.id]=true
	for shots: Array in [raid.archers.shots,raid.throwers.shots,raid.hexes.shots]:
		for shot: Dictionary in shots:
			active[shot.source]=true
	for id in raid.perimeter_sources.keys():
		if not active.has(id): raid.perimeter_sources.erase(id)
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
		foe.arcade_detour=since+2.35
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
	if foe.get("arcade_elite",false): value=12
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
			g.events.append({"kind":"arcadeCoin","value":drop.value,"cash":g.progress.coins})
		if drop.has("node"):
			drop.node.hide()
			drop.node.queue_free()
		drops.remove_at(i)

func coin_cost(price: int) -> int:
	return 0 if infinite_gold else price

func coin_label(price: int) -> String:
	return "бесплатно" if infinite_gold else "%d мон."%price

func gold_text(amount: float) -> String:
	return ("%.1f" % amount).trim_suffix(".0").replace(".", ",")

func dismantle_refund(row: Dictionary) -> float:
	# A forged weapon keeps the price of its base, even after refits.
	return float(PRICES.get(row.type, 0)) * .5

func repair_cost(row:Dictionary) -> int:
	if row.is_empty() or not PRICES.has(row.type) or row.hp<=0 or row.hp>=row.max_hp: return 0
	return ceili(float(PRICES[row.type]) * (row.max_hp - row.hp) / (2.0 * row.max_hp))

func reason(row: Dictionary) -> String:
	if g.hp<=0 or g.siege.phase=="lose": return "Забег окончен"
	var kind: String=row.type
	if not PRICES.has(kind): return "Недоступно в этом режиме"
	if g.progress.coins<coin_cost(PRICES[kind]): return "Не хватает монет"
	if UPGRADE.has(kind):
		var rigs:=0
		for entry in g.build.records.values():
			if entry.hp>0 and UPGRADE.has(entry.type): rigs+=1
		if rigs>=RIG_LIMIT: return "Достигнут предел орудий"
	return g.build._placement(row,"",false)

func place(kind: String, p: Vector2, turns := 0) -> String:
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
		if not g.build.is_barrier(kind): g.build.hide_selection()
	return id

func upgrade(path: String) -> bool:
	if path not in ["power","control"] or g.hp<=0 or g.siege.phase=="lose": return false
	var row: Dictionary=g.build._serviceable("bolt")
	if row.is_empty() or not UPGRADE.has(row.type):
		g._say("Подойди к орудию, чтобы его улучшить")
		return false
	if row.get("branch","")!="":
		g._say("Ветка этого орудия уже выбрана")
		return false
	var fee:=coin_cost(UPGRADE[row.type])
	if g.progress.coins<fee:
		g._say("Нужно %d монет"%fee)
		return false
	row.branch=path
	g.progress.coins-=fee
	g.build.upgrades.set_visual(row)
	var profile: Dictionary=g.build.upgrades.offer(row,path)
	g._say(str(profile.name)+": "+str(profile.description))
	g.events.append({"kind":"arcadeUpgrade","target":row.id,"branch":path,"cost":fee})
	return true

func _rig_price(kind: String) -> String:
	var cards: int = g.battle_forge.base_count(kind)
	return "карта ×%d" % cards if cards > 0 else coin_label(PRICES[kind])

func hud() -> void:
	var battle: Node3D=g.siege
	if g.now-updated>=.09 or g.now<updated or (battle.phase=="lose" and not prior_cue.begins_with(battle.phase+"/")):
		updated=g.now
		if is_instance_valid(approaches): approaches.sample()
		var wallet: String="∞" if infinite_gold else gold_text(g.progress.coins)
		g.readout.text="◈  %s монет    ·    ♥  %d/%d\nКостёр  %d/%d\nПобеждено  %d    ·    На поле  %d"%[wallet,g.hp,g.HERO_MAX_HP,battle.fire,CAMP_MAX,total_kills,battle.enemies.size()]
		if is_instance_valid(banner):
			var accent: Color=battle.opening.get("accent",Color("#ffe3a2"))
			emblem.add_theme_color_override("font_color",accent)
			var cue:="%s/%d"%[battle.phase,battle.wave]
			if cue!=prior_cue:
				prior_cue=cue
				banner.add_theme_color_override("font_color",accent.lightened(.20))
				if cue_animation: cue_animation.kill()
				banner.pivot_offset=banner.size*.5
				banner.scale=Vector2.ONE*1.12
				cue_animation=create_tween()
				cue_animation.tween_property(banner,"scale",Vector2.ONE,.48).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			match battle.phase:
				"prep":
					banner.text="ОРДА ПРИБЛИЖАЕТСЯ   ·   %d" % ceili(maxf(0.0,due-g.now))
					emblem.text="УКРЕПИ КОСТЁР"
				"wave":
					banner.text="%s   ·   НАТИСК %02d" % [_time_string(battle.assault_time()),battle.wave]
					emblem.text=warlord.hint(g.now)
				"lose":
					banner.text="КОСТЁР ПОГАС   ·   %s" % _time_string(battle.assault_time())
					emblem.text="ПОВЕРЖЕНО  %d" % total_kills
			if battle.phase in ["prep","wave"] and not auto_spawn:
				if battle.phase=="prep": banner.text="ПОДГОТОВКА"
				emblem.text="Автоспавн выключен  ·  F3"
	if battle.phase=="lose":
		g.prompt.text="Backspace — новый забег   ·   Esc — меню"
		return
	if g.hp<=0:
		g.prompt.text=g.revive_hint()
		return
	if g.battle_forge and not g.battle_forge.pending.is_empty():
		g.prompt.text=g.battle_forge.placement_hint()
		return
	var kind: String=g.build.selected
	if PRICES.has(kind):
		var title: String=g.build.NAMES[kind]
		if g.build.is_barrier(kind): title+="  %d°   ·   Колесо / R — поворот"%(g.build.rotation_index*90)
		g.prompt.text="%s   ·   %s   ·   %s"%[title,coin_label(PRICES[kind]),g.build.last_hint if g.build.last_hint!="" else "ЛКМ поставить · ПКМ отмена"]
	else:
		if g.now<g.message_until:
			g.prompt.text=g.message
			return
		var arm: Dictionary=g.build._serviceable("bolt")
		var hint:=""
		if int(arm.get("forge_id",0))>3:
			if arm.get("branch","")!="":
				hint=g.build.upgrades.label(arm)
			else:
				hint="Z · Мощь (+7 урона) / X · Контроль (−11 %% перезарядки)   ·   %s"%coin_label(UPGRADE[arm.type])
		elif not arm.is_empty() and UPGRADE.has(arm.type) and arm.get("branch","")=="":
			hint="Z · Мощь / X · Контроль   ·   %s"%coin_label(UPGRADE[arm.type])
		if hint=="":
			hint="2  Забор %s   ·   3  Стена %s   ·   4  Баллиста %s   ·   6  Катапульта %s   ·   7  Пушка %s"%[coin_label(PRICES.fence),coin_label(PRICES.wall),_rig_price("turret"),_rig_price("catapult"),_rig_price("cannon")]
		g.prompt.text=hint
