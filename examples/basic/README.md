# Basic CMakeCoverage example

This standalone C++ project demonstrates both coverage backends. It contains a
library, two test executables, and two CTest tests so the report receives data
from more than one test process.

The example deliberately leaves a few paths uncovered:

- `example::classify()` is tested with negative and positive values, but not
  zero.
- `example::is_even()` is not called by either test.

The `example::normalize_label()` function is fully exercised: the text test
covers both the empty-input early return and the non-empty transformation path.
This gives us one source file to compare across backends while the math example
continues to demonstrate incomplete coverage.

LLVM reports line, function, and branch coverage. The MSVC native collector
reports line and function coverage; branch coverage availability depends on the
collector and report format.

## Prerequisites

- Windows 10/11
- CMake 3.21 or newer
- Ninja or a Visual Studio generator supported by the installed CMake version
- VS Code with CMake Tools and C/C++ extensions
- PowerShell 7 (`pwsh`) for the coverage runner
- For LLVM: a local LLVM build containing `clang-cl.exe`, `llvm-profdata.exe`,
  and `llvm-cov.exe`, including PE/COFF binary-ID support from
  [LLVM PR #250006](https://github.com/llvm/llvm-project/pull/250006)
- For MSVC: Visual Studio C++ Build Tools with the Code Coverage component

For LLVM, install the CMakeCoverage user configuration from
[DeveloperEnvironment.Configurations](https://github.com/Fraggis/DeveloperEnvironment.Configurations)
to deploy the local-toolchain user preset. Edit its paths if your LLVM build is
in a different location.

For MSVC, open VS Code from a Visual Studio Developer PowerShell so that
`cl.exe` and the matching Visual Studio environment are available.

## Open in VS Code

1. Open the CMakeCoverage repository root in VS Code.
2. Install the recommended extensions when prompted.
3. Select **LLVM coverage (Ninja)** or **MSVC native coverage (Ninja)**.
   To use a Visual Studio generator, add a machine-specific `msvc-vs` preset
   to the untracked `CMakeUserPresets.json`, using the Visual Studio generator
   name reported by `cmake --help` for the installed Visual Studio version.
4. Configure and build using the CMake Tools status-bar actions.
5. Run the tests from the CMake Tools Test Explorer with coverage.
6. Generate the report using the configured post-run target.

CMake Tools is configured at the repository root to use this example as its
active CMake project. Both backends write `coverage/coverage.info` under
their respective build directories.

## Command line

LLVM:

```powershell
cmake --preset llvm-ninja
cmake --build --preset llvm-ninja
cmake --build out/build/llvm-ninja --target cmake_coverage_clean
ctest --preset llvm-ninja --output-on-failure
cmake --build out/build/llvm-ninja --target cmake_coverage_report
```

MSVC Ninja:

```powershell
cmake --preset msvc-ninja
cmake --build --preset msvc-ninja
cmake --build out/build/msvc-ninja --target cmake_coverage_clean
# Run CTest through the CMakeCoverage runner (see the repository VS Code setup).
cmake --build out/build/msvc-ninja --target cmake_coverage_report
```

For a Visual Studio generator, configure the local `msvc-vs` user preset,
then build and clean using the Debug configuration:

```powershell
cmake --preset msvc-vs
cmake --build --preset msvc-vs
cmake --build --preset msvc-vs --target cmake_coverage_clean
# Run tests through CMake Tools Test Explorer with coverage.
cmake --build --preset msvc-vs --target cmake_coverage_report
```

The MSVC collector must wrap the CTest invocation; running CTest directly does
not collect native coverage.

## Notes

- The tracked LLVM preset remains machine-independent; user-specific LLVM paths
  belong in the untracked CMakeUserPresets.json.
- Visual Studio generator names are version-specific, so the shared presets do
  not select a particular Visual Studio release.
- The example references CMakeCoverage directly from this checkout.
- The project uses enable_testing() rather than include(CTest) to avoid adding
  CTest dashboard targets to the CMake Tools target list.
