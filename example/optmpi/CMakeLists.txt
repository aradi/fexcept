# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a project with optional MPI support using the optional MPI exceptions of FExcept
#
# The examples are built with MPI disabled (default) or, if the option FEXCEPT_EXAMPLE_WITH_MPI is
# set, with MPI enabled. Can be built standalone against an installed FExcept (pass its installation
# prefix via CMAKE_PREFIX_PATH) or as part of the FExcept build.

cmake_minimum_required(VERSION 3.25)

project(fexcept_example_optmpi LANGUAGES Fortran)

option(FEXCEPT_EXAMPLE_WITH_MPI "Whether to build the examples with MPI support" OFF)

# Use FExcept from the enclosing source tree, if available, or find an installed one (which also
# finds MPI, if requested)
if (NOT TARGET FExcept::fexcept)
  if (FEXCEPT_EXAMPLE_WITH_MPI)
    find_package(FExcept REQUIRED COMPONENTS mpi)
  else ()
    find_package(FExcept REQUIRED)
  endif ()
endif ()

# Value of FEXCEPT_OPTMPI_WITH_MPI and FExcept library selecting whether MPI is used
if (FEXCEPT_EXAMPLE_WITH_MPI)
  set(with_mpi 1)
  set(fexcept_library FExcept::fexcept_mpi)
else ()
  set(with_mpi 0)
  set(fexcept_library FExcept::fexcept)
endif ()

add_executable(example_optmpi_simple app/simple.F90)
target_link_libraries(example_optmpi_simple PRIVATE ${fexcept_library})
# Select whether MPI is used and enable the FExcept debug checks in Debug builds (and disable them
# in every other build type)
target_compile_definitions(
  example_optmpi_simple PRIVATE FEXCEPT_OPTMPI_WITH_MPI=${with_mpi} FEXCEPT_DEBUG=$<CONFIG:Debug>
)

# Example using the Fypp macros (only built if Fypp is found)
find_program(FYPP_EXECUTABLE fypp)
if (FYPP_EXECUTABLE)
  add_custom_command(
    OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/simple_fypp.f90
    COMMAND ${FYPP_EXECUTABLE} -I${FExcept_FYPP_INCLUDE_DIR}
        -DFEXCEPT_OPTMPI_WITH_MPI=${with_mpi} -DFEXCEPT_DEBUG=$<CONFIG:Debug>
        ${CMAKE_CURRENT_SOURCE_DIR}/app/simple_fypp.fypp ${CMAKE_CURRENT_BINARY_DIR}/simple_fypp.f90
    MAIN_DEPENDENCY ${CMAKE_CURRENT_SOURCE_DIR}/app/simple_fypp.fypp
    VERBATIM
  )
  add_executable(example_optmpi_simple_fypp ${CMAKE_CURRENT_BINARY_DIR}/simple_fypp.f90)
  target_link_libraries(example_optmpi_simple_fypp PRIVATE ${fexcept_library})
else ()
  message(STATUS "Fypp not found, skipping the Fypp example")
endif ()
