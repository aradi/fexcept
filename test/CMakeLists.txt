# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Sets the variable <env_var> to the environment settings (list) selecting <nimages> images in the
# coarray runtimes of the different compilers (gfortran, Intel, NAG)
function (fexcept_get_coarray_env env_var nimages)
  set(${env_var}
    GFORTRAN_NUM_IMAGES=${nimages}
    FOR_COARRAY_NUM_IMAGES=${nimages}
    NAGFORTRAN_NUM_IMAGES=${nimages}
  )
  return(PROPAGATE ${env_var})
endfunction ()

# Runs the given tests with a single image in coarray enabled builds, where all programs using
# FExcept are coarray programs (the coarray runtimes start one image per core by default otherwise).
function (fexcept_set_single_image)
  if (FEXCEPT_WITH_COARRAY)
    fexcept_get_coarray_env(env 1)
    set_tests_properties(${ARGN} PROPERTIES ENVIRONMENT "${env}")
  endif ()
endfunction ()

# Adds a test running a coarray program
#
# The number of images is set via the environment variables of the coarray runtimes. As images may
# hang if another one crashes (e.g. with gfortran), a timeout is set. Further test properties (e.g.
# PASS_REGULAR_EXPRESSION) can be set by the caller.
#
# Usage: fexcept_add_coarray_test(NAME <name> COMMAND <executable> [<argument>...])
#
function (fexcept_add_coarray_test)
  cmake_parse_arguments(PARSE_ARGV 0 arg "" "NAME" "COMMAND")
  if (NOT arg_NAME OR NOT arg_COMMAND OR arg_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "Usage: fexcept_add_coarray_test(NAME <name> COMMAND <command>...)")
  endif ()
  add_test(NAME ${arg_NAME} COMMAND ${FEXCEPT_TEST_COARRAY_LAUNCHER} ${arg_COMMAND})
  fexcept_get_coarray_env(env ${FEXCEPT_TEST_COARRAY_NIMAGES})
  set_tests_properties(${arg_NAME} PROPERTIES TIMEOUT 30 ENVIRONMENT "${env}")
endfunction ()

# Disables tests which are known to fail with a given compiler due to a bug of it
#
# The tests are disabled (reported as not run by CTest) unless FEXCEPT_TEST_KNOWN_COMPILER_BUGS is
# set, which can be used to check whether a new compiler version fixed the bug. The tests must have
# been added already.
#
# Usage: fexcept_disable_for_compiler_bug(<compiler_id> <test>...)
#
# compiler_id: value of CMAKE_Fortran_COMPILER_ID identifying the compiler (e.g. NVHPC)
#
function (fexcept_disable_for_compiler_bug compiler_id)
  foreach (test IN LISTS ARGN)
    if (NOT TEST ${test})
      message(FATAL_ERROR "fexcept_disable_for_compiler_bug: unknown test '${test}'")
    endif ()
  endforeach ()
  if (FEXCEPT_TEST_KNOWN_COMPILER_BUGS OR NOT CMAKE_Fortran_COMPILER_ID STREQUAL compiler_id)
    return()
  endif ()
  set_tests_properties(${ARGN} PROPERTIES DISABLED TRUE)
  list(JOIN ARGN ", " tests)
  message(STATUS "Disabled tests failing due to known compiler bugs: ${tests}")
endfunction ()

add_subdirectory(serial)
if (FEXCEPT_WITH_MPI)
  add_subdirectory(mpi)
endif ()
add_subdirectory(optmpi)
if (FEXCEPT_WITH_COARRAY)
  add_subdirectory(coarray)
endif ()
# Tests of the examples as standalone projects (require the installation rules)
if (FEXCEPT_INSTALL)
  add_subdirectory(integration/cmake)
endif ()

# Tests of the Fypp macros, if the Fypp preprocessor is available (version 3.3 or newer is needed
# for the generation of dependency files)
find_program(FYPP_EXECUTABLE fypp)
if (FYPP_EXECUTABLE)
  execute_process(
    COMMAND ${FYPP_EXECUTABLE} --version
    OUTPUT_VARIABLE fypp_version
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  string(REGEX REPLACE "^fypp " "" fypp_version "${fypp_version}")
endif ()
if (NOT FYPP_EXECUTABLE)
  message(STATUS "Fypp preprocessor not found, skipping the tests of the Fypp macros")
elseif (fypp_version VERSION_LESS 3.3)
  message(STATUS "Fypp ${fypp_version} too old (3.3 needed), skipping the tests of the Fypp macros")
else ()
  add_subdirectory(fypp)
endif ()
