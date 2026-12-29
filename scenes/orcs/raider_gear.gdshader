shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://scenes/bestiary/style/gouache.gdshaderinc"
#include "res://scenes/bestiary/style/expression.gdshaderinc"
#include "res://scenes/bestiary/style/batch.gdshaderinc"

varying vec3 local;
varying float kind;
varying float weight;

void vertex() {
	local=VERTEX;
	kind=UV.x;
	weight=UV.y;
	if (UV2.x>6.5) {
		vec4 intent = read_face(INSTANCE_ID);
		VERTEX.y += UV2.x<7.5 ? jaw_lift(intent) : ear_lift(intent,-.487);
	}
	// Follow the moving joint. This also keeps cloth still on pause, in an
	// inspection pose and after a fall, without an extra timer on each body.
	if (weight>0.) {
		vec3 up=normalize(MODEL_MATRIX[1].xyz);
		vec3 side=normalize(MODEL_MATRIX[0].xyz);
		vec3 front=normalize(MODEL_MATRIX[2].xyz);
		float step=dot(MODEL_MATRIX[3].xz,vec2(2.87,3.54))+.7*weight;
		float free_end=weight*weight;
		VERTEX.x+=(.047*sin(step)-.32*side.y)*free_end;
		VERTEX.z+=(.034*cos(step)-.22*front.y)*free_end;
		VERTEX.y+=.027*sin(step+local.x*2.7)*free_end*up.y;
	}
}

// Panel and crest are carried by the mesh, so the entire cast shares
// one equipment material. Panel values follow RaiderMesh.ClothPanel.
void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n,VIEW)<0.) { n = -n; }
	NORMAL = n;
	vec3 normal = (INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	vec3 direction = (INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz;
	vec3 dye = COLOR.rgb;
	vec3 p = local;
	vec3 at = local*2.;
	int panel = int(round(UV2.x));
	int crest = int(round(UV2.y));
	int finish = LEATHER;
	int pattern = 0;
	float exposure = .985;
	float aa = clamp(length(fwidth(p))*.47,.002,.058);
	if (kind>.5 && kind<1.5) { finish = dye.r>dye.b+.164 ? BRASS : IRON; }
	if (kind>1.5 && kind<2.5) { finish = PELT; }
	if (kind>2.5 && kind<3.5) { finish = IVORY; }
	if (kind>3.5 && kind<4.5) { finish = WOOL; }
	if (kind>4.5 && kind<5.5) { finish = GLASS; }
	if (kind>5.5) { finish = SLATE; }

	if (panel==1) {
		at = (p-vec3(0.,.156,0.))/vec3(.65,.304,.517);
		pattern = crest;
		exposure -= .604*smoothstep(.15,.43,p.y);
		exposure -= .324*stroke(p.y+.142,.008,.072);
	} else if (panel==2) {
		float side = crest==87 || crest==92 ? -1. : 1.;
		vec2 q = p.xy/vec2(.658,.545)-vec2(0.,.064);
		float edge = dot(q,vec2(-.646*side,.763))-.165;
		float lengthwise = dot(q,vec2(.763*side,.646))+p.z*.34;
		float hem = stroke(abs(edge)-.106,.011,aa*1.6);
		float thread = 1.-smoothstep(.257,.291+aa*3.,abs(fract(lengthwise*9.)-.5));
		float stud = 1.-smoothstep(.031,.153,length(vec2(abs(p.x)-.24,p.y-.295)));
		dye *= 1.-.33*smoothstep(.091,.142,abs(edge));
		dye += vec3(.34,.211,.116)*hem*thread;
		exposure -= .37*stud;
	} else if (panel==3) {
		at = (p-vec3(0.,.335,0.))/vec3(.498,.23,.49);
		pattern = finish==PELT ? 3 : 0;
		exposure -= .372*smoothstep(.348,.522,p.y);
	} else if (panel==4) {
		at = p/vec3(.667,.431,.719);
		pattern = crest;
		exposure -= .386*smoothstep(.04,.39,p.y);
	} else if (panel==5) {
		at = (p-vec3(0.,.23,0.))/vec3(.446,.276,.419);
		if (finish==PELT && abs(p.x)<.294) { pattern = 3; }
		if (finish==IRON) { pattern = 6; }
		if (finish==WOOL) { pattern = 4; }
		if (finish==LEATHER) { pattern = 5; }
		exposure -= .383*stroke(p.y-.116,.005,.054);
	} else if (panel==6) {
		at = (vec3(abs(p.x),p.y,p.z)-vec3(.48,.341,0.))/vec3(.27,.192,.326);
		pattern = 6;
	} else if (finish==GLASS) {
		at = (p-vec3(0.,.29,0.))/vec3(.24,.53,.26);
		pattern = 10;
	}
	vec3 plain = dye;
	inlay(dye,at,pattern);
	float strength = panel==1 ? .75 : .647;
	dye = mix(plain,dye,finish==PELT ? .503 : strength);
	vec3 glow;
	gouache(dye,glow,at,normal,direction,finish,exposure);
	if (finish==GLASS) { glow += dye*.253; }
	ALBEDO = dye;
	EMISSION = glow;
	ROUGHNESS = 1.;
	SPECULAR = 0.;
}
