extends RefCounted
## One shared, opaque, indexed surface per bond and condition. No decals,
## per-brick scene nodes, runtime mesh surgery or calls to the gameplay RNG.
const PLATFORM = preload("res://scenes/forge_platform.gd")
const CUTTER = preload("res://scenes/stone_cut.gd")
const CUT = CUTTER.Cut
const JOINT = preload("res://scenes/barrier_joint.gd")
const BONDS := 3
const STAGES := 4
const LEVEL := &"masonry_stage"
const WALL_ROWS := [.0,.291,.56,.829,1.10,1.377,1.655]
static var _library: Array[Dictionary] = []
static var wreckage: Array[Dictionary] = []

static func stage(hp: int, capacity: int) -> int:
	var left := hp*10
	if left<=2*capacity: return 3
	if left<=5*capacity: return 2
	if left<=7*capacity: return 1
	return 0

static func wall(row: Dictionary) -> bool:
	return row.type=="wall" or row.type=="edge_wall"

static func bond(row: Dictionary) -> int:
	# Position stays fixed through upgrades and repairs. Adjacent two-metre
	# sections, including offsets from angled sockets, vary independently.
	return posmod(roundi(row.x*2.)+roundi(row.z*4.)+int(row.get("story",0)),BONDS)

static func _block(p: Vector3,h: Vector3,ink: Color,n: Vector3,seed: int) -> Dictionary:
	return {"center":p,"half":h,"normal":n,"color":ink,"seed":seed,"lost":false}

