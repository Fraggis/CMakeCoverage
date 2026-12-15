include_guard(GLOBAL)

function(_cmake_coverage_collect_targets directory output_variable)
    get_property(_targets DIRECTORY "${directory}" PROPERTY BUILDSYSTEM_TARGETS)
    set(_all_targets "${_targets}")
    get_property(_subdirectories DIRECTORY "${directory}" PROPERTY SUBDIRECTORIES)
    foreach(_subdirectory IN LISTS _subdirectories)
        _cmake_coverage_collect_targets("${_subdirectory}" _nested_targets)
        list(APPEND _all_targets ${_nested_targets})
    endforeach()
    set("${output_variable}" "${_all_targets}" PARENT_SCOPE)
endfunction()

function(_cmake_coverage_validate_llvm_tests discovery_directory)
    _cmake_coverage_collect_tests("${discovery_directory}" _all_tests)
    get_property(_registered_tests GLOBAL PROPERTY _CMAKECOVERAGE_LLVM_REGISTERED_TESTS)
    set(_unregistered_tests)
    foreach(_test IN LISTS _all_tests)
        if(NOT _test IN_LIST _registered_tests)
            list(APPEND _unregistered_tests "${_test}")
        endif()
    endforeach()
    if(_unregistered_tests)
        message(FATAL_ERROR
            "LLVM coverage tests must be registered with "
            "cmake_coverage_register_test(): ${_unregistered_tests}"
        )
    endif()
    if(NOT _registered_tests)
        message(FATAL_ERROR "No LLVM coverage tests were registered in the configured discovery scope.")
    endif()
endfunction()

function(_cmake_coverage_collect_tests directory output_variable)
    get_property(_tests DIRECTORY "${directory}" PROPERTY TESTS)
    set(_all_tests "${_tests}")

    get_property(_subdirectories DIRECTORY "${directory}" PROPERTY SUBDIRECTORIES)
    foreach(_subdirectory IN LISTS _subdirectories)
        _cmake_coverage_collect_tests("${_subdirectory}" _subdirectory_tests)
        list(APPEND _all_tests ${_subdirectory_tests})
    endforeach()

    set("${output_variable}" "${_all_tests}" PARENT_SCOPE)
endfunction()

function(_cmake_coverage_register_llvm_test)
    cmake_parse_arguments(PARSE_ARGV 0 ARG "" "NAME;TARGET" "")
    if(ARG_UNPARSED_ARGUMENTS OR ARG_KEYWORDS_MISSING_VALUES OR
            NOT ARG_NAME OR NOT ARG_TARGET)
        message(FATAL_ERROR
            "cmake_coverage_register_test() requires NAME and TARGET arguments."
        )
    endif()
    if(NOT TEST "${ARG_NAME}")
        message(FATAL_ERROR
            "Coverage test '${ARG_NAME}' must be added with add_test() before registration."
        )
    endif()
    # Registered test names become JUnit filenames and CMake list elements.
    # Restrict them to portable filename stems so the CLI and CMake Tools
    # workflows interpret the same test identity on every supported platform.
    if(ARG_NAME MATCHES "[/\\\\:;<>\"|?*]" OR
            ARG_NAME MATCHES "[[:cntrl:]]" OR ARG_NAME MATCHES "[. ]$")
        message(FATAL_ERROR
            "Coverage test name '${ARG_NAME}' contains characters that cannot be "
            "used in a portable JUnit result filename. Avoid path separators, "
            "Windows-invalid filename characters, control characters, semicolons, "
            "and trailing dots or spaces."
        )
    endif()
    string(REGEX MATCH "^[^.]+" _device_name "${ARG_NAME}")
    string(TOUPPER "${_device_name}" _device_name)
    if(_device_name MATCHES "^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$")
        message(FATAL_ERROR
            "Coverage test name '${ARG_NAME}' uses a reserved Windows device name."
        )
    endif()
    if(NOT TARGET "${ARG_TARGET}")
        message(FATAL_ERROR
            "Coverage test '${ARG_NAME}' must invoke a CMake executable target "
            "directly; target '${ARG_TARGET}' does not exist."
        )
    endif()

    get_target_property(_target_type "${ARG_TARGET}" TYPE)
    if(NOT _target_type STREQUAL "EXECUTABLE")
        message(FATAL_ERROR
            "Coverage test '${ARG_NAME}' invokes '${ARG_TARGET}', "
            "which is not an executable target."
        )
    endif()

    get_property(_registered_tests GLOBAL PROPERTY _CMAKECOVERAGE_LLVM_REGISTERED_TESTS)
    if(ARG_NAME IN_LIST _registered_tests)
        message(FATAL_ERROR "Coverage test '${ARG_NAME}' was registered more than once.")
    endif()

    set(_profile_dir "${CMAKE_BINARY_DIR}/coverage/profiles")
    string(SHA256 _test_id "${ARG_NAME}")
    set(_test_profile_dir "${_profile_dir}/${_test_id}")
    get_property(_environment TEST "${ARG_NAME}" PROPERTY ENVIRONMENT)
    set(_updated_environment)
    foreach(_entry IN LISTS _environment)
        if(NOT _entry MATCHES "^LLVM_PROFILE_FILE=")
            list(APPEND _updated_environment "${_entry}")
        endif()
    endforeach()
    list(APPEND _updated_environment "LLVM_PROFILE_FILE=${_test_profile_dir}/%p.profraw")
    set_property(TEST "${ARG_NAME}" PROPERTY ENVIRONMENT "${_updated_environment}")
    set_property(GLOBAL APPEND PROPERTY _CMAKECOVERAGE_LLVM_REGISTERED_TESTS "${ARG_NAME}")
    string(SHA256 _test_id "${ARG_NAME}")
    set_property(GLOBAL PROPERTY
        "_CMAKECOVERAGE_LLVM_TEST_TARGET_${_test_id}" "${ARG_TARGET}"
    )
