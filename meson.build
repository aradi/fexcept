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

# Coarray support. The FExcept libraries are compiled with the coarray flags of the project using
# FExcept, which is responsible for compiling and linking all its code (also the code using FExcept)
# with the same flags. The flags are therefore not part of the FExcept dependencies.
# The libraries are linked without the coarray runtime: its symbols are resolved when the
# executable is linked (the runtime may be a static library, e.g. gfortran's libcaf_shmem.a, which
# can not be linked into shared libraries).
coarray_args = []
lib_override_options = []
with_coarray = get_option('coarray')
with_mpi = get_option('mpi')

# With coarray support, all programs using FExcept would become coarray programs, which may start
# several images per MPI process (the sources reject this combination as well)
if with_mpi and with_coarray
  error('The options mpi and coarray can not be enabled at the same time. Use separate FExcept '
        + 'builds for MPI and for coarray projects.')
endif

if with_coarray
  coarray_args = get_option('coarray_flags')
  lib_override_options = ['b_lundef=false']
endif

fexcept_lib = library(
  'fexcept',
  'src/fexcept.f90',
  'src/fexcept_helpers.f90',
  'src/fexcept_impl.f90',
  'src/fexcept_optmpi_nompi.f90',
  'src/fexcept_optmpi_nompi_impl.f90',
  fortran_args: coarray_args,
  override_options: lib_override_options,
  version: meson.project_version(),
  soversion: soversion,
  install: true,
)
# Stamp files depending on the libraries, passed as sources in the dependencies: the code of the
# project using FExcept is then compiled only after the module files of FExcept had been created.
# (Meson only knows the modules used by the project from scanning its sources, which fails for the
# modules selected by preprocessor macros, e.g. FEXCEPT_OPTMPI_MODULE.)
python = import('python').find_installation()
stamp_command = [python, '-c', 'import sys; open(sys.argv[1], "w").close()', '@OUTPUT@']
fexcept_stamp = custom_target(
  'fexcept_modules',
  output: 'fexcept_modules.stamp',
  command: stamp_command,
  depends: fexcept_lib,
)

fexcept_dep = declare_dependency(
  link_with: fexcept_lib,
  sources: fexcept_stamp,
  include_directories: include_directories('include'),
  variables: {'includedir': includedir},
)
meson.override_dependency('fexcept', fexcept_dep)

# Preprocessor macros signaling parallel extensions to build. They enable the
# guarded parallel sources and are passed to all of them, so that the sources
# can reject unsupported combinations of the extensions.
parallel_args = []
if with_mpi
  parallel_args += ['-DFEXCEPT_WITH_MPI']
endif
if with_coarray
  parallel_args += ['-DFEXCEPT_WITH_COARRAY']
endif

if with_mpi
  mpi_dep = dependency('mpi', language: 'fortran')
  fexcept_mpi_lib = library(
    'fexcept_mpi',
    'src/fexcept_mpi.F90',
    'src/fexcept_mpi_impl.F90',
    'src/fexcept_optmpi_mpi.F90',
    dependencies: [fexcept_dep, mpi_dep],
    override_options: lib_override_options,
    fortran_args: coarray_args + parallel_args,
    version: meson.project_version(),
    soversion: soversion,
    install: true,
  )
  fexcept_mpi_stamp = custom_target(
    'fexcept_mpi_modules',
    output: 'fexcept_mpi_modules.stamp',
    command: stamp_command,
    depends: fexcept_mpi_lib,
  )
  fexcept_mpi_dep = declare_dependency(
    link_with: fexcept_mpi_lib,
    sources: fexcept_mpi_stamp,
    dependencies: [fexcept_dep, mpi_dep],
    variables: {'includedir': includedir},
  )
  meson.override_dependency('fexcept_mpi', fexcept_mpi_dep)
endif

if with_coarray
  fexcept_coarray_lib = library(
    'fexcept_coarray',
    'src/fexcept_coarray.F90',
    'src/fexcept_coarray_impl.F90',
    dependencies: fexcept_dep,
    override_options: lib_override_options,
    fortran_args: coarray_args + parallel_args,
    version: meson.project_version(),
    soversion: soversion,
    install: true,
  )
  fexcept_coarray_stamp = custom_target(
    'fexcept_coarray_modules',
    output: 'fexcept_coarray_modules.stamp',
    command: stamp_command,
    depends: fexcept_coarray_lib,
  )
  fexcept_coarray_dep = declare_dependency(
    link_with: fexcept_coarray_lib,
    sources: fexcept_coarray_stamp,
    dependencies: fexcept_dep,
    variables: {'includedir': includedir},
  )
  meson.override_dependency('fexcept_coarray', fexcept_coarray_dep)
endif
