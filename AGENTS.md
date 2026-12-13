# Agent instructions and continuation status

This file is the handoff point for future ChatGPT/agent sessions working on
CMakeCoverage. Read it before making changes, then inspect the current branch
and source files; this status is a snapshot, not a substitute for checking HEAD.

## Project purpose

CMakeCoverage is a CMake/CTest coverage integration package for C++ projects.
The intended design is one public CMake API with two independent compiler
backends:

- LLVM/Clang coverage.
- MSVC native coverage.

It is deliberately CMake/CTest-centric, not a general-purpose coverage
framework. CMake Tools integration is optional; command-line and CI workflows
must remain usable without VS Code.

The repository is currently private and under active development. The public
API and configuration are not stable.

## Working rules

- Work on the existing feature branch `design/common-api`, not `main`.
- Preserve the user's uncommitted local changes. Do not reset, clean, stage,
  commit, or push local changes unless explicitly asked.
- Do not claim tests pass unless they were actually run.
- The assistant can edit GitHub files/branches, but cannot run the user's
  Windows/Visual Studio/Clang toolchain. The user runs local validation and
  supplies logs.
- Inspect actual source and diffs before accepting agent summaries.
- Keep LLVM and MSVC implementations as separate backends. Avoid merging
  compiler-specific lifecycle logic into a monolithic implementation.
- CTest is the source of truth for test discovery and execution.
- Do not remove validation checks merely to make a report succeed.
- Keep consumer configuration generic and build-tree paths configurable.
- Do not introduce project-specific assumptions into reusable package code.
- No staging/committing/pushing to `main` without explicit authorization.

## User's environment

- Windows 11.
- Repository local path: `D:\Development\Programming\Projects\CMakeCoverage`.
- VS Code Insiders with CMake Tools.
- CMake executable: `C:\Program Files\CMake\bin\cmake.exe`.
- LLVM tools are from the Visual Studio Insiders installation:
  `C:\Program Files\Microsoft Visual Studio\18\Insiders\VC\Tools\Llvm\x64\bin\llvm-profdata.exe`
  and corresponding `llvm-cov.exe`.
- The example is configured with Ninja and the `llvm-ninja` preset.
- The user has synced the feature branch locally and opens the repository root
  in VS Code. Root `.vscode/settings.json` points CMake Tools at
  `examples/basic`.

## Branch and latest known state

- Repository: `Fraggis/CMakeCoverage` (private).
- Branch: `design/common-api`.
- Latest known HEAD at handoff:
  `f7f6e07932b077beba1c8390fba7342ab30d8803`
- Latest commit message: `fix: use supported CMake Tools test name substitution`.
- User's local checkout may be behind this HEAD; check before continuing.

The branch contains initial package scaffolding, architecture/configuration
docs, the extracted LLVM implementation, a basic consumer example, root-level
VS Code configuration, and a partially implemented CMake Tools coverage
runner. The MSVC backend has not yet been extracted, despite the intended
architecture and an example MSVC preset.

## Current implementation / workflow

- Public entry point: `include(CMakeCoverage)` (via `cmake/CMakeCoverage.cmake`).
- Main API currently includes `cmake_coverage_enable()` and the LLVM test
  registration helper `cmake_coverage_register_test(...)`.
- Backend selection uses the `CMAKECOVERAGE_BACKEND` cache variable with
  `AUTO`, `LLVM`, and `MSVC`.
- Common targets currently include `cmake_coverage_clean` and
  `cmake_coverage_report`.
- LLVM backend implementation lives under `cmake/backends/` and
  `cmake/scripts/llvm/`.
- Root VS Code settings are in `.vscode/`; they direct CMake Tools to
  `examples/basic`.
- Example source and presets are in `examples/basic/`.
- The example intentionally uses `enable_testing()` rather than
  `include(CTest)` to avoid CTest dashboard targets cluttering the CMake
  Tools target list. This still supports CTest registration and execution.
- The example has two registered tests: `example.math` and `example.text`.
- Build output is ignored via the repository `.gitignore` rule for nested
  `out/` directories.

## Latest local validation result

The user ran the VS Code CMake Tools coverage workflow.

