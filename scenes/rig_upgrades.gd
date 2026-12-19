extends Node
## Committed choices, scoped to the one reachable rig. Economy and
## combat tooltips are derived from the same v430 balance fixture.
var b: Node3D
var g: Node3D
var config: Dictionary

func setup(builder: Node3D,game: Node3D) -> void:
	b=builder
	g=game
	config=JSON.parse_string(FileAccess.get_file_as_string("res://data/artillery-v430.json")).balance

func profile(kind: String,path := "") -> Dictionary:
	return config[kind].get(path,config[kind].base)

func _reason(row: Dictionary,info: Dictionary) -> String:
	if g.siege.phase!="prep": return "Улучшай орудия между волнами"
	if row.get("branch","")!="": return "У этого орудия уже выбрана ветка"
	if g.progress.camp_level<int(info.camp): return "Сначала нужен костёр уровня %d (P)"%int(info.camp)
	if not b._affords(info.cost): return "Не хватает материалов в сундуке"
	if g.siege.wave>=4 and g.progress.coins<int(info.late): return "Не хватает монет"
	return ""

func set_visual(row: Dictionary) -> void:
	for path in ["power","control"]:
		var part: Node3D=row.node.find_child("Upgrade_"+path+"*",true,false)
		if is_instance_valid(part): part.visible=path==row.get("branch","")

func buy(path: String) -> bool:
	if path not in ["power","control"]: return false
	var row: Dictionary=b._serviceable("bolt")
	if row.is_empty():
		g._say("Подойди к орудию на его уровне")
		return false
	var info := profile(row.type,path)
	var why:=_reason(row,info)
	if why!="":
		g._say(why)
		return false
	var detail: Node3D=row.node.find_child("Upgrade_"+path+"*",true,false)
	if not is_instance_valid(detail): return false
	var coins:=int(info.late) if g.siege.wave>=4 else 0
	b._apply_cost(info.cost)
	g.progress.coins-=coins
	row.branch=path
	set_visual(row)
	g._say("%s: %s"%[info.name,info.description])
	g.events.append({"kind":"rigUpgrade","item":row.type,"target":row.id,"branch":path,"cost":info.cost,"coins":coins})
	return true

func label(row: Dictionary) -> String:
	if row.is_empty(): return ""
	var path: String=row.get("branch","")
	if path!="":
		var chosen:=profile(row.type,path)
		return "%s  ·  %s"%[chosen.name,chosen.description]
	if g.siege.phase!="prep": return ""
	var text: Array[String]=[]
	for p in ["power","control"]:
		var info:=profile(row.type,p)
		var tail: String=" / %d монет"%int(info.late) if g.siege.wave>=4 else ""
		text.append("%s %s (%d дер. / %d кам. / %d оск.%s)"%["Z" if p=="power" else "X",info.name,int(info.cost.wood),int(info.cost.stone),int(info.cost.shard),tail])
	return "    ·    ".join(text)
