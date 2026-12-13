# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a project using the coarray exceptions of FExcept
#
# Can be built standalone against an installed FExcept (pass its installation prefix via
# CMAKE_PREFIX_PATH) or as part of the FExcept build. The FExcept targets carry the coarray flags
# FExcept was built with, so they are applied to the examples automatically.

cmake_minimum_required(VERSION 3.25)

project(fexcept_example_coarray LANGUAGES Fortran)

# Use FExcept from the enclosing source tree, if available, or find an installed one
if (NOT TARGET FExcept::fexcept_coarray)
  find_package(FExcept REQUIRED COMPONENTS coarray)
endif ()

set(
  examples
  simple
  teams
)
foreach (example IN LISTS examples)
  add_executable(example_coarray_${example} ${example}.F90)
  target_link_libraries(example_coarray_${example} PRIVATE FExcept::fexcept_coarray)
  # Enable the FExcept debug checks in Debug builds (and disable them in every other build type)
  target_compile_definitions(example_coarray_${example} PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)
endforeach ()

# Examples using the Fypp macros (only built if Fypp 3.3 or newer is found, as needed for writing
# dependency files)
find_program(FYPP_EXECUTABLE fypp)
if (FYPP_EXECUTABLE)
  execute_process(
    COMMAND ${FYPP_EXECUTABLE} --version
    OUTPUT_VARIABLE fypp_version
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  string(REGEX REPLACE "^fypp " "" fypp_version "${fypp_version}")
endif ()
if (FYPP_EXECUTABLE AND fypp_version VERSION_GREATER_EQUAL 3.3)
  set(
    fypp_examples
    simple_fypp
  )
  foreach (example IN LISTS fypp_examples)
    add_custom_command(
      OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/${example}.f90
      COMMAND ${FYPP_EXECUTABLE} -I${FExcept_FYPP_INCLUDE_DIR} -DFEXCEPT_DEBUG=$<CONFIG:Debug>
          --depfile=${CMAKE_CURRENT_BINARY_DIR}/${example}.f90.d
          ${CMAKE_CURRENT_SOURCE_DIR}/${example}.fypp ${CMAKE_CURRENT_BINARY_DIR}/${example}.f90
      MAIN_DEPENDENCY ${CMAKE_CURRENT_SOURCE_DIR}/${example}.fypp
      DEPFILE ${CMAKE_CURRENT_BINARY_DIR}/${example}.f90.d
      VERBATIM
    )
    add_executable(example_coarray_${example} ${CMAKE_CURRENT_BINARY_DIR}/${example}.f90)
    target_link_libraries(example_coarray_${example} PRIVATE FExcept::fexcept_coarray)
  endforeach ()
else ()
  message(STATUS "Fypp 3.3 or newer not found, skipping the Fypp examples")
endif ()
