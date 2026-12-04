# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

#[=================================================================================================[
#                  Basic project definition
]=================================================================================================]

cmake_minimum_required(VERSION 3.25)

list(APPEND CMAKE_MESSAGE_CONTEXT FExcept)

# The version is stored in the file VERSION (shared with the Meson and fpm builds)
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" _fexcept_version)
string(STRIP "${_fexcept_version}" _fexcept_version)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION")

project(
  FExcept
  VERSION ${_fexcept_version}
  DESCRIPTION "Library offering modern and robust exception-like error handling for Fortan"
  LANGUAGES Fortran
)

#[=================================================================================================[
#                  Options
]=================================================================================================]

option(
  FEXCEPT_WITH_MPI
  "Whether library should be built with MPI support"
  OFF
)
option(
  FEXCEPT_WITH_COARRAY
  "Whether library should be built with coarray support"
  OFF
)
set(
  FEXCEPT_COARRAY_FLAGS
  ""
  CACHE STRING
  "FExcept: Compiler and linker flags enabling coarrays (default: chosen based on the compiler)"
)
set(
  FEXCEPT_COARRAY_LINK_FLAGS
  ""
  CACHE STRING
  "FExcept: Additional linker flags for coarray programs (e.g. coarray runtime library)"
)
option(
  FEXCEPT_BUILD_EXAMPLES
  "FExcept: Whether to build the examples"
  ${PROJECT_IS_TOP_LEVEL}
)
option(
  FEXCEPT_BUILD_TESTS
  "FExcept: Whether to build the tests"
  ${PROJECT_IS_TOP_LEVEL}
)
option(
  FEXCEPT_INSTALL
  "FExcept: Install project"
  ${PROJECT_IS_TOP_LEVEL}
)
set(
  FEXCEPT_INSTALL_MODULEDIR
  "modules"
  CACHE STRING
  "FExcept: Sub-directory for installed Fortran module files (relative to CMAKE_INSTALL_LIBDIR)"
)

#[=================================================================================================[
#                  Project configuration                                                          #
]=================================================================================================]

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)

list(APPEND CMAKE_MODULE_PATH ${PROJECT_SOURCE_DIR}/cmake)
include(FExceptHelpers)

fexcept_setup_build_type("RelWithDebInfo")

if (FEXCEPT_WITH_MPI)
  find_package(MPI REQUIRED COMPONENTS Fortran)
endif ()

if (FEXCEPT_WITH_COARRAY)
  fexcept_setup_coarray_flags()
endif ()


#[=============================================================================[
#                       Main definition                                       #
]=============================================================================]

add_subdirectory(src)

if (FEXCEPT_BUILD_EXAMPLES)
  add_subdirectory(example)
endif ()

if (FEXCEPT_BUILD_TESTS)
  enable_testing()
  add_subdirectory(test)
endif ()


#[=============================================================================[
#                       Install or Export                                     #
]=============================================================================]

if (FEXCEPT_INSTALL)

  # pkg-config files
  if (FEXCEPT_WITH_COARRAY)
    set(FEXCEPT_COARRAY_FLAGS_PC "${FEXCEPT_COARRAY_FLAGS}")
    set(FEXCEPT_COARRAY_LINK_FLAGS_PC "${FEXCEPT_COARRAY_LINK_FLAGS}")
  else ()
    set(FEXCEPT_COARRAY_FLAGS_PC "")
    set(FEXCEPT_COARRAY_LINK_FLAGS_PC "")
  endif ()
  configure_file(cmake/fexcept.pc.in fexcept.pc @ONLY)
  set(pcfiles ${CMAKE_CURRENT_BINARY_DIR}/fexcept.pc)
  if (FEXCEPT_WITH_MPI)
    configure_file(cmake/fexcept_mpi.pc.in fexcept_mpi.pc @ONLY)
    list(APPEND pcfiles ${CMAKE_CURRENT_BINARY_DIR}/fexcept_mpi.pc)
  endif ()
  if (FEXCEPT_WITH_COARRAY)
    configure_file(cmake/fexcept_coarray.pc.in fexcept_coarray.pc @ONLY)
    list(APPEND pcfiles ${CMAKE_CURRENT_BINARY_DIR}/fexcept_coarray.pc)
  endif ()
  install(
    FILES ${pcfiles}
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/pkgconfig
    COMPONENT FExcept_development
  )

  # cmake export files
  write_basic_package_version_file(
    ${CMAKE_CURRENT_BINARY_DIR}/fexcept-config-version.cmake
    VERSION ${PROJECT_VERSION}
    COMPATIBILITY SameMajorVersion
  )
  configure_package_config_file(
      cmake/fexcept-config.cmake.in
      ${CMAKE_CURRENT_BINARY_DIR}/fexcept-config.cmake
      INSTALL_DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/FExcept
      PATH_VARS CMAKE_INSTALL_INCLUDEDIR
  )
  install(
    FILES
      ${CMAKE_CURRENT_BINARY_DIR}/fexcept-config-version.cmake
      ${CMAKE_CURRENT_BINARY_DIR}/fexcept-config.cmake
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/FExcept
    COMPONENT FExcept_development
  )

  export(
    EXPORT FExceptTargets
    FILE fexcept-targets.cmake
    NAMESPACE FExcept::
  )
  install(
    EXPORT FExceptTargets
    FILE fexcept-targets.cmake
    NAMESPACE FExcept::
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/FExcept
    COMPONENT FExcept_development
  )
endif ()

# Make project available for FetchContent
if (NOT PROJECT_IS_TOP_LEVEL)
  # Directory containing the Fypp include files (to be passed to Fypp via -I)
  set(FExcept_FYPP_INCLUDE_DIR "${PROJECT_SOURCE_DIR}/include")
  return(
    PROPAGATE
      FExcept_VERSION FExcept_VERSION_MAJOR FExcept_VERSION_MINOR FExcept_VERSION_PATCH
      FExcept_FYPP_INCLUDE_DIR
  )
endif ()
