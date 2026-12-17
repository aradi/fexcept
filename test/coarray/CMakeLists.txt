# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

include(CheckSourceCompiles)
include(CMakePushCheckState)

# Whether the compiler accepts RETURN within CHANGE TEAM (forbidden by the standard). If yes, the
# propagation within CHANGE TEAM is tested at run time (detected in debug mode), otherwise it is
# tested as compile time failure.
cmake_push_check_state(RESET)
set(CMAKE_REQUIRED_FLAGS "${FEXCEPT_COARRAY_FLAGS}")
set(CMAKE_REQUIRED_LINK_OPTIONS ${FEXCEPT_COARRAY_LINK_OPTIONS})
set(CMAKE_REQUIRED_LIBRARIES ${FEXCEPT_COARRAY_LINK_ITEMS})
check_source_compiles(Fortran [=[
program check_return_in_team
  implicit none
  call return_in_team()
contains
  subroutine return_in_team()
    use iso_fortran_env, only : team_type
    type(team_type) :: team
    form team (1, team)
    change team (team)
      if (num_images() > 1000000) return
    end team
  end subroutine return_in_team
end program check_return_in_team
]=] FEXCEPT_TEST_RETURN_IN_TEAM)
cmake_pop_check_state()

set(moduledir "${CMAKE_CURRENT_BINARY_DIR}/modules")

add_executable(test_coarray_cases coarray_cases.F90)
set_target_properties(test_coarray_cases PROPERTIES Fortran_MODULE_DIRECTORY "${moduledir}")
target_link_libraries(test_coarray_cases PRIVATE fexcept_coarray)
target_compile_definitions(test_coarray_cases PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)
if (FEXCEPT_TEST_RETURN_IN_TEAM)
  target_compile_definitions(test_coarray_cases PRIVATE FEXCEPT_TEST_RETURN_IN_TEAM)
endif ()

set(positive_cases
  no_error
  single_level
  double_create
  two_sync_points
  pass_through
  full_sub_team
  sub_team
  nested_teams
  stop_request
  stop_sub_team
  stop_and_error
  catch_and_reraise
  catch_in_team
  serial_callee
  serial_callee_some_images
  serial_round_trip
)
# Misuse cases that must be detected (only checked in debug mode). The regular expressions match
# the message without any compiler dependent prefix (e.g. "ERROR STOP " for gfortran).
set(negative_cases
  "fail_missing_init_frame\;Propagating from a coarray exception frame which has not been initialized"
  "fail_unhandled_reuse\;Coarray exception frame which still needs handling passed to a routine"
  "fail_unhandled\;Unhandled coarray exception frame .* went out of scope"
  "fail_unhandled_in_team\;Unhandled coarray exception frame .* went out of scope"
  "fail_pass_upstream\;Coarray exception frame which still needs handling passed to a routine"
  "fail_wrong_team\;Synchronizing a coarray exception frame in a team different from the one it was initialized in"
  "fail_larger_team\;Propagating from a coarray exception frame whose team contains more images"
  "fail_upstream_missing_init\;Propagating into a coarray exception frame which has not been initialized"
)
# The misuse of the serial frame happens on one image only. With gfortran's coarray runtime, ERROR
# STOP on one image does not terminate the images waiting in a collective, so the test would hang.
if (NOT CMAKE_Fortran_COMPILER_ID STREQUAL "GNU")
  list(APPEND negative_cases
    "fail_serial_missing_init\;Propagating from an exception frame which has not been initialized"
  )
endif ()
if (FEXCEPT_TEST_RETURN_IN_TEAM)
  list(APPEND negative_cases
    "fail_sync_in_team\;Synchronizing a coarray exception frame in a team different from the one it was initialized in"
  )
endif ()

