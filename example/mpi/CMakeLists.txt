# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a project using the MPI exceptions of FExcept

cmake_minimum_required(VERSION 3.25)

project(fexcept_example_mpi LANGUAGES Fortran)

# Use FExcept from the enclosing source tree, if available, or find an installed one (which also
# finds MPI)
if (NOT TARGET FExcept::fexcept_mpi)
  find_package(FExcept REQUIRED COMPONENTS mpi)
endif ()

add_executable(example_mpi_simple app/simple.F90)
target_link_libraries(example_mpi_simple PRIVATE FExcept::fexcept_mpi)
# Enable the FExcept debug checks in Debug builds (and disable them in every other build type)
target_compile_definitions(example_mpi_simple PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)

add_executable(example_mpi_groups app/groups.F90)
target_link_libraries(example_mpi_groups PRIVATE FExcept::fexcept_mpi)
target_compile_definitions(example_mpi_groups PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)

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
  add_executable(example_mpi_simple_fypp ${CMAKE_CURRENT_BINARY_DIR}/simple_fypp.f90)
  target_link_libraries(example_mpi_simple_fypp PRIVATE FExcept::fexcept_mpi)
else ()
  message(STATUS "Fypp not found, skipping the Fypp example")
endif ()
