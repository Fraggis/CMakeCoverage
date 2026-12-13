# Configuration

This document describes the planned consumer configuration contract. Backend
options will become available as their implementations are extracted.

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

## Register LLVM coverage tests

The LLVM backend needs an explicit association between each CTest test and the
executable target it runs. Register each eligible test after enabling coverage:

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

Planned LLVM settings:

- `CMAKECOVERAGE_LLVM_COV`
- `CMAKECOVERAGE_LLVM_PROFDATA`
- `CMAKECOVERAGE_LLVM_IGNORE_FILENAME_REGEX`

Planned MSVC settings:

- `CMAKECOVERAGE_MSVC_CONSOLE`
- `CMAKECOVERAGE_MSVC_OUTPUT`

These backend options are provisional until extraction and fixture testing
confirm their precise types, defaults, and behaviour. Avoid depending on them
before the corresponding backend is implemented.
