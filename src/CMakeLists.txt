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

add_library(fexcept)
target_sources(fexcept PRIVATE fexcept.f90 fexcept_impl.f90)
fexcept_setup_library(fexcept)
set(install_targets fexcept)
set(install_includes
  "${PROJECT_SOURCE_DIR}/include/fexcept.fpp"
  "${PROJECT_SOURCE_DIR}/include/fexcept.fypp"
)
if (FEXCEPT_WITH_MPI)
  add_library(fexcept_mpi)
  target_sources(fexcept_mpi PRIVATE fexcept_mpi.F90 fexcept_mpi_impl.F90)
  # Enables the MPI sources (guarded, as fpm compiles all sources)
  target_compile_definitions(fexcept_mpi PRIVATE FEXCEPT_WITH_MPI)
  target_link_libraries(fexcept_mpi PUBLIC MPI::MPI_Fortran fexcept)
  fexcept_setup_library(fexcept_mpi)
  list(APPEND install_targets fexcept_mpi)
  list(APPEND install_includes
    "${PROJECT_SOURCE_DIR}/include/fexcept_mpi.fpp"
    "${PROJECT_SOURCE_DIR}/include/fexcept_mpi.fypp"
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
  # Submodule files are only needed to build the library itself. Their names are compiler dependent,
  # we try to exclude the most likely cases.
  install(
    DIRECTORY "${moduledir}/"
    DESTINATION "${CMAKE_INSTALL_LIBDIR}/${FEXCEPT_INSTALL_MODULEDIR}"
    COMPONENT FExcept_development
    PATTERN "*_impl*" EXCLUDE
    PATTERN "*.smod" EXCLUDE
  )
  install(
    FILES ${install_includes}
    DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}"
    COMPONENT FExcept_development
  )
endif ()
