# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Folder for generated mod-files
set(moduledir "${CMAKE_CURRENT_BINARY_DIR}/modules")

# Sets up the common properties of the FExcept libraries
function (fexcept_setup_library target)

  add_library(FExcept::${target} ALIAS ${target})

  target_include_directories(
    ${target} PUBLIC
    $<BUILD_INTERFACE:${moduledir}>
    $<BUILD_INTERFACE:${PROJECT_SOURCE_DIR}/include>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_LIBDIR}/${FEXCEPT_INSTALL_MODULEDIR}>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
  )
  set_target_properties(
    ${target}
    PROPERTIES
      VERSION ${PROJECT_VERSION}
      SOVERSION ${PROJECT_VERSION_MAJOR}
      EXPORT_NAME ${target}
      OUTPUT_NAME ${target}
      Fortran_MODULE_DIRECTORY "${moduledir}"
  )

endfunction ()

# Preprocessor macros signaling the requested parallel extensions. They enable the guarded parallel
# sources (as fpm compiles all sources) and are passed to all of them, so that the sources can
# reject unsupported combinations of the extensions (fpm defines them for all sources as well).
set(parallel_defines)
if (FEXCEPT_WITH_MPI)
  list(APPEND parallel_defines FEXCEPT_WITH_MPI)
endif ()
if (FEXCEPT_WITH_COARRAY)
  list(APPEND parallel_defines FEXCEPT_WITH_COARRAY)
endif ()

add_library(fexcept)
target_sources(
  fexcept PRIVATE
  fexcept.f90 fexcept_helpers.f90 fexcept_impl.f90
  fexcept_optmpi_nompi.f90 fexcept_optmpi_nompi_impl.f90
)
if (FEXCEPT_WITH_COARRAY)
  # In a coarray enabled build, all libraries and the code using them must be compiled (Fortran
  # sources only) and linked with the coarray flags, as some compilers (e.g. gfortran) change the
  # layout of derived types with allocatable components in coarray mode. All other FExcept libraries
  # link to fexcept, so the flags are set (publicly) here. At link time, the flags are only applied
  # to executables, as they may pull in a static coarray runtime (e.g. gfortran's libcaf_shmem.a),
  # which can not be linked into shared libraries. The same holds for the coarray link libraries
  # (FEXCEPT_COARRAY_LINK_LIBRARIES), which are added as link libraries, so that they follow the
  # object files and the other libraries.
  target_compile_options(
    fexcept PUBLIC "$<$<COMPILE_LANGUAGE:Fortran>:${FEXCEPT_COARRAY_COMPILE_OPTIONS}>"
  )
  target_link_options(
    fexcept PUBLIC
    "$<$<STREQUAL:$<TARGET_PROPERTY:TYPE>,EXECUTABLE>:${FEXCEPT_COARRAY_LINK_OPTIONS}>"
  )
  target_link_libraries(
    fexcept INTERFACE
    "$<$<STREQUAL:$<TARGET_PROPERTY:TYPE>,EXECUTABLE>:${FEXCEPT_COARRAY_LINK_ITEMS}>"
  )
endif ()
fexcept_setup_library(fexcept)
set(install_targets fexcept)
set(install_includes
  "${PROJECT_SOURCE_DIR}/include/fexcept.fpp"
  "${PROJECT_SOURCE_DIR}/include/fexcept.fypp"
  "${PROJECT_SOURCE_DIR}/include/fexcept_mpi.fpp"
  "${PROJECT_SOURCE_DIR}/include/fexcept_mpi.fypp"
  "${PROJECT_SOURCE_DIR}/include/fexcept_optmpi.fpp"
  "${PROJECT_SOURCE_DIR}/include/fexcept_optmpi.fypp"
)
if (FEXCEPT_WITH_MPI)
  add_library(fexcept_mpi)
  target_sources(fexcept_mpi PRIVATE fexcept_mpi.F90 fexcept_mpi_impl.F90 fexcept_optmpi_mpi.F90)
  target_compile_definitions(fexcept_mpi PRIVATE ${parallel_defines})
  target_link_libraries(fexcept_mpi PUBLIC MPI::MPI_Fortran fexcept)
  fexcept_setup_library(fexcept_mpi)
  list(APPEND install_targets fexcept_mpi)
endif ()
if (FEXCEPT_WITH_COARRAY)
  add_library(fexcept_coarray)
  target_sources(fexcept_coarray PRIVATE fexcept_coarray.F90 fexcept_coarray_impl.F90)
  target_compile_definitions(fexcept_coarray PRIVATE ${parallel_defines})
  target_link_libraries(fexcept_coarray PUBLIC fexcept)
  fexcept_setup_library(fexcept_coarray)
  list(APPEND install_targets fexcept_coarray)
  list(APPEND install_includes
    "${PROJECT_SOURCE_DIR}/include/fexcept_coarray.fpp"
    "${PROJECT_SOURCE_DIR}/include/fexcept_coarray.fypp"
  )
endif ()

if (FEXCEPT_INSTALL)
  install(
    TARGETS ${install_targets}
    EXPORT FExceptTargets
    LIBRARY
      DESTINATION "${CMAKE_INSTALL_LIBDIR}"
      COMPONENT FExcept_runtime
      NAMELINK_COMPONENT FExcept_development
    ARCHIVE
      DESTINATION "${CMAKE_INSTALL_LIBDIR}"
      COMPONENT FExcept_development
    RUNTIME
      DESTINATION "${CMAKE_INSTALL_BINDIR}"
      COMPONENT FExcept_runtime
  )
  # Submodule files and the internal helper module are only needed to build the library itself. The
  # names of the submodule files are compiler dependent, we try to exclude the most likely cases.
  install(
    DIRECTORY "${moduledir}/"
    DESTINATION "${CMAKE_INSTALL_LIBDIR}/${FEXCEPT_INSTALL_MODULEDIR}"
    COMPONENT FExcept_development
    PATTERN "*_impl*" EXCLUDE
    PATTERN "*.smod" EXCLUDE
    PATTERN "fexcept_helpers.*" EXCLUDE
  )
  install(
    FILES ${install_includes}
    DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
    COMPONENT FExcept_development
  )
endif ()
