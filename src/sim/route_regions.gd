extends RefCounted

## V5.4d: the route search's km per region and nation (src/sim/route_search.gd's tally), out of
## that file at pass 2 on #547 for the size ratchet. A LEAF, as the search is.
##
## Region bounding boxes for the lookups, built a region per unit the first time a request
## brings these rings, keyed by the rings' hash, which the search takes at start(): rings
## changed in place are boxed again (pass 2 on #547; keyed by identity, they were not).
## SLICED like the search: a step's region costs a Region.contains() on the last region and,
## where the line leaves it, a scan of the regions whose box holds the midpoint (region_at):
## unsliced, with region_at_lonlat()'s full scans, one stretch's tally took up to 73 ms (into
## Andorra, which has no region; measured).

const RK = preload("res://src/sim/route_constants.gd")
const Region = preload("res://src/core/region.gd")

var _key := 0
var _ids: Array = []
var _boxes: Dictionary = {}


func pending(rings: Dictionary, key: int) -> bool:
	return not rings.is_empty() and (_key != key or _boxes.size() < _ids.size())


## One unit of the boxes' build: the first resets for new rings and sorts their ids; each
## later one boxes one region over its outer rings' native convex hulls.
func box_unit(rings: Dictionary, key: int) -> void:
	if _key != key:
		_key = key
		_ids = rings.keys()
		_ids.sort()
		_boxes = {}
		return
	var id = _ids[_boxes.size()]
	var box := Rect2()
	var first := true
	for polygon in rings[id]:
		if (polygon as Array).is_empty():
			continue
		for pt in Geometry2D.convex_hull(polygon[0]):
			box = Rect2(pt, Vector2.ZERO) if first else box.expand(pt)
			first = false
	_boxes[id] = box.grow(1e-6)


## One step of `d` km and relief class `cls`, its midpoint `mid`, onto the tally `t`'s result
## `r`: km per region and nation; land no region holds is km_unassigned.
func tally(t: Dictionary, r: Dictionary, mid: Vector2, d: float, cls: int) -> void:
	var rings: Dictionary = t["rings"]
	var last: String = t["last"]
	if rings.is_empty() or (last == "" and cls == RK.OPEN_WATER):
		return  # at sea: no region, and no scan per step
	if last == "" or not Region.contains(rings[last], mid.x, mid.y):
		last = region_at(rings, mid)
		t["last"] = last
	if last == "":
		if cls != RK.OPEN_WATER:
			r["km_unassigned"] = float(r["km_unassigned"]) + d  # land with no region (Andorra): kept, not dropped
		return
	r["km_region"][last] = float(r["km_region"].get(last, 0.0)) + d
	var nation := String((t["region_nation"] as Dictionary).get(last, ""))
	if nation != "":
		r["km_nation"][nation] = float(r["km_nation"].get(nation, 0.0)) + d


## Region.region_at_lonlat()'s answer (the first of the SORTED ids whose rings hold the point),
## asking Region.contains() only of the regions whose box holds it: a full scan costs 1.2 to
## 6.7 ms on the real rings (measured), past a slice.
func region_at(rings: Dictionary, at: Vector2) -> String:
	for id in _ids:
		if (_boxes[id] as Rect2).has_point(at) and Region.contains(rings[id], at.x, at.y):
			return String(id)
	return ""
