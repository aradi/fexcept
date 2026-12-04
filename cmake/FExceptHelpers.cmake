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
# If FEXCEPT_COARRAY_FLAGS is empty, it is set to a default value based on the compiler. The flags
# are used to compile and link (FEXCEPT_COARRAY_LINK_FLAGS only to link). Stops if no default is known
# for the compiler. Sets FEXCEPT_COARRAY_COMPILE_OPTIONS and FEXCEPT_COARRAY_LINK_OPTIONS (lists) in
# the parent scope.
#
function (fexcept_setup_coarray_flags)

  if (NOT FEXCEPT_COARRAY_FLAGS)
    set(_compiler "${CMAKE_Fortran_COMPILER_ID}")
    set(_version "${CMAKE_Fortran_COMPILER_VERSION}")
    if (_compiler STREQUAL "GNU" AND _version VERSION_GREATER_EQUAL 16)
      # Shared memory coarray runtime of gfortran (libcaf_shmem)
      set(_flags "-fcoarray=shared")
    elseif (_compiler STREQUAL "IntelLLVM" OR _compiler STREQUAL "Intel")
      set(_flags "-coarray=shared")
    elseif (_compiler STREQUAL "NAG")
      set(_flags "-coarray")
    else ()
      message(FATAL_ERROR
        "No default coarray flags known for the Fortran compiler ${_compiler} ${_version}. Set "
        "FEXCEPT_COARRAY_FLAGS (and FEXCEPT_COARRAY_LINK_FLAGS if needed), e.g. for gfortran with "
        "OpenCoarrays: -DFEXCEPT_COARRAY_FLAGS=-fcoarray=lib -DFEXCEPT_COARRAY_LINK_FLAGS=-lcaf_mpi"
      )
    endif ()
    get_property(_help CACHE FEXCEPT_COARRAY_FLAGS PROPERTY HELPSTRING)
    set(FEXCEPT_COARRAY_FLAGS "${_flags}" CACHE STRING "${_help}" FORCE)
  endif ()
  message(STATUS "Coarray flags: ${FEXCEPT_COARRAY_FLAGS} ${FEXCEPT_COARRAY_LINK_FLAGS}")

  separate_arguments(_compile_options NATIVE_COMMAND "${FEXCEPT_COARRAY_FLAGS}")
  separate_arguments(
    _link_options NATIVE_COMMAND "${FEXCEPT_COARRAY_FLAGS} ${FEXCEPT_COARRAY_LINK_FLAGS}"
  )

  # Check whether a program using teams works with the flags. The output is checked as well, as
  # some coarray runtimes stop silently (exit code 0) at unsupported features (e.g. gfortran with
  # -fcoarray=single at FORM TEAM).
  # The check is only repeated, if the flags changed since the last successful one.
  set(_checked_flags "${FEXCEPT_COARRAY_FLAGS};${FEXCEPT_COARRAY_LINK_FLAGS}")
  if (NOT CMAKE_CROSSCOMPILING AND NOT _checked_flags STREQUAL "${FEXCEPT_COARRAY_CHECKED_FLAGS}")
    try_run(
      _run_result _compile_result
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
  if (flag == num_images() .and. this_image() == 1) print "(a)", "coarray teams work"
end program check_coarray_teams
]=]
      COMPILE_DEFINITIONS ${_compile_options}
      LINK_OPTIONS ${_link_options}
      COMPILE_OUTPUT_VARIABLE _compile_output
      RUN_OUTPUT_VARIABLE _run_output
    )
    if (NOT (_compile_result AND _run_result EQUAL 0 AND _run_output MATCHES "coarray teams work"))
      message(FATAL_ERROR
        "Building and running a program with coarray teams failed with the coarray flags "
        "'${FEXCEPT_COARRAY_FLAGS}' and link flags '${FEXCEPT_COARRAY_LINK_FLAGS}'\n"
        "Compilation output:\n${_compile_output}\nRun output:\n${_run_output}"
      )
    endif ()
    message(STATUS "Checking coarray teams - works")
    set(FEXCEPT_COARRAY_CHECKED_FLAGS "${_checked_flags}" CACHE INTERNAL "Successfully checked flags")
  endif ()

  set(FEXCEPT_COARRAY_COMPILE_OPTIONS ${_compile_options} PARENT_SCOPE)
  set(FEXCEPT_COARRAY_LINK_OPTIONS ${_link_options} PARENT_SCOPE)

endfunction ()
