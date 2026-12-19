extends Node
## A live Warfront drill, seeded from the same layout as the original replay.
var g: Node3D
var scenario: Dictionary
var status := ""
var staged := false
var gates: Array = []
var snares: Array = []

var orc_tide := false
var tide_alert := 0.0
var siege_arena: Node3D
var overview := 51.0
var fronts := [0,0,0,0]
const TideArt = preload("res://scenes/orc_tide_art.gd")

func setup(game: Node3D, tide := false) -> void:
	g=game
	orc_tide=tide
	scenario=JSON.parse_string(FileAccess.get_file_as_string("res://data/fort-test.json")).maps[g.map_id]
	g.stock=scenario.stock.duplicate()
	g.progress.coins=int(scenario.coins)
	g.progress.camp_level=3
	var members: Dictionary=scenario.players
	g.position_xz=Vector2(members.host.x,members.host.z)
	g.crew.at=Vector2(members.guest.x,members.guest.z)
	g.build.items.merge(members.host.items,true)
	g.rune_hammer.made=true
	g.rune_hammer.rune=true
	g.rune_hammer.choose(true)
	g.rune_hammer.charge=int(g.rune_hammer.cfg.thunder.max)
	var resources := {}
	for id in scenario.resources: resources[id]=true
	for row in g.resources.values():
		if not resources.has(row.id):
			row.hp=0
			g._fell(row,false)
	var s: Node3D=g.siege
	s.wave=6
	s.fire=int(scenario.fire)
	if orc_tide:
		scenario.opening=preload("res://scenes/orc_tide.gd").opening()
		g.position_xz=Vector2(1.0,4.6)
		g.crew.at=g.position_xz+Vector2(-1.7,-.61)
		siege_arena=preload("res://scenes/orc_tide_arena.gd").new()
		g.add_child(siege_arena)
		siege_arena.setup(g)
		var points: Array=preload("res://scenes/orc_tide.gd").ORIGINS
		s.rifts.relocate(points)
		if DisplayServer.get_name()!="headless" and g.crew.parts.has("BodyPivot"): TideArt.shield(g.crew.parts.BodyPivot[0])
		g.yaw=0.0
		g.pitch=1.22
		g.distance=31.0
	s.opening=scenario.opening
	var source: Node3D=load("res://assets/%s-fort.glb"%g.map_id).instantiate()
	add_child(source)
	source.hide()
	for raw in scenario.pieces: _put(raw,source)
	if orc_tide:
		for spec in [["south-watch","turret",3,9,PI,"control",27],["west-watch","turret",-7,1,PI*.5,"power",26],
			["east-trap","spikes",13,3,0.0,"",0],["west-trap","gustplate",-13,3,0.0,"",0],
			["south-trap","spikes",-3,15,0.0,"",0],["north-trap","gustplate",3,-11,0.0,"",0]]:
			_put({"id":"siege-"+spec[0],"type":spec[1],"x":spec[2],"z":spec[3],"yaw":spec[4],
				"branch":spec[5],"hp":125,"maxHp":125,"ammo":spec[6]},source)
	source.queue_free()
	g.build.sequence=1000
	g._say("Форт готов · O ворота · H гроза · L валун")

func _put(raw: Dictionary,source: Node3D) -> void:
	var b: Node3D=g.build
	var v: Node3D=b.storeys
	var kind: String=raw.get("fortKind",raw.type)
	var p:=Vector2(raw.x,raw.z)
	var row: Dictionary={"id":raw.id,"type":kind,"x":p.x,"z":p.y,"yaw":raw.yaw,"hp":raw.hp,"max_hp":raw.maxHp,"ammo":raw.ammo}
	if raw.has("branch"): row.branch=raw.branch
	if raw.has("mountId"):
		var deck: Dictionary=b.records[raw.mountId]
		row.mount=deck.id
		row.mount_y=deck.top
	var model: Node3D
	if v.KITS.has(kind):
		row.story=int(raw.story)
		row.turn=int(raw.turn)
		var proof: Dictionary=v.layout(row)
		if proof.is_empty():
			push_error("Invalid preset foundation: "+str(row))
			return
		row.merge(proof)
		v.slots[v.key(kind,p,row.story,row.turn)]=row
		model=v.models[kind].duplicate(0)
		v.add_child(model)
		v.pose(model,row)
	elif b.models.has(kind):
		model=b._create_model(row)
	else:
		var template: Node3D=source.find_child("Build_"+str(raw.id),true,false)
		if not is_instance_valid(template):
			push_error("Missing preset model: "+str(raw.id))
			return
		model=template.duplicate(0)
		b.add_child(model)
		model.transform=template.global_transform
		if kind=="parapet":
			var deck: Dictionary=b.records[raw.deckId]
			row.rail_deck=raw.deckId
			row.bottom=deck.top
			row.top=float(deck.top)+.85
		if kind=="gate":
			row.open=false
			gates.append(row)
		if kind=="snare": snares.append(row)
	row.node=model
	b.records[row.id]=row
	if kind=="stoneBasket": b.draw_basket(row)
	if b.mounts.RIGS.has(kind): b.upgrades.set_visual(row)
	if kind=="rollstone":
		var loaded: Node3D=model.find_child("RollLoaded*",true,false)
		if loaded and raw.get("branch","") in ["power","control"]:
			loaded.hide()
			loaded.name="BoulderUnfitted"
			var refit: Node3D=b.boulder_ammo[raw.branch].duplicate(0)
			model.add_child(refit)
			refit.position=loaded.position
			refit.name="RollLoaded"

