# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Library-only build, meant for Meson projects using FExcept as a subproject.
# Use CMake to develop FExcept itself, to build the tests and examples, and to install the library.

project(
  'fexcept',
  'fortran',
  version: files('VERSION'),
  license: 'BSD-2-Clause-Patent',
  meson_version: '>=1.1',
  default_options: ['buildtype=release'],
)

soversion = meson.project_version().split('.')[0]

# Directory containing the fpp and Fypp include files. Exported as 'includedir', the same name as
# in the pkg-config file, so that dep.get_variable('includedir') works for both subproject and
# installed FExcept.
includedir = meson.current_source_dir() / 'include'

fexcept_lib = library(
  'fexcept',
  'src/fexcept.f90',
  'src/fexcept_impl.f90',
  version: meson.project_version(),
  soversion: soversion,
  install: true,
)
fexcept_dep = declare_dependency(
  link_with: fexcept_lib,
  include_directories: include_directories('include'),
  variables: {'includedir': includedir},
)
meson.override_dependency('fexcept', fexcept_dep)

mpi_dep = dependency('mpi', language: 'fortran', required: get_option('mpi'))
if mpi_dep.found()
  fexcept_mpi_lib = library(
    'fexcept_mpi',
    'src/fexcept_mpi.F90',
    'src/fexcept_mpi_impl.F90',
    dependencies: [fexcept_dep, mpi_dep],
    # Enables the MPI sources (guarded, as fpm compiles all sources)
    fortran_args: ['-DFEXCEPT_WITH_MPI'],
    version: meson.project_version(),
    soversion: soversion,
    install: true,
  )
  fexcept_mpi_dep = declare_dependency(
    link_with: fexcept_mpi_lib,
    dependencies: [fexcept_dep, mpi_dep],
    variables: {'includedir': includedir},
  )
  meson.override_dependency('fexcept_mpi', fexcept_mpi_dep)
endif
