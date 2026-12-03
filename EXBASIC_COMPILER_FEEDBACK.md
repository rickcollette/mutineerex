# exBASIC compiler feedback from Mutineer-eX

This is a living engineering log for compiler bugs, missed optimizations, and
diagnostic improvements discovered while building Mutineer-eX. Keep resolved
items here as regression-test candidates instead of deleting them.

Current release baseline: exBASIC 1.2.5, Atari target, modules normally loaded
at `$4000`. The `UPDATE_EXB` source clone captured the fixes now included in
the release. EOS keeps an 8 KB cartridge mapped at `$A000-$BFFF`, so a
GRAPHICS 0 executable has an inclusive `MEMTOP` of about `$9C1F`.

## Updating this file

For each new observation:

1. Assign the next `EXB-###` identifier.
2. Record the compiler version, exact command/options, expected and actual
   behavior, and a size/frame delta when available.
3. Mark it `open`, `needs minimal repro`, `mitigated`, or `fixed in <version>`.
4. Link the Mutineer-eX workaround so it can be removed after a compiler fix.
5. Preserve fixed entries as candidates for the exBASIC regression suite.

## Summary

| ID | Status | Priority | Subject |
| --- | --- | --- | --- |
| EXB-001 | Fixed in 1.2.4; retain regression case | High | Unreachable functions from an included source still consume linked space |
| EXB-002 | Fixed in 1.2.5; retain regression case | High | Target fitting should include provable startup heap allocations |
| EXB-003 | Fixed in 1.2.5; retain regression case | Medium | Constant propagation should specialize module configuration and `DIM` bounds |
| EXB-004 | Fixed in 1.2.3; retain regression case | Medium | Failed optimizer candidates leak linker-error diagnostics before a successful fallback |
| EXB-005 | Fixed in 1.2.5; retain regression case | Medium | Memory reports need emitted/reachable status and per-routine size attribution |
| EXB-006 | Fixed in 1.2.5; retain regression case | Medium | Optimizer scoring should expose and maximize usable runtime headroom |
| EXB-007 | Fixed in 1.2.5; retain regression case | High | Legacy string parameters/temporaries can create 259-1,299 byte frames |
| EXB-008 | Fixed in 1.2.5; retain regression case | Medium | Infer bounded string capacities through slices, assignments, and `CONST` calls |

The `UPDATE_EXB` source clone passes `make -C UPDATE_EXB test` and
`UPDATE_EXB\testsuite\frame-tests.py`. The installed v1.2.5 release passes the
Mutineer-eX full build and WFC screen tests. The targeted frame suite checks
optimizer headroom selection, startup-fit rejection, module/DIM specialization,
string-capacity propagation, and per-routine attribution. See each item below
for the measured behavior.

## EXB-001: unreachable included functions remain in the linked image

Status: **fixed in 1.2.4; retain a standalone regression test**  
Observed in: **1.2.2**  
Impact: **high on 48 KB and mapped-cartridge programs**

Mutineer-eX removed every call to message-base selection, deletion, and
modification from `MESSAGE`. Those entry labels disappeared from the `.lbl`
file, but leaving the function definitions in the included `messages.bas`
still kept the image too large. Call-graph separation alone did not reclaim
the bodies.

Observed project measurements with the same bytecode-oriented build:

| Layout | `MAIN used` |
| --- | ---: |
| Unreachable maintenance functions still present in included sources | 23,745 bytes |
| Reader/new-draft and maintenance functions physically split into source files | 22,209 bytes |
| Difference | **1,536 bytes** |

The physical split was required before this target could link. During the
initial diagnosis the constrained command was:

```text
-memtop:$9C1F -reserve-top:512 -no-native -no-ext
```

After the split, the project-side startup-heap audit proved that the explicit
512-byte linker reserve was duplicating the separately enforced array, frame,
and safety allowance. The current `MESSAGE` build therefore uses reserve 0
and has 668 bytes of audited runtime margin. The 1,536-byte linked-size delta
is independent of that reserve change.

