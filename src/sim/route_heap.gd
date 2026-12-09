extends RefCounted

## The route search's open set (src/sim/route_search.gd): a binary min-heap on two parallel
## packed arrays, float32 keys and int32 cells. tools/route_search_probe.gd's, sift for sift,
## so the search's pin to the probe's expanded count holds (equal keys pop in the same order).

## The heap: parallel packed arrays, which GDScript passes by reference (class_packedfloat32array:
## "Packed arrays are always passed by reference"). The probe's, sift for sift.
static func push(k: PackedFloat32Array, v: PackedInt32Array, key: float, val: int) -> void:
	k.append(key)
	v.append(val)
	var c := k.size() - 1
	while c > 0:
		var p := (c - 1) >> 1
		if k[p] <= k[c]:
			break
		var tk := k[p]
		k[p] = k[c]
		k[c] = tk
		var tv := v[p]
		v[p] = v[c]
		v[c] = tv
		c = p


static func pop(k: PackedFloat32Array, v: PackedInt32Array) -> int:
	var top := v[0]
	var last := k.size() - 1
	k[0] = k[last]
	v[0] = v[last]
	k.resize(last)
	v.resize(last)
	var c := 0
	while true:
		var l := 2 * c + 1
		if l >= last:
			break
		var r := l + 1
		var m := l if (r >= last or k[l] <= k[r]) else r
		if k[c] <= k[m]:
			break
		var tk := k[m]
		k[m] = k[c]
		k[c] = tk
		var tv := v[m]
		v[m] = v[c]
		v[c] = tv
		c = m
	return top
