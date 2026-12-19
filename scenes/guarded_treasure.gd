extends Node3D
## Optional wilderness encounters. Their lifetime is exactly the current Normal
## expedition: siege waves do not respawn guards or pay the chest again.
const ART=preload("res://scenes/guarded_treasure_art.gd")
const RUNIC = preload("res://scenes/runic_guardian.gd")
const RUNIC_SITES := ["east-grave","quarry-grave"]
const SITES := {
	"compact":[
		["pine-cairn","Сосновый тайник",Vector2(-20,12),2.02,[Vector2(-21.8,10.6),Vector2(-18.9,9.7)],{"coins":2,"wood":3,"stone":2}],
		["east-grave","Каменная могила",Vector2(20,-11),-.20,[Vector2(18.9,-9.6),Vector2(21.9,-9.5),Vector2(21.9,-12.1)],{"coins":3,"stone":3,"shard":1}],
	],
	"frontier":[
		["watchfort","Клад дозорных руин",Vector2(-37,18),2.36,[Vector2(-38.3,17),Vector2(-36,16.3),Vector2(-35.25,17.4)],{"coins":3,"wood":3,"stone":3}],
		["quarry-grave","Клад старого карьера",Vector2(14.2,-61.1),2.79,[Vector2(12.2,-62.2),Vector2(15.7,-59.2),Vector2(13.45,-59.6)],{"coins":5,"stone":4,"shard":1}],
	],
}
const TAKE := 2.15
const ALERT := 5.85
const LEASH := 7.60
const REACH := 1.86
const WINDUP := .50
const RECOVERY := .53
var g: Node3D
var sites: Array[Dictionary]=[]
var native_art := false
var cue_mesh: ArrayMesh
var cue_paint: StandardMaterial3D

func setup(live: Node3D) -> void:
	g=live
	native_art=DisplayServer.get_name()!="headless"
	var src: Node3D=g.siege.cast.get("forest_skeleton_orc___")
	if not is_instance_valid(src):
		push_error("Guarded treasure: no skeleton in native cast")
		return
	var model:Node3D=src.duplicate(0)
	add_child(model)
	model.hide()
	if native_art:
		ART.bind_baked_rig(model)
		cue_paint=ART.material(Color("#e2714c72"),0,0,true)
		var shape:=SurfaceTool.new()
		shape.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in range(12):
			var a:=lerpf(-1.0,1.0,float(j)/12.0)
			var b:=lerpf(-1.0,1.0,float(j+1)/12.0)
			shape.add_vertex(Vector3.ZERO)
			shape.add_vertex(Vector3(sin(a),0,-cos(a))*REACH)
			shape.add_vertex(Vector3(sin(b),0,-cos(b))*REACH)
		cue_mesh=shape.commit()
	for info: Array in SITES.get(g.map_id,[]):
		var at:Vector2=info[2]
		_replace_dressing(String(info[0]),at)
		var chest:=Node3D.new()
		chest.name="Coffer_"+info[0]
		add_child(chest)
		chest.position=_world(at,0)
		chest.rotation.y=float(info[3])
		var site:Dictionary={"id":info[0],"name":info[1],"at":at,"reward":info[5],"chest":chest,"guards":[],"claimed":false,"alert":false,"visit":false}
		if native_art:
			site.art=ART.forge(chest,info[0]=="quarry-grave")
			site.title=ART.marker(chest,Vector3(0,1.50,0),ART.WATCH)
			site.title.text=site.name
			site.title.hide()
		# Use the same footprint queries as props and building validation without
		# editing authored GLBs, static collider files or the siege nav graph.
		var block:Array=[at.x,at.y,at.x,at.y,.70,.81,null,"guarded coffer"]
		g.data.solids.append(block)
		for zz in range(floori((at.y-1.10)/5.0),floori((at.y+1.10)/5.0)+1):
			for xx in range(floori((at.x-1.10)/5.0),floori((at.x+1.10)/5.0)+1):
				var key:=Vector2i(xx,zz)
				if not g.buckets.has(key): g.buckets[key]=[]
				g.buckets[key].append(block)
		for i in info[4].size():
			var post:Vector2=info[4][i]
			var runic:bool=i==0 and info[0] in RUNIC_SITES
			var skin:Node3D=RUNIC.new() if runic else model.duplicate(0)
			add_child(skin)
			skin.show()
			skin.position=_world(post,0)
			var edge:=at.direction_to(post)
			skin.rotation.y=_bearing(edge)+(PI if runic else 0.0)
			if not runic: skin.scale*=1.08 if i==0 else .96+float(i)*.025
			var foe:Dictionary={"id":"guard-%s-%d"%[site.id,i+1],"at":post,"home":post,"out":edge,"hp":RUNIC.HP if runic else (52 if i==0 else 44),"node":skin,"runic":runic,"parts":{} if runic else ART.pose_parts(skin),"seed":i+1.0,"step":1.63*i,"hit":-10.0,"swing":-10.0,"next":0.0,"lunge":false,"push":Vector2.ZERO}
			if native_art and not runic:
				var cue:=MeshInstance3D.new()
				cue.mesh=cue_mesh
				cue.material_override=cue_paint
				cue.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(cue)
				cue.hide()
				foe.cue=cue
			site.guards.append(foe)
		sites.append(site)
	model.queue_free()

