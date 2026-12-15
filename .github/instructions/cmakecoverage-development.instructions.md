---
applyTo: "**/*"
---

# CMakeCoverage development instructions

- Treat CMakeCoverage as a CMake/CTest coverage integration package, not a general-purpose coverage framework. Keep CTest as the source of truth for test selection and execution.
- Keep LLVM and MSVC instrumentation, collection, and report-generation logic in their respective backend modules. Put only genuinely shared lifecycle and API behavior in the common layer.
- Keep consumer configuration portable. Do not introduce machine-specific paths, local toolchain locations, or personal environment settings into tracked package files or default presets.
- Ensure report inputs correspond to registered, in-scope tests that actually ran. Do not broaden report discovery beyond the selected test scope.
- Keep backend capability differences explicit in implementation and documentation. Do not imply that the backends provide identical metrics or report details where they do not.
- When changing behavior, inspect the existing implementation and relevant tests first. Add or change tests to cover the behavior being modified, and avoid speculative validation or infrastructure without a demonstrated requirement.
- Keep the basic example and its setup instructions aligned with the actual public API and supported workflows.
