cmake_minimum_required(VERSION 3.21)

if(DEFINED COVERAGE_REPORT_FILE AND NOT COVERAGE_REPORT_FILE STREQUAL "")
    get_filename_component(_coverage_output_dir "${COVERAGE_REPORT_FILE}" DIRECTORY)
    set(_html_report_dir "${_coverage_output_dir}/html")
    file(REMOVE "${COVERAGE_REPORT_FILE}")
    file(REMOVE_RECURSE "${_html_report_dir}")
    if(EXISTS "${COVERAGE_REPORT_FILE}" OR EXISTS "${_html_report_dir}")
        message(WARNING "Could not remove the previous LLVM coverage report.")
        set(_report_cleanup_failed TRUE)
    endif()
endif()

include("${CMAKE_CURRENT_LIST_DIR}/../coverage-session.cmake")
if(_report_cleanup_failed)
    message(FATAL_ERROR "Could not remove the previous LLVM coverage report.")
endif()

foreach(_required_variable IN ITEMS
        COVERAGE_BUILD_DIR
        COVERAGE_PROFILE_DIR
        COVERAGE_TEST_RESULT_DIR
        COVERAGE_REGISTERED_TESTS
        COVERAGE_REPORT_FILE
        COVERAGE_PROFILE_FILE
        COVERAGE_CONFIG
        COVERAGE_CTEST_COMMAND
        COVERAGE_LLVM_PROFDATA
        COVERAGE_LLVM_COV)
    if(NOT DEFINED ${_required_variable})
        message(FATAL_ERROR "Missing required coverage setting: ${_required_variable}")
    endif()
endforeach()

if(NOT DEFINED COVERAGE_LLVM_COV_EXPORT_ARGS)
    set(COVERAGE_LLVM_COV_EXPORT_ARGS)
endif()
if(NOT DEFINED COVERAGE_LLVM_COV_SHOW_ARGS)
    set(COVERAGE_LLVM_COV_SHOW_ARGS)
endif()

if(NOT COVERAGE_REGISTERED_TESTS)
    message(FATAL_ERROR "No registered LLVM coverage tests were supplied to the report step.")
endif()

if(NOT DEFINED COVERAGE_UNINSTRUMENTED_TESTS)
    set(COVERAGE_UNINSTRUMENTED_TESTS)
endif()

set(_result_files)
foreach(_test_name IN LISTS COVERAGE_REGISTERED_TESTS)
    set(_result_file "${COVERAGE_TEST_RESULT_DIR}/${_test_name}.coverage.xml")
    if(EXISTS "${_result_file}")
        list(APPEND _result_files "${_result_file}")
    endif()
endforeach()
if(NOT _result_files)
    message(FATAL_ERROR
        "No results for registered LLVM coverage tests were found in "
        "'${COVERAGE_TEST_RESULT_DIR}'; clean the coverage state before running CTest."
    )
endif()

execute_process(
    COMMAND "${COVERAGE_CTEST_COMMAND}"
        --test-dir "${COVERAGE_BUILD_DIR}"
        -C "${COVERAGE_CONFIG}"
        --show-only=json-v1
    RESULT_VARIABLE _ctest_result
    OUTPUT_VARIABLE _ctest_json
    ERROR_VARIABLE _ctest_error
)
if(NOT "${_ctest_result}" STREQUAL "0")
    message(FATAL_ERROR "CTest could not enumerate tests: ${_ctest_error}")
endif()

string(JSON _test_count LENGTH "${_ctest_json}" tests)
if(_test_count LESS 1)
    message(FATAL_ERROR "CTest reported no tests for the active configuration.")
endif()

