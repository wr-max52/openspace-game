shader_type spatial;
// The squid in a squid borg's tank (the barge duke and its suite bosses), alive on
// its own: it rides the head bone as its own mesh (SkinnedBody._add_rider), and this
// moves it inside the tank in its own space. Up close it bobs, drifts, turns and
// rocks, its mantle breathes and its arms wave; past life_far it holds still (no
// one can see it). When the borg dies `alive` runs down to 0 once (SkinnedBody.die):
// the arms twitch, then go limp and draw together, and the squid is thrown about the
// tank as the body falls (slosh), turns across the fall and settles on the low
// side, grey and dull. Every vertex stays inside the glass.
//
// Units are the squid model's own (it is about 1.9 tall, centred, mantle up, arms
// down); the node scales it into the tank. Alive, no per-frame script: TIME and
// per-borg instance uniforms do it all; only a death runs a few seconds of slosh.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;   // glTF: G rough, B metal
uniform vec4 tint : source_color = vec4(1.0);
uniform float life_near = 8.0;     // metres: full life inside this
uniform float life_far = 14.0;     // still past this

uniform vec3 tank_center = vec3(0.0, 0.05, 0.0);   // the liquid ball, in the squid's units
uniform float tank_radius = 1.08;                   // a little inside the glass

instance uniform float seed = 0.0;                          // each borg's own rhythm
instance uniform float alive = 1.0;                         // 1 alive, 0 dead
instance uniform vec3 fall_down = vec3(0.0, -1.0, 0.0);     // world down, for the dead to settle
instance uniform vec3 slosh = vec3(0.0);                    // dead: where it has been thrown in the tank (world m)
instance uniform vec3 slosh_v = vec3(0.0);                  // and how fast it is moving (world m/s)

varying float v_dead;

mat3 turn(vec3 a, float ang) {
	float c = cos(ang);
	float s = sin(ang);
	float t = 1.0 - c;
	return mat3(
		vec3(t * a.x * a.x + c, t * a.x * a.y + s * a.z, t * a.x * a.z - s * a.y),
		vec3(t * a.x * a.y - s * a.z, t * a.y * a.y + c, t * a.y * a.z + s * a.x),
		vec3(t * a.x * a.z + s * a.y, t * a.y * a.z - s * a.x, t * a.z * a.z + c));
}

void vertex() {
	float t = TIME + seed * 17.0;
	float dist = length(NODE_POSITION_WORLD - CAMERA_POSITION_WORLD);
	float life = alive * (1.0 - smoothstep(life_near, life_far, dist));
	float dead = 1.0 - alive;
	dead = dead * dead * (3.0 - 2.0 * dead);
	mat3 inv = inverse(mat3(MODEL_MATRIX));
	vec3 lo = inv * slosh;               // the throw, in the squid's units
	vec3 lv = inv * slosh_v;
	vec3 p = VERTEX;
	float w = smoothstep(-0.15, -0.95, p.y);        // 0 above the eyes, 1 at the arm tips
	float mantle = smoothstep(0.25, 0.6, p.y);
	float ang = atan(p.z, p.x);

	// A swim stroke every few seconds: the mantle squeezes, the arms sweep in, then
	// splay wide; dead, they draw together.
	float breath = sin(t * 2.2);
	float stroke = sin(t * 2.2 - 1.2 - w * 3.0);
	float rk = 1.0 + life * (mantle * 0.06 * breath + w * 0.3 * stroke);
	rk *= 1.0 - dead * w * 0.3;
	p.xz *= rk;
	// Waves running down each arm, a quicker ripple on top, and the tips curling up
	// in turn.
	float wave = life * pow(w, 1.2);
	p.x += wave * (0.2 * sin(t * 2.6 - w * 5.0 + ang * 2.0) + 0.07 * sin(t * 5.3 - w * 9.0 + ang * 5.0));
	p.z += wave * (0.2 * cos(t * 2.1 - w * 4.3 + ang * 3.0) + 0.07 * cos(t * 4.7 - w * 8.0 + ang * 4.0));
	p.y += life * w * w * 0.25 * max(0.0, sin(t * 0.9 + ang * 3.0 + seed));
	// A twitch while it dies.
	float bell = 4.0 * alive * (1.0 - alive);
	p.xz += bell * w * 0.08 * vec2(sin(TIME * 31.0 + ang * 5.0), cos(TIME * 27.0 + ang * 4.0));

	// The whole squid: a look round, a rock, a bob after each pulse and a drift
	// about the tank, the arms trailing where it has been.
	mat3 r = turn(vec3(0.0, 1.0, 0.0), life * (0.9 * sin(t * 0.37) + 0.3 * sin(t * 0.83 + 1.0)));
	r = turn(vec3(1.0, 0.0, 0.0), life * 0.12 * sin(t * 0.61 + 2.0)) * r;
	r = turn(vec3(0.0, 0.0, 1.0), life * 0.12 * sin(t * 0.47 + 0.5)) * r;
	vec3 off = life * vec3(0.14 * sin(t * 0.53 + seed), 0.07 * sin(t * 2.2 - 1.6), 0.14 * sin(t * 0.41 + 2.0 * seed));
	vec3 drift_v = life * vec3(0.074 * cos(t * 0.53 + seed), 0.154 * cos(t * 2.2 - 1.6), 0.057 * cos(t * 0.41 + 2.0 * seed));
	vec3 trail = -(drift_v * 1.2 + lv * 0.25);
	trail = length(trail) > 0.5 ? normalize(trail) * 0.5 : trail;
	p += pow(w, 1.5) * trail;

	// Dead: thrown about the tank as the borg falls (slosh, SkinnedBody._slosh_step),
	// rocked by how fast it moves, turned across the fall and left on the low side.
	vec3 down = normalize(inv * fall_down);
	float phi = acos(clamp(-down.y, -1.0, 1.0));
	// Upright tank: each borg's squid keels over its own way (seed), so the
	// axis stays steady as the tank tips.
	vec3 ax = normalize(cross(vec3(0.0, 1.0, 0.0), down) + 0.05 * vec3(cos(seed * 2.4), 0.0, sin(seed * 2.4)));
	mat3 d = turn(ax, dead * (radians(78.0) - phi));
	vec3 rock_ax = cross(vec3(0.0, 1.0, 0.0), lv);
	if (length(rock_ax) > 0.0001) {
		d = turn(normalize(rock_ax), min(length(lv) * 0.6, 1.0)) * d;
	}

	vec3 q = d * (r * p + off) + lo;
	// Never through the glass: what reaches it presses flat against it.
	vec3 fc = q - tank_center;
	float fl = length(fc);
	VERTEX = fl > tank_radius ? tank_center + fc * (tank_radius / fl) : q;
	NORMAL = d * (r * NORMAL);
	TANGENT = d * (r * TANGENT);
	BINORMAL = d * (r * BINORMAL);
	v_dead = dead;
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb * tint.rgb;
	float grey = dot(col, vec3(0.3, 0.59, 0.11));
	ALBEDO = mix(col, vec3(grey) * vec3(0.75, 0.72, 0.7), v_dead * 0.8);
	vec4 orm = texture(orm_tex, UV);
	ROUGHNESS = mix(orm.g, 1.0, v_dead * 0.3);
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
}
