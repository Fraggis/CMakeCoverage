# CMakeCoverage regression tests

The regression suite uses Pester 5. The files under `tests/scripts` are
isolated PowerShell test scenarios; they are invoked by Pester test cases as
child processes. They are deliberately not named `*.Tests.ps1`, so Pester
discovery never executes scenario code as a side effect.

Install Pester 5 and run the focused suite from the repository root with
PowerShell 7:

```powershell
Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser
Invoke-Pester -Path ./tests -ExcludeTag Integration -Output Detailed
```

The standard suite covers LLVM discovery and report generation, the coverage
runner protocol, MSVC linker and LCOV behavior, and release version selection.
The scenario scripts use explicit assertions and throw on failure; Pester
reports each scenario as an individual test case.

The LLVM discovery and report tests use fake tool executables for configure-
and report-pipeline checks. The MSVC linker and runner tests use fake collector
commands to verify argument forwarding, exit-code handling, instrumentation
failure behavior, and rejection of incomplete report inputs. They do not
replace end-to-end validation with the actual compiler and Microsoft collector.

The MSVC tests dot-source `VisualStudioEnvironment.ps1`, which discovers a
Visual Studio installation with `vswhere` and initializes its x64 developer
environment. The Visual Studio integration test requires the Visual Studio
C++ tools and Ninja, and performs an end-to-end configure, build, collect, and
LCOV report check with the actual Microsoft Code Coverage collector. Run it
separately on a suitable Windows machine:

```powershell
Invoke-Pester -Path ./tests -Tag Integration -Output Detailed
```

The integration case is tagged so it can be selected independently from the
portable regression scenarios. CI runs it once in the latest-CMake matrix leg.

`publish-release.ps1` exercises automatic version selection, explicit
overrides, and rejection of non-increasing versions using disposable local
repositories.
