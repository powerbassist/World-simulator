// V5.4b. The ground's one shader: it flattens the hillshade to plain paper as the zoom
// outruns it (map_ground.gd's FLAT_FROM / FLAT_TO say when; flat_amount is that fade, 0
// whenever the tile pyramid covers the zoom), and it washes the land with its cover class.
//
// FLATTEN. The ground is paper times a hillshade on land and a flat sea elsewhere, so the
// one thing this has to tell is land from sea: the sea's brightest channel stays under 0.2
// (ground_generate.py's SEA and SHELF) and the shaded land's stays over it. A pixel between
// the two is the coast's antialiasing, and mixes in proportion.
// Worn by the GROUND layer alone (map_view's GroundLayer), never the photograph: a shallow
// sea is as bright as land in the photograph, so the colour test below would paper it over.
// The photograph shows only where the ground feathers out.
//
// WASH (ground_cover.gd). `cover` is the class map on the ground's own grid, one 8-bit class
// per texel; the grid's place on screen comes in as uniforms and the fragment's own screen
// position (a varying from the vertex, since every tile and the base quad share this
// material) says which texel it is over. The class is looked up in `tint_mul` and the four
// nearest texels are blended bilinearly, in colour: a class map filtered as a texture would
// invent class 2.5, and a nearest read would show 128 px/deg as blocks at zoom 32. At
// tint_amount 0 the multiplier is exactly 1 and the colour is untouched.
shader_type canvas_item;

uniform vec3 paper = vec3(0.70, 0.66, 0.57);
uniform float flat_amount = 0.0;

uniform sampler2D cover : filter_nearest, repeat_disable;
uniform vec2 cover_origin = vec2(0.0);
uniform vec2 cover_span = vec2(1.0);
uniform vec2 cover_texels = vec2(1.0);
uniform float tint_amount = 0.0;
uniform vec4 tint_mul[6];

varying vec2 vpos;

void vertex() {
	vpos = VERTEX;
}

vec3 mul_at(ivec2 p, ivec2 hi) {
	int c = int(texelFetch(cover, clamp(p, ivec2(0), hi), 0).r * 255.0 + 0.5);
	return tint_mul[clamp(c, 0, 5)].rgb;
}

void fragment() {
	float lum = max(COLOR.r, max(COLOR.g, COLOR.b));
	float land = smoothstep(0.20, 0.32, lum);
	COLOR.rgb = mix(COLOR.rgb, paper, flat_amount * land);
	if (tint_amount > 0.0) {
		vec2 t = (vpos - cover_origin) / cover_span * cover_texels - 0.5;
		ivec2 i = ivec2(floor(t));
		vec2 f = t - floor(t);
		ivec2 hi = ivec2(cover_texels) - ivec2(1);
		vec3 m = mix(
			mix(mul_at(i, hi), mul_at(i + ivec2(1, 0), hi), f.x),
			mix(mul_at(i + ivec2(0, 1), hi), mul_at(i + ivec2(1, 1), hi), f.x),
			f.y);
		COLOR.rgb *= mix(vec3(1.0), m, tint_amount);
	}
}
