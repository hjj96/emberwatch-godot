shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://scenes/bestiary/style/gouache.gdshaderinc"

#include "res://scenes/bestiary/style/expression.gdshaderinc"
#include "res://scenes/bestiary/style/batch.gdshaderinc"
uniform float side;

// The snout, ears and jaw share HeadPivot space. The same paint frame
// also follows the rigid crowd's moving joints without a second draw.
uniform int part;
uniform int crest;
uniform vec4 ink : source_color;
uniform vec4 tint : source_color;
uniform float shade = 1.;
varying vec3 local;

void vertex() {
	local = VERTEX;
	if (part<=1) {
		vec4 intent = read_face(INSTANCE_ID);
		if (part==0) {
			// The separate nose is the only island in front of the sphere.
			float nose = smoothstep(.365,.482,local.z);
			VERTEX.y += nose*(intent.w*.012 + intent.z*.004);
			VERTEX.x *= 1.+nose*intent.w*.074;
		} else if (local.z<.13) {
			VERTEX.y += ear_lift(intent,local.x);
		} else {
			float lower = 1.-smoothstep(-.266,-.194,local.y);
			VERTEX.y += lower*jaw_lift(intent);
		}
	}
	if (part==1 && COLOR.r>.84) {
		// Hide only the tiny tooth inside the new curved tusk.
		VERTEX = vec3(sign(local.x)*.133,-.28,.458);
	}
	if (part==4) {
		VERTEX.y += .091*brow_lift(read_face(INSTANCE_ID),side,local.x*side*7.5);
	}
	if (part>=2 && part<=4) { COLOR = tint; }
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n,VIEW)<0.) { n = -n; }
	NORMAL = n;
	vec3 normal = (INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	vec3 direction = (INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz;
	vec3 dye = COLOR.rgb*shade;
	vec3 p = local;
	vec3 at = p;
	float aa = clamp(length(fwidth(p))*.41,.001,.031);
	int kind = SKIN;
	float visibility = 1.;
	if (part<=1) {
		at = p/vec3(.385,.39,.45);
		vec3 cheek = vec3(abs(p.x),p.y,p.z);
		float socket = 1.-smoothstep(.102,.234,distance(cheek,vec3(.143,.029,.371)));
		float nose = smoothstep(.347,.422,p.z)*(1.-smoothstep(.055,.105,abs(p.x)));
		float bridge = 1.-smoothstep(.009,.112,length(vec2(p.x,p.y+.077)));
		vec2 nostril = (cheek.xy-vec2(.035,-.114))*vec2(1.,1.36);
		float slit = stroke(length(nostril),.017,aa)*smoothstep(.483,.511,p.z);
		float mouth = (1.-smoothstep(.01,.027,abs(p.y+.24)))*smoothstep(.47,.49,p.z);
		float blush = 1.-smoothstep(.043,.165,distance(cheek,vec3(.239,-.12,.277)));
		float inner = smoothstep(.337,.47,cheek.x)*smoothstep(.012,.153,p.z);
		visibility -= socket*.817*(1.-nose);
		visibility -= .42*smoothstep(.181,.267,-p.y)*smoothstep(.38,.435,p.z);
		dye = mix(dye,dye*vec3(1.05,.749,.717)+vec3(.117,.017,.021),max(blush*.59,inner*.83));
		if (part==0) { inlay(dye,at,7); }
		float stripe = stroke(p.x+.267-.28*p.y,.046,aa)*smoothstep(.10,.23,p.z);
		dye = mix(dye,ink.rgb,stripe*ink.a*smoothstep(-.336,-.207,p.y));
		dye = mix(dye,dye*vec3(1.11,.84,.72)+vec3(.122,.032,.02),nose*bridge*.74);
		dye *= 1.-.78*max(slit,mouth);
	} else if (part==2) {
		at = p/vec3(.224,.28,.165);
		float edge = -p.y-.17*p.z-.082;
		if (edge<0.) { inlay(dye,at,2); }
		else { kind = LEATHER; }
		dye = mix(dye,vec3(.35,.168,.132),smoothstep(-aa,aa,edge));
		dye += vec3(.226,.141,.082)*stroke(edge-.03,.01,aa);
		visibility -= .51*stroke(edge+.008,.007,aa+.013);
	} else if (part==3) {
		at = (p-vec3(0.,-.02,.06))/vec3(.305,.17,.33);
		float sole = smoothstep(-.115-aa,-.115+aa,p.y);
		dye = mix(dye*.41,dye*vec3(1.31,1.21,1.13),sole);
		vec3 boot = dye;
		inlay(dye,at,1);
		dye = mix(boot,dye,.791);
		kind = LEATHER;
	} else if (part==4) {
		at = p/vec3(.13,.05,.058);
		kind = PELT;
		dye *= vec3(.848,.738,.797);
	} else if (part==5) {
		// The body, breeches and belt were merged by the rigid importer.
		// A single tunic pattern stays inside the waist and under the strap.
		at = (p-vec3(0.,.111,0.))/vec3(.627,.337,.49);
		if (p.y>-.174) {
			kind = WOOL;
			vec3 wool = dye;
			inlay(dye,at,crest);
			dye = mix(wool,dye,.703);
			visibility -= .508*smoothstep(.173,.444,p.y);
			visibility -= .412*stroke(p.y+.176,.008,.062);
		} else {
			kind = LEATHER;
			at = p/vec3(.623,.56,.49);
			float seam = stroke(p.y+.296,.008,aa);
			float stitch = 1.-smoothstep(.136,.172+aa*6.,abs(fract(p.x*11.)-.5));
			dye += vec3(.232,.139,.074)*seam*stitch;
		}
	} else {
		kind = BRASS;
		at = (p-vec3(0.,-.266,.446))/vec3(.215,.135,.064);
		float d = abs(at.x)+abs(at.y)*.71;
		dye *= 1.-.459*stroke(d-.312,.047,aa*6.);
		dye += vec3(.186,.122,.061)*stroke(d-.405,.03,aa*6.);
	}
	vec3 glow;
	gouache(dye,glow,at,normal,direction,kind,max(0.,visibility));
	ALBEDO = dye;
	EMISSION = glow;
	ROUGHNESS = 1.;
	SPECULAR = 0.;
}
