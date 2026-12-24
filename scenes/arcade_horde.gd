extends Node
## A session-local arcade economy. Nothing here touches campaign inventories.
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const PRICES := {"fence": 5, "turret": 12, "catapult": 19, "cannon": 26}
const RIG_LIMIT := 12
const SPEED := 1.28
const CAMP_MAX := 420
const UPGRADE := {"turret": 14, "catapult": 18, "cannon": 22}
const INTRO := 5.0
const REST := 3.0
var g: Node3D
var due := INTRO
var total_kills := 0
var common_credit := 0
var last_bonus := 0
const LEVEL_MINUTES := {"compact":15,"frontier":15}
const BOSS_HP := 1200
var boss_at: float
var boss: Dictionary={}
var top_view:=true
var overview := 31.0
var approaches: Control
var banner: Label
var emblem: Label
var prior_cue := ""
var cue_animation: Tween
var updated := -10.0
var light_backup: Dictionary={}
var scrap: Dictionary={}

func setup(live: Node3D, ui: bool, key: DirectionalLight3D, light: Environment) -> void:
	g=live
	boss_at=clampi(LEVEL_MINUTES.get(g.map_id,15),15,60)*60.0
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
	g.siege_hud.hide()
	approaches=preload("res://scenes/arcade_approaches.gd").new()
	g.canvas.add_child(approaches)
	approaches.setup(self)
	g.preview.text="WASD движение · Space прыжок · ЛКМ топор\n2 забор · 4 баллиста · 6 катапульта · 7 пушка\nЛКМ поставить · R поворот · ПКМ отмена\nF4 выбор карт и верстак\nZ мощь / X контроль у орудия · K наём у костра\nBackspace заново · Esc меню"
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

func tick() -> void:
	for id in scrap.keys():
		if g.now<float(scrap[id]): continue
		var wreck: Dictionary=g.build.records.get(id,{})
		if not wreck.is_empty() and wreck.hp<=0:
			wreck.node.queue_free()
			g.build.records.erase(id)
			g.build.invalidate_index()
		scrap.erase(id)
	if g.siege.fire<=0:
		g.siege.phase="lose"
		return
	if g.now>=boss_at and boss.is_empty():
		_start_finale()
	if g.siege.phase=="prep" and g.now>=due and g.hp>0: g.siege.begin()

func _start_finale() -> void:
	var battle: Node3D=g.siege
	if battle.phase=="prep": battle.begin()
	# Keep live enemies and discard only future arrivals. Spawn beyond the cap.
	battle.opening.queue.resize(battle.spawn_index)
	battle.opening.erase("flank")
	var entry: Dictionary=plan(1).queue[0].duplicate()
	entry.type="champion"
	entry.hp=BOSS_HP
	for key in ["thrower","mage","bone","shard"]: entry.erase(key)
	battle.opening.queue.append(entry)
	battle._spawn(entry)
	battle.spawn_index+=1
	boss=battle.enemies.back()
	boss.stats=boss.stats.duplicate()
	boss.stats.damage=42
	boss.stats.interval=1.8
	boss.node.scale*=1.38
	boss.body_radius=.9
	updated=-10.0
	g.events.append({"kind":"arcadeBoss","id":boss.id})

func clock_text() -> String:
	var seconds:=ceili(maxf(0,boss_at-g.now))
	return "Босс через %02d:%02d"%[seconds/60,seconds%60]

func cleared() -> void:
	last_bonus=5+mini(10,g.siege.wave*2)
	g.progress.coins+=last_bonus
	g.siege.fire=mini(CAMP_MAX,int(g.siege.fire)+48)
	g.events.append({"kind":"arcadeCleared","wave":g.siege.wave,"bonus":last_bonus})
	g.siege.wave+=1
	g.siege.phase="prep"
	g.siege.opening=plan(g.siege.wave)
	g.siege.rifts.reset()
	g.siege.heavy.reset()
	due=g.now+REST

func retire(id: String) -> void:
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
	var ahead:=at.move_toward(Vector2.ZERO,3.55)
	var radius:=float(foe.stats.radius)
	for row in g.build.nearby(at):
		if row.type!="fence" or row.hp<=0: continue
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
			var into: Vector2=post.move_toward(Vector2.ZERO,1.75)
			if not _fence_leg(post,into,radius): continue
			var score: float=at.distance_to(pre)+post.length()+float(int(foe.march_id)%2)*(side*.20)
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
	if foe.type=="champion": value=4
	elif foe.family=="mage": value=3
	else:
		common_credit+=1
		if common_credit>=3:
			common_credit-=3
			value=1
	if value>0:
		g.progress.coins+=value
		g.events.append({"kind":"arcadeCoin","value":value,"cash":g.progress.coins})

