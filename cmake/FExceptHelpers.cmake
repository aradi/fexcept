# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Sets up the build type.
function (fexcept_setup_build_type default_build_type)

  get_property(_multiConfig GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
  if (_multiConfig)
    message(STATUS "Build type multi-config (build type selected at the build step)")
  else ()
    if (NOT CMAKE_BUILD_TYPE)
      message(STATUS "Build type ${default_build_type} (default single-config)")
      set(CMAKE_BUILD_TYPE "${default_build_type}" CACHE STRING "Type of the build" FORCE)
    else ()
      message(STATUS "Build type ${CMAKE_BUILD_TYPE} (manually selected single-config)")
    endif ()
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS "Debug" "Release" "RelWithDebInfo")
  endif ()

endfunction ()


# Sets up the coarray flags.
#
# No default flags are chosen, so that the coarray runtime is always selected explicitly by whoever
# builds FExcept. If the compiler needs flags, but none were set, the check below fails. The flags
# are used to compile and link, FEXCEPT_COARRAY_LINK_LIBRARIES only to link. The latter are passed
# as link libraries, so that they follow the object files and libraries on the link line (as needed
# for libraries like -lcaf_shmem). Sets FEXCEPT_COARRAY_COMPILE_OPTIONS,
# FEXCEPT_COARRAY_LINK_OPTIONS and FEXCEPT_COARRAY_LINK_ITEMS (lists) in the parent scope.
#
function (fexcept_setup_coarray_flags)

  message(STATUS "Coarray flags: ${FEXCEPT_COARRAY_FLAGS}")
  message(STATUS "Coarray link libraries: ${FEXCEPT_COARRAY_LINK_LIBRARIES}")

  separate_arguments(FEXCEPT_COARRAY_COMPILE_OPTIONS NATIVE_COMMAND "${FEXCEPT_COARRAY_FLAGS}")
  separate_arguments(FEXCEPT_COARRAY_LINK_OPTIONS NATIVE_COMMAND "${FEXCEPT_COARRAY_FLAGS}")
  separate_arguments(
    FEXCEPT_COARRAY_LINK_ITEMS NATIVE_COMMAND "${FEXCEPT_COARRAY_LINK_LIBRARIES}"
  )

  # Check whether a program using teams can be built with the flags. The program is only linked,
  # not run, as some coarray runtimes need a launcher (e.g. cafrun for OpenCoarrays).
  # The check is only repeated, if the flags changed since the last successful one.
  set(_checked_flags "${FEXCEPT_COARRAY_FLAGS};${FEXCEPT_COARRAY_LINK_LIBRARIES}")
  if (NOT _checked_flags STREQUAL "${FEXCEPT_COARRAY_CHECKED_FLAGS}")
    try_compile(
      _compile_result
      SOURCE_FROM_CONTENT check_coarray_teams.f90 [=[
program check_coarray_teams
  use iso_fortran_env, only : team_type
  implicit none
  type(team_type) :: team
  integer :: flag
  flag = this_image()
  form team (1, team)
  change team (team)
    call co_max(flag)
  end team
  if (flag /= num_images()) error stop
end program check_coarray_teams
]=]
      COMPILE_DEFINITIONS ${FEXCEPT_COARRAY_COMPILE_OPTIONS}
      LINK_OPTIONS ${FEXCEPT_COARRAY_LINK_OPTIONS}
      LINK_LIBRARIES ${FEXCEPT_COARRAY_LINK_ITEMS}
      OUTPUT_VARIABLE _compile_output
    )
    if (NOT _compile_result)
      message(FATAL_ERROR
        "Building a program with coarray teams failed with the coarray flags "
        "'${FEXCEPT_COARRAY_FLAGS}' and link libraries '${FEXCEPT_COARRAY_LINK_LIBRARIES}'. Set "
        "FEXCEPT_COARRAY_FLAGS (and FEXCEPT_COARRAY_LINK_LIBRARIES if needed)"
        "\n"
        "Compilation output:\n${_compile_output}"
      )
    endif ()
    message(STATUS "Checking coarray teams - builds")
    set(FEXCEPT_COARRAY_CHECKED_FLAGS
      "${_checked_flags}" CACHE INTERNAL "Successfully checked flags"
    )
  endif ()

  return(
    PROPAGATE
    FEXCEPT_COARRAY_COMPILE_OPTIONS FEXCEPT_COARRAY_LINK_OPTIONS FEXCEPT_COARRAY_LINK_ITEMS
  )

endfunction ()
