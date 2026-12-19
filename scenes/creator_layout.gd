extends Node
## Native local save per map. Like the web Creator, only workshop layout is
## persistent. Never deserialize engine objects, transforms or topology IDs.
const VERSION := 1
const MAX_BYTES := 64 * 1024
var c: Node
var g: Node3D
var auto := true

func setup(creator: Node, live: Node3D) -> void:
	c=creator
	g=live
	for flag in OS.get_cmdline_user_args():
		if flag.begins_with("--verify"): auto=false

func _path() -> String:
	return "user://creator-"+g.map_id+"-1.json"

func _int(v: Variant, low: int, high: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=low and float(v)<=high and float(v)==floorf(float(v))

func capture() -> Dictionary:
	var s: Dictionary=c.before if g.siege.phase=="wave" else c.snapshot()
	var rows: Array=[]
	var refs := {}
	for row in s.get("rows",[]): refs[row.id]=row
	for row in s.get("rows",[]):
		var mount: Dictionary=refs.get(row.get("mount",""),{})
		if row.has("mount") and mount.is_empty(): return {}
		rows.append({"kind":row.type,"x":row.x,"z":row.z,"turn":posmod(roundi(float(row.yaw)/(PI*.5)),4),
			"story":row.get("story",0),"deck":mount.get("story",0),"branch":row.get("branch",""),
			"hp":row.hp,"ammo":row.get("ammo",0)})
	var cleared: Array=[]
	for row in g.resources.values():
		if Vector2(row.x,row.z).length()<=18: continue
		var hp: int=int(s.get("resources",{}).get(row.id,row.hp))
		if hp<=0: cleared.append(row.id)
	return {"version":VERSION,"map":g.map_id,"pieces":rows,"cleared":cleared}

func _valid(data: Variant) -> bool:
	if not data is Dictionary or data.get("map","")!=g.map_id or not _int(data.get("version"),VERSION,VERSION):
		return false
	var pieces: Variant=data.get("pieces")
	var cleared: Variant=data.get("cleared")
	if not pieces is Array or pieces.size()>c.LIMIT or not cleared is Array or cleared.size()>g.resources.size(): return false
	for id in cleared:
		if not id is String or not g.resources.has(id): return false
	for row in pieces:
		if not row is Dictionary or not row.get("kind") is String: return false
		var kind: String=row.kind
		var b: Node3D=g.build
		var vertical: bool=b.storeys.KITS.has(kind)
		var rig: bool=b.mounts.RIGS.has(kind)
		if not vertical and not b.SPECS.has(kind): return false
		var limit:=floori(float(g.data.meta.limit))
		if not _int(row.get("x"),-limit,limit) or not _int(row.get("z"),-limit,limit) or not _int(row.get("turn"),0,3): return false
		var has_tier:=vertical or kind=="watchtower"
		if not _int(row.get("story"),1 if has_tier else 0,2 if has_tier else 0) or not _int(row.get("deck"),0,2 if rig else 0): return false
		if row.get("branch") not in (["","power","control"] if rig else [""]): return false
		var max_hp: int=b.storeys.KITS[kind][0] if vertical else b.SPECS[kind][0]
		var max_ammo:=0 if not rig else 24 if kind=="turret" else int(b.upgrades.profile(kind,row.branch).capacity)
		if kind=="stoneBasket": max_ammo=int(b.field_data.basketCapacity)
		if not _int(row.get("hp"),1,max_hp) or not _int(row.get("ammo"),0,max_ammo): return false
	return true

func apply(data: Variant) -> bool:
	if g.siege.phase!="prep" or not _valid(data): return false
	var b: Node3D=g.build
	var old: Dictionary=c.snapshot()
	var old_at: Vector2=g.position_xz
	var old_message: String=g.message
	var old_message_until: float=g.message_until
	var before_event: int=g.events.size()
	var hp_snapshot := {}
	var old_story: int=b.storeys.story
	var old_mounts: bool=b.mounts.enabled
	for id in data.cleared:
		hp_snapshot[id]=g.resources[id].hp
		g.resources[id].hp=0
	c._restore_fort({"rows":[],"sequence":1})
	c.restoring_layout=true
	var good:=true
	for item: Dictionary in data.pieces:
		var at:=Vector2(item.x,item.z)
		b.storeys.story=clampi(maxi(int(item.story),int(item.deck)),1,2)
		b.mounts.enabled=int(item.deck)>0
		var snap: Dictionary=b.snap(item.kind,at,int(item.turn))
		if Vector2(snap.x,snap.z)!=at:
			good=false
			break
		var id: String=b.place(item.kind,at,int(item.turn))
		if id=="":
			good=false
			break
		var row: Dictionary=b.records[id]
		row.hp=int(item.hp)
		row.ammo=int(item.ammo)
		if row.type=="stoneBasket": b.draw_basket(row)
		if item.branch!="":
			row.branch=item.branch
			b.upgrades.set_visual(row)
	c.restoring_layout=false
	b.storeys.story=old_story
	b.mounts.enabled=old_mounts
	g.events.resize(before_event)
	g.message=old_message
	g.message_until=old_message_until
	if not good:
		for id in hp_snapshot: g.resources[id].hp=hp_snapshot[id]
		c._restore_fort(old)
		g.position_xz=old_at
		return false
	for id in hp_snapshot:
		if int(hp_snapshot[id])>0: g._fell(g.resources[id],false)
	if g._blocked(g.position_xz,g.position_xz,0.0,.38,"",false): c._reposition()
	c.undo_log.clear()
	c.redo_log.clear()
	return true

func read_layout(path := "") -> bool:
	if path=="": path=_path()
	for name in [path,path+".bak"]:
		var file:=FileAccess.open(name,FileAccess.READ)
		if file==null or file.get_length()>MAX_BYTES: continue
		var json:=JSON.new()
		var result:=json.parse(file.get_as_text())
		file.close()
		if result==OK and apply(json.data): return true
	return false

func write_layout(path := "") -> bool:
	if path=="": path=_path()
	var data:=capture()
	if not _valid(data): return false
	var content:=JSON.stringify(data)
	if content.to_utf8_buffer().size()>MAX_BYTES: return false
	var temp:=path+".tmp"
	var file:=FileAccess.open(temp,FileAccess.WRITE)
	if file==null: return false
	file.store_string(content)
	file.flush()
	var ok:=file.get_error()==OK
	file.close()
	if not ok: return false
	var backed:=FileAccess.file_exists(path)
	if backed:
		if FileAccess.file_exists(path+".bak") and DirAccess.remove_absolute(path+".bak")!=OK: return false
		if DirAccess.rename_absolute(path,path+".bak")!=OK: return false
	if DirAccess.rename_absolute(temp,path)!=OK:
		if backed: DirAccess.rename_absolute(path+".bak",path)
		return false
	return true
