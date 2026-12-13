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

Select the **LLVM coverage (Ninja)** configure preset, then configure and build
using the CMake Tools status-bar actions. Run tests from the CMake Tools test
view and generate a report with **Terminal → Run Task → Coverage: generate
report**.

The current extracted implementation supports the LLVM backend. The MSVC
preset is included as the intended second workflow but is not usable until the
MSVC backend extraction is complete.

See [the example README](examples/basic/README.md) for prerequisites and the
command-line workflow.

## Documentation

- [Architecture](docs/architecture.md)
- [Configuration](docs/configuration.md)
- [Examples](examples/README.md)