set(_selected_executables)
set(_raw_profiles)
foreach(_result_file IN LISTS _result_files)
    get_filename_component(_result_name "${_result_file}" NAME)
    string(REGEX REPLACE "\\.coverage\\.xml$" "" _test_name "${_result_name}")
    file(READ "${_result_file}" _junit_contents)

    set(_test_executable)
    math(EXPR _last_test_index "${_test_count} - 1")
    foreach(_test_index RANGE 0 ${_last_test_index})
        string(JSON _candidate_name GET "${_ctest_json}" tests "${_test_index}" name)
        if(_candidate_name STREQUAL _test_name)
            string(JSON _command_length LENGTH
                "${_ctest_json}" tests "${_test_index}" command
            )
            if(_command_length GREATER 0)
                string(JSON _test_executable GET
                    "${_ctest_json}" tests "${_test_index}" command 0
                )
            endif()
            break()
        endif()
    endforeach()

    if(NOT _test_executable)
        message(FATAL_ERROR
            "Coverage result '${_test_name}' does not match an executable test "
            "in CTest's current test list."
        )
    endif()

    if(NOT _junit_contents MATCHES "<testcase([ >])")
        message(FATAL_ERROR
            "CTest produced no JUnit test case for '${_test_name}'; coverage "
            "was not exported."
        )
    endif()
    if(_junit_contents MATCHES "<(failure|error)([ >])")
        message(FATAL_ERROR
            "CTest test '${_test_name}' failed; coverage was not exported."
        )
    endif()

    if(NOT EXISTS "${_test_executable}")
        message(FATAL_ERROR
            "Coverage test '${_test_name}' has no existing executable in "
            "configuration '${COVERAGE_CONFIG}'."
        )
    endif()

    string(SHA256 _test_id "${_test_name}")
    file(GLOB _test_profiles
        "${COVERAGE_PROFILE_DIR}/${_test_id}/*.profraw"
    )
    if(NOT _test_profiles)
        if(_test_name IN_LIST COVERAGE_UNINSTRUMENTED_TESTS)
            message(STATUS
                "Skipping out-of-scope LLVM coverage test '${_test_name}': "
                "its target is not automatically instrumented and produced no profile."
            )
            continue()
        endif()
        message(FATAL_ERROR
            "CTest test '${_test_name}' passed but produced no LLVM .profraw "
            "profile. Check that the selected preset builds an instrumented "
            "Clang executable."
        )
    endif()

    list(APPEND _raw_profiles ${_test_profiles})
    if(NOT _test_executable IN_LIST _selected_executables)
        list(APPEND _selected_executables "${_test_executable}")
    endif()
endforeach()

if(NOT _raw_profiles OR NOT _selected_executables)
    message(FATAL_ERROR
        "No selected test profiles or executables were found; refusing to "
        "write an empty coverage report."
    )
endif()

execute_process(
    COMMAND "${COVERAGE_LLVM_PROFDATA}" merge
        -sparse
        -failure-mode=any
        -o "${COVERAGE_PROFILE_FILE}"
        ${_raw_profiles}
    RESULT_VARIABLE _merge_result
    OUTPUT_VARIABLE _merge_output
    ERROR_VARIABLE _merge_error
)
if(NOT "${_merge_result}" STREQUAL "0")
    message(FATAL_ERROR
        "llvm-profdata merge failed: ${_merge_error}${_merge_output}"
    )
endif()

list(POP_FRONT _selected_executables _primary_executable)
set(_export_command
    "${COVERAGE_LLVM_COV}"
    export
    --format=lcov
    --instr-profile "${COVERAGE_PROFILE_FILE}"
    "${_primary_executable}"
)
if(NOT "${COVERAGE_IGNORE_FILENAME_REGEX}" STREQUAL "")
    string(REPLACE ";" "\\;" _ignore_filename_regex "${COVERAGE_IGNORE_FILENAME_REGEX}")
    list(APPEND _export_command "--ignore-filename-regex=${_ignore_filename_regex}")
endif()
foreach(_executable IN LISTS _selected_executables)
    list(APPEND _export_command --object "${_executable}")
endforeach()
list(APPEND _export_command ${COVERAGE_LLVM_COV_EXPORT_ARGS})

execute_process(
    COMMAND ${_export_command}
    OUTPUT_FILE "${COVERAGE_REPORT_FILE}"
    RESULT_VARIABLE _export_result
    ERROR_VARIABLE _export_error
)
if(NOT "${_export_result}" STREQUAL "0")
    file(REMOVE "${COVERAGE_REPORT_FILE}")
    message(FATAL_ERROR "llvm-cov export failed: ${_export_error}")
endif()

if(NOT EXISTS "${COVERAGE_REPORT_FILE}")
    message(FATAL_ERROR "llvm-cov did not create the LCOV coverage report.")
