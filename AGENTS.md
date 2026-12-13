# Agent instructions and project status

Read this file before continuing work. Then inspect the current branch and
relevant source files; this status is a snapshot, not a substitute for checking
the repository's actual HEAD and working tree.

## Immediate project goal and priorities

The immediate goal is to make CMakeCoverage publishable as a clear, working
reference implementation for an upstream CMake Tools coverage-integration fix.

Priorities, in order:

1. **Keep the current working example understandable and reproducible.**
   Resolve the known LLVM toolchain prerequisite, document it precisely, and
   ensure the existing coverage workflow can be demonstrated.
2. **Document external prerequisites and integration limitations.**
   The LLVM PE/COFF binary-ID support is not yet available in the user's
   currently used toolchain unless they build LLVM with the relevant upstream
   change. The required CMake Tools change has not yet been proposed as a PR.
   Document both facts and the steps needed to reproduce/use the reference
   implementation. Do not hide these dependencies or imply they are already
   upstream.
3. **Prepare the repository for publication as a useful reference.**
   Keep the public API, example, runner behavior, architecture, and setup
   instructions coherent enough that the repository can be inspected and used
   when preparing the CMake Tools PR. Prefer focused changes that improve
   clarity, correctness, and reproducibility.
4. **Continue the package extraction in focused increments.**
   Preserve the agreed common API and separate LLVM/MSVC backend design.
   Do not expand scope just to make the repository look feature-complete before
   the reference implementation is useful.

### Explicitly out of scope for now

- Do **not** set up GitHub Actions, CI pipelines, build matrices, release
  automation, or artifact publishing. The user does not want to spend time on
  CI infrastructure at this stage.
- Do **not** build or distribute convenience LLVM binaries, checked-in tool
  bundles, or downloadable LLVM artifacts. Document how a developer can build
  LLVM with the required change and point to the upstream PR instead.
- Do **not** spend time designing a long-term binary distribution or
  toolchain-management strategy.
- Do **not** start or submit the CMake Tools PR unless the user explicitly asks.
  The purpose of this repository work is to provide a concrete reference for
  that future PR.
- Do not introduce unrelated refactors, broad compatibility work, or
  speculative workarounds for the known LLVM issue.

Use documentation as the solution for both external prerequisites at this
stage. The LLVM prerequisite concerns PE/COFF binary-ID support; the separate
CMake Tools prerequisite concerns the extension's coverage-runner integration.

## Project purpose and architecture

CMakeCoverage is a CMake/CTest coverage integration package for C++ projects.
The intended design is one public CMake API with two independent compiler
backends:

- LLVM/Clang source-based coverage.
- MSVC native coverage.

It is deliberately CMake/CTest-centric, not a general-purpose coverage
framework. CMake Tools integration is optional; command-line workflows must
remain usable without VS Code.

Keep compiler-specific instrumentation and collection logic in separate
backend modules. CTest remains the source of truth for test selection and
execution. The package should not force consumers to recreate compiler-specific
instrumentation setup.

## Scope and change discipline

Keep implementation changes tied to the problem being solved. A change should
have a clear requirement, demonstrated defect, or necessary consequence of the
chosen design.

Before changing existing behavior:

1. Identify the original requirement or defect.
2. Trace the relevant behavior to its source and determine why it was added.
3. Establish whether the proposed change actually affects the reported problem.
4. Prefer the smallest complete change that addresses it.

Do not add defensive validation, extra abstractions, compatibility paths,
configuration options, fallback behavior, or test infrastructure merely because
they might be useful. Add them only when a concrete requirement or demonstrated
failure justifies their cost.

Do not expand a task to fix adjacent or pre-existing behavior unless it blocks
the requested outcome or the scope is explicitly agreed. In particular, keep
CMakeCoverage's runner integration separate from CMake Tools' existing LCOV
parsing and validation. Do not duplicate or strengthen parser validation in the
runner unless evidence shows that the runner introduces a requirement the
existing CMake Tools path does not already satisfy.

Tests should demonstrate the behavior required by the change and protect
relevant existing behavior. Avoid adding broad test frameworks or unrelated
coverage solely to make a change appear more complete.

Review the resulting diff from a maintainer's perspective. Every added
condition, helper, setting, file, and test should be explainable in terms of the
problem it solves. Prefer a focused, easy-to-review patch over speculative
hardening or opportunistic cleanup.

If a potentially useful improvement is outside the task, record it as a
separate follow-up rather than implementing it opportunistically. Ask before
broadening scope when the trade-off is material.

