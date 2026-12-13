include_guard(GLOBAL)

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

    if("MSVC" IN_LIST _compiler_ids)
        set(_backend MSVC)
    elseif("Clang" IN_LIST _compiler_ids)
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

function(cmake_coverage_enable)
    if(ARGC GREATER 0)
        message(FATAL_ERROR "cmake_coverage_enable() takes no arguments.")
    endif()

    get_property(_already_enabled GLOBAL PROPERTY _CMAKECOVERAGE_ENABLED)
    if(_already_enabled)
        message(FATAL_ERROR "cmake_coverage_enable() may only be called once per build.")
    endif()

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

    if(_backend STREQUAL "LLVM" AND NOT "Clang" IN_LIST _compiler_ids)
        message(FATAL_ERROR
            "The LLVM coverage backend requires Clang for at least one enabled "
            "language. Detected compiler IDs: ${_compiler_ids}."
        )
    elseif(_backend STREQUAL "MSVC" AND NOT "MSVC" IN_LIST _compiler_ids)
        message(FATAL_ERROR
            "The MSVC coverage backend requires the Microsoft compiler (cl.exe) "
            "for at least one enabled language. Detected compiler IDs: ${_compiler_ids}."
        )
    endif()

    if(_backend STREQUAL "LLVM")
        set(_backend_module "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/backends/CMakeCoverageLLVM.cmake")
        set(_backend_enable_function _cmake_coverage_enable_llvm)
        set(_backend_register_function _cmake_coverage_register_llvm_test)
    else()
        set(_backend_module "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/backends/CMakeCoverageMSVC.cmake")
        set(_backend_enable_function _cmake_coverage_enable_msvc)
        set(_backend_register_function "")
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
endfunction()

function(cmake_coverage_register_test)
    get_property(_enabled GLOBAL PROPERTY _CMAKECOVERAGE_ENABLED)
    if(NOT _enabled)
        message(FATAL_ERROR
            "Call cmake_coverage_enable() before cmake_coverage_register_test()."
        )
    endif()

    get_property(_backend GLOBAL PROPERTY _CMAKECOVERAGE_BACKEND)
    if(NOT _backend STREQUAL "LLVM")
        message(FATAL_ERROR
            "cmake_coverage_register_test() is currently an LLVM-only capability; "
            "the MSVC backend collects coverage around the CTest invocation."
        )
    endif()

    if(NOT COMMAND _cmake_coverage_register_llvm_test)
        message(FATAL_ERROR
            "The LLVM backend does not provide test registration."
        )
    endif()

    cmake_language(CALL _cmake_coverage_register_llvm_test ${ARGV})
endfunction()
