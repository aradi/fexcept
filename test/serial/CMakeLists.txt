# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

set(moduledir "${CMAKE_CURRENT_BINARY_DIR}/modules")

add_executable(test_serial_cases serial_cases.F90)
set_target_properties(test_serial_cases PROPERTIES Fortran_MODULE_DIRECTORY "${moduledir}")
target_link_libraries(test_serial_cases PRIVATE fexcept)
target_compile_definitions(test_serial_cases PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)

set(positive_cases
  no_error raise_error raise_exception raise_exception_unallocated rethrow propagate_deep error_code
  stop_request
)
# Misuse cases that must be detected (only checked in debug mode). The regular expressions match
# the stop message without the compiler dependent prefix (e.g. "ERROR STOP " for gfortran).
set(negative_cases
  "fail_missing_init_frame\;Raising an exception in an exception frame which has not been initialized[^\n]*\ndetected at [^\n]*serial_cases.F90:[0-9]+"
  "fail_unhandled\;Unhandled exception frame .* went out of scope\ninitialized at [^\n]*serial_cases.F90:[0-9]+"
  "fail_reuse\;Exception frame which still needs handling passed to a routine[^\n]*\ndetected at [^\n]*serial_cases.F90:[0-9]+\npreviously initialized at [^\n]*serial_cases.F90:[0-9]+"
  "fail_pass_upstream\;Exception frame which still needs handling passed to a routine"
  "fail_unhandled_exception\;Unhandled exception frame .* went out of scope\ninitialized at [^\n]*\ncontained exception: Raised error\n-> raised at [^\n]*serial_cases.F90:[0-9]+"
)

foreach (case IN LISTS positive_cases)
  add_test(NAME serial_${case} COMMAND $<TARGET_FILE:test_serial_cases> ${case})
endforeach ()

if (CMAKE_BUILD_TYPE STREQUAL "Debug")
  foreach (case_and_regex IN LISTS negative_cases)
    list(GET case_and_regex 0 case)
    list(GET case_and_regex 1 regex)
    add_test(NAME serial_${case} COMMAND $<TARGET_FILE:test_serial_cases> ${case})
    set_tests_properties(serial_${case} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}")
  endforeach ()
  # String representation of an exception with recorded propagation steps (re-raise + propagate)
  add_test(NAME serial_rethrow_output COMMAND $<TARGET_FILE:test_serial_cases> rethrow)
  set_tests_properties(serial_rethrow_output PROPERTIES PASS_REGULAR_EXPRESSION
    "Raised error\n-> raised at [^\n]*serial_cases.F90:[0-9]+\n-> propagated at [^\n]*serial_cases.F90:[0-9]+\n-> propagated at [^\n]*serial_cases.F90:[0-9]+\n"
  )
endif ()


# Misuses that must be rejected at compile time (in both modes);
# none is the correct usage which should build without errors
set(
  compile_fail_cases
  none
  raise_error_with_exception
  raise_exception_with_error
  raise_exception_nonalloc
)
foreach (case IN LISTS compile_fail_cases)
  string(TOUPPER "${case}" ucase)
  add_library(test_serial_compile_fail_${case} OBJECT EXCLUDE_FROM_ALL compile_fail.F90)
  set_target_properties(test_serial_compile_fail_${case} PROPERTIES
    Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_${case}"
  )
  target_compile_definitions(test_serial_compile_fail_${case} PRIVATE FAIL_${ucase})
  target_link_libraries(test_serial_compile_fail_${case} PRIVATE fexcept)
  add_test(
    NAME serial_compile_fail_${case}
    COMMAND ${CMAKE_COMMAND} --build ${CMAKE_BINARY_DIR} --target test_serial_compile_fail_${case}
  )
  if (NOT case STREQUAL "none")
    set_tests_properties(serial_compile_fail_${case} PROPERTIES WILL_FAIL TRUE)
  endif ()
endforeach ()
# LFortran: no type check of the arguments of type-bound procedure calls
fexcept_disable_for_compiler_bug(LFortran serial_compile_fail_raise_error_with_exception)
# LFortran: non-allocatable actual argument accepted for an allocatable dummy argument
fexcept_disable_for_compiler_bug(LFortran serial_compile_fail_raise_exception_nonalloc)


# Mixed-mode tests: project A compiled in production mode, project B in debug mode, independent of
# the build type, linked against the same (mode independent) library.

add_library(test_serial_mixed_proj_a STATIC mixed_proj_a.F90)
target_compile_definitions(test_serial_mixed_proj_a PRIVATE FEXCEPT_DEBUG=0)
set_target_properties(test_serial_mixed_proj_a PROPERTIES
  Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_a"
)
target_include_directories(test_serial_mixed_proj_a PUBLIC "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_a")
target_link_libraries(test_serial_mixed_proj_a PUBLIC fexcept)

add_executable(test_serial_mixed mixed_proj_b.F90)
target_compile_definitions(test_serial_mixed PRIVATE FEXCEPT_DEBUG=1)
set_target_properties(test_serial_mixed PROPERTIES
  Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules_mixed_b"
)
target_link_libraries(test_serial_mixed PRIVATE test_serial_mixed_proj_a)

# Positive cases with the expected output
set(mixed_positive_cases
  "no_error\;^No exception"
  "error_from_a\;Exception: Error from A @ .*mixed_proj_a.F90"
  "a_sloppy\;^No exception"
  "error_from_callback\;Exception: Error from B callback @ .*mixed_proj_b.F90"
  "callback_ignored_by_a\;^No exception"
)
foreach (case_and_regex IN LISTS mixed_positive_cases)
  list(GET case_and_regex 0 case)
  list(GET case_and_regex 1 regex)
  add_test(NAME serial_mixed_${case} COMMAND $<TARGET_FILE:test_serial_mixed> ${case})
  set_tests_properties(serial_mixed_${case} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}")
endforeach ()

# Misuses in B (or bugs of A affecting B's frames) which must be detected, with expected message
set(mixed_negative_cases
  "fail_unhandled\;Unhandled exception frame .* went out of scope"
  "fail_reuse\;Exception frame which still needs handling passed to a routine"
  "fail_a_missing_init\;Propagating from an exception frame which has not been initialized"
  "fail_a_raise_missing_init\;Raising an exception in an exception frame which has not been initialized"
  "fail_callback_missing_init\;Propagating into an exception frame which has not been initialized"
  "fail_callback_unhandled\;Unhandled exception frame .* went out of scope"
)
foreach (case_and_regex IN LISTS mixed_negative_cases)
  list(GET case_and_regex 0 case)
  list(GET case_and_regex 1 regex)
  add_test(NAME serial_mixed_${case} COMMAND $<TARGET_FILE:test_serial_mixed> ${case})
  set_tests_properties(serial_mixed_${case} PROPERTIES PASS_REGULAR_EXPRESSION "${regex}")
endforeach ()

get_property(serial_tests DIRECTORY PROPERTY TESTS)
fexcept_set_single_image(${serial_tests})
