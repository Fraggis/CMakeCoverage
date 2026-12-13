# Architecture

## Design

CMakeCoverage is a CMake/CTest integration package, not a compiler-independent coverage framework. Its responsibilities are to configure instrumentation, coordinate test-time collection, and produce coverage reports.

The package has one public CMake API and two independent backends:

- LLVM source-based coverage.
- Microsoft native code coverage.

The common layer owns backend selection, compatibility checks, common targets, shared configuration, and the consumer-facing lifecycle. Backend modules own compiler-specific instrumentation and collector/report details.

## Consumer-facing contract

The intended entry point is:

```cmake
include(CMakeCoverage)
cmake_coverage_enable()
```

The intended backend selector is `CMAKE_COVERAGE_BACKEND`, with `AUTO`, `LLVM`, and `MSVC` values.

The common layer should expose consistent clean and export/report targets where meaningful. Backend-specific options should be namespaced, for example:

- `CMAKE_COVERAGE_LLVM_COV`
- `CMAKE_COVERAGE_LLVM_PROFDATA`
- `CMAKE_COVERAGE_MSVC_CONSOLE`

Common output and test-discovery settings should be backend-neutral where the semantics genuinely match.

These names are design targets, not a finalized compatibility contract. They should be confirmed before the first functional release.

## Backend boundaries

### LLVM

The LLVM backend owns Clang instrumentation flags, per-test profile handling, profile merging, LCOV generation, HTML output, and LLVM-specific validation.

### MSVC

The MSVC backend owns MSVC instrumentation, linker integration, Microsoft coverage collection, and report generation.

The two implementations have different instrumentation and collection lifecycles. Keep those details in their respective backends rather than hiding them behind a lowest-common-denominator implementation.

## CTest and CMake Tools

CTest remains responsible for deciding which tests run. Coverage collection must wrap or integrate with CTest without replacing its test selection and result semantics.

CMake Tools integration should be optional. The package may provide a common runner and stable target names for its coverage workflow, but command-line CMake/CTest and CI usage must not depend on VS Code.

## Scope and test discovery

Test discovery and registration validation need an explicit, configurable scope. The package must not silently assume that every test in an entire superbuild belongs to the consuming project.

The report pipeline must also respect the tests that belong to the configured scope and the tests actually executed. It must not accidentally consume unrelated result files merely because they share an output directory.

## Validation strategy

Before release, validate both backends in independent fixture projects:

- A small LLVM project using Clang and CTest.
- A small MSVC project using Visual Studio and Ninja where supported by the native collector.
- A superbuild fixture to verify test-discovery scoping.
- A CMake Tools workflow, in addition to command-line and CI workflows.

CppRefresh will be the first real consumer, but it must not be the only validation environment.
