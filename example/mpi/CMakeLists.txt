# Licensed under the BSD Zero Clause License:
# may be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a project using the MPI exceptions of FExcept
#
# Can be built standalone against an installed FExcept (pass its installation prefix via
# CMAKE_PREFIX_PATH) or as part of the FExcept build.

cmake_minimum_required(VERSION 3.25)

project(fexcept_example_mpi LANGUAGES Fortran)

# Use FExcept from the enclosing source tree, if available, or find an installed one (which also
# finds MPI)
if (NOT TARGET FExcept::fexcept_mpi)
  find_package(FExcept REQUIRED COMPONENTS mpi)
endif ()

set(
  examples
  simple
  groups
)
foreach (example IN LISTS examples)
  add_executable(example_mpi_${example} ${example}.F90)
  target_link_libraries(example_mpi_${example} PRIVATE FExcept::fexcept_mpi)
  # Enable the FExcept debug checks in Debug builds (and disable them in every other build type)
  target_compile_definitions(example_mpi_${example} PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)
endforeach ()
