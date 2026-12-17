# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Tests of the optional MPI frames. Each test source is compiled with MPI disabled (linked against
# fexcept) and, if FExcept is built with MPI support, with MPI enabled (linked against fexcept_mpi).

set(positive_cases
  no_error
  sync_raise
  serial_callee
  serial_callee_some_ranks
  fixed_serial_interface
)
# Misuse cases that must be detected (only checked in debug mode)
set(negative_cases
  "fail_missing_init\;Propagating from an (optional )?MPI exception frame which has not been initialized"
  "fail_unhandled\;Unhandled (optional )?MPI exception frame .* went out of scope"
  "fail_upstream_missing_init\;Propagating into an (optional )?MPI exception frame which has not been initialized"
)
# Misuses that must be rejected at compile time; none is the correct usage. no_switch and
# invalid_switch test the check of FEXCEPT_OPTMPI_WITH_MPI in the include file.
set(compile_fail_cases
  none
  raise_error
  propagate_serial
  propagate_optmpi
  sync_propagate_with_serial
  pass_to_serial
  no_switch
  invalid_switch
)

# Adds a test case for the current mode (variables mode, exe, nprocs_list), with MPI for each number
# of processes in nprocs_list (0: without MPI launcher)
function (fexcept_add_optmpi_test case regex)
  foreach (nprocs IN LISTS nprocs_list)
    if (nprocs EQUAL 0)
      set(name optmpi_${mode}_${case})
      add_test(NAME ${name} COMMAND ${exe} ${case})
      fexcept_set_single_image(${name})
    else ()
      set(name optmpi_${mode}${nprocs}_${case})
      add_test(
        NAME ${name}
        COMMAND ${MPIEXEC_EXECUTABLE} ${MPIEXEC_NUMPROC_FLAG} ${nprocs} ${MPIEXEC_PREFLAGS}
            $<TARGET_FILE:${exe}> ${MPIEXEC_POSTFLAGS} ${case}
      )
      set_tests_properties(${name} PROPERTIES TIMEOUT 30)
    endif ()
    if (regex)
      set_tests_properties(${name} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}")
    endif ()
  endforeach ()
endfunction ()

set(modes nompi)
if (FEXCEPT_WITH_MPI)
  list(APPEND modes mpi)
endif ()

foreach (mode IN LISTS modes)
  if (mode STREQUAL "mpi")
    set(with_mpi 1)
    set(lib fexcept_mpi)
    set(nprocs_list 1 ${FEXCEPT_TEST_MPI_NPROCS})
  else ()
    set(with_mpi 0)
    set(lib fexcept)
    set(nprocs_list 0)
  endif ()

  set(exe test_optmpi_${mode}_cases)
  add_executable(${exe} optmpi_cases.F90)
  set_target_properties(${exe} PROPERTIES
    Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_${mode}"
  )
  target_link_libraries(${exe} PRIVATE ${lib})
  target_compile_definitions(
    ${exe} PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug> FEXCEPT_OPTMPI_WITH_MPI=${with_mpi}
  )

  foreach (case IN LISTS positive_cases)
    fexcept_add_optmpi_test(${case} "")
  endforeach ()
  if (CMAKE_BUILD_TYPE STREQUAL "Debug")
    foreach (case_and_regex IN LISTS negative_cases)
      list(GET case_and_regex 0 case)
      list(GET case_and_regex 1 regex)
      fexcept_add_optmpi_test(${case} "${regex}")
    endforeach ()
  endif ()

  foreach (case IN LISTS compile_fail_cases)
    string(TOUPPER "${case}" ucase)
    set(target test_optmpi_${mode}_compile_fail_${case})
    add_library(${target} OBJECT EXCLUDE_FROM_ALL compile_fail.F90)
    set_target_properties(${target} PROPERTIES
      Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_${mode}_${case}"
    )
    target_link_libraries(${target} PRIVATE ${lib})
    if (case STREQUAL "no_switch")
      target_compile_definitions(${target} PRIVATE FAIL_NONE)
    elseif (case STREQUAL "invalid_switch")
      target_compile_definitions(${target} PRIVATE FAIL_NONE FEXCEPT_OPTMPI_WITH_MPI=2)
    else ()
      target_compile_definitions(
        ${target} PRIVATE FAIL_${ucase} FEXCEPT_OPTMPI_WITH_MPI=${with_mpi}
      )
    endif ()
    add_test(
      NAME optmpi_${mode}_compile_fail_${case}
      COMMAND ${CMAKE_COMMAND} --build ${CMAKE_BINARY_DIR} --target ${target}
    )
    if (NOT case STREQUAL "none")
      set_tests_properties(optmpi_${mode}_compile_fail_${case} PROPERTIES WILL_FAIL TRUE)
    endif ()
  endforeach ()
  # LFortran: no type check of the arguments of type-bound procedure calls
  fexcept_disable_for_compiler_bug(LFortran optmpi_${mode}_compile_fail_propagate_serial)
  # nvfortran: no type check of class(t) dummy arguments, if t has type-bound procedures
  fexcept_disable_for_compiler_bug(NVHPC optmpi_${mode}_compile_fail_propagate_serial)
endforeach ()