Successful steps:
1. CMake Tools built `math_tests` and `text_tests`.
2. The pre-run target `cmake_coverage_clean` completed.
3. CMake Tools invoked the package runner for each test separately.
4. Both tests passed:
   - `example.math`
   - `example.text`
5. CTest wrote JUnit result files to relative paths under
   `coverage/results/`; the earlier invalid `${buildDirectory}` variable
   issue is resolved.
6. The post-run target `cmake_coverage_report` was invoked.

The report then failed during `llvm-cov export` with:

```
error: failed to load coverage:
'.../coverage/coverage.profdata':
Missing binary ID: 36cdf243f4a1545e4c4c44205044422e
error: could not load coverage information
```

This is the current blocking issue. The profile merge completed and
`llvm-cov` was reached; do not conflate this with the earlier JUnit result
problem, which is fixed.

## Important user correction about the current blocker

The user explicitly said:

> We know what this is since we have a PR for this in the LLVM project.

Therefore, do **not** ask the user to run generic diagnostic commands for
profile IDs, tool versions, or profile files as the first response. The user
expects us to identify the known LLVM issue/PR and understand its status.

The previous assistant attempted GitHub PR/issue searches using overly narrow
queries such as `"Missing binary ID" repo:llvm/llvm-project` and
`"binary ID" llvm-cov repo:llvm/llvm-project is:pr`, which returned no useful
result. That does not establish that no PR exists.

### Next task: identify the LLVM PR

1. Search the LLVM project broadly for the known Windows/COFF/PE coverage
   binary-ID issue. Try terminology and code-path variants, not only the exact
   error text. Relevant terms may include `llvm-cov`, `llvm-profdata`,
   `binary ID`, `binary-id`, `COFF`, `PE/COFF`, Windows, profile
   instrumentation, and coverage mapping.
2. Inspect candidate PR descriptions, discussion, patches, and merge status.
   Verify the issue actually explains this exact missing-binary-ID failure
   before concluding it is the one the user means.
3. Compare the user's toolchain version (Visual Studio 18 Insiders LLVM tools)
   with the PR's fix and LLVM release/commit status.
4. If the fix is already in a newer LLVM build, determine whether the user
   needs a newer toolchain or whether the current VS-bundled tools contain it.
   Do not assume version numbers without evidence.
5. If the PR is not discoverable, ask the user for its URL/number rather than
   continuing with unrelated diagnostics.
6. Once identified, decide whether CMakeCoverage should document a minimum
   LLVM version, detect the affected toolchain, or simply leave the issue to
   the LLVM toolchain. Do not add a workaround until the PR's scope and
   semantics are understood.

## CMake Tools / runner caveats to revisit

The log showed CMake Tools invoking CTest once per test with a filter, e.g.:

```
ctest.exe -T test --output-on-failure --output-on-failure
  --output-junit coverage/results/example.math.coverage.xml -R ^example\.m
```

The duplicate `--output-on-failure` is harmless but indicates the option is
set in more than one place. Inspect the preset and VS Code settings to remove
redundancy if appropriate.

The prior settings change replaced unsupported `${buildDirectory}` with the
relative JUnit output path `coverage/results/${testName}.coverage.xml`.
CMake Tools expanded `${testName}` correctly. Its working directory was the
build directory, and the clean target created the results directory.

The report error now occurs after JUnit processing. The current next step is
the LLVM PR, not more CMake Tools path debugging.

## Suggested continuation sequence

1. Read this file and inspect the latest branch HEAD.
2. Identify and verify the LLVM PR described by the user.
3. Explain whether it affects this toolchain and what the correct next action is.
4. After the LLVM issue is resolved or understood, rerun the report workflow.
5. Only then continue the package extraction: finish and independently test the
   MSVC backend, tighten the common API contract, review CMake Tools runner
   semantics, add regression coverage, and update docs.
6. Keep CppRefresh as the known-good reference consumer until both backends
   and the standalone example have been validated.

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
- CMake Tools support is optional; CLI and CI use must work without VS Code.
- Test discovery scope is configurable; report inputs must be limited to
  registered/in-scope tests that actually ran.
- The package should not force consumers to recreate compiler-specific
  instrumentation setup.
- The repository remains private until both backends are extracted, CppRefresh
  consumes the package, and docs/examples/license are ready.

