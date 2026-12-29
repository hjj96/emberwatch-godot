extends "res://scenes/forest/conifer.gd"
## Old Scots pines on exposed shoulders. Long bare elbows, shelf-like
## crowns and visible sky between the fans. Same needle brush as the firs.
# Fork height, bud height, horizontal reach, fan radius, bearing.
const FANS:=[
	[.383,.513,.76,.541,.10], [.476,.608,.655,.52,2.51],
	[.524,.65,.655,.606,4.59], [.61,.709,.636,.672,.94],
	[.64,.745,.68,.622,3.21], [.68,.793,.57,.672,5.75],
	[.732,.83,.47,.649,1.71], [.785,.861,.362,.67,3.995],
	[.819,.88,.137,.663,.44],
]

func build(bounds:Vector2,key:int) -> ArrayMesh:
	soil=bounds.x
	configure(bounds.y,clampf(bounds.y*.302,1.29,1.65),Form.CROOKED,key)
	trunk(.223)
	var offset:=rng.randf()*TAU
	for i in FANS.size():
		var fan:Array=FANS[i]
		var side:=ray(float(fan[4])+offset)
		var fork:=spine(fan[0])
		var bud:=spine(fan[1])+side*crown*float(fan[2])
		var arm:=fork.lerp(bud,.67)-Vector3.UP*.152
		var bark:=Color("#ab673e")
		limb(fork,arm,.108,.073,bark)
		limb(arm,bud,.074,.04,bark)
		var spread:float=crown*fan[3]
		var hue:=Color("#295b4d").lerp(Color("#759e58"),float(i)/(FANS.size()-1))
		for j in 5:
			var d:=ray(offset+float(i)*.78+j*TAU/5.+rng.randf_range(-.194,.194))
			var r:=spread*rng.randf_range(.659,1.108)
			var anchor:=bud+Vector3.UP*rng.randf_range(-.09,.075)
			var tip:=Vector3.UP*minf(height*.98-anchor.y,.26+.36*r)+side*.127
			if i==FANS.size()-1:tip=spine(1.)-anchor
			_spray(anchor,tip,d,r,1.244*spread,hue*rng.randf_range(.883,1.124),j==1 and i%3==0)
			# A crest on the upwind side breaks up the flat edge of the fan.
			if j==2 or j==3:
				var start:=anchor.lerp(anchor+tip,.397)+side*.098
				_spray(start,tip*.566,d,r*.713,spread*.856,hue*1.1,false)
	fit_height(bounds.x,bounds.y)
	return finish()