foreach (case IN LISTS positive_cases)
  fexcept_add_coarray_test(NAME coarray_${case} COMMAND $<TARGET_FILE:test_coarray_cases> ${case})
  # Some coarray runtimes return a zero exit code even if an image fails: check the output as well
  set_tests_properties(coarray_${case} PROPERTIES PASS_REGULAR_EXPRESSION "All images passed")
endforeach ()

if (CMAKE_BUILD_TYPE STREQUAL "Debug")
  foreach (case_and_regex IN LISTS negative_cases)
    list(GET case_and_regex 0 case)
    list(GET case_and_regex 1 regex)
    fexcept_add_coarray_test(NAME coarray_${case} COMMAND $<TARGET_FILE:test_coarray_cases> ${case})
    set_tests_properties(coarray_${case} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}")
  endforeach ()
endif ()


# Misuses that must be rejected at compile time (in both modes); none is the correct usage
set(compile_fail_cases
  none
  raise_error_coarray
  raise_exception_coarray
  propagate_serial
  sync_propagate_with_serial
  propagate_from_serial_with_coarray
  propagate_to_serial_with_coarray
  set_team
  sync_raise_exception_with_frame
  sync_raise_exception_with_error
  sync_raise_exception_nonalloc
)
if (NOT FEXCEPT_TEST_RETURN_IN_TEAM)
  list(APPEND compile_fail_cases sync_in_change_team)
endif ()
foreach (case IN LISTS compile_fail_cases)
  string(TOUPPER "${case}" ucase)
  add_library(test_coarray_compile_fail_${case} OBJECT EXCLUDE_FROM_ALL compile_fail.F90)
  set_target_properties(test_coarray_compile_fail_${case} PROPERTIES
    Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_${case}"
  )
  target_compile_definitions(test_coarray_compile_fail_${case} PRIVATE FAIL_${ucase})
  target_link_libraries(test_coarray_compile_fail_${case} PRIVATE fexcept_coarray)
  add_test(
    NAME coarray_compile_fail_${case}
    COMMAND ${CMAKE_COMMAND} --build ${CMAKE_BINARY_DIR} --target test_coarray_compile_fail_${case}
  )
  if (NOT case STREQUAL "none")
    set_tests_properties(coarray_compile_fail_${case} PROPERTIES WILL_FAIL TRUE)
  endif ()
endforeach ()


# Mixed-mode test: project A compiled in production mode, project B in debug mode, independent of
# the build type, linked against the same (mode independent) library.
add_library(test_coarray_mixed_proj_a STATIC mixed_proj_a.F90)
target_compile_definitions(test_coarray_mixed_proj_a PRIVATE FEXCEPT_DEBUG=0)
set_target_properties(test_coarray_mixed_proj_a PROPERTIES
  Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_a"
)
target_include_directories(
  test_coarray_mixed_proj_a PUBLIC "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_a"
)
target_link_libraries(test_coarray_mixed_proj_a PUBLIC fexcept_coarray)

add_executable(test_coarray_mixed mixed_proj_b.F90)
target_compile_definitions(test_coarray_mixed PRIVATE FEXCEPT_DEBUG=1)
set_target_properties(test_coarray_mixed PROPERTIES
  Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_b"
)
target_link_libraries(test_coarray_mixed PRIVATE test_coarray_mixed_proj_a)

set(mixed_cases
  "no_error\;No exception"
  "error_from_a\;Exception: Error from A @ .*mixed_proj_a.F90"
  "a_sloppy\;No exception"
  "fail_reuse\;Coarray exception frame which still needs handling passed to a routine"
  "fail_a_missing_init\;Propagating from a coarray exception frame which has not been initialized"
)
foreach (case_and_regex IN LISTS mixed_cases)
  list(GET case_and_regex 0 case)
  list(GET case_and_regex 1 regex)
  fexcept_add_coarray_test(
    NAME coarray_mixed_${case}
    COMMAND $<TARGET_FILE:test_coarray_mixed> ${case}
  )
  set_tests_properties(coarray_mixed_${case} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}")
endforeach ()
