extends Node
## A live, repeatable native sandbox. Every battle starts from a snapshot
## of player construction and uses an original, bounded v430 enemy queue.
const MODES := ["rush","split","breaker","mixed"]
const LABELS := ["Фронтальный натиск","Два фронта","Таран","Смешанная орда"]
const LIMIT := 144
const HISTORY := 24
var g: Node3D
var profiles: Dictionary
var selection := 0
var report := {}
var last_runs := {}
var before := {}
var undo_log: Array = []
var redo_log: Array = []
var restoring_layout := false
var storage: Node
var layout_dirty := false

func setup(game: Node3D) -> void:
	g=game
	profiles=JSON.parse_string(FileAccess.get_file_as_string("res://data/creator-trials.json")).maps[g.map_id]
	profiles.mixed=preload("res://scenes/enemy_roster.gd").creator(profiles.split)
	g.progress.camp_level=3
	g.rune_hammer.made=true
	for row in g.resources.values():
		if Vector2(row.x,row.z).length()<=18:
			row.hp=0
			g._fell(row,false)
	g.siege.opening=plan()
	g._say("Creator · ресурсы не расходуются. Tab — выбрать испытание")

func init_storage() -> void:
	storage=preload("res://scenes/creator_layout.gd").new()
	add_child(storage)
	storage.setup(self,g)
	if storage.auto and storage.read_layout():
		g._say("Creator · форт загружен")

func save_edit() -> void:
	layout_dirty=true
	auto_save()

func auto_save() -> void:
	if not storage or not storage.auto or restoring_layout or not layout_dirty: return
	if storage.write_layout(): layout_dirty=false
	else: g._say("Не удалось сохранить форт")

func plan() -> Dictionary:
	return profiles[MODES[selection]]

func cycle() -> void:
	if g.siege.phase!="prep": return
	selection=(selection+1)%MODES.size()
	g.siege.opening=plan()
	g._say(LABELS[selection]+"  ·  "+str(plan().queue.size())+" врагов")

func snapshot() -> Dictionary:
	var b: Node3D=g.build
	var rows := []
	for live in b.records.values():
		if live.hp<=0: continue
		var row: Dictionary=live.duplicate(true)
		var model: Node3D=row.node
		for key in ["node","trap_models","cycle","last_shot","aim_again","aim_yaw","shot_age","heavy_cast","motion","aim_head","head","arm","loaded","aim_to"]:
			row.erase(key)
		row.model_transform=model.transform
		rows.append(row)
	return {"rows":rows,"sequence":b.sequence}

func _restore_fort(data: Dictionary) -> void:
	var b: Node3D=g.build
	for row in b.records.values():
		if is_instance_valid(row.node):
			row.node.hide()
			row.node.queue_free()
	b.records.clear()
	b.invalidate_index()
	b.storeys.clear_slots()
	for original in data.rows:
		var row: Dictionary=original.duplicate(true)
		var model: Node3D
		if b.storeys.KITS.has(row.type):
			model=b.storeys.models[row.type].duplicate(0)
			b.storeys.add_child(model)
			b.storeys.slots[b.storeys.key(row.type,Vector2(row.x,row.z),row.story,row.turn)]=row
		else:
			model=b._create_model(row)
		model.transform=row.model_transform
		row.erase("model_transform")
		row.node=model
		b.records[row.id]=row
		if b.mounts.RIGS.has(row.type): b.upgrades.set_visual(row)
		if row.type=="stoneBasket": b.draw_basket(row)
	b.sequence=data.sequence
	b.last_grid=""
	g.floor_id=""
	g.lift_velocity=0.0
	g.air=0.0
	if g._blocked(g.position_xz,g.position_xz,0.0,.38,"",false):
		_reposition()
	g.siege.nav_ready=false

func record(saved: Dictionary) -> void:
	undo_log.append(saved)
	if undo_log.size()>HISTORY: undo_log.pop_front()
	redo_log.clear()
	save_edit()

func history(redo: bool) -> void:
	if g.siege.phase!="prep": return
	var from: Array=redo_log if redo else undo_log
	var to: Array=undo_log if redo else redo_log
	if from.is_empty():
		g._say("Нечего возвращать" if redo else "Нечего отменять")
		return
	to.append(snapshot())
	_restore_fort(from.pop_back())
	save_edit()
	g._say("Правка возвращена" if redo else "Правка отменена")

func _reposition() -> void:
	var home: Dictionary=g.data.meta.players.host
	var spawn:=Vector2(home.x,home.z)
	for offset in [Vector2.ZERO,Vector2(0,1.3),Vector2(-1.3,1.3),Vector2(1.3,1.3),Vector2(0,-1.7),Vector2(1.6,0)]:
		var p: Vector2=spawn+offset
		if not g._blocked(p,p,0.0,.4,"",false):
			g.position_xz=p
			break
	g.pace=Vector2.ZERO
	g.floor_id=""
	g.air=0.0
	g.lift_velocity=0.0
	g.jump_buffer=0.0