## Working rules

- Record decisions as concise, actionable instructions or neutral project
  context. Do not copy conversational comments, chat excerpts, or first-person
  statements into this file. Translate them into durable guidance that explains
  the required behavior and its rationale.
- Work on the existing feature branch `design/common-api`, not `main`,
  unless the user explicitly changes that instruction.
- Preserve the user's uncommitted local changes. Do not reset, clean, stage,
  commit, or push local changes unless explicitly asked.
- Do not claim tests pass unless they were actually run.
- The assistant can edit GitHub files/branches, but cannot run the user's
  Windows/Visual Studio/Clang toolchain. The user runs local validation and
  supplies logs.
- Inspect actual source and diffs before accepting agent summaries.
- Keep consumer configuration generic and build-tree paths configurable.
- Do not put the user's machine-specific paths into tracked package files,
  presets, or documentation as if they were portable defaults. They may be
  shown only as clearly labelled examples from the user's environment.
- Do not remove validation checks merely to make a report succeed.
- No staging/committing/pushing to `main` without explicit authorization.

## User's environment

- Windows 11.
- CMakeCoverage local path:
  `D:\Development\Programming\Projects\CMakeCoverage`.
- VS Code Insiders with CMake Tools.
- CMake executable:
  `C:\Program Files\CMake\bin\cmake.exe`.
- A local LLVM source checkout/build exists at:
  `D:/Development/Programming/Projects/LLVM/llvm-project/build-msvc-debug/`.
- The local LLVM build's tools are under its `bin` directory, including
  `clang-cl.exe`, `llvm-cov.exe`, and `llvm-profdata.exe`.
- The example's `llvm-ninja` preset now reads `LLVM_BUILD_DIR` from the
  environment and selects all three executables from that one build. The
  variable should point to the LLVM build root, not its `bin` directory.
- This path was found in the CppRefresh `CMakePresets.json` preset
  `llvm-clang-cl-coverage-debug`. Treat it as user-local context only; never
  hardcode it into CMakeCoverage.
- The user is using Ninja for the CMakeCoverage LLVM example.
- The user has synced the feature branch locally and opens the repository root
  in VS Code. Root `.vscode/settings.json` points CMake Tools at
  `examples/basic`.

## External prerequisites that must be documented

### LLVM PE/COFF binary IDs

The relevant upstream LLVM change is:

- LLVM PR #250006: **[COFF] Add build ID support for PE images**
- https://github.com/llvm/llvm-project/pull/250006

The missing binary ID error from `llvm-cov export` is the Windows PE/COFF
binary-ID support gap addressed by this PR. The patch extracts the raw 16-byte
RSDS GUID from the PE image and exposes it as the binary ID; it intentionally
does not include the PDB age or path.

Until this support is available in a released/installed LLVM toolchain, a
developer testing this Windows workflow needs LLVM built from source with the
PR's change applied. The user's local build is at the path above. Document the
upstream PR and build prerequisite; do not prescribe generic profile-ID
diagnostics or invent a minimum LLVM release number. Check the PR's current
state before making claims about whether it has merged or shipped.

Do not distribute prebuilt LLVM tools as part of this project at this stage.

### CMake Tools integration change

The current CMakeCoverage workflow also relies on a CMake Tools integration
change that has not yet been proposed upstream. This repository is being
prepared as the concrete reference implementation for that change.

Document the current integration requirement and any known limitation in the
CMake Tools documentation/example setup. Be precise about what the current
extension supports and what the proposed change would enable; inspect the
actual extension implementation/source when describing behavior. Do not claim
the change is upstream or available in a released extension. Do not start the
PR automatically.

Do not create a CI project or release automation to validate or distribute
this integration. A clear manual reproduction path and recorded local test
results are sufficient for the present milestone.

## Branch and latest known state

- Repository: `Fraggis/CMakeCoverage` (currently private; publication is the
  immediate goal once the reference implementation and documentation are
  ready).
- Working branch: `design/common-api`.
- Recent commits on this branch include the local LLVM preset and documentation
  updates (`7291065`, `6940d39`, `5fede45`). Recheck the actual branch head.

Check the actual remote and local HEAD before continuing; this snapshot may
become stale.

The branch contains initial package scaffolding, architecture/configuration
docs, the extracted LLVM implementation, a basic consumer example, root-level
VS Code configuration, and a partially implemented CMake Tools coverage
runner. The MSVC backend extraction is not yet complete.

## Current implementation / workflow

