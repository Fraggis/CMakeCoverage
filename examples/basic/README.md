# Basic CMakeCoverage example

This is a small, standalone C++ project intended to demonstrate CMakeCoverage
as a consumer would use it. It contains a library, two test executables, and
two CTest tests so the report has more than one test process contributing
coverage data.

The example is also a VS Code workspace: its `.vscode` directory recommends
the required extensions and configures CMake Tools to expose build, test, and
coverage actions.

## Prerequisites

- Windows 10/11
- CMake 3.21 or newer
- Ninja
- VS Code
- VS Code extensions: CMake Tools and C/C++ (recommended automatically)
- PowerShell 7 (`pwsh`) for the coverage runner
- For LLVM: Clang/clang-cl plus matching `llvm-profdata` and `llvm-cov`
- For MSVC: Visual Studio C++ Build Tools and the Microsoft Code Coverage
  collector supported by the extracted MSVC backend

The compiler and its tools must be available in the environment used by VS
Code. For MSVC, open VS Code from a Visual Studio Developer PowerShell so
`cl.exe` is on PATH. For LLVM, ensure `clang-cl.exe`, `llvm-profdata.exe`,
and `llvm-cov.exe` are available.

## Open in VS Code

1. Open this `examples/basic` directory in VS Code.
2. Install the recommended extensions when prompted.
3. Select **LLVM coverage (Ninja)** or **MSVC native coverage (Ninja)** from
   the CMake preset selector.
4. Configure and build using the CMake Tools status-bar actions.
5. Run the tests from the CMake Tools test view.
6. Generate the report using the **Coverage: generate report** task, or build
   the `cmake_coverage_report` target.

CMake Tools' coverage action is configured with the package runner and the
pre/post coverage targets. The LCOV report is written to
`out/build/<preset>/coverage/coverage.info`; the LLVM HTML report is written
to `out/build/<preset>/coverage/html/index.html`.

## Command line

Run these commands from this directory. Choose one preset consistently:

```powershell
# LLVM
cmake --preset llvm-ninja
cmake --build --preset llvm-ninja
cmake --build out/build/llvm-ninja --target cmake_coverage_clean
ctest --preset llvm-ninja --output-on-failure
cmake --build out/build/llvm-ninja --target cmake_coverage_report

# Or MSVC, from a Visual Studio Developer PowerShell
cmake --preset msvc-ninja
cmake --build --preset msvc-ninja
cmake --build out/build/msvc-ninja --target cmake_coverage_clean
ctest --preset msvc-ninja --output-on-failure
cmake --build out/build/msvc-ninja --target cmake_coverage_report
```

## Notes

- The presets use Ninja and resolve compilers from PATH; they do not hardcode
  machine-specific Visual Studio or LLVM installation paths.
- The package is referenced directly from this repository using a relative
  module path. This keeps the example useful before the package is installed
  or published.
- The MSVC preset becomes usable once the MSVC backend extraction is complete.
  Until then, the currently extracted implementation supports the LLVM preset.
- The VS Code coverage-runner integration depends on the package runner
  contract. If the CMake Tools version or runner protocol changes, update this
  example alongside the package and verify it against the supported CMake
  Tools release.
