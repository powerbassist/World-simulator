// V5.4b. The network's lines -- map_net_mesh.gd's mesh (the vertex encoding is
// documented there). map_line.gdshader's sibling: the same palette-by-index
// arrangement, so a ground-band step or a zoom rewrites texels and never the mesh,
// plus a third palette row for the railway's ties.
//
// Palette, one column per line class: row 0 the colour, row 1 the width in screen
// pixels (.r), row 2 the tie colour (.rgb) and its strength (.a; 0 = a plain line).
// A tie is a short stripe across the line every tie_px along it, measured in screen
// pixels from the line's start so it holds its size at every zoom.
shader_type canvas_item;

uniform sampler2D palette : filter_nearest, repeat_disable;
// Screen pixels per degree (BASE_SCALE * zoom); map_view sets it per re-record.
uniform float px_per_deg = 12.0;
uniform float tie_px = 6.0;
uniform float tie_share = 0.3;
// map_net.gd's HAND_STEP: COLOR.g times it is the px_per_deg where a river polygon takes
// this line's reach over (0 = never).
uniform float hand_step = 1.6;

varying float v_along_px;
varying flat vec4 v_tie;

void vertex() {
	int index = int(round(COLOR.r * 255.0));
	float hand = round(COLOR.g * 255.0) * hand_step;
	float width_px = texelFetch(palette, ivec2(index, 1), 0).r;
	VERTEX += UV * (0.5 * width_px / px_per_deg);
	// Every vertex of a line carries one code, so a handed-over line collapses whole.
	if (hand > 0.0 && px_per_deg >= hand) {
		VERTEX = vec2(0.0);
	}
	float steps = round(COLOR.b * 255.0) + 256.0 * round(COLOR.a * 255.0);
	v_along_px = steps * 0.001 * px_per_deg;
	v_tie = texelFetch(palette, ivec2(index, 2), 0);
	COLOR = texelFetch(palette, ivec2(index, 0), 0);
}

void fragment() {
	float on = step(fract(v_along_px / tie_px), tie_share) * v_tie.a;
	COLOR.rgb = mix(COLOR.rgb, v_tie.rgb, on);
}
