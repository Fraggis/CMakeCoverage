# Changelog

## 1.0.0

Initial stable release of CMakeCoverage.

### Highlights

- One public CMake entry point with separate LLVM/Clang and MSVC coverage backends.
- LLVM compile-time instrumentation with per-test profile isolation and LLVM coverage reports.
- MSVC post-link instrumentation and collection through Microsoft's Code Coverage command-line tool.
- Common clean and report targets, with backend-supported LCOV output.
- CTest command-line workflows and optional VS Code CMake Tools integration.

### Requirements and limitations

- CMake 3.27 or newer.
- LLVM backend: Clang/clang-cl, llvm-profdata, and llvm-cov.
- MSVC backend: Windows, MSVC, Microsoft's Code Coverage command-line tool, PowerShell 7, and a Debug configuration.
- MSVC provides statement and function coverage; meaningful branch-coverage measurements are not available.
- The MSVC Visual Studio generator has end-to-end CI integration coverage. MSVC Ninja has focused fixture coverage; real-collector end-to-end Ninja validation has not been established.
- The VS Code Test Explorer workflow currently depends on the CMake Tools feature/coverage-runner development branch. Command-line workflows do not require that integration.

Within the v1 series, changes preserve backward compatibility. Breaking changes require a new major version.
