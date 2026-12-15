# Configuration

This document describes the consumer configuration contract for both coverage backends.

## Requirements

### General

- CMake 3.27 or newer.

### VS Code Test Explorer

The VS Code Test Explorer workflow currently requires the
[CMake Tools `feature/coverage-runner` development branch](https://github.com/Fraggis/vscode-cmake-tools/tree/feature/coverage-runner).
This is a temporary requirement while the coverage-runner integration is
developed for potential upstream inclusion. The command-line workflows do not
require this CMake Tools integration.

### MSVC backend

- Windows and the Microsoft compiler (`cl.exe`).
- A Visual Studio installation with Microsoft's **Code Coverage command-line tool** (`Microsoft.CodeCoverage.Console.exe`) installed.
- PowerShell 7 (`pwsh`) for MSVC coverage collection and LCOV conversion.
- A Debug configuration.
- The Visual Studio or Ninja generator.

## Add CMakeCoverage to a project

The recommended initial integration uses FetchContent:

```cmake
include(FetchContent)

FetchContent_Declare(
    CMakeCoverage
    GIT_REPOSITORY https://github.com/Fraggis/CMakeCoverage.git
    GIT_TAG        <pinned-version-or-commit>
)

FetchContent_MakeAvailable(CMakeCoverage)

list(APPEND CMAKE_MODULE_PATH "${cmakecoverage_SOURCE_DIR}/cmake")
include(CMakeCoverage)
```

## Enable coverage

Declare the targets and CTest tests first, then call `cmake_coverage_enable()`:

```cmake
set(CMAKECOVERAGE_BACKEND AUTO)
# add_test() calls and LLVM test registrations go above this point.
cmake_coverage_enable()
```

The backend selector accepts:

| Value | Selection |
|---|---|
| `AUTO` | MSVC for the Microsoft compiler; LLVM for Clang |
| `LLVM` | Explicitly require Clang |
| `MSVC` | Explicitly require the Microsoft compiler |

Unsupported compilers, generators, and missing tools produce a configuration error. The MSVC backend requires Debug: Ninja rejects a non-Debug build type during configuration, while Visual Studio configurations other than Debug are rejected when their build targets run.

## LLVM test registration

The LLVM backend associates each CTest test with its executable target to isolate profile data:

```cmake
cmake_coverage_register_test(
    NAME   unit.parser
    TARGET parser_tests
)
```

The test must already have been declared with `add_test()`, and the target must be an executable. MSVC does not require this registration. Registered test names are also used as JUnit result filenames; avoid path separators, Windows-invalid filename characters, control characters, semicolons, trailing dots or spaces, and reserved Windows device names (for example `CON` or `NUL`). Registration is LLVM-only and is rejected whenever the selected backend is MSVC, including registration attempted before `cmake_coverage_enable()`.

The discovery root controls automatic instrumentation, not whether registration
is permitted. Tests registered against targets outside this directory tree
remain accepted for compatibility, but those targets are not automatically
instrumented. CMakeCoverage emits a warning for these registrations. Manually
instrument an outside target if it should contribute coverage. An outside
test that produces no profile is skipped during report generation; an outside
test that produces a profile is included, along with its executable, in the
report. Tests inside the discovery root remain subject to normal profile
validation.

The collector is discovered in the Visual Studio installation associated with the compiler. If automatic discovery does not find it, set `CMAKECOVERAGE_MSVC_CONSOLE` to the full path of `Microsoft.CodeCoverage.Console.exe`.

MSVC instruments executable, shared-library, and module-library targets in the top-level CMake build. Visual Studio generators use an MSBuild target after the build step; Ninja uses a linker launcher. Other generators are rejected.

The collector records instrumented binaries executed during the CTest invocation, including test fixtures started by tests. It does not require per-test registration.

MSVC produces LCOV line and function coverage. Branch coverage is not available from the native collector. Function records are omitted for a source file when function names are ambiguous; line coverage remains available.

## LLVM toolchain on Windows

The tracked example preset uses the standard `clang-cl` executable name. Create an untracked `CMakeUserPresets.json` beside `CMakePresets.json` to point to your local LLVM executables. A ready-to-copy template is provided in [`examples/basic/CMakeUserPresets.example.json`](../examples/basic/CMakeUserPresets.example.json). Copy it to `examples/basic/CMakeUserPresets.json` and replace the three paths with executables from the same LLVM build. The local preset adds `llvm-local` configure, build, and test presets while inheriting the tracked LLVM settings.

Alternatively, set `CMAKE_CXX_COMPILER`, `CMAKECOVERAGE_LLVM_COV`, and `CMAKECOVERAGE_LLVM_PROFDATA` through your own user preset or CMake configuration.

## Common targets and output

Run `cmake_coverage_clean` before each coverage collection, then run the selected backend's test workflow and build `cmake_coverage_report`. Cleaning is required to prevent profile data and JUnit results from earlier runs being included in the next report.

Cleaning opens a session for one report attempt. A report attempt consumes that
session even if it fails; clean and collect again before retrying or generating
another report. Reconfiguring the build also invalidates the session. A session
may contain multiple test invocations. If collection is abandoned or restarted
before reporting, clean again: the package cannot distinguish those invocations
from an intentional combined collection. Do not run clean, collection, or
reporting concurrently in the same build tree.
Cleaning or attempting a report removes the previous backend report, including
LLVM's generated HTML, so a failed attempt does not leave an old report in place.

Both backends provide:

| Target | Purpose |
|---|---|
| `cmake_coverage_clean` | Remove data from a previous coverage run |
| `cmake_coverage_report` | Generate the report supported by the selected backend |

Both write `coverage.info` under `CMAKECOVERAGE_OUTPUT_DIR`, which defaults to `${CMAKE_BINARY_DIR}/coverage`.

For MSVC, run tests through the package runner so the Microsoft collector wraps CTest. For LLVM, use the CTest workflow configured for per-test JUnit output and profile isolation. The VS Code CMake Tools workflow uses the common package runner and the same clean/report targets.

## Backend-specific settings

- LLVM: `CMAKECOVERAGE_LLVM_COV`, `CMAKECOVERAGE_LLVM_PROFDATA`, `CMAKECOVERAGE_LLVM_IGNORE_FILENAME_REGEX`, `CMAKECOVERAGE_LLVM_COV_EXPORT_ARGS`, `CMAKECOVERAGE_LLVM_COV_SHOW_ARGS`.
- MSVC: `CMAKECOVERAGE_MSVC_CONSOLE`.

The LLVM argument settings let consumers pass additional arguments directly to
`llvm-cov export` and `llvm-cov show` without requiring CMakeCoverage to add a
package setting for every LLVM option. Each setting is a CMake list: specify
one command-line argument per list item, keeping an option and its value as
separate items when appropriate. The lists are appended to their respective
commands and default to empty. For example, to require binary-ID consistency
during LCOV export:

```cmake
set(CMAKECOVERAGE_LLVM_COV_EXPORT_ARGS
    --check-binary-ids
)
```

These arguments are passed through as supplied. Consumers are responsible for
using options supported by their installed LLVM version and avoiding conflicts
with arguments managed by CMakeCoverage. The package's LCOV structural
validation remains enabled regardless of the additional LLVM arguments.

## Command-line test execution

The package does not require VS Code to generate reports.

For LLVM, run each registered test separately and write its JUnit result to the
matching file under `CMAKECOVERAGE_TEST_RESULT_DIR`. For example, from a build
directory named `build`:

```powershell
ctest --test-dir . -R '^unit.parser$' --output-junit coverage/results/unit.parser.coverage.xml --output-on-failure
```

Repeat this for each registered test that should contribute to the report,
then build `cmake_coverage_report`.

For MSVC, the collector must wrap CTest. From the build directory, invoke:

```powershell
pwsh -NoProfile -File <CMakeCoverage-source>/cmake/scripts/coverage-runner.ps1 ctest.exe --test-dir . --output-on-failure
```

The runner reads the configured collector path from `CMakeCache.txt`, collects
the CTest run, and returns CTest's exit code. Then build
`cmake_coverage_report`. The same runner is used by CMake Tools through its
coverage-runner protocol.
