# Architecture

## Purpose and boundaries

CMakeCoverage is a CMake and CTest integration package. It configures compiler
instrumentation, coordinates coverage collection around CTest, and generates
reports. It is not a compiler-independent coverage framework.

The package has one consumer-facing API and two independent backends:

- LLVM source-based coverage for Clang.
- Microsoft native code coverage for MSVC.

The common layer selects and validates a backend, establishes common targets,
and defines the consumer-facing lifecycle. Backend modules own compiler- and
collector-specific behaviour. The backends must not be forced into a
lowest-common-denominator implementation.

## Consumer-facing API

The public entry points are:

```cmake
include(CMakeCoverage)

# LLVM only; register after add_test() and before enabling coverage.
cmake_coverage_register_test(
    NAME   my.test
    TARGET my_test_executable
)

cmake_coverage_enable()
```

The registration function is an LLVM-specific capability because LLVM
collection associates a CTest test with an executable to isolate profile data.
The MSVC backend instruments eligible binaries and collects coverage around
the CTest invocation, so it does not require the same registration.

The LLVM backend instruments eligible targets in the configured CMake directory scope at configure time. It applies Clang source-based coverage compile and link options to targets already created in that scope. Call `cmake_coverage_enable()` after declaring those targets and tests.

The common targets are:

- `cmake_coverage_clean`: remove data from a previous coverage run.
- `cmake_coverage_report`: generate the reports supported by the selected
  backend from the current run's collected data.

The target names intentionally use a package-specific prefix to reduce
collisions with consumer targets.

## Configuration naming

Public cache variables use the `CMAKECOVERAGE_` prefix. The conventional
`CMAKE_` prefix is reserved for CMake's own variables and policies; this
package should not claim that namespace.

The backend selector is `CMAKECOVERAGE_BACKEND`, with values:

- `AUTO`: choose MSVC for the Microsoft compiler or LLVM for Clang.
- `LLVM`: require Clang.
- `MSVC`: require the Microsoft compiler.

Automatic selection does not silently fall back when a backend's tools or
other requirements are missing. Configuration must fail with an actionable
message.

Backend-specific configuration is namespaced, for example
`CMAKECOVERAGE_LLVM_COV` and `CMAKECOVERAGE_MSVC_CONSOLE`. Common settings
should be shared only when their semantics genuinely match.

## Backend boundaries

### LLVM

The LLVM backend owns Clang instrumentation, test-to-executable registration,
per-test profile isolation, profile merging, LCOV export, HTML generation, and
LLVM-specific validation.

The report pipeline must be scoped to tests in the configured discovery scope
and results from the current invocation. It must not consume unrelated or stale
JUnit files merely because they share an output directory.

### MSVC

The MSVC backend owns native instrumentation, linker integration for supported
generators, Microsoft coverage collection, and report generation. Its supported
generators, configurations, and report formats are documented by that backend.

The MSVC collection lifecycle differs from LLVM's per-test profile workflow.
That difference is intentional and should remain visible in the implementation.

## CTest and CMake Tools

CTest remains the source of truth for test selection and execution. Coverage
collection wraps or integrates with the CTest invocation without replacing its
selection semantics or hiding its exit status.

CMake Tools integration is optional. The package provides a common runner and
stable pre/post targets, but command-line CMake/CTest usage must also work
without VS Code. For LLVM, invoke each registered test separately with its own
CTest JUnit output file. For MSVC, invoke CTest through the package runner so
the Microsoft collector wraps the test run.

## Scope and build-tree isolation

The two backends have different scope semantics.

For LLVM, `CMAKECOVERAGE_TEST_DISCOVERY_ROOT` selects the source-directory
tree whose CTest tests are discovered and validated for registration. It also
defines the CMake directory scope in which eligible targets are automatically
instrumented. Tests registered outside that scope remain accepted for
compatibility, but their executable targets are not automatically
instrumented.

The MSVC backend does not use
`CMAKECOVERAGE_TEST_DISCOVERY_ROOT`. It recursively examines the CMake
directory tree for eligible executable, shared-library, and module-library
targets to instrument. MSVC collection then wraps the selected CTest
invocation; test-to-executable registration is not part of this backend.

Coverage profiles, test results, and reports default to locations inside the
binary tree. Concurrent build trees must not share mutable coverage state by
default. Explicitly shared output locations are unsupported unless a backend
documents otherwise.

## Compatibility and support policy

The minimum CMake version is 3.27, which supports generator expressions in
MSVC linker-launcher properties. Supported compiler, generator, configuration,
and collector combinations are backend-specific and must be tested independently.

The common report target means "generate the reports supported by this
backend"; it does not promise identical report formats or coverage metrics
across LLVM and MSVC.

## Validation strategy

The MSVC Visual Studio generator workflow is covered by an end-to-end
integration test in CI using the Microsoft collector. The MSVC Ninja paths
have focused test-fixture coverage, but an end-to-end run using the real
Microsoft collector with Ninja has not been established.

LLVM validation uses Clang and CTest fixtures. Superbuild fixtures verify
discovery and instrumentation scope. CMake Tools workflows are also exercised
in addition to command-line and CI workflows.

CppRefresh will be the first real consumer, but it must not be the only
validation environment.