Expected behavior: whole-program reachability should omit an unreferenced
`FUNC`, including its bytecode/native body, literals, routine-only runtime
dependencies, and private metadata, regardless of whether it came from the
main file or an `INCLUDE`.

Suggested minimal regression:

```basic
' main.bas
Used()
INCLUDE "library.bas"

' library.bas
FUNC Used()
  PRINT "USED"
ENDFUNC

FUNC Dead()
  ' Add enough unique strings and operations to make the size visible.
  PRINT "THIS MUST NOT BE LINKED"
ENDFUNC
```

Compare the executable and memory report with and without `Dead`. They should
be identical apart from debug/source metadata.

Current workaround: physically separate the source into
`message_reader.bas`, `message_ops.bas`, `message_select.bas`, and minimal
base-metadata helpers, then compile them as `MESSAGE`, `MSGOPS`, and `MBASE`.

1.2.3 spot-check: an included, uncalled `Dead` routine with 80 unique
`PRINT` strings was reported as unreachable and not emitted; its marker string
was absent from the XEX. The heavy and empty `Dead` variants produced the same
XEX file length, although the heavy variant's reported `MAIN used` was 2 bytes
larger. The body and literals are pruned, but this small size delta still needs
an explanation in a permanent regression test.

1.2.4 regression rerun: with `Dead` in an included `library.bas`, the empty and
80-string variants both produced a 733-byte XEX and reported `MAIN used: 615
bytes`. The marker was absent from both XEX files. This resolves the prior
2-byte report delta for this case.

## EXB-002: target fitting does not include startup heap requirements

Status: **fixed in 1.2.5; retain regression cases**

Observed in: **1.2.2**

`-memtop` and `-reserve-top` correctly constrain linked regions and frame
ceilings, but a successful link does not prove that startup `DIM` operations
and first-assignment legacy strings will fit. Mutineer-eX therefore has to
repeat compiler memory facts in `tools/build.py` and audit:

- `EXB_FREE` from `.lbl`;
- the configured effective ceiling;
- minimum dynamic arrays (`MsgText`, `BaseLevel`, `BasePresent`,
  `MonthDays`, and `Buf`);
- the largest call frame from `.mem`;
- an application safety allowance.

Without the external audit, a program can link below `$9C20` and still stop
with `ERROR- 2` during initialization.

Requested improvement:

- Report a **minimum provable startup heap** and **post-startup free bytes**.
- Include constant-bound `DIM` allocations and allocations whose bounds can
  be resolved by propagation.
- Warn or fail when linked storage + provable startup heap + active startup
  frame exceeds the effective ceiling.
- Let the optimizer use this number, not merely successful linkage, when
  choosing candidates.

Current audited results demonstrate the desired output style:

| Program | App margin | Compiler top reserve | Largest frame |
| --- | ---: | ---: | ---: |
| `MESSAGE` | 668 bytes | 0 bytes | 88 bytes |
| `MSGOPS` | 412 bytes | 256 bytes | 88 bytes |
| `MBASE` | 2,716 bytes | 256 bytes | 88 bytes |

1.2.3 spot-check: `-memory-report` reported an 18-byte fixed string buffer,
20 bytes of minimum startup heap, and post-startup free bytes. A constant
`DIM Items(7) BYTE` did not increase the reported startup heap; it changed
`MAIN used` by only the 2-byte array descriptor. The `-g` JSON lists the fixed
buffer allocation, but does not include the computed startup-heap/headroom
totals. Constant-bound dynamic arrays and structured headroom remain unverified
or unaccounted for.

