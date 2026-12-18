// V5.4b. The port and airport badges -- map_net_mesh.gd's build_badges() mesh. One
// draw call per kind instead of five canvas calls per badge (measured: ~90 badges in
// view at zoom 8 cost +3 ms and +457 draw calls drawn one by one, tools/frame_probe.gd
// "V5.4b net still z8.0").
//
// VERTEX is the badge's lon/lat; UV is the vertex's offset from it in badge RADII, y up
// (the layer's transform flips it to the screen). The shader makes the radius a
// constant number of screen pixels at every zoom, as the old drawn badge was. The
// colour is the vertex's own: a badge wears the same colours over either ground.
shader_type canvas_item;

uniform float px_per_deg = 12.0;
uniform float radius_px = 5.0;

void vertex() {
	VERTEX += UV * (radius_px / px_per_deg);
}
