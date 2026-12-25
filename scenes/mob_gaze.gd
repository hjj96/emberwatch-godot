extends RefCounted
## Model-space XY, independent of frame rate. A glance holds between short
## saccades. No global RNG calls and no timers that outlive their owners.
static func offset(now: float, seed_value: float, attention: Vector2, focused: bool) -> Vector2:
	var phase := fposmod(seed_value * .618033989,1.0)
	var time := now * (.88 + phase*.34) + phase * 13.0
	var beat := floorf(time)
	var scan := Vector2(sin(beat*2.39+phase*TAU),sin(beat*1.67+phase*8.6))
	var next := Vector2(sin((beat+1)*2.39+phase*TAU),sin((beat+1)*1.67+phase*8.6))
	scan = scan.lerp(next,smoothstep(.82,.99,time-beat))
	scan += Vector2(sin(time*4.22),cos(time*3.13))*.074
	var sway := scan * (Vector2(.065,.055) if focused else Vector2(.85,.58))
	return (attention + sway).limit_length(1.0)