func reason(row: Dictionary) -> String:
	if g.hp<=0 or g.siege.phase in ["lose","win"]: return "Забег окончен"
	var kind: String=row.type
	if not PRICES.has(kind): return "Недоступно в этом режиме"
	if g.progress.coins<int(PRICES[kind]): return "Не хватает монет"
	var same:=0
	for entry in g.build.records.values():
		if entry.hp>0 and (UPGRADE.has(entry.type) if UPGRADE.has(kind) else entry.type==kind): same+=1
	if same>=(RIG_LIMIT if UPGRADE.has(kind) else 18): return "Достигнут предел построек"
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
		g.progress.coins-=int(PRICES[kind])
		g.events.append({"kind":"arcadeBuild","type":kind,"id":id,"cost":PRICES[kind]})
		g.build.hide_selection()
	return id

func upgrade(path: String) -> bool:
	if path not in ["power","control"] or g.hp<=0 or g.siege.phase in ["lose","win"]: return false
	var row: Dictionary=g.build._serviceable("bolt")
	if row.is_empty() or not UPGRADE.has(row.type):
		g._say("Подойди к орудию, чтобы его улучшить")
		return false
	if row.get("branch","")!="":
		g._say("Ветка этого орудия уже выбрана")
		return false
	var fee:=int(UPGRADE[row.type])
	if g.progress.coins<fee:
		g._say("Нужно %d монет"%fee)
		return false
	var detail: Node3D=row.node.find_child("Upgrade_"+path+"*",true,false)
	if not is_instance_valid(detail): return false
	row.branch=path
	g.progress.coins-=fee
	g.build.upgrades.set_visual(row)
	var profile: Dictionary=g.build.upgrades.profile(row.type,path)
	g._say(str(profile.name)+": "+str(profile.description))
	g.events.append({"kind":"arcadeUpgrade","target":row.id,"branch":path,"cost":fee})
	return true

func hud() -> void:
	var battle: Node3D=g.siege
	if g.now-updated>=.09 or g.now<updated or (battle.phase in ["lose","win"] and not prior_cue.begins_with(battle.phase+"/")):
		updated=g.now
		if is_instance_valid(approaches): approaches.sample()
		g.readout.text="◈  %d монет    ·    ♥  %d/%d\nКостёр  %d/%d    ·    Викинги  %d/3\nПобеждено  %d    ·    На поле  %d"%[g.progress.coins,g.hp,g.HERO_MAX_HP,battle.fire,CAMP_MAX,g.garrison.guards.size(),total_kills,battle.enemies.size()]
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
			emblem.text=str(battle.opening.get("label","Без добычи")).to_upper() if battle.phase=="wave" else ""
			match battle.phase:
				"prep":
					banner.text=("ПЕРВЫЕ ОРКИ" if battle.wave==1 else "ЕЩЁ ОДИН НАТИСК   ·   +%d МОНЕТ"%last_bonus)+"   %d"%ceili(maxf(0.0,due-g.now))
				"wave":
					banner.text="НАТИСК %02d   ·   %d / %d"%[battle.wave,battle.kills,battle.opening.queue.size()]
					if battle.elapsed<battle.warning_until: banner.text+="   /   "+battle.warning
					if not boss.is_empty(): banner.text="ВОЖДЬ ОРДЫ   ·   %d / %d ♥"%[boss.hp,BOSS_HP]
				"win": banner.text="ПОБЕДА   ·   ВОЖДЬ ПОВЕРЖЕН"
				_: banner.text="КОСТЁР ПОГАС   ·   %d ОРКОВ ОТБИТО"%total_kills
			if battle.phase in ["wave","prep"]:
				if boss.is_empty(): emblem.text=clock_text()+"   ·   "+emblem.text if emblem.text!="" else clock_text()
				else: emblem.text="ФИНАЛЬНЫЙ БОЙ"
	if battle.phase in ["lose","win"]:
		g.prompt.text="Backspace — новый забег   ·   Esc — меню"
		return
	if g.hp<=0:
		g.prompt.text="Викинг сбит с ног — напарник может поднять его"
		return
	if g.now<g.message_until:
		g.prompt.text=g.message
		return
	if g.battle_forge and not g.battle_forge.pending.is_empty():
		g.prompt.text=g.battle_forge.placement_hint()
		return
	var kind: String=g.build.selected
	if PRICES.has(kind):
		g.prompt.text="%s   ·   %d монет   ·   %s"%[g.build.NAMES[kind],PRICES[kind],g.build.last_hint if g.build.last_hint!="" else "ЛКМ поставить · ПКМ отмена"]
	elif g.hired_builders.in_range():
		var price: int=g.garrison.arcade_price()
		g.prompt.text="K · Нанять викинга за %d монет"%price if price>=0 else "Отряд в сборе"
	else:
		var arm: Dictionary=g.build._serviceable("bolt")
		g.prompt.text="Z · Мощь / X · Контроль   ·   %d монет"%UPGRADE[arm.type] if not arm.is_empty() and UPGRADE.has(arm.type) and arm.get("branch","")=="" else "2  Забор %d   ·   4  Баллиста %d   ·   6  Катапульта %d   ·   7  Пушка %d"%[PRICES.fence,PRICES.turret,PRICES.catapult,PRICES.cannon]
