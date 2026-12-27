extends RefCounted

## Raster dimensions of the legacy constructor's precomputed modules.
const RADIUS := 6
const DIAMETER := RADIUS * 2 + 1
const PITCH := DIAMETER + 1
## Native dimensions of the current bank and player emblems.
const TROOP_RADIUS := 8
const TROOP_DIAMETER := TROOP_RADIUS * 2 + 1
const TROOP_PITCH := TROOP_DIAMETER + 1
const BANK_FRAME := Vector2i(637, 310)
const FRAME_PADDING := 4
## Owner rule: four empty native pixels between every pair of city frames,
## including A3. This is a minimum, with no tile-specific exact-distance rule.
const CITY_GAP := 4
const RING_GAP := 4
const RING_CITY_GAP := 4
const PARALLEL_TRACE_GAP := 2
const CITY_TRACE_GAP := 2
const RING_TRACE_GAP := 2
## Two empty frame pixels between the corner pixel and the entry pixel.
const CITY_CORNER_GAP := 2
const CITY_PIN_INSET := CITY_CORNER_GAP + 1


static func drawing_radius(drawing: Dictionary) -> int:
	# Recordings made before the 17px bank have no diameter field.
	return TROOP_RADIUS if drawing.get("troop_diameter") == TROOP_DIAMETER else RADIUS
