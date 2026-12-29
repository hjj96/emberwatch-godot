extends SceneTree
## Запускать дважды, с --headless и с окном. Чтение графических буферов,
## пауза при падении дерева и обзор двух игроков проверяются с окном.
const Trees=preload("res://scenes/forest/trees.gd")
const Timber=preload("res://scenes/forest/timber.gd")
const MAIN=preload("res://scenes/main_mode.gd")
var errors:=0
var graphical:=false
var g:Node3D
var cases:Dictionary={}

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,why:String) -> void:
	if ok:return
	errors+=1
	push_error(why)

func source_boxes() -> Dictionary:
	# Read the untouched glTF once. Compare to the same bounds Scenery
	# used for projectile hits before the visual replacement.
	var source:Node3D=load(g.terrain.scene_file_path).instantiate()
	var boxes:Dictionary={}
	for holder:Node3D in source.find_children("Gather_*","Node3D",true,false):
		for part:MeshInstance3D in holder.find_children("*","MeshInstance3D",true,false):
			if part.mesh and part.mesh.get_aabb().size.y>2.:
				boxes[String(holder.name).trim_prefix("Gather_")]=part.mesh.get_aabb()
	for marker:MeshInstance3D in source.find_children("NativeBatch_*","MeshInstance3D",true,false):
		boxes[String(marker.name)]=marker.mesh.get_aabb()
	boxes[g.raid_forest.STEMS]=boxes["tree-0"]
	source.free()
	return boxes

func inspect() -> void:
	var total:=0
	var seen:Dictionary={}
	var original:=source_boxes()
	for id in g.resources:
		var row:Dictionary=g.resources[id]
		if row.type!="tree":continue
		total+=1
		var art:Node3D=g.meshes.get(id)
		var pieces:=0
		var floor_y:float=g.ground(Vector2(row.x,row.z))
		var top:=floor_y
		if art:
			var family:="birch" if Trees.BIRCHES.has(id) else "pine" if id in Trees.PINES else "spruce"
			cases.get_or_add(family,id)
			for part:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
				if not part.has_meta("spruce_wind"):continue
				seen[part.mesh]=true
				pieces+=1
				var old:AABB=original[id]
				top=maxf(top,(part.global_transform*old).end.y)
				check(part.material_override.shader==Trees.WIND,"Материал дерева "+id)
		var slot:Dictionary=g.data.slots.get(id,{})
		for bit in slot.get("parts",[]):
			var node:MultiMeshInstance3D=g.batches[bit[0]]
			var batch:=node.multimesh
			var pose:Transform3D=g._matrix(g.batch_matrices[bit[0]],int(bit[1])*16)
			var source:AABB=original[bit[0]]
			top=maxf(top,(node.global_transform*pose*source).end.y)
			var family:="grove" if bit[0]==g.raid_forest.STEMS else "ridge" if batch.mesh.get_aabb().position.y<-.4 else "middle"
			cases.get_or_add(family,id)
			pieces+=1
			seen[batch.mesh]=true
			if not graphical:continue
			check(batch.get_instance_custom_data(bit[1]).a>.93,"Нет ветра "+id)
			check(batch.get_instance_transform(bit[1]).is_equal_approx(pose),"Сдвиг "+id)
			check_cell(node,bit[1],pose)
		check(pieces>0 and row.hit_height>2.,"Утрачен силуэт "+id)
		check(absf(row.hit_height-(top-floor_y))<.00001,"Изменена высота попадания "+id)
	# The outer ridge is outside the new 104 m playfield.
	check(cases.has_all(["birch","pine","spruce","middle","grove"]),"Нет представителя одной из групп леса")
	for mesh:ArrayMesh in seen:
		var fmt:int=mesh.surface_get_format(0)
		var attributes:=Mesh.ARRAY_FORMAT_COLOR|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2
		check((fmt&attributes)==attributes,"Утрачена окраска или разметка гибкости")
		check(mesh.get_surface_count()==1,"Лишние поверхности в модели")
	print("FOREST ",MAIN.MAP_ID," trees=",total," meshes=",seen.size()," families=",cases)

func check_cell(node:MultiMeshInstance3D,index:int,pose:Transform3D) -> void:
	if not node.has_meta(Trees.Cells.SLOTS):return
	var links:Dictionary=node.get_meta(Trees.Cells.SLOTS)
	check(links.has(index) and node.multimesh.visible_instance_count==0,"Двойная отрисовка леса")
	var link:Array=links[index]
	var mm:MultiMesh=link[0]
	check(mm.get_instance_color(link[1]).is_equal_approx(Color.WHITE),"Затемнение коры в OpenGL")
	var drawn:=mm.get_instance_transform(link[1])
	check(drawn.basis.is_equal_approx(pose.basis) and (pose.basis.y.is_zero_approx() or
			drawn.origin.is_equal_approx(pose.origin)),"Потерян срез при обновлении участка")

