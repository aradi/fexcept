# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Tests of the examples as standalone projects using an installed FExcept
#
# FExcept is installed into a fresh prefix within the build tree, each example project is built
# against it (in the same configuration as FExcept) and the resulting executables are run.

set(prefix "${CMAKE_CURRENT_BINARY_DIR}/install")

add_test(
  NAME example_install_fexcept
  COMMAND ${CMAKE_COMMAND} -DBINARY_DIR=${PROJECT_BINARY_DIR} -DPREFIX=${prefix}
      -DCONFIG=$<CONFIG> -P ${CMAKE_CURRENT_SOURCE_DIR}/install.cmake
)
set_tests_properties(example_install_fexcept PROPERTIES FIXTURES_SETUP fexcept_installed)


# Builds an example project against the installed FExcept
function (fexcept_add_example_build name)
  set(builddir "${CMAKE_CURRENT_BINARY_DIR}/${name}")
  add_test(
    NAME example_${name}_build
    COMMAND ${CMAKE_CTEST_COMMAND}
      --build-and-test "${PROJECT_SOURCE_DIR}/example/${name}" "${builddir}"
      --build-generator "${CMAKE_GENERATOR}"
      --build-makeprogram "${CMAKE_MAKE_PROGRAM}"
      --build-project fexcept_example_${name}
      --build-config $<CONFIG>
      --build-options
        -DCMAKE_BUILD_TYPE=$<CONFIG>
        -DCMAKE_Fortran_COMPILER=${CMAKE_Fortran_COMPILER}
        -DCMAKE_PREFIX_PATH=${prefix}
  )
  set_tests_properties(
    example_${name}_build
    PROPERTIES
    FIXTURES_REQUIRED fexcept_installed
    FIXTURES_SETUP example_${name}_built
  )
endfunction ()


# The examples end with an (intentionally) unhandled exception, so their output is checked instead
# of the exit code. The Fypp variants of the examples are only built (and tested) if Fypp is found.
find_program(FYPP_EXECUTABLE fypp)

fexcept_add_example_build(serial)
set(serial_examples
  "simple\;Message: Exception raised for demonstration\nLocation: [^\n]*simple.F90:[0-9]+"
)
if (FYPP_EXECUTABLE)
  list(APPEND serial_examples
    "simple_fypp\;Exception raised for demonstration\nLocation: [^\n]*simple_fypp.fypp:[0-9]+"
  )
endif ()
foreach (example_and_regex IN LISTS serial_examples)
  list(GET example_and_regex 0 example)
  list(GET example_and_regex 1 regex)
  add_test(
    NAME example_serial_${example}
    COMMAND "${CMAKE_CURRENT_BINARY_DIR}/serial/example_serial_${example}"
  )
  set_tests_properties(
    example_serial_${example}
    PROPERTIES
    FIXTURES_REQUIRED example_serial_built
    PASS_REGULAR_EXPRESSION "${regex}"
  )
  fexcept_set_single_image(example_serial_${example})
endforeach ()

fexcept_add_example_build(optmpi)
set(optmpi_examples simple)
if (FYPP_EXECUTABLE)
  list(APPEND optmpi_examples simple_fypp)
endif ()
set(optmpi_modes nompi)
if (FEXCEPT_WITH_MPI)
  list(APPEND optmpi_modes mpi)
endif ()
foreach (example IN LISTS optmpi_examples)
  foreach (mode IN LISTS optmpi_modes)
    set(name example_optmpi_${example}_${mode})
    set(exe "${CMAKE_CURRENT_BINARY_DIR}/optmpi/${name}")
    if (mode STREQUAL "mpi")
      add_test(
        NAME ${name}
        COMMAND ${MPIEXEC_EXECUTABLE} ${MPIEXEC_NUMPROC_FLAG} ${FEXCEPT_TEST_MPI_NPROCS}
            ${MPIEXEC_PREFLAGS} "${exe}" ${MPIEXEC_POSTFLAGS}
      )
    else ()
      add_test(NAME ${name} COMMAND "${exe}")
      fexcept_set_single_image(${name})
    endif ()
    set_tests_properties(
      ${name}
      PROPERTIES
      FIXTURES_REQUIRED example_optmpi_built
      PASS_REGULAR_EXPRESSION "Message: Exception raised for demonstration"
    )
  endforeach ()
endforeach ()

if (FEXCEPT_WITH_MPI)
  fexcept_add_example_build(mpi)
  set(mpi_examples
    "simple\;Message: Exception raised for demonstration"
    "groups\;Message: Error on rank [0-9]+ of group [0-9]+"
  )
  if (FYPP_EXECUTABLE)
    list(APPEND mpi_examples "simple_fypp\;Message: Exception raised for demonstration")
  endif ()
  foreach (example_and_regex IN LISTS mpi_examples)
    list(GET example_and_regex 0 example)
    list(GET example_and_regex 1 regex)
    add_test(
      NAME example_mpi_${example}
      COMMAND ${MPIEXEC_EXECUTABLE} ${MPIEXEC_NUMPROC_FLAG} ${FEXCEPT_TEST_MPI_NPROCS}
          ${MPIEXEC_PREFLAGS} "${CMAKE_CURRENT_BINARY_DIR}/mpi/example_mpi_${example}"
          ${MPIEXEC_POSTFLAGS}
    )
    set_tests_properties(
      example_mpi_${example}
      PROPERTIES
      FIXTURES_REQUIRED example_mpi_built
      PASS_REGULAR_EXPRESSION "${regex}"
    )
  endforeach ()
endif ()

if (FEXCEPT_WITH_COARRAY)
  fexcept_add_example_build(coarray)
  set(coarray_examples
    "simple\;Message: Exception raised for demonstration"
    "teams\;Message: Error on image [0-9]+ of team [0-9]+"
  )
  if (FYPP_EXECUTABLE)
    list(APPEND coarray_examples "simple_fypp\;Message: Exception raised for demonstration")
  endif ()
  foreach (example_and_regex IN LISTS coarray_examples)
    list(GET example_and_regex 0 example)
    list(GET example_and_regex 1 regex)
    fexcept_add_coarray_test(
      NAME example_coarray_${example}
      COMMAND "${CMAKE_CURRENT_BINARY_DIR}/coarray/example_coarray_${example}"
    )
    set_tests_properties(
      example_coarray_${example}
      PROPERTIES
      FIXTURES_REQUIRED example_coarray_built
      PASS_REGULAR_EXPRESSION "${regex}"
    )
  endforeach ()
endif ()