endif()
file(STRINGS "${COVERAGE_REPORT_FILE}" _report_lines)
set(_in_record FALSE)
set(_record_valid FALSE)
set(_record_has_lines FALSE)
set(_has_coverage_record FALSE)
foreach(_line IN LISTS _report_lines)
    if(_line MATCHES "^SF:")
        set(_in_record TRUE)
        set(_record_has_lines FALSE)
        if(_line MATCHES "^SF:[ \t]*[^ \t].*$")
            set(_record_valid TRUE)
        else()
            set(_record_valid FALSE)
        endif()
    elseif(_in_record AND _line STREQUAL "end_of_record")
        if(_record_valid AND _record_has_lines)
            set(_has_coverage_record TRUE)
            break()
        endif()
        set(_in_record FALSE)
    elseif(_in_record)
        if(_line MATCHES "^DA:[1-9][0-9]*,[0-9]+(,[^, \t]+)?$")
            set(_record_has_lines TRUE)
        elseif(NOT _line MATCHES "^(FNF|FNH|BRF|BRH|LF|LH):[0-9]+$"
                AND NOT _line MATCHES "^BRDA:[1-9][0-9]*,e?[0-9]+,.+,([0-9]+|-)$"
                AND NOT _line MATCHES "^FN:[1-9][0-9]*,.+$"
                AND NOT _line MATCHES "^FNDA:[0-9]+,.+$"
                AND NOT _line MATCHES "^FNL:[0-9]+,[1-9][0-9]*(,[1-9][0-9]*)?$"
                AND NOT _line MATCHES "^FNA:[0-9]+,[0-9]+,.+$"
                AND NOT _line MATCHES "^VER:.+$"
                AND NOT _line MATCHES "^(#.*)?$")
            set(_record_valid FALSE)
        endif()
    endif()
endforeach()
if(NOT _has_coverage_record)
    file(REMOVE "${COVERAGE_REPORT_FILE}")
    message(FATAL_ERROR
        "LLVM coverage report is empty.\n\n"
        "No coverage records were found in the generated report. This can "
        "happen when no coverage was recorded."
    )
endif()

message(STATUS
    "LLVM coverage report generated: ${COVERAGE_REPORT_FILE}"
)

# Generate a navigable HTML report from the same merged profiles and
# executable set. Keep it beside the shared LCOV report so Debug and Release
# runs replace the same HTML output without mixing raw profiles.
file(MAKE_DIRECTORY "${_html_report_dir}")

set(_show_command
    "${COVERAGE_LLVM_COV}"
    show
    --format=html
    --show-branches=count
    --show-line-counts-or-regions
    --instr-profile "${COVERAGE_PROFILE_FILE}"
    --output-dir "${_html_report_dir}"
    "${_primary_executable}"
)
if(NOT "${COVERAGE_IGNORE_FILENAME_REGEX}" STREQUAL "")
    list(APPEND _show_command "--ignore-filename-regex=${_ignore_filename_regex}")
endif()
foreach(_executable IN LISTS _selected_executables)
    list(APPEND _show_command --object "${_executable}")
endforeach()
list(APPEND _show_command ${COVERAGE_LLVM_COV_SHOW_ARGS})

execute_process(
    COMMAND ${_show_command}
    RESULT_VARIABLE _show_result
    OUTPUT_VARIABLE _show_output
    ERROR_VARIABLE _show_error
)
if(NOT "${_show_result}" STREQUAL "0")
    file(REMOVE_RECURSE "${_html_report_dir}")
    file(REMOVE "${COVERAGE_REPORT_FILE}")
    message(FATAL_ERROR
        "llvm-cov show failed to generate the HTML branch report: "
        "${_show_error}${_show_output}"
    )
endif()

if(NOT EXISTS "${_html_report_dir}/index.html")
    file(REMOVE_RECURSE "${_html_report_dir}")
    file(REMOVE "${COVERAGE_REPORT_FILE}")
    message(FATAL_ERROR
        "llvm-cov show completed but did not create "
        "${_html_report_dir}/index.html."
    )
endif()

message(STATUS
    "LLVM HTML branch coverage report generated: "
    "${_html_report_dir}/index.html"
)
