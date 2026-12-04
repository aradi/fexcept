# Licensed under the BSD Zero Clause License:
# may be freely copied, modified and used without attribution.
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