endfunction()

function(_cmake_coverage_enable_llvm)
    if(CMAKE_VERSION VERSION_LESS 3.21)
        message(FATAL_ERROR
            "The LLVM coverage workflow requires CMake 3.21 or newer for "
            "CTest's --output-junit option."
        )
    endif()

    set(CMAKECOVERAGE_TEST_DISCOVERY_ROOT "${CMAKE_SOURCE_DIR}" CACHE PATH
        "Source directory whose tests must be registered for LLVM coverage"
    )
    get_filename_component(_discovery_root
        "${CMAKECOVERAGE_TEST_DISCOVERY_ROOT}" ABSOLUTE
        BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}"
    )
    if("${CMAKECOVERAGE_TEST_DISCOVERY_ROOT}" STREQUAL "" OR
            NOT IS_DIRECTORY "${_discovery_root}")
        message(FATAL_ERROR
            "CMAKECOVERAGE_TEST_DISCOVERY_ROOT must name an existing source directory; "
            "got '${CMAKECOVERAGE_TEST_DISCOVERY_ROOT}'."
        )
    endif()
    get_filename_component(_discovery_root "${_discovery_root}" REALPATH)

    set(_directories "${CMAKE_SOURCE_DIR}")
    set(_discovery_directory)
    while(_directories)
        list(POP_FRONT _directories _directory)
        get_filename_component(_source_directory "${_directory}" REALPATH)
        if(_source_directory STREQUAL _discovery_root)
            set(_discovery_directory "${_directory}")
            break()
        endif()
        get_property(_subdirectories DIRECTORY "${_directory}" PROPERTY SUBDIRECTORIES)
        list(APPEND _directories ${_subdirectories})
    endwhile()
    if(NOT _discovery_directory)
        message(FATAL_ERROR
            "CMAKECOVERAGE_TEST_DISCOVERY_ROOT '${_discovery_root}' must be a source "
            "directory already processed by CMake (the top-level directory or "
            "one added with add_subdirectory())."
        )
    endif()

    _cmake_coverage_validate_llvm_tests("${_discovery_directory}")
    get_property(_registered_tests GLOBAL PROPERTY _CMAKECOVERAGE_LLVM_REGISTERED_TESTS)

    # Instrument all targets already configured inside the discovery scope.
    _cmake_coverage_collect_targets("${_discovery_directory}" _scope_targets)

    # Registrations remain global for compatibility, but targets outside the
    # discovery scope are not covered by automatic instrumentation.
    set(_uninstrumented_tests)
    foreach(_test IN LISTS _registered_tests)
        string(SHA256 _test_id "${_test}")
        get_property(_test_target GLOBAL PROPERTY
            "_CMAKECOVERAGE_LLVM_TEST_TARGET_${_test_id}"
        )
        if(NOT _test_target IN_LIST _scope_targets)
            list(APPEND _uninstrumented_tests "${_test}")
        endif()
    endforeach()
    if(_uninstrumented_tests)
        message(WARNING
            "The following registered LLVM coverage tests use targets outside "
            "CMAKECOVERAGE_TEST_DISCOVERY_ROOT and will not be automatically "
            "instrumented: ${_uninstrumented_tests}. Manually instrument these "
            "targets if they should contribute coverage. Tests that produce no "
            "profile are excluded from the coverage report."
        )
    endif()

    foreach(_target IN LISTS _scope_targets)
        get_target_property(_type "${_target}" TYPE)
        if(_type STREQUAL "INTERFACE_LIBRARY" OR _type STREQUAL "UTILITY")
            continue()
        endif()
        target_compile_options("${_target}" PRIVATE
            -fprofile-instr-generate -fcoverage-mapping)
        if(_type MATCHES "^(EXECUTABLE|SHARED_LIBRARY|MODULE_LIBRARY)$")
            target_link_options("${_target}" PRIVATE -fprofile-instr-generate)
        endif()
    endforeach()

    get_filename_component(_llvm_bin_dir "${CMAKE_CXX_COMPILER}" DIRECTORY)
    find_program(CMAKECOVERAGE_LLVM_PROFDATA
        NAMES llvm-profdata HINTS "${_llvm_bin_dir}" REQUIRED
        DOC "Path to llvm-profdata used by CMakeCoverage"
    )
    find_program(CMAKECOVERAGE_LLVM_COV
        NAMES llvm-cov HINTS "${_llvm_bin_dir}" REQUIRED
        DOC "Path to llvm-cov used by CMakeCoverage"
    )

    set(CMAKECOVERAGE_OUTPUT_DIR "${CMAKE_BINARY_DIR}/coverage" CACHE PATH
        "Directory used for generated coverage reports"
    )
    get_filename_component(_coverage_dir "${CMAKECOVERAGE_OUTPUT_DIR}" ABSOLUTE
        BASE_DIR "${CMAKE_BINARY_DIR}"
    )
    set(CMAKECOVERAGE_TEST_RESULT_DIR "${CMAKE_BINARY_DIR}/coverage/results" CACHE PATH
        "Directory containing CTest JUnit results for coverage"
    )
    get_filename_component(_result_dir "${CMAKECOVERAGE_TEST_RESULT_DIR}" ABSOLUTE
        BASE_DIR "${CMAKE_BINARY_DIR}"
    )
    set(CMAKECOVERAGE_LLVM_IGNORE_FILENAME_REGEX "" CACHE STRING
        "Optional LLVM filename-ignore regular expression for coverage reports"
    )
    set(CMAKECOVERAGE_LLVM_COV_EXPORT_ARGS "" CACHE STRING
        "Additional arguments passed to llvm-cov export"
    )
    set(CMAKECOVERAGE_LLVM_COV_SHOW_ARGS "" CACHE STRING
        "Additional arguments passed to llvm-cov show"
    )

    set(_profile_dir "${CMAKE_BINARY_DIR}/coverage/profiles")
    set(_session_file "${CMAKE_BINARY_DIR}/coverage/.cmakecoverage-session")
    file(REMOVE "${_session_file}" "${_session_file}.used")
    set(_report_file "${_coverage_dir}/coverage.info")
    set(_profile_file "${_coverage_dir}/coverage.profdata")
    set(_report_script "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../scripts/llvm/coverage-report.cmake")
    set(_junit_files)
    foreach(_test IN LISTS _registered_tests)
        list(APPEND _junit_files "${_result_dir}/${_test}.coverage.xml")
    endforeach()

    add_custom_target(cmake_coverage_clean
        COMMAND "${CMAKE_COMMAND}" -E rm -f "${_session_file}" "${_session_file}.used"
        COMMAND "${CMAKE_COMMAND}" -E rm -rf "${_profile_dir}"
        COMMAND "${CMAKE_COMMAND}" -E rm -f "${_report_file}" "${_profile_file}" ${_junit_files}
        COMMAND "${CMAKE_COMMAND}" -E rm -rf "${_coverage_dir}/html"
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${_profile_dir}" "${_coverage_dir}" "${_result_dir}"
        COMMAND "${CMAKE_COMMAND}" -E touch "${_session_file}"
        VERBATIM
    )

    add_custom_target(cmake_coverage_report
        COMMAND "${CMAKE_COMMAND}"
            "-DCMAKECOVERAGE_SESSION_FILE=${_session_file}"
            "-DCOVERAGE_BUILD_DIR=${CMAKE_BINARY_DIR}"
            "-DCOVERAGE_PROFILE_DIR=${_profile_dir}"
            "-DCOVERAGE_TEST_RESULT_DIR=${_result_dir}"
            "-DCOVERAGE_REGISTERED_TESTS=${_registered_tests}"
            "-DCOVERAGE_UNINSTRUMENTED_TESTS=${_uninstrumented_tests}"
            "-DCOVERAGE_REPORT_FILE=${_report_file}"
            "-DCOVERAGE_PROFILE_FILE=${_profile_file}"
            "-DCOVERAGE_CONFIG=$<CONFIG>"
            "-DCOVERAGE_CTEST_COMMAND=${CMAKE_CTEST_COMMAND}"
            "-DCOVERAGE_LLVM_PROFDATA=${CMAKECOVERAGE_LLVM_PROFDATA}"
            "-DCOVERAGE_LLVM_COV=${CMAKECOVERAGE_LLVM_COV}"
            "-DCOVERAGE_IGNORE_FILENAME_REGEX=${CMAKECOVERAGE_LLVM_IGNORE_FILENAME_REGEX}"
            "-DCOVERAGE_LLVM_COV_EXPORT_ARGS=${CMAKECOVERAGE_LLVM_COV_EXPORT_ARGS}"
            "-DCOVERAGE_LLVM_COV_SHOW_ARGS=${CMAKECOVERAGE_LLVM_COV_SHOW_ARGS}"
            -P "${_report_script}"
        VERBATIM
    )
endfunction()
