# CMakeCoverage

CMakeCoverage provides native-code coverage for CMake projects.
It integrates with CMake/CTest through one public CMake entry point and
separate compiler-specific backends for LLVM/Clang and MSVC.

## Requirements

- CMake 3.21 or newer.
- Backend-specific tools are listed in the [configuration requirements](docs/configuration.md).

The VS Code Test Explorer workflow currently requires the
[CMake Tools `feature/coverage-runner` development branch](https://github.com/Fraggis/vscode-cmake-tools/tree/feature/coverage-runner).
This is a temporary requirement while the coverage-runner integration is
developed for potential upstream inclusion. The command-line workflows do not
require this CMake Tools integration.

CMakeCoverage v1 establishes the stable public API and configuration
contract. Within the v1 series, changes will preserve backward compatibility;
breaking changes require a new major version.

## How the backends work

The two backends use different instrumentation and collection models.

**LLVM / Clang — compile-time instrumentation**

LLVM instruments code during compilation using `-fprofile-instr-generate` and
`-fcoverage-mapping`. The runtime support is linked into the executable. When
tests run, the instrumented code writes raw profile data (`.profraw` files).
LLVM's `llvm-profdata` and `llvm-cov` tools process that data into coverage
reports.

**MSVC — post-link instrumentation**

MSVC uses the `/PROFILE` linker option to prepare the executable for profiling.
After linking, `Microsoft.CodeCoverage.Console` instruments the resulting
binary. The same tool collects coverage while tests execute, and the collected
data is converted into reports.

In short, LLVM adds instrumentation as part of compilation, whereas MSVC
instruments the linked binaries and uses Microsoft's collector during test
execution.

![LLVM and MSVC coverage instrumentation workflows](docs/images/backend-workflows.svg)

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

Successful Test Explorer coverage runs for both backends are included below.

<div align="center">
  <img width="75%" alt="Side-by-side CMake Tools Test Explorer coverage results" src="https://github.com/user-attachments/assets/d39a19ff-bc61-4376-bbae-d26530db3bda" />
  <br />
  <sub><strong>Left:</strong> MSVC with the Visual Studio 2026 generator. <strong>Right:</strong> Clang/LLVM with Ninja.</sub>
</div>
<br />

Both views show the same example project and tests in the VS Code CMake Tools
Test Explorer. The numbered explanations below follow the columns from left
to right (**Statement**, **Function**, **Branch**):

1. **Statement** coverage tells you whether a line of code was executed.
2. **Function** coverage shows whether functions were entered.
3. **Branch** coverage tells you whether all paths through decisions were
   exercised.

The two views look different because the backends do not provide identical
coverage data. LLVM's `llvm-cov` report includes statement, function, and
branch coverage. The data from the MSVC native collector includes statement and function
coverage. Although its output also contains branch records, these currently
report no branches as covered. Consequently, the MSVC results do not provide
meaningful branch-coverage measurements. Small
differences in statement or function percentages can also occur because the
two toolchains map executed code to source lines and functions differently.
The screenshots are therefore a comparison of each backend's reported
coverage, not a claim that the percentages should match exactly.

The example includes three tracked configure presets:

- **LLVM coverage (Ninja)** — uses the standard `clang-cl` executable name.
- **MSVC native coverage (Ninja)** — uses the MSVC compiler with Ninja.
- **MSVC native coverage (Visual Studio 2026)** — uses the Visual Studio 2026
  generator and MSBuild instrumentation.

Configure and build using the CMake Tools status-bar actions. Run tests from
the CMake Tools Test Explorer with coverage. The configured post-run target
generates the report; a second report requires a fresh clean and collection.

See [the example README](examples/basic/README.md) for prerequisites and the
command-line workflow.

## Documentation

- [Architecture](docs/architecture.md)
- [Configuration](docs/configuration.md)
- [Examples](examples/README.md)
