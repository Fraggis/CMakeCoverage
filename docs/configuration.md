# Configuration

This document describes the current consumer configuration contract. The LLVM backend is extracted; MSVC extraction is still in progress.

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

# FetchContent exposes this source directory for the declared dependency.
list(APPEND CMAKE_MODULE_PATH "${cmakecoverage_SOURCE_DIR}/cmake")
include(CMakeCoverage)
```

The package's root CMakeLists.txt is safe to add as a subdirectory; it only
calls `project()` and includes CTest when configured as the top-level project.
The package is also intended to support vendoring and package-manager
integration.

## Enable coverage

Call the API after the project has enabled its compiler languages and after
the relevant targets and CTest tests have been declared:

```cmake
set(CMAKECOVERAGE_BACKEND AUTO)
# add_test() calls and coverage registrations go above this point.
cmake_coverage_enable()
```

The backend selector accepts:

| Value | Selection |
|---|---|
| `AUTO` | MSVC for the Microsoft compiler; LLVM for Clang |
| `LLVM` | Explicitly require Clang |
| `MSVC` | Explicitly require the Microsoft compiler |

Unsupported compilers and missing backend implementations or tools produce a
configuration error. AUTO does not silently substitute a different backend.

## Select the LLVM toolchain on Windows

The LLVM compiler and coverage utilities must come from the same LLVM build.
For Windows PE/COFF coverage, that build must also include PE image binary-ID
support from [LLVM PR #250006](https://github.com/llvm/llvm-project/pull/250006).

Keep machine-specific tool paths out of the tracked `CMakePresets.json`.
The recommended setup is to install a user configuration from
[DeveloperEnvironment.Configurations](https://github.com/Fraggis/DeveloperEnvironment.Configurations).
Its `CMakeCoverage` package deploys `examples/basic/CMakeUserPresets.json`,
which defines `llvm-ninja-local` and inherits from the tracked `llvm-ninja`
preset. The user preset sets `CMAKE_CXX_COMPILER`, `CMAKECOVERAGE_LLVM_COV`,
and `CMAKECOVERAGE_LLVM_PROFDATA` to executables from one local LLVM build.

The configuration package currently contains maintainer-local paths. Adjust
the installed user preset when using a different LLVM installation. Because
`CMakeUserPresets.json` is user-specific and untracked, these changes remain
outside the CMakeCoverage project history. Restart VS Code after installing
or editing the user preset so CMake Tools reloads the preset list. Do not mix
a compiler from one LLVM installation with coverage tools from another.

## Register LLVM coverage tests

The LLVM backend needs an explicit association between each CTest test and the
executable target it runs. Register each eligible test before enabling coverage:

```cmake
cmake_coverage_register_test(
    NAME   unit.parser
    TARGET parser_tests
)
```

The test name must match the name passed to `add_test()`. The target must be an
executable target. This registration is not required by the MSVC backend.

## Common targets

After successful backend configuration, these targets are available:

| Target | Purpose |
|---|---|
| `cmake_coverage_clean` | Remove data from a previous coverage run |
| `cmake_coverage_report` | Generate reports from collected coverage data |

A typical command-line workflow is:

```powershell
cmake --build build --target cmake_coverage_clean
ctest --test-dir build --output-on-failure
cmake --build build --target cmake_coverage_report
```

The exact test invocation may require backend-specific arguments or a
backend-provided runner. See the backend documentation.

## Configuration namespace

Package settings use the `CMAKECOVERAGE_` prefix. The `CMAKE_` prefix is
reserved for CMake's own variables.

Planned common settings include:

| Setting | Initial default | Meaning |
|---|---|---|
| `CMAKECOVERAGE_BACKEND` | `AUTO` | Backend selection |
| `CMAKECOVERAGE_OUTPUT_DIR` | `${CMAKE_BINARY_DIR}/coverage` | Report output directory |
| `CMAKECOVERAGE_TEST_DISCOVERY_ROOT` | Consumer source root | CMake directory scope for test discovery |
| `CMAKECOVERAGE_TEST_RESULT_DIR` | Backend-managed build-tree path | Test result files |

LLVM settings:

- `CMAKECOVERAGE_LLVM_COV`
- `CMAKECOVERAGE_LLVM_PROFDATA`
- `CMAKECOVERAGE_LLVM_IGNORE_FILENAME_REGEX`

Planned MSVC settings:

- `CMAKECOVERAGE_MSVC_CONSOLE`
- `CMAKECOVERAGE_MSVC_OUTPUT`

The LLVM settings are available in the extracted backend. The MSVC settings remain provisional until that backend is extracted.