func _replace_dressing(id:String,at:Vector2) -> void:
	# Two inherited noninteractive props occupy the same authored areas.
	# Replace their scenery and footprints, keeping other chests (especially
	# the shared supply chest) and unrelated wilderness dressing untouched.
	var label: String
	if id=="pine-cairn":
		label="cache"
		for lid:Node3D in g.terrain.find_children("Shared chest lid*","Node3D",true,false):
			var old:Node3D=lid.get_parent()
			if Vector2(old.global_position.x,old.global_position.z).distance_squared_to(Vector2(-16,11))<.2:
				old.hide()
	elif id=="watchfort":
		label="watchfort cache"
		for item:Node3D in g.terrain.find_children("Watchfort reward coffer*","Node3D",true,false):
			if Vector2(item.global_position.x,item.global_position.z).distance_squared_to(at)<9.0: item.hide()
		for dummy:Node3D in g.terrain.find_children("Forest skeleton*","Node3D",true,false):
			if String(dummy.name).begins_with("Forest skeleton pose root"): continue
			if Vector2(dummy.global_position.x,dummy.global_position.z).distance_squared_to(at)<3.0: dummy.hide()
	else: return
	for i in range(g.data.solids.size()-1,-1,-1):
		var row:Array=g.data.solids[i]
		if row[7]!=label or Vector2(row[0],row[1]).distance_squared_to(at)>25.0: continue
		g.data.solids.remove_at(i)
		for tile in g.buckets: g.buckets[tile].erase(row)

func _world(at: Vector2, height:float) -> Vector3:
	return Vector3(at.x,g.ground(at)+height,at.y)

func _bearing(heading:Vector2) -> float:
	return -atan2(heading.x,-heading.y)

func _phase_open() -> bool:
	return g.siege.phase in ["prep","wave"]

func _alive(site:Dictionary) -> int:
	var n:=0
	for foe in site.guards:
		if foe.hp>0: n+=1
	return n

func _clear(from:Vector2,to:Vector2,extra_y := 0.0) -> bool:
	return g.siege.projectile_clear(_world(from,.62+extra_y),_world(to,.63),"",g.floor_id)

func _site_near(at:Vector2) -> Dictionary:
	for site: Dictionary in sites:
		if at.distance_squared_to(site.at)>TAKE*TAKE: continue
		# Stop short of the chest's own collider. Can't claim through a wall.
		var reach:Vector2=site.at+Vector2(site.at).direction_to(at)*.77
		if _clear(at,reach,g.air): return site
	return {}

func _loot(site:Dictionary) -> String:
	var reward:Dictionary=site.reward
	var list:=PackedStringArray(["монеты +%d"%int(reward.coins)])
	for id in ["wood","stone","shard"]:
		if reward.has(id): list.append("%s +%d"%[g.build.BILL_NAMES[id],int(reward[id])])
	return " · ".join(list)

