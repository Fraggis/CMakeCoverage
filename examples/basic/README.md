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

The LLVM preset expects `LLVM_BUILD_DIR` to point to the root of one LLVM
build. It explicitly selects `bin/clang-cl.exe`, `bin/llvm-profdata.exe`,
and `bin/llvm-cov.exe` from that same directory. Set it before launching
VS Code; for example, from PowerShell:

```powershell
[Environment]::SetEnvironmentVariable(
    "LLVM_BUILD_DIR",
    "D:\\path\\to\\llvm-project\\build",
    "User"
)
```

Restart VS Code after setting the user environment variable. Do not mix tools
from different LLVM installations. For MSVC, open VS Code from a Visual Studio
Developer PowerShell so `cl.exe` is on PATH.

## Open in VS Code

1. Open the **CMakeCoverage repository root** in VS Code.
2. Install the recommended extensions when prompted.
3. Select **LLVM coverage (Ninja)** from the CMake preset selector.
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

- The LLVM preset uses the explicit local toolchain selected by
  `LLVM_BUILD_DIR`; the MSVC preset resolves `cl.exe` from the environment.
  Neither preset hardcodes a machine-specific installation path.
- The package is referenced directly from this repository using a relative
  module path. This keeps the example useful before the package is installed
  or published.
- The MSVC preset becomes usable once the MSVC backend extraction is complete.
  Until then, the currently extracted implementation supports the LLVM preset.
- The CMake project uses `enable_testing()` directly rather than importing
  CTest's optional dashboard targets. CTest test discovery and `ctest`
  execution still work, without cluttering the CMake Tools build-target list.