- Public entry point: `include(CMakeCoverage)` via
  `cmake/CMakeCoverage.cmake`.
- Main API currently includes `cmake_coverage_enable()` and the LLVM test
  registration helper `cmake_coverage_register_test(...)`.
- Backend selection uses `CMAKECOVERAGE_BACKEND` with `AUTO`, `LLVM`, and
  `MSVC`.
- Common targets currently include `cmake_coverage_clean` and
  `cmake_coverage_report`.
- LLVM backend implementation lives under `cmake/backends/` and
  `cmake/scripts/llvm/`.
- Root VS Code settings are in `.vscode/`; they direct CMake Tools to
  `examples/basic`.
- Example source and presets are in `examples/basic/`.
- The example intentionally uses `enable_testing()` rather than
  `include(CTest)` to avoid CTest dashboard targets cluttering the CMake
  Tools target list.
- The example has two registered tests: `example.math` and `example.text`.
- Build output is ignored via the repository `.gitignore` rule for nested
  `out/` directories.

## Latest local validation result

The user ran the VS Code CMake Tools coverage workflow.

Successful steps:

1. CMake Tools built `math_tests` and `text_tests`.
2. The pre-run target `cmake_coverage_clean` completed.
3. CMake Tools invoked the package runner for each test separately.
4. Both tests passed: `example.math` and `example.text`.
5. CTest wrote JUnit result files under `coverage/results/`; the earlier
   unsupported `${buildDirectory}` substitution issue is resolved.
6. The post-run target `cmake_coverage_report` was invoked.

The report failed during `llvm-cov export` with the following diagnostic:

```
error: failed to load coverage:
'.../coverage/coverage.profdata':
Missing binary ID: 36cdf243f4a1545e4c4c44205044422e
error: could not load coverage information
```

This failure is understood and corresponds to the PE/COFF binary-ID support
described in LLVM PR #250006. Do not restart generic diagnostics. The next
technical validation should use LLVM built with that change, then rerun the
existing workflow and record the result.

## CMake Tools / runner details to retain

The log showed CMake Tools invoking CTest once per test with a filter, for
example:

```
ctest.exe -T test --output-on-failure --output-on-failure
  --output-junit coverage/results/example.math.coverage.xml -R ^example\\.m
```

Both tests passed and the JUnit output paths were expanded correctly. The
duplicate `--output-on-failure` appears to come from more than one
configuration point; remove redundancy only after confirming the relevant
CTest args source.

The report error happens after JUnit processing. Do not regress the working
runner/result-file path behavior while documenting or refining CMake Tools
integration.

## Immediate next steps

1. Read this file and inspect actual branch HEAD and working-tree state.
2. Review the current example, presets, runner, README, and configuration docs.
3. The example preset and documentation now select `clang-cl`, `llvm-cov`,
   and `llvm-profdata` from the same `LLVM_BUILD_DIR`. Have the user configure
   that environment variable to their local build and rerun from a fresh
   CMake build directory (the compiler path is cached).
4. Document the CMake Tools integration dependency as a proposed/unsubmitted
   upstream change, with a reproducible description of the current reference
   workflow. Inspect the actual CMake Tools extension source before describing
   unsupported or newly required behavior.
5. Have the user run the existing example with their local LLVM build and
   record the outcome. Do not ask them to repeat diagnostics already resolved.
6. Make only the focused fixes needed to make the reference implementation
   accurate, reproducible, and ready for publication.
7. Review licensing and ensure the repository has a suitable license before
   making it public. Do not assume a license.
8. Publish readiness is the milestone. CI, automated release workflows, and
   convenience LLVM binaries are explicitly deferred.
9. After publication/reference readiness, continue the MSVC backend extraction
   and broader package validation as separately scoped work.

## Architecture decisions already agreed

- Package name: CMakeCoverage.
- One public CMake entry point and common API.
- Separate LLVM and MSVC backend modules.
- Common layer owns backend selection, compatibility checks, common targets,
  output conventions, and shared lifecycle.
- LLVM backend owns Clang instrumentation, per-test profiles, profile merge,
  LCOV and HTML generation.
- MSVC backend owns native instrumentation, Visual Studio targets hook,
  Ninja linker launcher, Microsoft collector and report generation.
- CTest remains the source of truth.
- CMake Tools support is optional; CLI workflows must work without VS Code.
- Test discovery scope is configurable; report inputs must be limited to
  registered/in-scope tests that actually ran.
- Common report target means reports supported by the selected backend, not
  identical report formats or metrics.
