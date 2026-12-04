# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

set(moduledir "${CMAKE_CURRENT_BINARY_DIR}/modules")

add_executable(test_mpi_cases mpi_cases.F90)
set_target_properties(test_mpi_cases PROPERTIES Fortran_MODULE_DIRECTORY "${moduledir}")
target_link_libraries(test_mpi_cases PRIVATE fexcept_mpi)
target_compile_definitions(test_mpi_cases PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)

set(FEXCEPT_TEST_MPI_NPROCS 4 CACHE STRING "FExcept: Number of MPI processes for the tests")

set(positive_cases
  no_error
  single_level
  double_create
  two_sync_points
  pass_through
  dup_comm
  sub_comm
  serial_callee
  serial_callee_some_ranks
  serial_round_trip
  stop_request
  stop_sub_comm
  stop_and_error
  catch_and_reraise
)
# Misuse cases that must be detected (only checked in debug mode). The regular expressions match
# the stop message without the compiler dependent prefix (e.g. "ERROR STOP " for gfortran).
set(negative_cases
  "fail_missing_init_frame\;Propagating from an MPI exception frame which has not been initialized"
  "fail_unhandled_reuse\;MPI exception frame which still needs handling passed to a routine"
  "fail_unhandled\;Unhandled MPI exception frame .* went out of scope"
  "fail_pass_upstream\;MPI exception frame which still needs handling passed to a routine"
  "fail_serial_missing_init\;Propagating from an exception frame which has not been initialized"
)

function(fexcept_add_mpi_test case)
  add_test(
    NAME mpi_${case}
    COMMAND ${MPIEXEC_EXECUTABLE} ${MPIEXEC_NUMPROC_FLAG} ${FEXCEPT_TEST_MPI_NPROCS}
        ${MPIEXEC_PREFLAGS} $<TARGET_FILE:test_mpi_cases> ${MPIEXEC_POSTFLAGS} ${case}
  )
  set_tests_properties(mpi_${case} PROPERTIES TIMEOUT 30)
endfunction()

foreach (case IN LISTS positive_cases)
  fexcept_add_mpi_test(${case})
endforeach ()

if (CMAKE_BUILD_TYPE STREQUAL "Debug")
  foreach (case_and_regex IN LISTS negative_cases)
    list(GET case_and_regex 0 case)
    list(GET case_and_regex 1 regex)
    fexcept_add_mpi_test(${case})
    set_tests_properties(mpi_${case} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}")
  endforeach ()
endif ()


# Misuses that must be rejected at compile time (in both modes); NONE is the correct usage
set(compile_fail_cases
  NONE RAISE_ERROR_MPI
  RAISE_EXC_MPI
  PROPAGATE_SERIAL
  SYNC_PROPAGATE_WITH_SERIAL
  PROPAGATE_FROM_SERIAL_WITH_MPI
  PROPAGATE_TO_SERIAL_WITH_MPI
  SET_COMM
  SYNC_RAISE_EXC_WITH_FRAME
  SYNC_RAISE_EXC_WITH_ERROR
  SYNC_RAISE_EXC_NONALLOC
)
foreach (case IN LISTS compile_fail_cases)
  string(TOLOWER "${case}" lcase)
  add_library(test_mpi_compile_fail_${lcase} OBJECT EXCLUDE_FROM_ALL compile_fail.F90)
  set_target_properties(test_mpi_compile_fail_${lcase} PROPERTIES
    Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_${lcase}"
  )
  target_compile_definitions(test_mpi_compile_fail_${lcase} PRIVATE FAIL_${case})
  target_link_libraries(test_mpi_compile_fail_${lcase} PRIVATE fexcept_mpi)
  add_test(
    NAME mpi_compile_fail_${lcase}
    COMMAND ${CMAKE_COMMAND} --build ${CMAKE_BINARY_DIR} --target test_mpi_compile_fail_${lcase}
  )
  if (NOT case STREQUAL "NONE")
    set_tests_properties(mpi_compile_fail_${lcase} PROPERTIES WILL_FAIL TRUE)
  endif ()
endforeach ()


# Mixed-mode test: project A compiled in production mode, project B in debug mode, independent of
# the build type, linked against the same (mode independent) library.
add_library(test_mpi_mixed_proj_a STATIC mixed_proj_a.F90)
target_compile_definitions(test_mpi_mixed_proj_a PRIVATE FEXCEPT_DEBUG=0)
set_target_properties(test_mpi_mixed_proj_a PROPERTIES
  Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_a"
)
target_include_directories(test_mpi_mixed_proj_a PUBLIC "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_a")
target_link_libraries(test_mpi_mixed_proj_a PUBLIC fexcept_mpi)

add_executable(test_mpi_mixed mixed_proj_b.F90)
target_compile_definitions(test_mpi_mixed PRIVATE FEXCEPT_DEBUG=1)
set_target_properties(test_mpi_mixed PROPERTIES
  Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_b"
)
target_link_libraries(test_mpi_mixed PRIVATE test_mpi_mixed_proj_a)

set(mixed_cases
  "no_error\;No exception"
  "error_from_a\;Exception: Error from A @ .*mixed_proj_a.F90"
  "a_sloppy\;No exception"
  "fail_reuse\;MPI exception frame which still needs handling passed to a routine"
  "fail_a_missing_init\;Propagating from an MPI exception frame which has not been initialized"
)
foreach (case_and_regex IN LISTS mixed_cases)
  list(GET case_and_regex 0 case)
  list(GET case_and_regex 1 regex)
  add_test(
    NAME mpi_mixed_${case}
    COMMAND ${MPIEXEC_EXECUTABLE} ${MPIEXEC_NUMPROC_FLAG} ${FEXCEPT_TEST_MPI_NPROCS}
        ${MPIEXEC_PREFLAGS} $<TARGET_FILE:test_mpi_mixed> ${MPIEXEC_POSTFLAGS} ${case}
  )
  set_tests_properties(mpi_mixed_${case} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}" TIMEOUT 30)
endforeach ()
