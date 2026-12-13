# Ninja linker launcher: run the original link command, then instrument its image.
if(NOT CMAKECOVERAGE_MSVC_CONFIGURATION STREQUAL "Debug")
    message(FATAL_ERROR "CMakeCoverage MSVC coverage supports Debug builds only.")
endif()

set(_command "")
set(_separator_found FALSE)
math(EXPR _last "${CMAKE_ARGC} - 1")
foreach(_index RANGE ${_last})
    if(_separator_found)
        set(_equals "")
        while("${CMAKE_ARGV${_index}}]" MATCHES "]${_equals}]")
            string(APPEND _equals "=")
        endwhile()
        string(APPEND _command " [${_equals}[${CMAKE_ARGV${_index}}]${_equals}]")
    elseif(CMAKE_ARGV${_index} STREQUAL "--")
        set(_separator_found TRUE)
    endif()
endforeach()
if(NOT _command)
    message(FATAL_ERROR "CMakeCoverage MSVC linker launcher received no link command.")
endif()

cmake_language(EVAL CODE "execute_process(COMMAND${_command} RESULT_VARIABLE _link_result)")
if(NOT _link_result EQUAL 0)
    message(FATAL_ERROR "Link failed: ${_link_result}")
endif()

execute_process(
    COMMAND "${CMAKECOVERAGE_MSVC_CONSOLE}" instrument --nologo "${CMAKECOVERAGE_MSVC_BINARY}"
    RESULT_VARIABLE _instrument_result
)
if(NOT _instrument_result EQUAL 0)
    file(REMOVE "${CMAKECOVERAGE_MSVC_BINARY}")
    message(FATAL_ERROR
        "Instrumenting ${CMAKECOVERAGE_MSVC_BINARY} failed: ${_instrument_result}"
    )
endif()
