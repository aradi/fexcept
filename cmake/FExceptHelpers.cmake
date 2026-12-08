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
      set(CMAKE_BUILD_TYPE "${default_build_type}" CACHE STRING "Build type" FORCE)
      set_property(CACHE CMAKE_BUILD_TYPE PROPERTY HELPSTRING "Choose the type of build")
      set_property(
        CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS "Debug" "Release" "RelWithDebInfo"
      )
    else ()
      message(STATUS "FExcept: build type: ${CMAKE_BUILD_TYPE} (manually selected single-config)")
    endif ()
  endif ()

endfunction ()


# Sets up the coarray flags.
#
# No default flags are chosen, so that the coarray runtime is always selected explicitly by whoever
# builds FExcept. If the compiler needs flags, but none were set, the check below fails. The flags
# are used to compile and link (FEXCEPT_COARRAY_LINK_FLAGS only to link). Sets
# FEXCEPT_COARRAY_COMPILE_OPTIONS and FEXCEPT_COARRAY_LINK_OPTIONS (lists) in the parent scope.
#
function (fexcept_setup_coarray_flags)

  message(STATUS "Coarray flags: ${FEXCEPT_COARRAY_FLAGS} ${FEXCEPT_COARRAY_LINK_FLAGS}")

  separate_arguments(FEXCEPT_COARRAY_COMPILE_OPTIONS NATIVE_COMMAND "${FEXCEPT_COARRAY_FLAGS}")
  separate_arguments(
    FEXCEPT_COARRAY_LINK_OPTIONS
    NATIVE_COMMAND "${FEXCEPT_COARRAY_FLAGS} ${FEXCEPT_COARRAY_LINK_FLAGS}"
  )

  # Check whether a program using teams can be built with the flags. The program is only linked,
  # not run, as some coarray runtimes need a launcher (e.g. cafrun for OpenCoarrays).
  # The check is only repeated, if the flags changed since the last successful one.
  set(_checked_flags "${FEXCEPT_COARRAY_FLAGS};${FEXCEPT_COARRAY_LINK_FLAGS}")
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
      OUTPUT_VARIABLE _compile_output
    )
    if (NOT _compile_result)
      message(FATAL_ERROR
        "Building a program with coarray teams failed with the coarray flags "
        "'${FEXCEPT_COARRAY_FLAGS}' and link flags '${FEXCEPT_COARRAY_LINK_FLAGS}'. Set "
        "FEXCEPT_COARRAY_FLAGS (and FEXCEPT_COARRAY_LINK_FLAGS if needed), e.g. -fcoarray=shared "
        "for gfortran 16 or newer, -coarray=shared for the Intel compilers, -coarray for NAG, or "
        "-fcoarray=lib for gfortran with OpenCoarrays (with FEXCEPT_COARRAY_LINK_FLAGS=-lcaf_mpi)."
        "\n"
        "Compilation output:\n${_compile_output}"
      )
    endif ()
    message(STATUS "Checking coarray teams - builds")
    set(FEXCEPT_COARRAY_CHECKED_FLAGS "${_checked_flags}" CACHE INTERNAL "Successfully checked flags")
  endif ()

  return(PROPAGATE FEXCEPT_COARRAY_COMPILE_OPTIONS FEXCEPT_COARRAY_LINK_OPTIONS)

endfunction ()
