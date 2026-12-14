include_guard(GLOBAL)

# Load the LLVM registration helper so tests can be registered before
# cmake_coverage_enable() performs backend setup.
include("${CMAKE_CURRENT_LIST_DIR}/backends/CMakeCoverageLLVM.cmake")

# CMakeCoverage requires CTest's JUnit output support, used by the coverage
# runners to identify the tests executed in a coverage invocation.
if(CMAKE_VERSION VERSION_LESS 3.21)
    message(FATAL_ERROR
        "CMakeCoverage requires CMake 3.21 or newer; found ${CMAKE_VERSION}."
    )
endif()

function(_cmake_coverage_detect_compiler output_variable)
    set(_compiler_ids)
    foreach(_language IN ITEMS C CXX)
        if(CMAKE_${_language}_COMPILER_LOADED)
            list(APPEND _compiler_ids "${CMAKE_${_language}_COMPILER_ID}")
        endif()
    endforeach()

    list(REMOVE_DUPLICATES _compiler_ids)
    if(_compiler_ids STREQUAL "MSVC")
        set(_backend MSVC)
    elseif(_compiler_ids STREQUAL "Clang")
        set(_backend LLVM)
    else()
        message(FATAL_ERROR
            "CMakeCoverage could not select a backend automatically. "
            "Supported compiler families are Clang (LLVM coverage) and "
            "Microsoft Visual C++ (MSVC native coverage). Set "
            "CMAKECOVERAGE_BACKEND explicitly only if the corresponding "
            "compiler is in use."
        )
    endif()

    set("${output_variable}" "${_backend}" PARENT_SCOPE)
endfunction()

function(_cmake_coverage_resolve_backend output_variable)
    set(CMAKECOVERAGE_BACKEND "AUTO" CACHE STRING
        "Coverage backend: AUTO, LLVM, or MSVC."
    )
    set_property(CACHE CMAKECOVERAGE_BACKEND PROPERTY STRINGS AUTO LLVM MSVC)
    string(TOUPPER "${CMAKECOVERAGE_BACKEND}" _requested_backend)

    if(NOT _requested_backend MATCHES "^(AUTO|LLVM|MSVC)$")
        message(FATAL_ERROR
            "Invalid CMAKECOVERAGE_BACKEND='${CMAKECOVERAGE_BACKEND}'. "
            "Expected AUTO, LLVM, or MSVC."
        )
    endif()

    if(_requested_backend STREQUAL "AUTO")
        _cmake_coverage_detect_compiler(_backend)
    else()
        set(_backend "${_requested_backend}")
    endif()

    set(_compiler_ids)
    foreach(_language IN ITEMS C CXX)
        if(CMAKE_${_language}_COMPILER_LOADED)
            list(APPEND _compiler_ids "${CMAKE_${_language}_COMPILER_ID}")
        endif()
    endforeach()

    list(REMOVE_DUPLICATES _compiler_ids)
    if(_backend STREQUAL "LLVM" AND NOT _compiler_ids STREQUAL "Clang")
        message(FATAL_ERROR
            "The LLVM coverage backend requires Clang for every enabled language. "
            "Detected compiler IDs: ${_compiler_ids}."
        )
    elseif(_backend STREQUAL "MSVC" AND NOT _compiler_ids STREQUAL "MSVC")
        message(FATAL_ERROR
            "The MSVC coverage backend requires the Microsoft compiler (cl.exe) "
            "for every enabled language. Detected compiler IDs: ${_compiler_ids}."
        )
    endif()

    set("${output_variable}" "${_backend}" PARENT_SCOPE)
endfunction()

function(cmake_coverage_enable)
    if(ARGC GREATER 0)
        message(FATAL_ERROR "cmake_coverage_enable() takes no arguments.")
    endif()

    get_property(_already_enabled GLOBAL PROPERTY _CMAKECOVERAGE_ENABLED)
    if(_already_enabled)
        message(FATAL_ERROR "cmake_coverage_enable() may only be called once per build.")
    endif()

    _cmake_coverage_resolve_backend(_backend)
    get_property(_registered_tests GLOBAL PROPERTY _CMAKECOVERAGE_LLVM_REGISTERED_TESTS)
    if(_backend STREQUAL "MSVC" AND _registered_tests)
        message(FATAL_ERROR
            "LLVM tests were registered with cmake_coverage_register_test(), but "
            "CMAKECOVERAGE_BACKEND selects MSVC. Remove the LLVM registrations; "
            "MSVC collects coverage around the CTest invocation."
        )
    endif()

    if(_backend STREQUAL "LLVM")
        set(_backend_module "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/backends/CMakeCoverageLLVM.cmake")
        set(_backend_enable_function _cmake_coverage_enable_llvm)
    else()
        set(_backend_module "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/backends/CMakeCoverageMSVC.cmake")
        set(_backend_enable_function _cmake_coverage_enable_msvc)
    endif()

    if(NOT EXISTS "${_backend_module}")
        message(FATAL_ERROR
            "The ${_backend} backend has been selected, but its implementation "
            "has not yet been added to this CMakeCoverage checkout."
        )
    endif()

    include("${_backend_module}")
    if(NOT COMMAND ${_backend_enable_function})
        message(FATAL_ERROR
            "Backend module '${_backend_module}' does not define "
            "${_backend_enable_function}()."
        )
    endif()

    set_property(GLOBAL PROPERTY _CMAKECOVERAGE_ENABLED TRUE)
    set_property(GLOBAL PROPERTY _CMAKECOVERAGE_BACKEND "${_backend}")
    set(CMAKECOVERAGE_SELECTED_BACKEND "${_backend}" CACHE INTERNAL
        "Coverage backend selected by CMakeCoverage."
    )

    cmake_language(CALL ${_backend_enable_function})

    foreach(_target IN ITEMS cmake_coverage_clean cmake_coverage_report)
        if(NOT TARGET "${_target}")
            message(FATAL_ERROR
                "The ${_backend} backend did not create required target '${_target}'."
            )
        endif()
    endforeach()

    # CMake Tools invokes a single package runner. Record the selected backend
    # in the build tree so the runner can dispatch without IDE-specific state.
    string(TOLOWER "${_backend}" _backend_mode)
    file(WRITE "${CMAKE_BINARY_DIR}/cmakecoverage-mode.txt" "${_backend_mode}\n")
endfunction()

function(cmake_coverage_register_test)
    get_property(_backend GLOBAL PROPERTY _CMAKECOVERAGE_BACKEND)
    if(NOT _backend)
        _cmake_coverage_resolve_backend(_backend)
    endif()
    if(NOT _backend STREQUAL "LLVM")
        message(FATAL_ERROR
            "cmake_coverage_register_test() is an LLVM-only capability; "
            "the selected backend is ${_backend}. MSVC collects coverage "
            "around the CTest invocation and does not require per-test registration."
        )
    endif()

    if(NOT COMMAND _cmake_coverage_register_llvm_test)
        message(FATAL_ERROR
            "The LLVM backend does not provide test registration."
        )
    endif()

    cmake_language(CALL _cmake_coverage_register_llvm_test ${ARGV})
endfunction()
