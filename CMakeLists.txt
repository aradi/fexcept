# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

#[=================================================================================================[
#                  Basic project definition
#]=================================================================================================]

cmake_minimum_required(VERSION 3.25)

list(APPEND CMAKE_MESSAGE_CONTEXT FExcept)

# The version is stored in the file VERSION (shared with the Meson and fpm builds)
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" _fexcept_version)
string(STRIP "${_fexcept_version}" _fexcept_version)
set_property(
  DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION"
)

project(
  FExcept
  VERSION ${_fexcept_version}
  DESCRIPTION "Library offering modern and robust exception-like error handling for Fortan"
  LANGUAGES Fortran
)

#[=================================================================================================[
#                  Options
#]=================================================================================================]

option(
  FEXCEPT_WITH_MPI
  "Whether to build the MPI exceptions (fexcept_mpi)"
  OFF
)
option(
  FEXCEPT_WITH_COARRAY
  "Whether to build the coarray exceptions (fexcept_coarray)"
  OFF
)
set(
  FEXCEPT_COARRAY_FLAGS
  ""
  CACHE STRING
  "Compiler and linker flags enabling coarrays (no defaults, must be set if needed)"
)
set(
  FEXCEPT_COARRAY_LINK_LIBRARIES
  ""
  CACHE STRING
  "Libraries linked into coarray programs after the object files (e.g. coarray runtime library)"
)
option(
  FEXCEPT_BUILD_EXAMPLES
  "Whether to build the examples"
  ${PROJECT_IS_TOP_LEVEL}
)
option(
  FEXCEPT_BUILD_TESTS
  "Whether to build the tests"
  ${PROJECT_IS_TOP_LEVEL}
)
option(
  FEXCEPT_INSTALL
  "Install project"
  ${PROJECT_IS_TOP_LEVEL}
)
set(
  FEXCEPT_INSTALL_MODULEDIR
  "modules"
  CACHE STRING
  "Sub-directory for installed Fortran module files (relative to CMAKE_INSTALL_LIBDIR)"
)
set(
  FEXCEPT_TEST_MPI_NPROCS
  4
  CACHE STRING
  "Number of MPI processes for the tests (only used for the MPI tests)"
)
set(
  FEXCEPT_TEST_COARRAY_NIMAGES
  4
  CACHE STRING
  "Number of images for the tests (only used for the coarray tests)"
)
set(
  FEXCEPT_TEST_COARRAY_LAUNCHER
  ""
  CACHE STRING
  "Launcher for the coarray tests (e.g. 'cafrun;-n;4' for OpenCoarrays, default: none)"
)
option(
  FEXCEPT_TEST_KNOWN_COMPILER_BUGS
  "Whether to run the tests which are known to fail due to bugs of the compiler used"
  OFF
)
# Settings rarely needed by users (shown only in the advanced view of ccmake and cmake-gui)
mark_as_advanced(
  FEXCEPT_INSTALL_MODULEDIR
  FEXCEPT_TEST_MPI_NPROCS
  FEXCEPT_TEST_COARRAY_NIMAGES
  FEXCEPT_TEST_COARRAY_LAUNCHER
  FEXCEPT_TEST_KNOWN_COMPILER_BUGS
)

#[=================================================================================================[
#                  Project configuration
#]=================================================================================================]

include(CMakePackageConfigHelpers)
include(GNUInstallDirs)

list(APPEND CMAKE_MODULE_PATH ${PROJECT_SOURCE_DIR}/cmake)
include(FExceptHelpers)

fexcept_setup_build_type("RelWithDebInfo")

# With coarray support, all programs using FExcept would become coarray programs, which may start
# several images per MPI process (the sources reject this combination as well)
if (FEXCEPT_WITH_MPI AND FEXCEPT_WITH_COARRAY)
  message(FATAL_ERROR
    "FEXCEPT_WITH_MPI and FEXCEPT_WITH_COARRAY can not be enabled at the same time. Use separate "
    "FExcept builds for MPI and for coarray projects."
  )
endif ()

if (FEXCEPT_WITH_MPI)
  find_package(MPI REQUIRED COMPONENTS Fortran)
endif ()

if (FEXCEPT_WITH_COARRAY)
  fexcept_setup_coarray_flags()
endif ()


#[=================================================================================================[
#                  Main definition
#]=================================================================================================]

add_subdirectory(src)

# Directory containing the Fypp include files (to be passed to Fypp via -I)
set(FExcept_FYPP_INCLUDE_DIR "${PROJECT_SOURCE_DIR}/include")

if (FEXCEPT_BUILD_EXAMPLES)
  add_subdirectory(example)
endif ()

if (FEXCEPT_BUILD_TESTS)
  enable_testing()
  add_subdirectory(test)
endif ()


#[=================================================================================================[
#                  Install or Export
#]=================================================================================================]

if (FEXCEPT_INSTALL)

  # pkg-config files
  if (FEXCEPT_WITH_COARRAY)
    set(FEXCEPT_COARRAY_FLAGS_PC "${FEXCEPT_COARRAY_FLAGS}")
    set(FEXCEPT_COARRAY_LINK_LIBRARIES_PC "${FEXCEPT_COARRAY_LINK_LIBRARIES}")
  else ()
    set(FEXCEPT_COARRAY_FLAGS_PC "")
    set(FEXCEPT_COARRAY_LINK_LIBRARIES_PC "")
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
  return(
    PROPAGATE
      FExcept_VERSION
      FExcept_VERSION_MAJOR
      FExcept_VERSION_MINOR
      FExcept_VERSION_PATCH
      FExcept_FYPP_INCLUDE_DIR
  )
endif ()
