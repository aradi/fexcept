# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a project with optional MPI support using the optional MPI exceptions of FExcept
#
# Each example is built with MPI disabled (<name>_nompi) and, if FExcept was built with MPI support,
# also with MPI enabled (<name>_mpi). A real project would build only one of them, depending on a
# project option. Can be built standalone against an installed FExcept (pass its installation prefix
# via CMAKE_PREFIX_PATH) or as part of the FExcept build.

cmake_minimum_required(VERSION 3.25)

project(fexcept_example_optmpi LANGUAGES Fortran)

# Use FExcept from the enclosing source tree, if available, or find an installed one (which also
# finds MPI, if FExcept was built with MPI support)
if (NOT TARGET FExcept::fexcept)
  find_package(FExcept REQUIRED OPTIONAL_COMPONENTS mpi)
endif ()

set(modes "nompi\;0\;FExcept::fexcept")
if (TARGET FExcept::fexcept_mpi)
  list(APPEND modes "mpi\;1\;FExcept::fexcept_mpi")
endif ()

set(
  examples
  simple
)
foreach (example IN LISTS examples)
  foreach (mode_settings IN LISTS modes)
    list(GET mode_settings 0 mode)
    list(GET mode_settings 1 with_mpi)
    list(GET mode_settings 2 library)
    set(target example_optmpi_${example}_${mode})
    add_executable(${target} ${example}.F90)
    target_link_libraries(${target} PRIVATE ${library})
    # Select the mode and enable the FExcept debug checks in Debug builds (and disable them in every
    # other build type)
    target_compile_definitions(
      ${target} PRIVATE FEXCEPT_OPTMPI_WITH_MPI=${with_mpi} FEXCEPT_DEBUG=$<CONFIG:Debug>
    )
  endforeach ()
endforeach ()

# Examples using the Fypp macros (only built if Fypp 3.3 or newer is found, as needed for writing
# dependency files)
find_program(FYPP_EXECUTABLE fypp)
if (FYPP_EXECUTABLE)
  execute_process(
    COMMAND ${FYPP_EXECUTABLE} --version
    OUTPUT_VARIABLE fypp_version
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  string(REGEX REPLACE "^fypp " "" fypp_version "${fypp_version}")
endif ()
if (FYPP_EXECUTABLE AND fypp_version VERSION_GREATER_EQUAL 3.3)
  set(
    fypp_examples
    simple_fypp
  )
  foreach (example IN LISTS fypp_examples)
    foreach (mode_settings IN LISTS modes)
      list(GET mode_settings 0 mode)
      list(GET mode_settings 1 with_mpi)
      list(GET mode_settings 2 library)
      set(target example_optmpi_${example}_${mode})
      set(output ${CMAKE_CURRENT_BINARY_DIR}/${example}_${mode}.f90)
      add_custom_command(
        OUTPUT ${output}
        COMMAND ${FYPP_EXECUTABLE} -I${FExcept_FYPP_INCLUDE_DIR}
            -DFEXCEPT_OPTMPI_WITH_MPI=${with_mpi} -DFEXCEPT_DEBUG=$<CONFIG:Debug>
            --depfile=${output}.d ${CMAKE_CURRENT_SOURCE_DIR}/${example}.fypp ${output}
        DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/${example}.fypp
        DEPFILE ${output}.d
        VERBATIM
      )
      add_executable(${target} ${output})
      target_link_libraries(${target} PRIVATE ${library})
    endforeach ()
  endforeach ()
else ()
  message(STATUS "Fypp 3.3 or newer not found, skipping the Fypp examples")
endif ()