The earlier `UPDATE_EXB` source-clone patch captured the missing startup-array
accounting. The v1.2.4 Windows AMD64 release was then installed and validated
(release archive SHA-256:
`f8ae1c6aea13648f815527024a1f44a9444a3c532334bc4f6f82abd5bc46893f`). Its
`.mem` and `.exdbg.json` reports include known constant-bound global arrays in
startup-heap/headroom estimates, list runtime-bound arrays as unquantified, and
avoid counting fixed buffers twice. The direct frame/startup-memory regression
passes with the released compiler. On the Mutineer-eX build, `RDCONF` reports
4,802 bytes of known arrays plus an 88-byte largest reachable frame; `WFC`
reports 68 known bytes and 2 unquantified arrays, while `MAINBBS` reports 58
known bytes and 2 unquantified arrays. Constant propagation, bounds resolved
through propagation, and rejecting builds whose startup requirements exceed
available memory remain unimplemented.

v1.2.4 validation commands:

```text
tools\exbasic\exbasic.exe -v
python tools\build.py
python tools\wfc_screen_test.py
python UPDATE_EXB\testsuite\frame-tests.py tools\exbasic\exbasic.exe tools\exbasic
```

The compiler reported `exBASIC 1.2.4`; the full Mutineer-eX rebuild, including
the EOS and SDX disk images, succeeded. The WFC screen tests passed (6 tests),
and the direct frame/startup-memory regression passed with the release
compiler.

v1.2.5 implementation: startup propagation resolves deterministic signed
word assignments and constant branches before `DIM`; provable global array
allocations contribute to startup-heap and post-startup-headroom estimates.
Fixed buffers are reported separately because they are already part of linked
storage. A forced build or every linked optimizer candidate is rejected when
linked storage plus known startup arrays plus the largest reachable frame
exceeds the effective ceiling. Runtime-dependent arrays remain explicitly
unquantified; uncertain control flow or side effects stop propagation rather
than guessing. The regression verifies a propagated `DIM`, its exact array
bytes, and a 32,768-byte startup allocation rejected with no output XEX.

## EXB-003: specialize constant module configuration

Status: **fixed in 1.2.5; retain regression cases**

Compiler: **1.2.2**

All BBS overlays share startup code resembling:

```basic
ModuleImage = 4
Q1 = 0
IF ModuleImage = 8 OR ModuleImage = 9 OR ModuleImage = 10 THEN Q1 = 1935
DIM MsgText(Q1) BYTE
```

`ModuleImage` is assigned once before the include and is constant for that
compilation. Propagating it would fold the branch and expose the exact `DIM`
bound. This would improve code size and make EXB-002's startup-heap result
precise.

Useful related features would be either:

- global constant propagation across `INCLUDE` boundaries; or
- a first-class compile-time `CONST`/conditional-compilation facility for
  building specialized overlays from shared source.

The lack of specialization currently encourages duplicated physical source,
which is harder to maintain.

v1.2.5 implementation: module configuration assignments are propagated
through supported signed-word arithmetic and deterministic `IF`/short-circuit
paths. The regression specializes image 4 to a one-byte `MsgText` array and
image 8 to 1,936 bytes, and confirms the generated bytecode no longer loads
the configuration variable. Unsupported operations and uncertain paths stop
the pass; unsigned-word values are not folded.

## EXB-004: failed optimizer candidates emit scary linker errors

Status: **fixed in 1.2.3; retain a regression case**  
Observed in: **1.2.2**

The automatic optimizer probes layouts that may overflow before finding a
valid bytecode or no-extended-instruction fallback. Diagnostics from rejected
candidates can contain `ld65: Error:` and region-overflow messages even when a
later candidate succeeds.

Mutineer-eX treats any `ld65: Error:` as a broken build, because otherwise a
real partial-link failure is too easy to miss. It therefore pins known-good
choices such as `-native:hot -no-ext` or `-no-native -no-ext`, losing some of
the convenience of target-aware automatic selection.

1.2.3 spot-check: with `MEMTOP=$3000` and a 512-byte top reserve, the two
oversized candidates were omitted, four fitting candidates were listed, the
build exited successfully, and no raw `ld65: Error:` leaked into output.

