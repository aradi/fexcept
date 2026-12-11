# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Runs the given tests with a single image in coarray enabled builds, where all programs using FExcept
# are coarray programs (the coarray runtimes start one image per core by default otherwise).
function (fexcept_set_single_image)
  if (FEXCEPT_WITH_COARRAY)
    set_tests_properties(
      ${ARGN}
      PROPERTIES
      ENVIRONMENT "GFORTRAN_NUM_IMAGES=1;FOR_COARRAY_NUM_IMAGES=1;NAGFORTRAN_NUM_IMAGES=1"
    )
  endif ()
endfunction ()

add_subdirectory(serial)

if (FEXCEPT_WITH_MPI)
  add_subdirectory(mpi)
endif ()

add_subdirectory(optmpi)

if (FEXCEPT_WITH_COARRAY)
  set(
    FEXCEPT_TEST_COARRAY_NIMAGES 4
    CACHE STRING "Number of images for the coarray tests"
  )
  set(
    FEXCEPT_TEST_COARRAY_LAUNCHER ""
    CACHE STRING
    "Launcher for the coarray tests (e.g. 'cafrun;-n;4' for OpenCoarrays, default: none)"
  )

  # Adds a test running a coarray program
  #
  # The number of images is set via the environment variables of the coarray runtimes (gfortran,
  # Intel, NAG). As images may hang if another one crashes (e.g. with gfortran), a timeout is set.
  # Further test properties (e.g. PASS_REGULAR_EXPRESSION) can be set by the caller.
  #
  # Arguments: test name, command (executable and arguments)
  #
  function (fexcept_add_coarray_test name)
    add_test(NAME ${name} COMMAND ${FEXCEPT_TEST_COARRAY_LAUNCHER} ${ARGN})
    set_tests_properties(
      ${name}
      PROPERTIES
      TIMEOUT 30
      ENVIRONMENT
        "GFORTRAN_NUM_IMAGES=${FEXCEPT_TEST_COARRAY_NIMAGES};FOR_COARRAY_NUM_IMAGES=${FEXCEPT_TEST_COARRAY_NIMAGES};NAGFORTRAN_NUM_IMAGES=${FEXCEPT_TEST_COARRAY_NIMAGES}"
    )
  endfunction ()

  add_subdirectory(coarray)
endif ()

# Tests of the examples as standalone projects (require the installation rules)
if (FEXCEPT_INSTALL)
  add_subdirectory(examples)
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
