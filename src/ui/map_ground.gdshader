// V5.4b. Flattens the ground's hillshade to plain paper as the zoom outruns it
// (map_ground.gd's FLAT_FROM / FLAT_TO say when; flat_amount is that fade).
//
// The ground is paper times a hillshade on land and a flat sea elsewhere, so the one
// thing this has to tell is land from sea: the sea's brightest channel stays under
// 0.2 (ground_generate.py's SEA and SHELF) and the shaded land's stays over it. A
// pixel between the two is the coast's antialiasing, and mixes in proportion.
// Worn by the GROUND layer alone (map_view's GroundLayer), never the photograph: a
// shallow sea is as bright as land in the photograph, so the colour test below would
// paper it over. The photograph shows only where the ground feathers out.
shader_type canvas_item;

uniform vec3 paper = vec3(0.70, 0.66, 0.57);
uniform float flat_amount = 0.0;

void fragment() {
	float lum = max(COLOR.r, max(COLOR.g, COLOR.b));
	float land = smoothstep(0.20, 0.32, lum);
	COLOR.rgb = mix(COLOR.rgb, paper, flat_amount * land);
}