Expected behavior:

- Suppress raw errors from exploratory candidates unless every candidate
  fails, or label them clearly as rejected-candidate diagnostics.
- On success, print a compact candidate table with size, target overflow,
  estimated cycles, and runtime headroom.
- Return raw linker errors only for the final failure.

## EXB-005: memory report should distinguish emitted from analyzed routines

Status: **fixed in 1.2.5; retain regression cases**

Observed in: **1.2.2**

The memory report lists frames for routines found in included source even
when no corresponding callable entry label is emitted. That makes it unclear
whether a routine contributes code, only analysis metadata, or neither. It
also makes a simple `max(frame)` audit conservatively include unreachable
routines.

Requested additions per routine:

- reachable/emitted status;
- bytecode bytes, native bytes, literals, and runtime helpers retained solely
  by that routine;
- frame bytes and temporary-pool bytes;
- callers or the root that made it reachable.

A `--gc-report` or a discarded-routines section would make EXB-001 much
easier to diagnose.

1.2.3 spot-check: `.mem` reports reachable/emitted status, and `-g` JSON adds
those flags plus callers (`Live`: `<root>`; uncalled `Dead`: no callers). The
JSON also lists fixed startup buffers. Per-routine bytecode/native size,
literals, and retained runtime-helper attribution are still absent.

1.2.4 direct regression rerun: the released compiler still reports reachable
and emitted state, callers, and startup-memory fields; the frame/startup-memory
test passes. Per-routine code/literal/runtime-helper attribution remains
absent.

v1.2.5 implementation: each routine reports reachable/emitted state,
callers, bytecode bytes, estimated native bytes, literal storage bytes,
runtime helpers, and helpers used exclusively by that routine. The memory
report also shows temporary-pool sizes and the source line for string
concatenation temporaries. Native-code size is explicitly an estimate based on
generated 6502 instruction encodings. Regression checks cover an uncalled
routine reporting zero emitted code, a live native routine with nonzero
attribution, literal-byte totals, helper ownership, and a temporary expression
source line.

## EXB-006: optimize for usable headroom, not just linked bytes

Status: **fixed in 1.2.5; retain regression cases**

Observed in: **1.2.2**

On these modules, the smallest executable file, the smallest linked `MAIN`,
and the safest runtime image are not always the same candidate. Native code,
extended instructions, runtime helper selection, fixed buffers, frames, and
dynamic startup data all trade space differently.

Suggested optimizer objectives/output:

1. Reject candidates that do not fit `MEMTOP`/`reserve-top`.
2. Reject candidates that cannot satisfy provable startup allocations.
3. Rank remaining candidates by the requested policy: speed, linked size, or
   post-startup headroom.
4. Report why the winner beat the alternatives.

An option such as `-optimize:headroom` would be useful for overlays loaded
under a cartridge or resident handler.

1.2.3 spot-check: `-optimize:size` and `-optimize:headroom` selected the
3,338-byte `native-hot` candidate (36,098 bytes of reported headroom), while
`-optimize:speed` selected `native-all` (6,666 bytes; 32,770 bytes of
headroom). The successful-candidate table reports size and headroom; estimated
cycles and a fuller winner rationale remain absent.

1.2.4 Mutineer-eX build: `MAINBBS` selected `native-hot-no-ext` at 20,811
bytes with 27,203 bytes of reported headroom. Runtime-bound startup arrays
remain excluded from the provable headroom, so this is not a guaranteed
runtime-free-memory figure.

v1.2.5 implementation: `-optimize:headroom` ranks fitting candidates by
post-startup headroom, using linked regions, known startup arrays, and the
largest reachable frame. The compact table reports each linked candidate's
size and headroom and marks the selected candidate. The regression verifies
that the selected candidate has maximal reported headroom and that no
candidate is selected when every linked candidate exceeds the provable startup
requirement. As before, runtime-bound arrays are reported as unquantified, not
silently treated as zero.

