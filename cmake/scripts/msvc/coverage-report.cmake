if(DEFINED CMAKECOVERAGE_REPORT_FILE AND NOT CMAKECOVERAGE_REPORT_FILE STREQUAL "")
    file(REMOVE "${CMAKECOVERAGE_REPORT_FILE}")
    if(EXISTS "${CMAKECOVERAGE_REPORT_FILE}")
        message(WARNING "Could not remove the previous MSVC coverage report.")
        set(_report_cleanup_failed TRUE)
    endif()
endif()

include("${CMAKE_CURRENT_LIST_DIR}/../coverage-session.cmake")
if(_report_cleanup_failed)
    message(FATAL_ERROR "Could not remove the previous MSVC coverage report.")
endif()

foreach(_variable IN ITEMS
        CMAKECOVERAGE_MSVC_CONSOLE CMAKECOVERAGE_MSVC_WORK_DIR CMAKECOVERAGE_REPORT_FILE)
    if(NOT DEFINED ${_variable} OR "${${_variable}}" STREQUAL "")
        message(FATAL_ERROR "${_variable} is required.")
    endif()
endforeach()

set(_work_dir "${CMAKECOVERAGE_MSVC_WORK_DIR}")
file(GLOB _inputs "${_work_dir}/data/*.coverage")
if(NOT _inputs)
    message(FATAL_ERROR
        "No MSVC coverage data in ${_work_dir}/data. Run tests through the "
        "CMakeCoverage runner after building cmake_coverage_clean."
    )
endif()

set(_merged "${_work_dir}/coverage.cobertura.xml")
file(REMOVE "${_merged}")
execute_process(
    COMMAND "${CMAKECOVERAGE_MSVC_CONSOLE}" merge --nologo ${_inputs}
        --output "${_merged}" --output-format cobertura
    RESULT_VARIABLE _result
    OUTPUT_VARIABLE _merge_output
    ERROR_VARIABLE _merge_error
)
message("${_merge_output}${_merge_error}")
if("${_merge_output}${_merge_error}" MATCHES "Skipping invalid file")
    message(FATAL_ERROR "Merging MSVC coverage data skipped an invalid input; refusing a partial report.")
endif()
if(NOT _result EQUAL 0 OR NOT EXISTS "${_merged}")
    message(FATAL_ERROR "Merging MSVC coverage data failed: ${_result}")
endif()

find_program(_pwsh NAMES pwsh pwsh-preview)
if(NOT _pwsh)
    message(FATAL_ERROR "PowerShell 7 (pwsh) is required to convert MSVC coverage to LCOV.")
endif()
get_filename_component(_output_dir "${CMAKECOVERAGE_REPORT_FILE}" DIRECTORY)
file(MAKE_DIRECTORY "${_output_dir}")
execute_process(
    COMMAND "${_pwsh}" -NoProfile -File "${CMAKE_CURRENT_LIST_DIR}/coverage-lcov.ps1"
        -InputFile "${_merged}" -OutputFile "${CMAKECOVERAGE_REPORT_FILE}"
    RESULT_VARIABLE _result
)
if(NOT _result EQUAL 0)
    file(REMOVE "${CMAKECOVERAGE_REPORT_FILE}")
    message(FATAL_ERROR "Converting MSVC coverage to LCOV failed: ${_result}")
endif()
message(STATUS "MSVC coverage report generated: ${CMAKECOVERAGE_REPORT_FILE}")
