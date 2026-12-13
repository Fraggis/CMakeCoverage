# CMakeCoverage

A reusable CMake and CTest coverage package for projects using either LLVM source-based coverage or Microsoft native code coverage.

> **Project status:** Common API and LLVM backend extracted. MSVC backend extraction is next.

## Goals

- One consumer-facing CMake entry point for LLVM and MSVC coverage.
- Backend-specific implementations, kept separate where their instrumentation and collection lifecycles differ.
- CTest remains the source of truth for test execution.
- A consistent set of coverage targets and output conventions where the selected backend supports them.
- Optional integration with CMake Tools in VS Code; core functionality must also work from the command line and CI.
- No requirement for consumers to recreate compiler instrumentation, linker integration, or collector setup.

## Consumer interface

The package API is:

```cmake
include(CMakeCoverage)
cmake_coverage_enable()
```

Select the backend with `CMAKECOVERAGE_BACKEND`:

- `AUTO`: MSVC for the Microsoft compiler, LLVM for Clang.
- `LLVM`: explicitly require Clang.
- `MSVC`: explicitly require the Microsoft compiler.

The common targets are `cmake_coverage_clean` and
`cmake_coverage_report`. LLVM additionally provides
`cmake_coverage_register_test(NAME ... TARGET ...)` to associate CTest tests
with executable targets.

See [Configuration](docs/configuration.md), [Architecture](docs/architecture.md), and the [basic example](examples/basic/README.md).

## Planned backends

- **LLVM:** Clang source-based coverage, per-test profile collection, profile merging, LCOV export, and HTML reports.
- **MSVC:** Microsoft native code coverage collection and report generation.

The backends share the public API and common integration layer, but retain
separate implementations.

## Repository layout

```text
CMakeCoverage/
├── cmake/
│   ├── CMakeCoverage.cmake
│   ├── CMakeCoverageCommon.cmake
│   └── backends/
├── docs/
│   ├── architecture.md
│   └── configuration.md
├── examples/
│   └── basic/
│       ├── .vscode/
│       ├── CMakeLists.txt
│       ├── CMakePresets.json
│       └── src/ and tests/
├── tests/
└── CMakeLists.txt
```

## Requirements

The initial minimum CMake version is 3.21. Compiler, generator, configuration,
and external-tool requirements are backend-specific and will be documented
with each backend.