func gate() -> bool:
	var closest := 3.3
	var available := {}
	for it in gates:
		if it.hp<=0: continue
		var distance: float=g.position_xz.distance_to(Vector2(it.x,it.z))
		if distance<closest:
			closest=distance
			available=it
	if available.is_empty() or g.air>.85: return false
	var at:=Vector2(available.x,available.z)
	var tangent:=Vector2.from_angle(available.yaw)
	if available.open:
		if g.build._point_gap(g.position_xz,at-tangent,at+tangent)<.57:
			g._say("Выйди из проёма, чтобы закрыть ворота")
			return true
		for e in g.siege.enemies:
			if e.hp>0 and g.build._point_gap(e.at,at-tangent,at+tangent)<.55:
				g._say("В проёме враг")
				return true
	available.open=not available.open
	var lattice: Node3D=available.node.find_child("Portcullis*iron grate*",true,false)
	if is_instance_valid(lattice):
		if not available.has("lattice_origin"): available.lattice_origin=lattice.position.y
		var y: float=float(available.lattice_origin)+(1.58 if available.open else 0.0)
		if DisplayServer.get_name()=="headless": lattice.position.y=y
		else:
			if available.has("gate_move") and available.gate_move.is_valid(): available.gate_move.kill()
			available.gate_move=create_tween()
			available.gate_move.tween_property(lattice,"position:y",y,.36).set_trans(Tween.TRANS_CUBIC)
	g.events.append({"kind":"gateToggle","id":available.id,"open":available.open})
	g._say("Ворота открыты" if available.open else "Ворота закрыты")
	return true

func tick() -> void:
	if orc_tide:
		var nearest := 30.0
		fronts=[0,0,0,0]
		for e in g.siege.enemies:
			if e.hp>0:
				nearest=minf(nearest,g.position_xz.distance_to(e.at))
				fronts[int(e.profile.portal)]+=1
		tide_alert=1.0-smoothstep(3.0,12.0,nearest)
		if is_instance_valid(siege_arena): siege_arena.tick(g.siege.elapsed,g.siege.active_portals)
	for row in snares:
		if row.hp<=0: continue
		var at:=Vector2(row.x,row.z)
		for foe in g.siege.enemies:
			if foe.hp<=0 or foe.family=="flyer" or float(foe.lift)>.22 or at.distance_squared_to(foe.at)>=2.05*2.05: continue
			if g.siege.traps._clear(at,foe.at,.04):
				foe.slow_until=maxf(float(foe.get("slow_until",0)),g.siege.elapsed+.55)

func end(result: String) -> void:
	var s: Node3D=g.siege
	status=result
	s.phase="done"
	tide_alert=0.0
	if is_instance_valid(s.tide_fx):
		s.tide_fx.hide()
		s.tide_fx.queue_free()
	s.rifts.reset()
	s.heavy.reset()
	s.throwers.reset()
	s.hexes.reset()
	s.roller.prepare()
	s.traps.reset()
	g.events.append({"kind":"fortTestResult","result":result,"kills":s.kills,"spawned":s.spawn_index,"fire":s.fire})
	g._say("Осада отбита" if status=="victory" else "Костёр пал")

func label() -> String:
	var s: Node3D=g.siege
	if orc_tide:
		if s.phase=="prep": return "Круговая осада · Enter — открыть разломы"
		if s.phase=="wave": return "Отбито %d / 100 · H гроза · C бросок молота"%s.kills
		return "%s · Отбито %d / 100 · Backspace — повторить"%["Форт устоял" if status=="victory" else "Костёр пал",s.kills]
	if s.phase=="prep": return "Подготовка форта · Enter — осада (96 врагов)" if staged else "Тест форта · Запуск осады…"
	if s.phase=="wave": return "Тест форта · Костёр %d · Отбито %d / 96 · O ворота · H гроза · Backspace повторить"%[s.fire,s.kills]
	return "%s · Костёр %d · Отбито %d / 96 · Backspace повторить / Ctrl+Backspace подготовка"%["Форт устоял" if status=="victory" else "Костёр пал",s.fire,s.kills]
