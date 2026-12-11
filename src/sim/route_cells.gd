extends RefCounted

## V5.4d S2b: the route search's cell rules on the 1' grid (RouteSearch's grid Dictionary:
## q, w, h, lon0, lat0, step, region, region_ids): where a city's drawn line starts (b), and
## a step's km onto a cell's region and nation, and the open steps a tunnel gap held (the tally). A leaf, as RouteSearch is.

const RK = preload("res://src/sim/route_constants.gd")


## The cell a city's line starts from (S2b (b), one rule for every city): its own cell when
## that is dry land of `nation` in the region raster; else the nearest such cell in km, a tie
## to the lower row then the lower column, looking out RK.CITY_SNAP_CELLS cells. The simplified
## coast and the 1' cells leave some cities on water (Lausanne), on land of no region beyond
## the raster's fringe rule (Le Havre) or on a neighbour's cell (Konstanz on CH05). No home
## cell in reach, or no raster: the plain cell, and the mask says why it cannot be built.
static func city_cell(grid: Dictionary, lon: float, lat: float, nation: String, region_nation: Dictionary) -> Vector2i:
	var step := float(grid["step"])
	var c := Vector2i(int(round((lon - float(grid["lon0"])) / step)), int(round((lat - float(grid["lat0"])) / step)))
	if (grid.get("region", PackedByteArray()) as PackedByteArray).is_empty() or _home_land(grid, c, nation, region_nation):
		return c
	# A column's km at the latitude half way to the candidate's row (pass 1 on #560: at the
	# city's own, a northern and a southern cell tied that are not equally near). The bound
	# below takes the narrowest column in reach, the poleward edge of the search.
	var kx_min := RK.KM_LAT * cos(deg_to_rad(minf(absf(lat) + RK.CITY_SNAP_CELLS * step, 90.0)))
	var best := c
	var best_d := INF
	for r in range(1, RK.CITY_SNAP_CELLS + 1):
		# A cell on ring r is at least r columns or r rows away: past the best, nothing nearer.
		if r * minf(kx_min, RK.KM_LAT) > best_d:
			break
		for j in range(c.y - r, c.y + r + 1):
			var kx := RK.KM_LAT * cos(deg_to_rad((lat + float(grid["lat0"]) + j * step) * 0.5))
			var row_ring := absi(j - c.y) == r
			for i in range(c.x - r, c.x + r + 1):
				if not row_ring and absi(i - c.x) != r:
					continue
				var d := Vector2((i - c.x) * kx, (j - c.y) * RK.KM_LAT).length()
				var cell := Vector2i(i, j)
				if (d < best_d or (d == best_d and (j < best.y or (j == best.y and i < best.x)))) \
						and _home_land(grid, cell, nation, region_nation):
					best = cell
					best_d = d
	return best


static func _home_land(grid: Dictionary, c: Vector2i, nation: String, region_nation: Dictionary) -> bool:
	var w := int(grid["w"])
	if c.x < 0 or c.x >= w or c.y < 0 or c.y >= int(grid["h"]):
		return false
	var off := (c.y * w + c.x) * 2
	var k := (grid["region"] as PackedByteArray).decode_u16(off)
	var ids: Array = grid.get("region_ids", [])
	return k > 0 and k <= ids.size() and (grid["q"] as PackedByteArray).decode_u16(off) != RK.WATER \
		and String(region_nation.get(ids[k - 1], "")) == nation


## `d` km onto the tally `t` (RouteSearch's) for the cell `c`'s region and its nation: land no
## region holds is km_unassigned, the sea is no one's. No raster, no region named. False on a
## stale sidecar. Here, beside the snap, for route_search.gd's size (the parent's gate on #560).
static func tally_cell(grid: Dictionary, t: Dictionary, c: Vector2i, d: float) -> bool:
	var rg: PackedByteArray = grid.get("region", PackedByteArray())
	if rg.is_empty():
		return true
	var ids: Array = grid.get("region_ids", [])
	var r: Dictionary = t["r"]
	var off := (c.y * int(grid["w"]) + c.x) * 2
	var k := rg.decode_u16(off)
	if k > ids.size():
		return false
	if k == 0:
		if (grid["q"] as PackedByteArray).decode_u16(off) != RK.WATER:
			r["km_unassigned"] = float(r["km_unassigned"]) + d
		return true
	var id := String(ids[k - 1])
	r["km_region"][id] = float(r["km_region"].get(id, 0.0)) + d
	var nation := String((t["region_nation"] as Dictionary).get(id, ""))
	if nation != "":
		r["km_nation"][nation] = float(r["km_nation"].get(nation, 0.0)) + d
	return true


## The tally's open steps held after a tunnel run (RK.TUNNEL_GAP_STEPS) that no tunnel step
## closed: back to their own classes.
static func release_held(r: Dictionary, held: Array) -> void:
	for h in held:
		r["km"][RK.CLASS_NAMES[h[0]]] += h[1]
	held.clear()
