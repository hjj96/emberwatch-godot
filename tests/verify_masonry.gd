extends SceneTree
## Godot 4.8 --headless --path . --script res://tests/verify_masonry.gd
const STONE = preload("res://scenes/masonry.gd")
const FX = preload("res://scenes/masonry_debris.gd")
var errors := 0

class Site extends Node3D:
	var now := 0.
	var cam := Camera3D.new()
	func ground(at: Vector2) -> float: return .02*at.x

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		errors+=1
		push_error(detail)

func thresholds() -> void:
	for total: int in [140,146,220,230]:
		for hp in range(1,total+1):
			var loss := (total-hp)*100
			var stage := int(loss>=total*30)+int(loss>=total*50)+int(loss>=total*80)
			check(STONE.stage(hp,total)==stage,"Boundary %d/%d"%[hp,total])

func courses() -> void:
	STONE.prepare()
	var signatures := {}
	for kind in ["wall","turret"]:
		for pattern in STONE.BONDS:
			var row := {"type":kind,"x":pattern*.5,"z":0.}
			var source: Dictionary=STONE.layout(row,0)
			for level in STONE.STAGES:
				var current: Dictionary=STONE.layout(row,level)
				var mesh: ArrayMesh=current.mesh
				var tag := "%s bond %d / %d"%[kind,pattern,level]
				check(mesh.get_surface_count()==1 and mesh.surface_get_material(0) is StandardMaterial3D,tag+" opaque batch")
				var data := mesh.surface_get_arrays(0)
				var points: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
				var ix: PackedInt32Array=data[Mesh.ARRAY_INDEX]
				# Check actual indexed geometry, not materials or the culling box.
				var coords := PackedVector3Array()
				for i in ix: coords.append(points[i])
				var key := hash(coords)
				check(not signatures.has(key),tag+" duplicate geometry")
				signatures[key]=true
				check(ix.size()<12000,tag+" exceeded triangle budget")
				var bottom := INF
				var top := -INF
				for p in coords:
					bottom=minf(bottom,p.y)
					top=maxf(top,p.y)
				check(bottom<0. and top>(1.6 if kind=="wall" else 2.97),tag+" missing stone or crown")
				check(current.broken.is_empty()==(level==0),tag+" lost fragments")
				if level==3: check(current.remaining.size()<source.remaining.size(),tag+" no missing blocks")
				check(STONE.layout(row,level).mesh==mesh,tag+" repeated bake")
			check(STONE.layout(row,0).mesh==source.mesh,"original mesh not reusable")
	check(signatures.size()==24,"did not exercise all layouts")

func volley() -> void:
	var site := Site.new()
	root.add_child(site)
	site.add_child(site.cam)
	var debris := FX.new()
	site.add_child(debris)
	debris.setup(site)
	for i in 64:
		var frame := Transform3D(Basis.IDENTITY,Vector3(i%8,0,i/8))
		var row := {"type":"wall" if i<56 else "cannon","x":i,"z":0.}
		for stage in [1,2,3]: debris.burst(frame,STONE.layout(row,stage).broken,false)
	debris._process(0.)
	check(debris.dust.visible_instance_count>=64 and debris.dust.visible_instance_count<=FX.MAX_DUST,"unfair dust allocation")
	check(debris.stones.visible_instance_count>=64 and debris.stones.visible_instance_count<=FX.MAX_STONES,"chip budget")
	var origin_count := {}
	for i in debris.stones.visible_instance_count: origin_count[debris._rocks[i].from]=true
	check(origin_count.size()>=64,"missing coverage")
	for i in 64:
		var frame := Transform3D(Basis.IDENTITY,Vector3(i%8,0,i/8))
		debris.burst(frame,STONE.layout({"type":"wall","x":i,"z":0.},0).remaining,true)
	for tick in [0.,.12,.44,.78,1.2,3.]:
		site.now=tick
		debris._process(0.)
		check(debris.stones.visible_instance_count<=FX.MAX_STONES and debris.dust.visible_instance_count<=FX.MAX_DUST,"collapse overflow")
	check(not debris.is_processing() and debris.stones.visible_instance_count==0 and debris.dust.visible_instance_count==0,"pooled debris not reclaimed")
	site.free()

func run() -> void:
	thresholds()
	courses()
	volley()
	print("MASONRY layouts=24 sites=64 errors=",errors)
	quit(int(errors>0))
