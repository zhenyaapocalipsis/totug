# City alignment search

The search compares every complete candidate with the current incumbent.
Unaffected road costs are additive, so an affected plan's length ceiling
is reduced by the incumbent's already achieved whole-board improvement.
Length never overrides a bend reduction. Existing geometry, marker and
raster audits remain mandatory.

Completed city amendments and extended translations cannot introduce a
new short painted normal lead. Existing defects in initial construction
may still be repaired by subsequent stages.

Checks:

```
python -B tools/board/city_alignment_benchmark.py --baseline-ref 2fc333c9db
godot --headless --path engine/godot --script res://../../tools/board/city_alignment_contract.gd --quit-after 1
```

The sequential benchmark uses separate fresh processes. Valid baseline
drawings must remain identical. Its temporary baseline/session is removed,
and only `work/city_benchmark_report.json` is retained. The contract checks
additivity on usable controls and available bank drawings, and verifies
that the previously invalid C8 city move now passes the full entry audit.

Measured sample (seed 34; whole search for each selected group):

| Group | Before | After | Result |
| --- | ---: | ---: | --- |
| c7 | 3116 ms | 1210 ms | Same geometry and score |
| c_s1 | 5732 ms | 3427 ms | Same geometry and score |
| c8 | 1371 ms | 1459 ms | Invalid short lead replaced with valid geometry |

These are group search timings, not a promised whole-bank speedup.
