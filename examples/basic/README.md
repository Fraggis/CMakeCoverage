# Basic CMakeCoverage example

This is a small, standalone C++ project intended to demonstrate CMakeCoverage
as a consumer would use it. It contains a library, two test executables, and
two CTest tests so the report has more than one test process contributing
coverage data.

## Prerequisites

- Windows 10/11
- CMake 3.21 or newer
- Ninja
- VS Code with CMake Tools and C/C++ extensions
- PowerShell 7 (`pwsh`) for the coverage runner
- For LLVM: a local LLVM build containing `clang-cl.exe`, `llvm-profdata.exe`,
  and `llvm-cov.exe`; on Windows, it must include the PE/COFF binary-ID
  support from [LLVM PR #250006](https://github.com/llvm/llvm-project/pull/250006)
- For MSVC: Visual Studio C++ Build Tools and the Microsoft Code Coverage
  collector supported by the extracted MSVC backend

The portable `llvm-ninja` preset uses the compiler and coverage tools found
through the normal CMake/tool environment. To use a particular local LLVM
build, install the `CMakeCoverage` user configuration from
[DeveloperEnvironment.Configurations](https://github.com/Fraggis/DeveloperEnvironment.Configurations).
It adds an untracked `CMakeUserPresets.json` with the `llvm-ninja-local` preset,
which inherits the tracked preset and overrides the compiler, `llvm-cov`, and
`llvm-profdata` with paths from that local build. The checked-in configuration
package currently targets the maintainer's local LLVM build; edit the paths in
your installed user preset to match your own installation. Keep those paths
out of the tracked project preset.

Restart VS Code after installing the configuration so CMake Tools discovers
the user preset. Do not mix tools from different LLVM installations. For MSVC, open VS Code from a Visual Studio
Developer PowerShell so `cl.exe` is on PATH.

## Open in VS Code

1. Open the **CMakeCoverage repository root** in VS Code.
2. Install the recommended extensions when prompted.
3. Select **LLVM coverage (Ninja, local LLVM)** after installing the user configuration, or **LLVM coverage (Ninja)** for a normal PATH-based setup.
4. Configure and build using the CMake Tools status-bar actions.
5. Run the tests from the CMake Tools test view.
6. Generate the report using **Terminal → Run Task → Coverage: generate report**.

CMake Tools is configured at the repository root to use this example as its
active CMake project. The LCOV report is written to
`out/build/llvm-ninja/coverage/coverage.info`; the LLVM HTML report is written
to `out/build/llvm-ninja/coverage/html/index.html`.

## Command line

Run these commands from this directory:

```powershell
cmake --preset llvm-ninja
cmake --build --preset llvm-ninja
cmake --build out/build/llvm-ninja --target cmake_coverage_clean
ctest --preset llvm-ninja --output-on-failure
cmake --build out/build/llvm-ninja --target cmake_coverage_report
```

## Notes

- The tracked LLVM preset remains machine-independent. The user preset supplied
  by DeveloperEnvironment.Configurations contains machine-specific tool paths.
  The MSVC preset resolves `cl.exe` from the environment.
- The package is referenced directly from this repository using a relative
  module path. This keeps the example useful before the package is installed
  or published.
- The MSVC preset becomes usable once the MSVC backend extraction is complete.
  Until then, the currently extracted implementation supports the LLVM preset.
- The CMake project uses `enable_testing()` directly rather than importing
  CTest's optional dashboard targets. CTest test discovery and `ctest`
  execution still work, without cluttering the CMake Tools build-target list.