func hint(at:Vector2) -> String:
	if not _phase_open() or g.hp<=0 or g.air>.80: return ""
	var site:=_site_near(at)
	if site.is_empty(): return ""
	if site.claimed: return "%s · Уже открыт"%site.name
	var remaining:=_alive(site)
	if remaining>0:
		var runic_alive:bool=site.guards.any(func(foe): return foe.runic and foe.hp>0)
		return "%s · Стражи: %d%s"%[site.name,remaining," · Страж рун" if runic_alive else ". Сначала одолей их."]
	return "F · Открыть: %s\n%s"%[site.name,_loot(site)]

func interact() -> bool:
	var site:=_site_near(g.position_xz) if g.hp>0 and g.air<=.80 and _phase_open() else {}
	if site.is_empty(): return false
	if site.claimed:
		g._say("Этот клад уже забран")
		return true
	var remaining:=_alive(site)
	if remaining>0:
		g._say("Клад под охраной · Стражи: %d"%remaining)
		return true
	site.claimed=true # Commit before updating art or HUD, exactly once.
	var reward:Dictionary=site.reward
	g.progress.coins+=int(reward.coins)
	for id in ["wood","stone","shard"]: g.bag[id]+=int(reward.get(id,0))
	g.events.append({"kind":"treasure_claim","id":site.id,"reward":reward.duplicate()})
	g._say("Клад забран · "+_loot(site))
	if native_art:
		var art:Dictionary=site.art
		art.rune.hide()
		art.stack.show()
		var lid:Node3D=art.lid
		var animation:=create_tween()
		animation.tween_property(lid,"rotation:x",-.17,.13).set_trans(Tween.TRANS_BACK)
		animation.tween_property(lid,"rotation:x",1.58,.44).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		animation.tween_callback(art.stack.hide)
		art.glow.light_energy=1.5
		animation.tween_property(art.glow,"light_energy",.0,.62)
	return true

func player_melee(heading: float, hammer:bool) -> int:
	if not _phase_open() or g.hp<=0: return 0
	var from:Vector2=g.position_xz
	var dir:=Vector2.UP.rotated(-heading)
	var reach:=float(g.rune_hammer.cfg.melee.range) if hammer else 3.25
	var candidates:Array[Dictionary]=[]
	for site:Dictionary in sites:
		if from.distance_squared_to(site.at)>pow(LEASH+reach+.4,2): continue
		for foe:Dictionary in site.guards:
			if foe.hp<=0: continue
			var to:Vector2=foe.at
			var side:=to-from
			if side.length_squared()>reach*reach or (side.length_squared()>.04 and dir.dot(side.normalized())<.50): continue
			if absf(g.ground(from)+g.air-g.ground(to))>.85 or not _clear(from,to,g.air): continue
			candidates.append({"site":site,"foe":foe,"distance":side.length_squared()})
	candidates.sort_custom(func(a,b): return a.distance<b.distance)
	for i in mini(3,candidates.size()):
		var amount:=int([29,13,9][i]) if not hammer else int(g.rune_hammer.cfg.melee.damage if i==0 else g.rune_hammer.cfg.melee.side)
		var heavy:bool=i==0 and (hammer or g.hero_motion.strike_style==&"overhead")
		_damage(candidates[i].site,candidates[i].foe,amount,from,&"heavy" if heavy else &"strike")
	return mini(3,candidates.size())

