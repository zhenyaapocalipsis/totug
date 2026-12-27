extends RefCounted
const Original=preload("res://core/map/prepared/shoulders.gd")
const Prepared=Original.Prepared
const Rules=Original.Rules
const EntryPolicy=preload("res://core/map/prepared/entry_policy.gd")
const Terms=preload("res://core/map/prepared/score_terms.gd")
const Pixels=preload("res://core/map/prepared/painted_audit.gd")
static var scores:Dictionary={}
static var raw_checks:Dictionary={}

# The immutable score depends on these native geometry/entry fields.
# Candidates inherit metadata through copy-on-write, so cache by content,
# never by Dictionary identity or an inherited cached-score property.
static func score(view:Dictionary)->Array:
	var key:String=JSON.stringify([view.sites,view.rings,view.ports,view.traces,view.trace_ends,view.get("short_diagonal_ring_nodes",[]),view.get("city_corner_gap",2),view.get("normal_city_entries",false),view.get("troop_diameter")]).sha256_text()
	if not scores.has(key):
		if scores.size()>=2048:scores.clear()
		scores[key]=Terms.score(view)
	return scores[key]

static func valid(view:Dictionary,source:Dictionary={})->bool:
	# Preserve every full geometry/entry/style gate and exact pixel result.
	return EntryPolicy.issues(view).is_empty() and raw_valid(view) and Rules.Rendering.entry_issues(view).is_empty() and score(view).slice(0,3)==[0,0,0] and Pixels.inspect(view,source).is_empty()

static func raw_valid(view:Dictionary)->bool:
	# Include the complete view: layout metadata, frame and gap policies
	# also affect this predicate, not only the visible trace coordinates.
	var key:String=JSON.stringify([view.sites.keys(),view.rings.keys(),view],"",true,true).sha256_text()
	if not raw_checks.has(key):
		if raw_checks.size()>=256:raw_checks.clear()
		raw_checks[key]=Rules.Router.new()._raw_valid(view)
	return bool(raw_checks[key])

static func admissible(candidate:Dictionary,source:Dictionary)->bool:
	return not candidate.is_empty() and candidate.sites==source.sites and candidate.trace_ends==source.trace_ends and EntryPolicy.issues(candidate).is_empty() and raw_valid(candidate) and Rules.Router.System.better(score(candidate),score(source)) and valid(candidate,source) and no_shoulders(candidate)

static func no_shoulders(view:Dictionary)->bool:return Original.no_shoulders(view)