func cycle(id:String) -> void:
	var row:Dictionary=g.resources[id]
	var slot:Dictionary=g.data.slots.get(id,{})
	var at:=Vector2(row.x,row.z)
	var ceiling:float=row.hit_height
	var original:int=row.hp
	var timber:Timber=g.raid_forest.timber
	g.now+=2.
	g.position_xz=at+Vector2(1.7,.3)
	g.scenery.hit(row,"hero")
	if graphical and row.hp>0:
		var mat:ShaderMaterial=g.arcade_horde.lighting.landscape.trees[0]
		var hit:Vector4=mat.get_shader_parameter("cut_b" if timber._next_hit==0 else "cut_a")
		check(Vector2(hit.x,hit.y).is_equal_approx(at),"Удар мимо дерева "+id)
	for i in original-1:g.scenery.hit(row,"hero")
	check(row.hp==0,"Прочность после последнего удара "+id)
	if graphical:
		check(timber.falling.has(id),"Нет падения "+id)
		var pivot:Node3D=timber.falling[id].pivot
		var count:int=slot.get("parts",[]).size()
		check(pivot.get_child_count()==maxi(1,count)+1,"Потеряны части при падении "+id)
		for piece:MultiMeshInstance3D in pivot.get_children():
			check(piece.material_override.shader==Trees.WIND and piece.multimesh.use_colors,
					"Изменение материала при рубке "+id)
		for part in slot.get("parts",[]):
			check_cell(g.batches[part[0]],part[1],Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
		if slot.has("stump"):
			var bit:Array=slot.stump
			var node:MultiMeshInstance3D=g.batches[bit[0]]
			check(node.multimesh.get_instance_transform(bit[1]).is_equal_approx(g._matrix(bit[2],0)),"Пень "+id)
		g.now+=.42
		g.raid_forest.renew()
		var rest:=pivot.transform
		check(rest.basis.y.y<.99,"Поворот ствола "+id)
		await process_frame
		await process_frame
		check(rest.is_equal_approx(pivot.transform),"Ствол двигается на паузе "+id)
		g.now+=.31
		g.raid_forest.renew()
		check(timber.falling[id].landed,"Крона не достигла земли "+id)
		g.now+=.54
		g.raid_forest.renew()
		check(timber.falling.is_empty(),"Осталась копия дерева "+id)
	row.hp=original
	g.raid_forest.depleted_at.erase(id)
	g._restore_resource(id)
	check(row.hit_height==ceiling,"Изменилась высота для снарядов "+id)
	if not graphical:return
	for bit in slot.get("parts",[]):
		var expected:Transform3D=g._matrix(g.batch_matrices[bit[0]],int(bit[1])*16)
		check_cell(g.batches[bit[0]],bit[1],expected)
	if slot.has("stump"):
		var bit:Array=slot.stump
		var mm:MultiMesh=g.batches[bit[0]].multimesh
		check(mm.get_instance_transform(bit[1]).basis.y.is_zero_approx(),"Остался пень "+id)
	else:
		check(g.meshes[id].visible,"Не вернулось дерево "+id)

func sight_lines() -> void:
	g.crew.set_local(true)
	g.now=36.
	g.arcade_horde.lighting.sample(g)
	var mats:Array=g.arcade_horde.lighting.landscape.trees
	for mat:ShaderMaterial in mats:
		var first:Vector4=mat.get_shader_parameter("first_hero")
		var second:Vector4=mat.get_shader_parameter("second_hero")
		check(first.w>0. and second.w>0.,"Пропал обзор в совместной игре")
		check(mat.get_shader_parameter("scene_clock")==g.now,"Отдельные часы у ветра")
	g.crew.set_local(false)
	g.arcade_horde.lighting.sample(g)
	for mat:ShaderMaterial in mats:
		check(mat.get_shader_parameter("second_hero")==Vector4.ZERO,"Обзор отсоединённого игрока")

func run() -> void:
	graphical=DisplayServer.get_name()!="headless"
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g=fort.session
	g.updating=false
	g.set_physics_process(false)
	await process_frame
	inspect()
	if graphical:sight_lines()
	for id in cases.values():await cycle(id)
	fort.queue_free()
	for i in 3:await process_frame
	print("FOREST graphical=",graphical," errors=",errors)
	quit(1 if errors else 0)
