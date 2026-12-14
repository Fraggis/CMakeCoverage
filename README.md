# CMakeCoverage

CMakeCoverage is a CMake/CTest coverage integration package for C++ projects.
It provides one public CMake entry point and separate compiler-specific
backends for LLVM/Clang and MSVC.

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

The screenshots below show successful Test Explorer coverage runs with both
backends.

<p align="center">
  <img width="75%" alt="Side-by-side CMake Tools Test Explorer coverage results" src="https://github.com/user-attachments/assets/d39a19ff-bc61-4376-bbae-d26530db3bda" />
</p>
<p align="center">
  <sub><strong>Left:</strong> MSVC with the Visual Studio 2026 generator. <strong>Right:</strong> Clang/LLVM with Ninja.</sub>
</p>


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