static func _wall_blocks(pattern: int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for row in WALL_ROWS.size()-1:
		var count := 3+row%2
		var left := -1.
		var bottom: float = -.035 if row==0 else WALL_ROWS[row]
		var top: float = WALL_ROWS[row+1]
		for i in count:
			var seed := 37*pattern+13*row+i*19
			var right := -1.+2.*(i+1)/count+sin(seed*1.42)*.103 if i<count-1 else 1.
			var depth := (.482 if row==0 else .36)+.014*sin(seed*.92)
			var half := Vector3((right-left)*.5-.005,(top-bottom)*.5-.004,depth)
			var p := Vector3((left+right)*.5,(bottom+top)*.5,.01*cos(seed))
			var ink := Color(PLATFORM.SLATE[(seed+row)%6]).darkened(.14 if row<=1 else .03)
			result.append(_block(p,half,ink,Vector3.BACK if seed%2 else Vector3.FORWARD,seed))
			left=right
	return result

static func _tower_blocks(pattern: int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for cell: Array in PLATFORM.blocks():
		var p: Vector3=cell[0]
		var seed := result.size()*7+pattern*11
		var n := Vector3(signf(p.x),0,0) if p.z==0. or (p.x!=0. and seed%2) else Vector3(0,0,signf(p.z))
		var h: Vector3=cell[1]
		# Shift the joints on the two wide courses. The bearing faces,
		# corner chamfers and sockets retain their exact outside profile.
		if p.y>.7 and h.x>.4:
			var shift:=Vector3(pattern-1,0,((pattern+1)%3)-1)*(.046 if p.y<1.5 else -.054)
			h-=shift*p.sign()
			p+=shift
		var color: Color=cell[2]
		if p.y>.34 and p.x*p.z!=0.:
			color=Color(PLATFORM.SLATE[(seed+result.size() / 4)%6])
		result.append(_block(p,h,color,n,seed))
	return result

# Each layout has a persistent fault line. Damage propagates out from it,
# preserving every intact neighbour and all the earlier breaks on repair.
static func _cut(b: Dictionary, pattern: int, level: int, is_wall: bool) -> int:
	if level==0: return CUT.WHOLE
	var p: Vector3=b.center
	if p.y<.34: return CUT.WHOLE
	if is_wall:
		var fault := (pattern-1)*.49+sin(p.y*5.+pattern)*.19
		var gap := absf(p.x-fault)
		# Clear the coping above a lost bearing stone too. Leave a broad
		# shoulder in the row below a breach, not isolated slivers in air.
		if level==3 and p.y>1.4 and (p.x*(pattern-1)>.31 or gap<.39): return CUT.GONE
		if gap<.34:
			if level==3 and p.y>1.05: return CUT.GONE
			if level>=2 and p.y>1.1: return CUT.STUMP
			return CUT.SPLIT if level>=2 or p.y>1.1 else CUT.NOTCHED
		if gap<.63 and level>=2:
			return CUT.SPLIT if b.seed%3!=0 or level==3 else CUT.NOTCHED
		if level==3: return CUT.SPLIT if b.seed%5==0 else CUT.NOTCHED
		if b.seed%5<level: return CUT.NOTCHED
	else:
		# Preserve the first bearing course and the four enamel seats.
		if p.y<.70 or (p.y>2.3 and p.x*p.z==0.): return CUT.WHOLE
		var corner := p.x*p.z!=0.
		var major := (p.x*p.z>0.)==(pattern==1) if pattern!=2 else p.z>0.
		if corner and major:
			if level==3 and p.y>2.3: return CUT.GONE
			if level>=2 and p.y>1.2: return CUT.STUMP
			return CUT.SPLIT if p.y>1.25 or level>1 else CUT.NOTCHED
		if not corner: return CUT.STUMP if level==3 else CUT.SPLIT
		if level==3: return CUT.SPLIT if p.y<2.3 else CUT.NOTCHED
		if level==2 or (b.seed+int(p.y*3))%3==0: return CUT.NOTCHED
	return CUT.WHOLE

static func _coping(tool: SurfaceTool, pattern: int, level: int, chunks: Array) -> void:
	var fault := (pattern-1)*.49
	var gap := [0.,.04,.17,.37][level] as float
	for side: int in [-1,1]:
		var start := fault+side*gap
		var width := (1.-side*start)*.5
		if width<.12: continue
		var x := start+side*width
		var sag := .009*level*level if level>1 else 0.
		var beam := Vector3(x,1.732-sag,0.)
		var half := Vector3(width-.003,.084,.395)
		var wood := Color("8c4a29") if side>0 else Color("a05c31")
		PLATFORM._beam(tool,beam,half*2,wood,.018)
		# A torn, layered end on each side of the cap.
		if level>0:
			for i in 3:
				var span := gap*(.35+.33*sin(i*1.9+side*.58))
				var splinter := Vector3(start-side*span*.46,beam.y-.031+.014*(i%2),(i-1)*.252)
				PLATFORM._beam(tool,splinter,Vector3(span+.03,.096,.153),wood.lightened(.12*i),.009)
		chunks.append(_block(beam,half,wood,Vector3.BACK,pattern))
		var band := side*.72
		if absf(band-x)>width-.07: continue
		PLATFORM._beam(tool,Vector3(band,1.791-sag,0),Vector3(.142,.102,.88),PLATFORM.IRON)
		for sign_z: int in [-1,1]:
			PLATFORM._beam(tool,Vector3(band,1.692-sag,.417*sign_z),Vector3(.136,.24,.05),PLATFORM.IRON)
			PLATFORM._beam(tool,Vector3(band,1.685-sag,.445*sign_z),Vector3(.055,.055,.023),PLATFORM.BRASS,.006)

# The retained and ejected halves must account for the original volume
# only once, even if a later hit dislodges the surviving tooth.
static func _half(b: Dictionary, retained: bool) -> Dictionary:
	var piece := b.duplicate()
	var along := Vector3.RIGHT if b.normal.x==0. else Vector3.FORWARD
	var distance := absf(along.dot(b.half))*.5
	var left: bool = (b.seed%2==0)==retained
	piece.center+=along*(-distance if left else distance)
	piece.half-=along.abs()*distance
	return piece

static func _bake(blocks: Array[Dictionary], is_wall: bool, pattern: int, level: int) -> Dictionary:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var remaining := []
	var broken := []
	if is_wall:
		_coping(tool,pattern,level,remaining)
	else:
		# A narrow interior pier leaves space behind lost corner stones.
		PLATFORM._beam(tool,Vector3.UP*1.38,Vector3(.58,2.39,.58),Color("384356"))
		PLATFORM.seals(tool)
	for b: Dictionary in blocks:
		var cut := _cut(b,pattern,level,is_wall)
		var previous := _cut(b,pattern,maxi(0,level-1),is_wall)
		if cut>previous:
			var chip := b.duplicate()
			if cut==CUT.STUMP: chip=_half(b,false)
			elif previous==CUT.STUMP: chip=_half(b,true)
			chip.lost=cut==CUT.GONE or cut==CUT.STUMP
			broken.append(chip)
		if cut==CUT.GONE: continue
		remaining.append(_half(b,true) if cut==CUT.STUMP else b)
		if not is_wall and cut==CUT.WHOLE:
			PLATFORM._stone(tool,b.center,b.half,b.color)
		else:
			CUTTER.carve(tool,b,cut)
	tool.index()
	if not is_wall:
		tool.append_from(PLATFORM.deck_mesh(),0,Transform3D.IDENTITY)
	tool.set_material(PLATFORM.platform_mesh().surface_get_material(0))
	var mesh := tool.commit()
	if not is_wall: mesh.custom_aabb=PLATFORM.platform_mesh().get_aabb()
	return {"mesh":mesh,"remaining":remaining,"broken":broken}

static func prepare() -> void:
	if not _library.is_empty(): return
	PLATFORM.platform_mesh()
	for is_wall in [true,false]:
		for pattern in BONDS:
			var blocks := _wall_blocks(pattern) if is_wall else _tower_blocks(pattern)
			for level in STAGES:
				_library.append(_bake(blocks,is_wall,pattern,level))
	for i in 6:
		var p:=Vector3(0,.19,(i-2.5)*.32)
		var n:=Vector3.BACK.rotated(Vector3.UP,i*2.4)
		wreckage.append(_block(p,Vector3(.956,.078,.154),Color(PLATFORM.BOARDS[i]),n,i))
		var bracket:=Vector3(.6*n.x,.36,.6*n.z)
		wreckage.append(_block(bracket,Vector3(.16,.12,.28),PLATFORM.IRON,n,i))

static func layout(row: Dictionary, level: int) -> Dictionary:
	return _library[((0 if wall(row) else BONDS)+bond(row))*STAGES+level]

static func part(model: Node3D, row: Dictionary) -> MeshInstance3D:
	if not wall(row): return model.get_node_or_null("TimberPlatform")
	for piece: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if piece.mesh and piece.get_aabb().size.y>.01:
			return JOINT.body(piece)
	return null

static func install(model: Node3D, row: Dictionary) -> void:
	prepare()
	var body := part(model,row)
	if not body: return
	var level := stage(row.hp,row.max_hp)
	body.mesh=layout(row,level).mesh
	if row.type=="edge_wall": body.scale.z=1./JOINT.WALL_DEPTH
	model.set_meta(LEVEL,level)
