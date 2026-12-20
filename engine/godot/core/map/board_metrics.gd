extends RefCounted

## Shared raster dimensions for troops, tunnel spaces, city boxes and routing.
const RADIUS := 6
const DIAMETER := RADIUS * 2 + 1
const PITCH := DIAMETER + 1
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
