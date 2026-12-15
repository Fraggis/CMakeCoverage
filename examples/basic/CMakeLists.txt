cmake_minimum_required(VERSION 3.27)

project(CMakeCoverageBasicExample LANGUAGES CXX)

option(BUILD_TESTING "Build the example tests" ON)
if(NOT BUILD_TESTING)
    message(FATAL_ERROR "The basic coverage example requires BUILD_TESTING=ON.")
endif()
enable_testing()

list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_LIST_DIR}/../../cmake")
include(CMakeCoverage)

add_library(example_library
    src/math.cpp
    src/text.cpp
)
target_include_directories(example_library PUBLIC include)
target_compile_features(example_library PUBLIC cxx_std_17)

add_executable(math_tests tests/math_tests.cpp)
target_link_libraries(math_tests PRIVATE example_library)
add_test(NAME example.math COMMAND math_tests)

add_executable(text_tests tests/text_tests.cpp)
target_link_libraries(text_tests PRIVATE example_library)
add_test(NAME example.text COMMAND text_tests)

# LLVM needs each CTest test associated with its executable. MSVC collects
# coverage from all instrumented binaries executed by the CTest invocation.
if(NOT CMAKE_CXX_COMPILER_ID STREQUAL "MSVC")
    cmake_coverage_register_test(NAME example.math TARGET math_tests)
    cmake_coverage_register_test(NAME example.text TARGET text_tests)
endif()

set(CMAKECOVERAGE_TEST_DISCOVERY_ROOT "${CMAKE_CURRENT_SOURCE_DIR}")
cmake_coverage_enable()
