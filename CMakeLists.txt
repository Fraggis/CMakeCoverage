cmake_minimum_required(VERSION 3.27)

if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    project(CMakeCoverage LANGUAGES NONE)
    include(CTest)
endif()
