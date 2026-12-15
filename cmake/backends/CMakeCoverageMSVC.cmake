include_guard(GLOBAL)

function(_cmake_coverage_enable_msvc)
    if(NOT WIN32)
        message(FATAL_ERROR "The MSVC coverage backend is supported on Windows only.")
    endif()
    if(NOT CMAKE_GENERATOR MATCHES "^Visual Studio " AND NOT CMAKE_GENERATOR STREQUAL "Ninja")
        message(FATAL_ERROR
            "The MSVC coverage backend supports Visual Studio and Ninja generators only; "
            "'${CMAKE_GENERATOR}' has not been validated."
        )
    endif()
    if(CMAKE_CONFIGURATION_TYPES)
        if(NOT CMAKE_CONFIGURATION_TYPES STREQUAL "Debug")
            message(WARNING
                "MSVC coverage supports Debug only. Other configurations will fail "
                "at build time. Use -DCMAKE_CONFIGURATION_TYPES=Debug for this build tree."
            )
        endif()
    elseif(NOT CMAKE_BUILD_TYPE STREQUAL "Debug")
        message(FATAL_ERROR "The MSVC coverage backend requires CMAKE_BUILD_TYPE=Debug.")
    endif()

    set(_hints "${CMAKE_GENERATOR_INSTANCE}" "$ENV{VSINSTALLDIR}")
    foreach(_compiler IN ITEMS "${CMAKE_CXX_COMPILER}" "${CMAKE_C_COMPILER}")
        if(_compiler MATCHES "^(.*)/VC/Tools/MSVC/")
            list(APPEND _hints "${CMAKE_MATCH_1}")
        endif()
    endforeach()
    find_program(CMAKECOVERAGE_MSVC_CONSOLE
        NAMES Microsoft.CodeCoverage.Console
        HINTS ${_hints}
        PATH_SUFFIXES Common7/IDE/Extensions/Microsoft/CodeCoverage.Console
        DOC "Path to Microsoft.CodeCoverage.Console.exe"
    )
    if(NOT CMAKECOVERAGE_MSVC_CONSOLE)
        message(FATAL_ERROR
            "Microsoft.CodeCoverage.Console.exe was not found in the Visual Studio "
            "installation that provides the compiler. Install Visual Studio's code "
            "coverage component or set CMAKECOVERAGE_MSVC_CONSOLE to its path."
        )
    endif()

    set(CMAKECOVERAGE_OUTPUT_DIR "${CMAKE_BINARY_DIR}/coverage" CACHE PATH
        "Directory used for generated coverage reports"
    )
    get_filename_component(_coverage_dir "${CMAKECOVERAGE_OUTPUT_DIR}" ABSOLUTE
        BASE_DIR "${CMAKE_BINARY_DIR}"
    )
    set(_work_dir "${CMAKE_BINARY_DIR}/coverage/msvc")
    set(_session_file "${CMAKE_BINARY_DIR}/coverage/.cmakecoverage-session")
    file(REMOVE "${_session_file}" "${_session_file}.used")
    set(_package_dir "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../scripts/msvc")
    set(_report_file "${_coverage_dir}/coverage.info")

    add_custom_target(cmake_coverage_clean
        COMMAND "${CMAKE_COMMAND}" -E rm -f "${_session_file}" "${_session_file}.used"
        COMMAND "${CMAKE_COMMAND}" -E rm -rf "${_work_dir}/data"
        COMMAND "${CMAKE_COMMAND}" -E rm -f "${_report_file}"
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${_work_dir}/data" "${_coverage_dir}"
        COMMAND "${CMAKE_COMMAND}" -E touch "${_session_file}"
        COMMENT "Discarding previous MSVC coverage data"
        VERBATIM
    )
    add_custom_target(cmake_coverage_report
        COMMAND "${CMAKE_COMMAND}"
            "-DCMAKECOVERAGE_SESSION_FILE=${_session_file}"
            "-DCMAKECOVERAGE_MSVC_CONSOLE=${CMAKECOVERAGE_MSVC_CONSOLE}"
            "-DCMAKECOVERAGE_MSVC_WORK_DIR=${_work_dir}"
            "-DCMAKECOVERAGE_REPORT_FILE=${_report_file}"
            -P "${_package_dir}/coverage-report.cmake"
        VERBATIM
    )

    # Instrument after all project directories have been processed, so target
    # declaration order does not affect which binaries are instrumented.
    cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}"
        CALL _cmake_coverage_instrument_msvc_targets
    )
endfunction()

function(_cmake_coverage_collect_msvc_targets directory output_variable)
    get_property(_targets DIRECTORY "${directory}" PROPERTY BUILDSYSTEM_TARGETS)
    get_property(_subdirectories DIRECTORY "${directory}" PROPERTY SUBDIRECTORIES)
    foreach(_subdirectory IN LISTS _subdirectories)
        _cmake_coverage_collect_msvc_targets("${_subdirectory}" _nested_targets)
        list(APPEND _targets ${_nested_targets})
    endforeach()
    set("${output_variable}" "${_targets}" PARENT_SCOPE)
endfunction()

function(_cmake_coverage_instrument_msvc_targets)
    set(_package_dir "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../scripts/msvc")
    _cmake_coverage_collect_msvc_targets("${CMAKE_SOURCE_DIR}" _targets)
    foreach(_target IN LISTS _targets)
        get_target_property(_type "${_target}" TYPE)
        if(NOT _type MATCHES "^(EXECUTABLE|SHARED_LIBRARY|MODULE_LIBRARY)$")
            continue()
        endif()

        # Native instrumentation requires a full PDB and a /PROFILE image.
        set_property(TARGET "${_target}" APPEND PROPERTY LINK_OPTIONS
            /DEBUG:FULL /INCREMENTAL:NO /PROFILE
        )
        if(CMAKE_GENERATOR MATCHES "^Visual Studio")
            set_property(TARGET "${_target}" APPEND PROPERTY LINK_LIBRARIES
                "${_package_dir}/MsvcNativeCoverage.targets"
            )
            set_property(TARGET "${_target}" PROPERTY
                VS_GLOBAL_CMakeCoverageConsole "${CMAKECOVERAGE_MSVC_CONSOLE}"
            )
        else()
            # Preserve and chain an existing linker launcher.
            foreach(_language IN ITEMS C CXX)
                get_target_property(_launcher "${_target}" ${_language}_LINKER_LAUNCHER)
                if(NOT _launcher)
                    set(_launcher "")
                endif()
                set_property(TARGET "${_target}" PROPERTY ${_language}_LINKER_LAUNCHER
                    "${CMAKE_COMMAND}"
                    "-DCMAKECOVERAGE_MSVC_CONSOLE=${CMAKECOVERAGE_MSVC_CONSOLE}"
                    "-DCMAKECOVERAGE_MSVC_BINARY=$<TARGET_FILE:${_target}>"
                    "-DCMAKECOVERAGE_MSVC_CONFIGURATION=$<CONFIG>"
                    -P "${_package_dir}/coverage-link.cmake"
                    --
                    ${_launcher}
                )
            endforeach()
        endif()
    endforeach()
endfunction()
