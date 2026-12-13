cmake_minimum_required(VERSION 3.21)

project(CMakeCoverageBasicExample LANGUAGES CXX)

# Keep the standard BUILD_TESTING switch without importing CTest's optional
# dashboard targets (Experimental, Continuous, Nightly, etc.). The project
# only needs CTest registration and test discovery.
option(BUILD_TESTING "Build the example tests" ON)
if(NOT BUILD_TESTING)
    message(FATAL_ERROR "The basic coverage example requires BUILD_TESTING=ON.")
endif()
enable_testing()

# Use the package directly from this checkout. Consumers can replace this
# path with their FetchContent or installed package location.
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

# LLVM needs each CTest test associated with its executable. The registration
# API is harmless for MSVC only once that backend's common contract supports it;
# for now, keep the current extracted LLVM path explicit.
if(NOT CMAKECOVERAGE_BACKEND STREQUAL "MSVC")
    cmake_coverage_register_test(NAME example.math TARGET math_tests)
    cmake_coverage_register_test(NAME example.text TARGET text_tests)
endif()

set(CMAKECOVERAGE_TEST_DISCOVERY_ROOT "${CMAKE_CURRENT_SOURCE_DIR}")
cmake_coverage_enable()
