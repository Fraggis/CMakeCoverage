# CMakeCoverage

CMakeCoverage is a CMake/CTest coverage integration package for C++ projects.
It provides one public CMake entry point and separate compiler-specific
backends for LLVM/Clang and MSVC.

The repository is under active development. The public API and configuration
are not yet considered stable.

## Repository layout

- `cmake/` — package implementation.
- `docs/` — architecture and configuration documentation.
- `examples/basic/` — a small consumer project with two test executables.
- `tests/` — package-focused regression tests.

## Try the example in VS Code

Open the **repository root** in VS Code. The root workspace configuration
recommends CMake Tools and C/C++, and points CMake Tools at
`examples/basic` as the active CMake project. This keeps the package source,
documentation, tests, and example visible in one workspace.

The example includes three tracked configure presets:

- **LLVM coverage (Ninja, requires LLVM PR #250006)** — uses the standard
  `clang-cl` executable name and expects an LLVM build with the PE/COFF
  binary-ID support described in [the LLVM toolchain requirements](docs/configuration.md#llvm-toolchain-on-windows).
- **MSVC native coverage (Ninja)** — uses the MSVC compiler with Ninja.
- **MSVC native coverage (Visual Studio 2026)** — uses the Visual Studio 2026
  generator and MSBuild instrumentation.

For LLVM development before the required change is available in a released
LLVM toolchain, install the CMakeCoverage user configuration from
[DeveloperEnvironment.Configurations](https://github.com/Fraggis/DeveloperEnvironment.Configurations).
It deploys a separate user preset that points to a locally built LLVM compiler
and its matching coverage tools. Machine-specific tool paths stay out of the
tracked presets.

Configure and build using the CMake Tools status-bar actions. Run tests from
the CMake Tools Test Explorer with coverage and generate a report using
**Terminal → Run Task → Coverage: generate report**.

See [the example README](examples/basic/README.md) for prerequisites and the
command-line workflow.

## Documentation

- [Architecture](docs/architecture.md)
- [Configuration](docs/configuration.md)
- [Examples](examples/README.md)
