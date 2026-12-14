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

LLVM reports statement, function, and branch coverage. The MSVC native
collector provides statement and function coverage, but its branch records
currently report no covered branches and therefore do not provide meaningful
branch-coverage measurements.

## Prerequisites

- Windows 10/11
- CMake 3.21 or newer
- Ninja or Visual Studio 2026 (generator: `Visual Studio 18 2026`)
- For the VS Code Test Explorer workflow: VS Code with the CMake Tools
  `feature/coverage-runner` development branch and the C/C++ extensions. This
  is a temporary requirement while the coverage-runner integration is
  developed for potential upstream inclusion. The command-line workflows do
  not require this CMake Tools integration.
- For MSVC: a Visual Studio C++ Build Tools installation with Microsoft's
  Code Coverage command-line tool (`Microsoft.CodeCoverage.Console.exe`).
- For MSVC: PowerShell 7 (`pwsh`) for coverage collection and LCOV conversion.
- For the LLVM backend: a local LLVM build containing `clang-cl.exe`,
  `llvm-profdata.exe`, and `llvm-cov.exe`.

For the LLVM backend, copy [`CMakeUserPresets.example.json`](CMakeUserPresets.example.json)
to `CMakeUserPresets.json` in this directory and replace the three placeholder
paths with the `clang-cl.exe`, `llvm-cov.exe`, and `llvm-profdata.exe` from your
local LLVM build. This adds an `llvm-local` preset without changing the tracked
`CMakePresets.json`. The actual `CMakeUserPresets.json` is ignored by Git.

For MSVC, open VS Code from a Visual Studio Developer PowerShell so that
`cl.exe` and the matching Visual Studio environment are available.

The Visual Studio preset is a working example targeting Visual Studio 2026.
If you use another Visual Studio release, copy the `msvc-vs` preset into your
untracked `CMakeUserPresets.json` and change its generator name to the one
reported by `cmake --help` for your installation.

## Open in VS Code

1. Open the CMakeCoverage repository root in VS Code.
2. Install the recommended extensions when prompted.
3. If using LLVM, first copy and configure `CMakeUserPresets.json` as
   described above, then select **LLVM coverage (local toolchain)**. For MSVC,
   select **MSVC native coverage (Ninja)** or
   **MSVC native coverage (Visual Studio 2026)**.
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
ctest --test-dir out/build/llvm-ninja -R '^example\\.math$' --output-junit out/build/llvm-ninja/coverage/results/example.math.coverage.xml --output-on-failure
ctest --test-dir out/build/llvm-ninja -R '^example\\.text$' --output-junit out/build/llvm-ninja/coverage/results/example.text.coverage.xml --output-on-failure
cmake --build out/build/llvm-ninja --target cmake_coverage_report
```

MSVC Ninja:

```powershell
cmake --preset msvc-ninja
cmake --build --preset msvc-ninja
cmake --build out/build/msvc-ninja --target cmake_coverage_clean
Push-Location out/build/msvc-ninja
pwsh -NoProfile -File ../../../cmake/scripts/coverage-runner.ps1 ctest.exe --test-dir . --output-on-failure
Pop-Location
cmake --build out/build/msvc-ninja --target cmake_coverage_report
```

MSVC Visual Studio:

```powershell
cmake --preset msvc-vs
cmake --build --preset msvc-vs
cmake --build out/build/msvc-vs --config Debug --target cmake_coverage_clean
Push-Location out/build/msvc-vs
pwsh -NoProfile -File ../../../cmake/scripts/coverage-runner.ps1 ctest.exe --test-dir . -C Debug --output-on-failure
Pop-Location
cmake --build out/build/msvc-vs --config Debug --target cmake_coverage_report
```

For LLVM, each registered test needs its own JUnit result file. For MSVC, the
package runner wraps the complete CTest invocation in the Microsoft collector;
running CTest directly does not collect native coverage.

## Notes

- The tracked LLVM preset remains machine-independent; user-specific LLVM paths
  belong in the untracked CMakeUserPresets.json.
- The example references CMakeCoverage directly from this checkout.
- The project uses enable_testing() rather than include(CTest) to avoid adding
  CTest dashboard targets to the CMake Tools target list.
