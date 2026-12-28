extends RefCounted
const SMITH = preload("res://scenes/hero/smith.gd")
const STEEL = preload("res://scenes/hero/forged_steel.gdshader")
const T = preload("res://scenes/hero/techniques.gd")
static var _models:Dictionary={}
var slots:Array[Node3D]=[]
var metal:=ShaderMaterial.new()
var axe:Node3D
var wrist:Node3D
var equipped:=0
var hidden:=false

func fit(parts:Dictionary,axe_mesh:Node3D) -> void:
	wrist=parts.HandR[0]
	axe=axe_mesh
	metal.shader=STEEL
	metal.set_shader_parameter("grain",preload("res://assets/meadow/brush-field.png"))
	if _models.is_empty():
		for id in range(1,T.NAMES.size()): _models[id]=SMITH.new().make(id)
		_models[-1]=SMITH.new().cuff()
	slots.append(axe)
	for id in range(1,T.NAMES.size()):
		var blade:=_attach(wrist,id,["","Blade","Spear","Maul"][id])
		blade.position=Vector3(0,.008,.072)
		blade.hide()
		slots.append(blade)
	_attach(wrist,-1,"CuffR")
	_attach(parts.HandL[0],-1,"CuffL")

func _attach(parent:Node3D,id:int,label:String) -> MeshInstance3D:
	var piece:=MeshInstance3D.new()
	piece.name=label
	piece.material_override=metal
	piece.mesh=_models[id]
	parent.add_child(piece)
	return piece

func equip(id:int) -> void:
	equipped=id
	for i in slots.size(): slots[i].visible=i==id and not hidden

func follow(game:Node3D) -> void:
	var conceal:bool=game.rune_hammer.equipped or not game.field_stones.windup.is_empty()
	if conceal!=hidden or slots[equipped].visible==conceal or (equipped!=T.AXE and axe.visible):
		hidden=conceal
		equip(equipped)
	if equipped==T.AXE or hidden: return
	var m:RefCounted=game.hero_motion
	var gap:=absf(float(game.now)-float(m.strike_contact))
	var power:=1.-smoothstep(.035,.22,gap)
	var age:float=game.now-game.hero_kit.switched_at
	power=maxf(power,.77*sin(PI*clampf(age/.34,0.,1.)))
	if game.hero_kit.charged_until>=game.now: power+=.44
	metal.set_shader_parameter("charge",power)
