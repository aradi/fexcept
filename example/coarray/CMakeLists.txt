# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a project using the coarray exceptions of FExcept
#
# The FExcept targets carry the coarray flags FExcept was built with, so they are applied to the
# examples automatically.

cmake_minimum_required(VERSION 3.25)

project(fexcept_example_coarray LANGUAGES Fortran)

# Use FExcept from the enclosing source tree, if available, or find an installed one
if (NOT TARGET FExcept::fexcept_coarray)
  find_package(FExcept REQUIRED COMPONENTS coarray)
endif ()

add_executable(example_coarray_simple app/simple.F90)
target_link_libraries(example_coarray_simple PRIVATE FExcept::fexcept_coarray)
# Enable the FExcept debug checks in Debug builds (and disable them in every other build type)
target_compile_definitions(example_coarray_simple PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)

add_executable(example_coarray_teams app/teams.F90)
target_link_libraries(example_coarray_teams PRIVATE FExcept::fexcept_coarray)
target_compile_definitions(example_coarray_teams PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)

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
  add_executable(example_coarray_simple_fypp ${CMAKE_CURRENT_BINARY_DIR}/simple_fypp.f90)
  target_link_libraries(example_coarray_simple_fypp PRIVATE FExcept::fexcept_coarray)
else ()
  message(STATUS "Fypp not found, skipping the Fypp example")
endif ()