func _clear_actions() -> void:
	g.attack_at=-1.0
	g.contact_at=-1.0
	g.last_attack=-10.0
	g.target_id=""
	g.last_chop=""
	g.jump_buffer=0.0
	g.stride=0.0
	g.stride_speed=0.0
	g.down_at=-1.0
	g.rescue_since=-1.0
	g.recover_at=-1.0
	g.hit_at=-10.0
	g.down_pose=0.0
	g.rune_hammer.cancel_trial_motion()
	g.hero_motion.cancel_strike()
	g.hero_motion.clear_hit()
	g.last_enemy_contact={}
	if is_instance_valid(g.melee_fx): g.melee_fx.clear_impact()
	if is_instance_valid(g.watchtower): g.watchtower.climb.clear()
	g.field_stones.windup.clear()
	g.field_stones.released_at=-5.0
	for projectile in g.field_stones.projectiles:
		if is_instance_valid(projectile.model):
			projectile.model.hide()
			projectile.model.queue_free()
	g.field_stones.projectiles.clear()
	g.clear_effects()

func start() -> void:
	before=snapshot()
	g.build.hide_selection()
	var resources := {}
	for row in g.resources.values(): resources[row.id]=row.hp
	before.resources=resources
	before.coins=g.progress.coins
	before.stock=g.stock.duplicate()
	before.bag=g.bag.duplicate()
	before.hero_hp=clampi(g.hp,1,g.HERO_MAX_HP)
	before.stones=g.field_stones.carried
	before.field_stock={}
	for source in g.field_stones.sources:
		before.field_stock[source.id]=[source.ready,source.used]
	var hammer: Node3D=g.rune_hammer
	before.hammer={"equipped":hammer.equipped,"made":hammer.made,"rune":hammer.rune,"charge":hammer.charge}
	_clear_actions()
	g.crew.reset_trial_state()
	for row in g.build.records.values():
		if row.hp<=0 or not g.build.mounts.RIGS.has(row.type): continue
		row.ammo=maxi(int(row.ammo),12 if row.type=="turret" else int(g.build.upgrades.profile(row.type,row.get("branch","")).capacity))

func finish(result: String) -> void:
	if before.is_empty(): return
	var s: Node3D=g.siege
	s.roller.prepare()
	var lost := 0
	for row in before.rows:
		if int(g.build.records.get(row.id,{}).get("hp",0))<=0: lost+=1
	report={"scenario":selection,"result":result,"planned":s.opening.queue.size(),"spawned":s.spawn_index,
		"stopped":s.kills,"damage":maxi(0,int(s.campaign.maxFire)-s.fire),"lost":lost}
	if result!="stopped":
		if last_runs.has(selection):
			var prior: Dictionary=last_runs[selection]
			report.delta=report.damage-prior.damage
		last_runs[selection]=report.duplicate()
	s.phase="prep"
	s.rifts.reset()
	s.heavy.reset()
	s.archers.reset()
	s.heavy_attacks.reset()
	s.throwers.reset()
	s.hexes.reset()
	s.traps.reset()
	for foe in s.enemies:
		if is_instance_valid(foe.node):
			foe.node.hide()
			foe.node.queue_free()
	s.enemies.clear()
	for visual in s.get_children():
		if visual.has_meta("trial_effect"):
			visual.hide()
			visual.queue_free()
	s.crowd.clear()
	s.fire=int(s.campaign.maxFire)
	s.elapsed=0.0
	s.active_portals.clear()
	s.flank_order.clear()
	s.latest_breach.clear()
	_restore_fort(before)
	for id in before.resources:
		var resource: Dictionary=g.resources[id]
		var was_dead: bool=resource.hp<=0
		resource.hp=before.resources[id]
		if was_dead and resource.hp>0: g._restore_resource(id)
	g.progress.coins=before.coins
	g.stock=before.stock
	g.bag=before.bag
	g.hp=before.hero_hp
	g.field_stones.carried=before.stones
	for source in g.field_stones.sources:
		var snapshot: Array=before.field_stock[source.id]
		source.ready=bool(snapshot[0])
		source.used=int(snapshot[1])
		source.mesh.visible=source.ready
	var hammer: Node3D=g.rune_hammer
	hammer.made=before.hammer.made
	hammer.equipped=before.hammer.equipped
	hammer.rune=before.hammer.rune
	hammer.charge=before.hammer.charge
	before.clear()
	_clear_actions()
	g.crew.reset_trial_state()
	_reposition()
	g._say("Испытание завершено. Форт восстановлен")
	g.events.append({"kind":"creatorRestore","report":report.duplicate()})

func label() -> String:
	var s: Node3D=g.siege
	if s.phase=="wave": return "Creator · %s · костёр %d · отбито %d / %d · Backspace остановить"%[LABELS[selection],s.fire,s.kills,s.opening.queue.size()]
	var tip := "Creator · %s · %d врагов · Tab сценарий · Enter начать"%[LABELS[selection],plan().queue.size()]
	if not report.is_empty():
		var result: String={"cleared":"успех","defeat":"прорыв","stopped":"остановлено"}[report.result]
		tip+="\n%s: отбито %d/%d · урон костру %d · потеряно деталей %d"%[result,report.stopped,report.planned,report.damage,report.lost]
		if report.has("delta"): tip+=" · разница урона %+d"%int(report.delta)
	return tip
