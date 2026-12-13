# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a project using the serial exceptions of FExcept

cmake_minimum_required(VERSION 3.25)

project(fexcept_example_serial LANGUAGES Fortran)

# Use FExcept from the enclosing source tree, if available, or find an installed one
if (NOT TARGET FExcept::fexcept)
  find_package(FExcept REQUIRED)
endif ()

add_executable(example_serial_simple app/simple.F90)
target_link_libraries(example_serial_simple PRIVATE FExcept::fexcept)
# Enable the FExcept debug checks in Debug builds (and disable them in every other build type)
target_compile_definitions(example_serial_simple PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)

# Example using the Fypp macros (only built if Fypp is found)
find_program(FYPP_EXECUTABLE fypp)
if (FYPP_EXECUTABLE)
  add_custom_command(
    OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/simple_fypp.f90
    COMMAND ${FYPP_EXECUTABLE} -I${FExcept_FYPP_INCLUDE_DIR} -DFEXCEPT_DEBUG=$<CONFIG:Debug>
        ${CMAKE_CURRENT_SOURCE_DIR}/app/simple_fypp.fypp ${CMAKE_CURRENT_BINARY_DIR}/simple_fypp.f90
    MAIN_DEPENDENCY ${CMAKE_CURRENT_SOURCE_DIR}/app/simple_fypp.fypp
    VERBATIM
  )
  add_executable(example_serial_simple_fypp ${CMAKE_CURRENT_BINARY_DIR}/simple_fypp.f90)
  target_link_libraries(example_serial_simple_fypp PRIVATE FExcept::fexcept)
else ()
  message(STATUS "Fypp not found, skipping the Fypp example")
endif ()
