// V5.4b, legend C. The river polygons -- map_water.gd's meshes. One colour for all of
// them (the one palette texel, MapNet.water_color), and each polygon shows only from
// its reach's hand-over zoom: COLOR.g is the hand code, the same byte and the same test
// map_net.gdshader hides the reach's line with. Every vertex of a polygon carries one
// code, so a polygon not yet due collapses whole and covers no pixel.
shader_type canvas_item;

uniform sampler2D palette : filter_nearest, repeat_disable;
uniform float px_per_deg = 12.0;
// map_net.gd's HAND_STEP.
uniform float hand_step = 1.6;

void vertex() {
	if (px_per_deg < round(COLOR.g * 255.0) * hand_step) {
		VERTEX = vec2(0.0);
	}
	COLOR = texelFetch(palette, ivec2(0, 0), 0);
}
