# CMakeCoverage

A reusable CMake and CTest coverage package for projects using either LLVM source-based coverage or Microsoft native code coverage.

> **Project status:** Initial architecture and repository scaffold. The coverage backends have not yet been extracted or implemented in this repository.

## Goals

- One consumer-facing CMake entry point for LLVM and MSVC coverage.
- Backend-specific implementations, kept separate where their instrumentation and collection lifecycles differ.
- CTest remains the source of truth for test execution.
- A consistent set of coverage targets and output conventions where the selected backend supports them.
- Optional integration with CMake Tools in VS Code; core functionality must also work from the command line and CI.
- No requirement for consumers to recreate compiler instrumentation, linker integration, or collector setup.

## Intended consumer interface

The intended interface is:

```cmake
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_LIST_DIR}/path/to/CMakeCoverage/cmake")
include(CMakeCoverage)

set(CMAKE_COVERAGE_BACKEND AUTO) # AUTO, LLVM, or MSVC
cmake_coverage_enable()
```

The exact options and lifecycle will be finalized as the existing implementations are extracted and tested.

## Planned backends

- **LLVM:** Clang/clang-cl source-based coverage, per-test profile collection, profile merging, LCOV export, and HTML reports.
- **MSVC:** Microsoft native code coverage collection and report generation.

The backends will share the public API and common integration layer, but will not be forced into a single implementation.

## Planned repository layout

```text
CMakeCoverage/
├── cmake/
│   ├── CMakeCoverage.cmake
│   ├── backends/
│   │   ├── llvm/
│   │   └── msvc/
│   └── scripts/
├── docs/
│   └── architecture.md
├── tests/
│   ├── fixtures/
│   ├── llvm/
│   └── msvc/
├── CMakeLists.txt
└── README.md
```

## Current status

The first step is to define the shared API and backend-selection rules, then extract each backend from the existing CppRefresh implementation. The package will not be considered ready until both backends have been validated in independent consumer projects.

## Requirements

The package is designed for CMake projects that use CTest. Backend-specific compiler and Microsoft coverage tooling requirements will be documented with each backend.
