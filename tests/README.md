# CMakeCoverage regression tests

These PowerShell scripts exercise the package's CMake and runner behavior on
Windows. Run them from the repository root with PowerShell 7:

```powershell
pwsh -NoProfile -File tests/scripts/llvm-coverage-discovery.tests.ps1
pwsh -NoProfile -File tests/scripts/llvm-coverage-report.tests.ps1
pwsh -NoProfile -File tests/scripts/msvc-coverage-link.tests.ps1
pwsh -NoProfile -File tests/scripts/msvc-coverage-lcov.tests.ps1
pwsh -NoProfile -File tests/scripts/coverage-runner.tests.ps1
pwsh -NoProfile -File tests/scripts/publish-release.tests.ps1
```

The LLVM discovery and report tests use fake tool executables for configure-
and report-pipeline checks. The MSVC linker and runner tests use fake collector
commands to verify argument forwarding, exit-code handling, instrumentation
failure behavior, and rejection of incomplete report inputs. They do not
replace end-to-end validation with the actual compiler and Microsoft collector.

The MSVC tests dot-source `VisualStudioEnvironment.ps1`, which discovers a Visual Studio installation with `vswhere` and initializes its x64 developer environment. It requires the Visual Studio C++ tools and Ninja, and can be run from an ordinary PowerShell 7 session without a preconfigured developer terminal.

The Windows CI workflow also runs `msvc-visual-studio.integration.tests.ps1` with the actual Visual Studio generator and Microsoft Code Coverage collector (once, in the latest-CMake matrix leg). This complements the isolated tests above with an end-to-end configure, build, collect, and LCOV report check.

`publish-release.tests.ps1` exercises automatic version selection, explicit overrides, and rejection of non-increasing versions using disposable local repositories.
