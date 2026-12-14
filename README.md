# CMakeCoverage

CMakeCoverage is a CMake/CTest coverage integration package for C++ projects.
It provides one public CMake entry point and separate compiler-specific
backends for LLVM/Clang and MSVC.

> [!IMPORTANT]
> **The VS Code CMake Tools changes are mandatory for the documented
> Test Explorer workflow.** Use the
> [CMake Tools `feature/coverage-runner` branch](https://github.com/Fraggis/vscode-cmake-tools/tree/feature/coverage-runner),
> which adds the coverage-runner integration and the
> `${buildDirectory}` variable used to locate reports in the active build
> directory. Without these changes, the repository's VS Code coverage workflow
> will not work.
>
> **The LLVM change is conditional:** it is required only when using the LLVM
> backend on Windows. That backend needs a local LLVM build containing the
> PE/COFF image build-ID support from
> [LLVM PR #250006](https://github.com/llvm/llvm-project/pull/250006).
> The `clang-cl`, `llvm-profdata`, and `llvm-cov` executables must come from
> that same build. The MSVC backend does not depend on this LLVM change.
>
> The MSVC backend also requires the **Microsoft Code Coverage command-line tool**
> (`Microsoft.CodeCoverage.Console.exe`) installed with Visual Studio, plus
> PowerShell 7. This is a Visual Studio component, not a VS Code extension; see
> [configuration requirements](docs/configuration.md).

The repository is under active development. The public API and configuration
are not yet considered stable.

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
branch coverage. The data available from the MSVC native collector includes
statement and function coverage; so far, we have not found branch-coverage
information in its output. CMake Tools displays the metrics available in each
report, which is why the MSVC result has no branch-coverage value. Small
differences in statement or function percentages can also occur because the
two toolchains map executed code to source lines and functions differently.
The screenshots are therefore a comparison of each backend's reported
coverage, not a claim that the percentages should match exactly.

The example includes three tracked configure presets:

- **LLVM coverage (Ninja; requires a local LLVM build with PR #250006)** — uses the standard
  `clang-cl` executable name and expects an LLVM build with the PE/COFF
  binary-ID support described in [the LLVM toolchain requirements](docs/configuration.md#llvm-toolchain-on-windows).
- **MSVC native coverage (Ninja)** — uses the MSVC compiler with Ninja.
- **MSVC native coverage (Visual Studio 2026)** — uses the Visual Studio 2026
  generator and MSBuild instrumentation.

Configure and build using the CMake Tools status-bar actions. Run tests from
the CMake Tools Test Explorer with coverage and generate a report using
**Terminal → Run Task → Coverage: generate report**.

See [the example README](examples/basic/README.md) for prerequisites and the
command-line workflow.

## Documentation

- [Architecture](docs/architecture.md)
- [Configuration](docs/configuration.md)
- [Examples](examples/README.md)
