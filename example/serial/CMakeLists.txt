# Licensed under the BSD Zero Clause License:
# may be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a project using the serial exceptions of FExcept
#
# Can be built standalone against an installed FExcept (pass its installation prefix via
# CMAKE_PREFIX_PATH) or as part of the FExcept build.

cmake_minimum_required(VERSION 3.25)

project(fexcept_example_serial LANGUAGES Fortran)

# Use FExcept from the enclosing source tree, if available, or find an installed one
if (NOT TARGET FExcept::fexcept)
  find_package(FExcept REQUIRED)
endif ()

set(
  examples
  simple
)
foreach (example IN LISTS examples)
  add_executable(example_serial_${example} ${example}.F90)
  target_link_libraries(example_serial_${example} PRIVATE FExcept::fexcept)
  # Enable the FExcept debug checks in Debug builds (and disable them in every other build type)
  target_compile_definitions(example_serial_${example} PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)
endforeach ()
