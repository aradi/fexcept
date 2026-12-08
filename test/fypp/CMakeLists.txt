# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Tests of the Fypp macros (only built if the Fypp preprocessor is available)

# Mode of the Fypp-processed tests (follows the build configuration)
set(fypp_debug "$<CONFIG:Debug>")

# Preprocesses a Fypp source file in the current source directory with the FExcept include files.
# The included files are tracked as dependencies via the dependency file written by Fypp.
function (fexcept_fypp_preprocess fyppfile f90file)
  set(outfile "${CMAKE_CURRENT_BINARY_DIR}/${f90file}")
  add_custom_command(
    OUTPUT "${outfile}"
    COMMAND ${FYPP_EXECUTABLE} -I${PROJECT_SOURCE_DIR}/include -DFEXCEPT_DEBUG=${fypp_debug}
        --depfile=${outfile}.d ${CMAKE_CURRENT_SOURCE_DIR}/${fyppfile} ${outfile}
    MAIN_DEPENDENCY ${CMAKE_CURRENT_SOURCE_DIR}/${fyppfile}
    DEPFILE ${outfile}.d
    VERBATIM
  )
endfunction ()


# Serial tests
fexcept_fypp_preprocess(fypp_serial.fypp fypp_serial.f90)
add_executable(test_fypp_serial ${CMAKE_CURRENT_BINARY_DIR}/fypp_serial.f90)
set_target_properties(test_fypp_serial PROPERTIES
  Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_serial"
)
target_link_libraries(test_fypp_serial PRIVATE fexcept)

set(positive_cases
  no_error
  raise_error
  create_and_raise
  rethrow
)
foreach (case IN LISTS positive_cases)
  add_test(NAME fypp_serial_${case} COMMAND $<TARGET_FILE:test_fypp_serial> ${case})
endforeach ()

if (CMAKE_BUILD_TYPE STREQUAL "Debug")
  set(negative_cases
    "fail_unhandled\;Unhandled exception frame .* went out of scope\ninitialized at [^\n]*fypp_serial.fypp:[0-9]+"
    "fail_missing_init\;Raising an exception in an exception frame which has not been initialized[^\n]*\ndetected at [^\n]*fypp_serial.fypp:[0-9]+"
  )
  foreach (case_and_regex IN LISTS negative_cases)
    list(GET case_and_regex 0 case)
    list(GET case_and_regex 1 regex)
    add_test(NAME fypp_serial_${case} COMMAND $<TARGET_FILE:test_fypp_serial> ${case})
    set_tests_properties(fypp_serial_${case} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}")
  endforeach ()
endif ()


get_property(serial_tests DIRECTORY PROPERTY TESTS)
fexcept_set_single_image(${serial_tests})


# MPI tests
if (FEXCEPT_WITH_MPI)
  fexcept_fypp_preprocess(fypp_mpi.fypp fypp_mpi.f90)
  add_executable(test_fypp_mpi ${CMAKE_CURRENT_BINARY_DIR}/fypp_mpi.f90)
  set_target_properties(test_fypp_mpi PROPERTIES
    Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_mpi"
  )
  target_link_libraries(test_fypp_mpi PRIVATE fexcept_mpi)
  set(mpi_cases
    round_trip
  )
  foreach (case IN LISTS mpi_cases)
    add_test(
      NAME fypp_mpi_${case}
      COMMAND ${MPIEXEC_EXECUTABLE} ${MPIEXEC_NUMPROC_FLAG} ${FEXCEPT_TEST_MPI_NPROCS}
          ${MPIEXEC_PREFLAGS} $<TARGET_FILE:test_fypp_mpi> ${MPIEXEC_POSTFLAGS} ${case}
    )
    set_tests_properties(fypp_mpi_${case} PROPERTIES TIMEOUT 30)
  endforeach ()
endif ()


# Coarray tests
if (FEXCEPT_WITH_COARRAY)
  fexcept_fypp_preprocess(fypp_coarray.fypp fypp_coarray.f90)
  add_executable(test_fypp_coarray ${CMAKE_CURRENT_BINARY_DIR}/fypp_coarray.f90)
  set_target_properties(test_fypp_coarray PROPERTIES
    Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_coarray"
  )
  target_link_libraries(test_fypp_coarray PRIVATE fexcept_coarray)
  set(coarray_cases
    round_trip
    sub_team
  )
  foreach (case IN LISTS coarray_cases)
    fexcept_add_coarray_test(fypp_coarray_${case} $<TARGET_FILE:test_fypp_coarray> ${case})
    set_tests_properties(fypp_coarray_${case} PROPERTIES PASS_REGULAR_EXPRESSION "All images passed")
  endforeach ()
endif ()
