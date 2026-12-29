extends "res://scenes/forge_fx_lines.gd"
## Short release silhouettes for the last two fusion steps. These strokes
## share the muzzle's lifetime and never trace a second damage path.
const FUSIONS = preload("res://scenes/fusion_recipes.gd")

# Resolve the recipe tree once for all batteries, not for every bolt.
static var _tiers := {}

static func _launch_tier(id: int) -> int:
	if not _tiers.has(id): _tiers[id] = FUSIONS.chain(id).size()
	return _tiers[id]

func _launch_crest(c: Dictionary,t: float,across: Vector3) -> void:
	var id: int = c.id
	var d: Vector3 = c.d
	var p: Vector3 = c.p
	var tone: Color = c.tone
	var high: bool = c.tier==4
	var fade := 1.-smoothstep(.4,1.,t)
	var u := 1.-(1.-t)*(1.-t)
	var radius := (.22+.83*u)*(1.28 if high else 1.)
	var center := p+d*(.14+.68*u)
	var spokes := 6 if high else 4
	match id:
		17,27,32,35,37,41,47,50,57,91,95:
			# Curved tongues peel away from the core; the trailing embers
			# carry momentum upward after the muzzle flash contracts.
			for i in spokes:
				var ray := across.rotated(d,TAU*i/spokes+u*1.54)
				var root := center+ray*radius*.48
				var tip := center+ray.rotated(d,.48)*radius+d*(.5+i%2*.37)*u+UP*t*t*.7
				_streak(root,tip,.34,EMBER,fade)
				_rod(root,tip,.138*fade,GOLD,Shape.CONE)
		19,24,31,46,48,61,87:
			# Forked, staggered leaders converge at the weapon's throat.
			for i in (4 if high else 3):
				var ray := across.rotated(d,TAU*i/(4 if high else 3)+.5*u)
				var knee := center+ray*radius*.64
				var elbow := knee+ray.rotated(d,1.57)*radius*.33-d*.28
				var end := center+ray*radius*1.38+d*.13
				_streak(center,knee,.16,tone,fade)
				_streak(knee,elbow,.13,PEARL,fade)
				_streak(elbow,end,.16,tone,fade)
		23,28,33,36,40,42,43,49,64,88:
			# A hollow spray of droplets, with a different fall for each
			# stream. Its open middle keeps the projectile legible.
			for i in spokes:
				var ray := across.rotated(d,TAU*i/spokes+.27)
				var tip := center+ray*radius*(.78+.29*(i%2))+d*t*(1.+i%3*.42)-UP*1.36*t*t
				_streak(center+ray*.31,tip,.12,tone,fade)
				_orb(tip,(.18+.074*(i%2))*fade,tone.lerp(PEARL,.32))
		55,56,62,90,92,94:
			for i in 6:
				var ray := across.rotated(d,TAU*i/6.+u*.36)
				var a := center+ray*.38*radius
				var b := center+ray*radius*(1.14 if i%2 else .91)+d*.52*u
				_rod(a,b,.19*fade,tone,Shape.GEM)
				_streak(a,b,.096,PEARL,fade)
		_:
			# Two interlocking arcs break apart on a fourth-tier release.
			_runes(center,radius,tone,fade,u*1.14,d)
			for i in spokes:
				var ray := across.rotated(d,TAU*i/spokes-u*1.14)
				var a := center+ray*radius
				var b := center+ray.rotated(d,.66)*radius
				_streak(a,b,.135,tone,fade)
				if high: _streak(a,a+ray*.48*u,.132,PEARL,fade)
