extends RefCounted
## A short additive performance over the existing walk, melee and root flight.
## Prepared once on the first visible contact; no extra per-enemy frame nodes.
const KEYS := [&"HandL",&"HandR",&"BodyPivot",&"HeadPivot",&"FootL",&"FootR",&"EyeL",&"EyeR",&"BrowL",&"BrowR"]
const END := .55
const GLINT := preload("res://scenes/orc_contact_rim.tres")

var joints:Array[Node3D]=[]
var before:Array[Transform3D]=[]
var rim:Array[MeshInstance3D]=[]
var strength:=1.0
var side:=1.0
var start:=-10.0
var variation:=0
var flash_at:=-10.0
var active:=false
var applied:=false
var lit:=false
var near_rim:=false

func bind(foe:Dictionary)->void:
	var head:Node3D=foe.parts.HeadPivot[0]
	for k in KEYS:
		var j:Node3D=foe.parts[k][0] if foe.parts.has(k) else head.find_child(String(k)+"*",true,false)
		joints.append(j)
		before.append(Transform3D.IDENTITY)
	# At most two existing draw surfaces. No unique shader/material, no model
	# duplication, no additional light, no overlays on uninvolved actors.
	for pivot:Node3D in [foe.parts.BodyPivot[0],head]:
		var best:MeshInstance3D=null
		var vol:=-1.0
		for child in pivot.get_children():
			if child is MeshInstance3D and child.mesh and child.material_overlay==null:
				var v:float=child.get_aabb().get_volume()
				if v>vol:
					vol=v
					best=child
		if best: rim.append(best)
	variation=int(foe.march_id)%3

func begin(time:float,energy:float,direction:float,heavy:bool,close:bool)->void:
	unapply()
	start=time
	strength=clampf(.50+energy*.50+(.18 if heavy else 0.0),.5,1.18)
	side=signf(direction) if absf(direction)>.17 else -1.0 if variation==1 else 1.0
	active=true
	near_rim=close
	if close and time-flash_at>.45: flash_at=time

func set_rim(on:bool)->void:
	if lit==on: return
	lit=on
	for mesh in rim: mesh.material_overlay=GLINT if on else null

func unapply()->void:
	if not applied: return
	for i in joints.size():
		if joints[i]!=null: joints[i].transform=before[i]
	applied=false

func limb(i:int,offset:Vector3,angle:Vector3)->void:
	var j:=joints[i]
	if not j: return
	j.position+=offset
	j.rotation+=angle

func sample(time:float, falling:=false)->void:
	if not active: return
	var t:=maxf(time-start,0)
	unapply()
	set_rim(near_rim and time-flash_at<.074)
	if t>=END:
		active=false
		set_rim(false)
		return
	for i in joints.size():
		if joints[i]!=null: before[i]=joints[i].transform
	applied=true
	# The force arrives before the wrists and head settle. Free palm guards
	# the cheek; weapon hand flies wide, follows through and is reeled in.
	var slam:float=(.38+.62*smoothstep(0,.068,t))*(1-smoothstep(.087,.25,t))*strength
	var trail:float=smoothstep(.025,.115,t)*(1-smoothstep(.15,.32,t))*strength
	var catch:float=smoothstep(.14,.28,t)*(1-smoothstep(.29,.50,t))*strength
	var shake:float=sin((t-.24)*33)*smoothstep(.21,.30,t)*(1-smoothstep(.32,.54,t))*strength
	var roll:float=side*(.68+variation*.08)
	limb(0,Vector3(-.25*slam+.09*catch,.42*slam+.13*catch,.30*slam),Vector3(-.86*slam+.32*catch,.23*roll*trail,-.58*slam+.18*shake))
	limb(1,Vector3(-.23*trail+.15*catch,.35*trail-.12*catch,-.36*slam+.20*catch),Vector3(.89*trail-.55*catch,-.55*roll*trail,.64*slam-.32*catch))
	limb(2,Vector3(.11*roll*slam,-.12*slam+.04*catch,-.13*slam),Vector3(-.30*slam+.18*catch,.43*roll*slam-.21*roll*catch,.18*roll*slam))
	limb(3,Vector3(-.045*roll*trail,.045*catch,-.085*trail),Vector3(-.31*trail+.23*catch,.23*roll*trail+.29*shake,-.20*roll*trail+.13*shake))
	var step:=smoothstep(.058,.17,t)*(1-smoothstep(.22,.37,t))*strength
	for k in 2:
		var across:float=1.0 if k==0 else -1.0
		var up_foot:bool=(across*side)>0
		limb(4+k,Vector3(across*(.065 if up_foot else .022)*step,(.17 if up_foot else 0.0)*step,(-.22 if up_foot else .07)*step),Vector3((-.33 if up_foot else .12)*step,0,across*.13*step))
	for k in 2:
		# Live eyes close at the lid. Keep the physical squash only for
		# the death pose, which no longer receives gaze samples.
		var age:=maxf(0,t-(.012 if k==1 else 0.0))
		var close:= (.38+.62*smoothstep(0,.040,age))*(1.0 if falling else 1.0-smoothstep(.11,.23,age))
		var e:=joints[6+k]
		if e and falling: e.scale*=Vector3(1+.065*close,1-.89*close,1)
		if not falling: close*=.36
		limb(8+k,Vector3(0,-.071*close,0),Vector3(0,0,(.19 if k==0 else -.19)*close))
