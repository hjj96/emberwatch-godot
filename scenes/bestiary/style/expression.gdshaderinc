// XY steers, Z blinks and W concentrates. A small lift on the side
// leading a glance keeps the two brows from mirroring every beat.
instance uniform vec4 expression : instance_index(0) = vec4(0.);

float brow_lift(vec4 intent, float side, float across) {
	float follow = intent.y*.138 + side*intent.x*.188*(1.-intent.z);
	float press = (.236+.201*across)*intent.w;
	return follow-press-.229*intent.z;
}

// Local metres on the rigid raider. A short intake of breath drops
// the lower lip and both tusks together. The ear turns about its root.
float jaw_lift(vec4 intent) {
	return .013*intent.w + .017*min(intent.w,0.) - .003*intent.y;
}

float ear_lift(vec4 intent, float x) {
	float raised = max(0.,-sign(x)*intent.x);
	float hinge = smoothstep(.271,.592,abs(x));
	return hinge*(.038*raised-.016*intent.w-.021*intent.z);
}