func _damage(site:Dictionary,foe:Dictionary,damage:int,from:Vector2,kind:=&"strike") -> void:
	if foe.hp<=0: return
	var old:int=foe.hp
	foe.hp=maxi(0,old-damage)
	g.show_damage(StringName(foe.id),_world(foe.at,1.61),old-int(foe.hp),kind)
	foe.hit=g.now
	foe.lunge=false
	foe.swing=-10.0
	foe.next=maxf(float(foe.next),float(g.now)+.72)
	foe.push=from.direction_to(foe.at)*2.25
	if foe.runic: foe.node.react(g.now,foe.hp==0,kind==&"heavy")
	elif native_art: foe.cue.hide()
	g.events.append({"kind":"treasure_guard_hit","target":foe.id,"damage":old-int(foe.hp),"hp":foe.hp})
	if foe.hp>0: return
	g.events.append({"kind":"treasure_guard_fall","id":foe.id,"site":site.id})
	if foe.runic:
		if native_art: g._chips(foe.at,"stone")
	elif native_art:
		var skin:Node3D=foe.node
		var animation:=create_tween().set_parallel(true)
		animation.tween_property(skin,"rotation:z",.91 if int(foe.seed)%2==0 else -.97,.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		animation.tween_property(skin,"position:y",skin.position.y-.28,.38)
		animation.chain().tween_property(skin,"scale",skin.scale*.02,.38).set_delay(.25)
		animation.chain().tween_callback(skin.hide)
		g._chips(foe.at,"stone")
	else: foe.node.hide()
	if _alive(site)==0:
		g.events.append({"kind":"treasure_unsealed","id":site.id})
		g._say("%s · Теперь открой клад (F)"%site.name)
		if native_art:
			var art:Dictionary=site.art
			art.rune.material_override=art.coin
			art.glow.light_energy=.78

func tick(dt:float) -> void:
	if not _phase_open(): return
	var hero:Vector2=g.position_xz
	for site:Dictionary in sites:
		var at:Vector2=site.at
		var distance:=hero.distance_squared_to(at)
		if native_art: site.title.visible=distance<9.5*9.5 and not site.claimed
		if not site.visit and distance<10.5*10.5:
			site.visit=true
			g.events.append({"kind":"treasure_discovered","id":site.id})
		var fresh:bool=distance<=ALERT*ALERT and g.hp>0 and absf(g.ground(hero)+g.air-g.ground(at))<2.1
		var pursue:bool=site.alert and distance<LEASH*LEASH and g.hp>0 and absf(g.ground(hero)+g.air-g.ground(at))<2.1
		site.alert=(fresh or pursue) and _alive(site)>0
		for foe:Dictionary in site.guards:
			if foe.hp<=0: continue
			if distance>31*31 and Vector2(foe.at).distance_squared_to(foe.home)<.1: continue
			if foe.runic: foe.node.tick(self,site,foe,hero,dt)
			else: _guard(site,foe,hero,dt)
		if native_art and not site.claimed and distance<12.5*12.5:
			var title:Label3D=site.title
			title.modulate=ART.FIRE if site.alert else (ART.GOLD if _alive(site)==0 else ART.WATCH)

func _guard(site:Dictionary,foe:Dictionary,hero:Vector2,dt:float) -> void:
	var old:Vector2=foe.at
	var gap:=old.distance_to(hero)
	var target:Vector2=foe.home
	var yaw_dir:Vector2=foe.out
	var age:float=g.now-float(foe.swing)
	var hit_age:float=g.now-float(foe.hit)
	var clear:bool=gap<REACH+.30 and _clear(hero,old,g.air) and absf(g.ground(hero)+g.air-g.ground(old))<.85
	var resting:=hit_age<.20 or (age>=0 and age<WINDUP+RECOVERY)
	if foe.lunge and (not site.alert or g.hp<=0):
		foe.lunge=false
		foe.swing=-10.0
		foe.next=g.now+.55
		resting=false
	if site.alert:
		yaw_dir=old.direction_to(hero) if not resting else Vector2(foe.get("aim",old.direction_to(hero)))
		if not resting and g.now>=float(foe.next) and gap<REACH-.17 and clear:
			foe.swing=g.now
			foe.aim=yaw_dir
			foe.lunge=true
			age=0.0
			resting=true
			g.events.append({"kind":"treasure_guard_windup","id":foe.id})
		elif foe.lunge and age>=WINDUP:
			foe.lunge=false
			foe.next=g.now+.80+.14*float(foe.seed)
			var delta:Vector2=hero-old
			var arc:bool=delta.length_squared()<.04 or delta.normalized().dot(foe.aim)>=.56
			if arc and gap<=REACH and clear:
				g.hurt_hero(12 if int(foe.seed)==1 else 9,foe.id,old,&"side",true)
			else: g.events.append({"kind":"treasure_guard_miss","id":foe.id})
		if gap>1.31: target=hero
		else: target=old
	else:
		yaw_dir=old.direction_to(foe.home) if old.distance_squared_to(foe.home)>.04 else foe.out
	if hit_age<.20:
		_walk(site,foe,old+Vector2(foe.push)*dt*(1.0-hit_age/.20))
	elif not resting and old.distance_squared_to(target)>.034:
		var move:=old.direction_to(target)
		# Soft separation; shoulder to shoulder, never march in one long line.
		for peer:Dictionary in site.guards:
			if peer==foe or peer.hp<=0: continue
			var delta:Vector2=old-Vector2(peer.at)
			if delta.length_squared()<1.45 and delta.length_squared()>.001: move+=delta.normalized()*.58
		var pace:=2.18+.10*float(foe.seed) if site.alert else 1.58
		if g.engineering: pace*=float(g.engineering.lab.monster_speed)
		var step:=minf(old.distance_to(target),pace*dt*.5)
		for bend in [0.0,.64,-.64,1.26,-1.26]:
			if _walk(site,foe,old+move.normalized().rotated(bend)*step): break
	if native_art:
		_pose(foe,yaw_dir,old.distance_to(foe.at),dt)
	else: foe.node.position=_world(foe.at,0)

func _walk(site: Dictionary, foe:Dictionary, next_at:Vector2) -> bool:
	var p:Vector2=foe.at
	if next_at.distance_squared_to(site.at)>LEASH*LEASH or absf(g.ground(p)-g.ground(next_at))>.32 or g._surface(next_at,g.data.wet)>.3: return false
	if g._blocked(p,next_at,0.0,.33): return false
	foe.at=next_at
	return true

func _pose(foe:Dictionary, forward:Vector2, travel:float, dt:float) -> void:
	var skin:Node3D=foe.node
	var age:float=g.now-float(foe.swing)
	var phase:=float(foe.step)+travel*5.6
	foe.step=phase
	var speed:=lerpf(float(foe.get("stride_load",0.0)),clampf(travel/maxf(.001,dt)/2.05,0,1),1.0-exp(-14.0*dt))
	foe.stride_load=speed
	var hit:=1.0-smoothstep(0,.27,g.now-float(foe.hit))
	var wind:=smoothstep(0,WINDUP,age) if age>=0 and age<WINDUP else 0.0
	var follow:float=1.0-smoothstep(0,RECOVERY,age-WINDUP) if age>=WINDUP and age<WINDUP+RECOVERY else 0.0
	skin.position=_world(foe.at,.026*speed*sin(phase*2.0))
	if forward.length_squared()>.01:
		skin.rotation.y=lerp_angle(skin.rotation.y,_bearing(forward),1.0-exp(-12*dt))
	if foe.cue:
		foe.cue.visible=foe.lunge
		if foe.lunge:
			foe.cue.position=_world(foe.at,.055)
			foe.cue.rotation.y=_bearing(foe.aim)
			foe.cue.scale=Vector3.ONE*lerpf(.66,1.0,wind)
	var pulse:float=sin(g.now*2.2+float(foe.seed))
	for key in foe.parts:
		var rest:Array=foe.parts[key]
		var pivot:Node3D=rest[0]
		var p:Vector3=rest[1]
		var r:Vector3=rest[2]
		var side:=1.0 if String(key).ends_with("R") else -1.0
		if String(key).begins_with("Foot"):
			p.z+=cos(phase)*side*.21*speed
			p.y+=maxf(0.0,sin(phase)*side)*.19*speed
			r.x+=cos(phase)*side*.17*speed
		elif key=="ArmR":
			r.z+=wind*1.14-follow*.56
			r.x+=sin(phase)*speed*.18+wind*.62-follow*.54
		elif key=="ArmL":
			r.x-=sin(phase)*speed*.24+wind*.28
			r.z-=wind*.25
		elif key=="Head":
			r.y+=pulse*.13
			r.x+=pulse*.025-.23*hit+.12*wind
		elif key=="Chest":
			r.y+=sin(phase)*speed*.13+wind*.37-follow*.47
			r.z+=cos(phase)*speed*.053+hit*.17
			r.x+=.10*speed+.17*hit-.15*follow
		elif key=="Pelvis":
			r.y-=sin(phase)*speed*.09
		pivot.position=pivot.position.lerp(p,1.0-exp(-21.0*dt))
		pivot.rotation=pivot.rotation.lerp(r,1.0-exp(-23.0*dt))
