// Both rigid eyes and brows address the same RGBA row of expressions.
uniform sampler2D face_row : filter_nearest, repeat_disable;
uniform bool in_crowd = false;

vec4 read_face(int id) {
	if (!in_crowd) { return expression; }
	vec4 intent = texelFetch(face_row,ivec2(id,0),0);
	intent.xyw = (intent.xyw*255.-128.)/127.;
	return intent;
}
