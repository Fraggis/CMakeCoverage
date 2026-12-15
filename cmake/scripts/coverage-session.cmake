if(NOT DEFINED CMAKECOVERAGE_SESSION_FILE OR CMAKECOVERAGE_SESSION_FILE STREQUAL "")
    message(FATAL_ERROR "CMAKECOVERAGE_SESSION_FILE is required.")
endif()

file(RENAME "${CMAKECOVERAGE_SESSION_FILE}" "${CMAKECOVERAGE_SESSION_FILE}.used"
    RESULT _session_result
)
if(NOT _session_result STREQUAL "0")
    if(EXISTS "${CMAKECOVERAGE_SESSION_FILE}")
        file(REMOVE "${CMAKECOVERAGE_SESSION_FILE}")
        if(EXISTS "${CMAKECOVERAGE_SESSION_FILE}")
            message(WARNING
                "Could not invalidate coverage session '${CMAKECOVERAGE_SESSION_FILE}'. "
                "Remove it or run cmake_coverage_clean before reporting again."
            )
        endif()
    endif()
    message(FATAL_ERROR
        "No open coverage session. Build cmake_coverage_clean, run the tests, "
        "and then build cmake_coverage_report. Each report attempt requires a new session. "
        "Session error: ${_session_result}"
    )
endif()