## EXB-007: large legacy-string frames need permanent regression tests

Status: **fixed in 1.2.5; retain regression cases**

Seen during: **1.2.1 to 1.2.2 migration**

The migration exposed these frame sizes:

| Routine | Observed frame |
| --- | ---: |
| `DiscoverFiles` | 1,299 bytes |
| two `ManageUsers` implementations | 259 bytes each |
| `AddDirectoryLine` | 269 bytes |

The causes included by-value legacy string parameters and multiple
simultaneously live `UCASE$`/string-expression temporaries. Converting inputs
to `CONST`, bounding strings, hoisting length/arithmetic, and removing
temporary-producing expressions reduced the affected built programs to an
88-byte largest frame. Current audited margins include RDCONF at 347 bytes
below the cartridge ceiling and CONFIG at 2,382 bytes.

Regardless of which changes belong in source versus compiler, exBASIC should
retain regression cases proving that:

- `CONST` string parameters do not copy the text into a 257-byte frame slot;
- bounded inputs/results preserve their capacity through calls;
- non-overlapping string temporaries reuse frame storage;
- expression lifetime ends at the earliest safe point;
- frame reports show the exact expression responsible for a large temporary.

v1.2.5 implementation: by-value STRING parameters use the largest bound
proven at all analyzed call sites, including bounded slices and concatenated
arguments; an unknown call site retains the legacy 255-character capacity.
`CONST` parameters remain reference-only. Local concatenation capacity is
propagated through assignments, and debug/memory reports identify the source
line of each hidden concatenation temporary. Regressions verify a 33-character
slice result (37-byte storage), a 35-character concatenation temporary
(39-byte storage), a 128-character by-value parameter (132-byte storage), and
the 259-byte safe fallback for a concatenated argument whose maximum exceeds
255. A 128-character caller bound passed through a `CONST` parameter also
produces a 129-character local result when concatenated with `"!"`. Two
sequential 129-character concat expressions reuse one 133-byte temporary pool.
The Mutineer-eX build's largest reachable frame is 88 bytes.

## EXB-008: infer bounded capacities through ordinary string code

Status: **fixed in 1.2.5; retain regression cases**

Compiler: **1.2.2**

Mutineer-eX frequently writes values such as:

```basic
Subj$ = L$[1, 33]
ToWho$ = L$[1, 40]
```

The maximum lengths are explicit, but a legacy destination or temporary can
still carry a 255-character capacity unless the program is manually
converted to bounded declarations and bounded function signatures.

Possible optimization:

- infer the maximum capacity of slices, literals, `LEFT$`/`RIGHT$`, and
  concatenations with known bounds;
- propagate that capacity through assignments and `CONST` arguments;
- allocate the smallest safe temporary;
- show the inferred capacity and fallback reason in `.mem`/debug output.

This should remain conservative at public/indirect boundaries, but local
inference would remove a substantial amount of repetitive annotation and
reduce accidental 257-byte allocations.

v1.2.5 implementation: capacity inference covers literals, statically
bounded slices, safe string functions, concatenation, local assignments, and
by-value call arguments with fully analyzed call sites. It never shrinks after
an unknown write/call or at a module boundary where external callers may
exist. Regression coverage exercises slice assignment through a `CONST`
parameter, capacity propagation through `CONST` calls, concatenation and its
temporary, and by-value parameter sizing.

## Project-side workarounds to revisit after compiler fixes

- Physical overlay/source splits for `MESSAGE`, `MSGOPS`, and `MBASE`.
- Explicit `-no-native -no-ext` on mapped message images.
- Explicit optimizer candidate choices on jobs/FMail and other constrained
  programs.
- Python-side `EXB_FREE` + arrays + frame + safety audits.
- Fixed/bounded string binders that provide explicit static storage and
  capacities, especially where unknown writes retain the legacy 255-character
  fallback.

