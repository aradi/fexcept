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

# Coarray support. Meson's built-in coarray dependency can not be used, as it falls back to
# single-image mode for gfortran (where FORM TEAM silently stops the program) and does not know ifx.
# In a coarray enabled build, all libraries and the code using them must be compiled and linked with
# the coarray flags, as some compilers (e.g. gfortran) change the layout of derived types with
# allocatable components in coarray mode. The flags are therefore part of all FExcept dependencies.
# The FExcept libraries themselves are linked without the coarray link flags (coarray_compile_dep),
# as those may pull in a static coarray runtime (e.g. gfortran's libcaf_shmem.a) which can not be
# linked into shared libraries. The runtime is linked into the executable instead.
coarray_dep = declare_dependency()
coarray_compile_dep = declare_dependency()
# Options for the FExcept libraries (undefined coarray runtime symbols are resolved by the executable)
lib_override_options = []
coarray_found = false
if not get_option('coarray').disabled()
  fc = meson.get_compiler('fortran')
  coarray_flags = get_option('coarray_flags')
  if coarray_flags.length() == 0
    if fc.get_id() == 'gcc' and fc.version().version_compare('>=16')
      # Shared memory coarray runtime of gfortran (libcaf_shmem)
      coarray_flags = ['-fcoarray=shared']
    elif fc.get_id() in ['intel-llvm', 'intel']
      coarray_flags = ['-coarray=shared']
    elif fc.get_id() == 'nagfor'
      coarray_flags = ['-coarray']
    endif
  endif
  coarray_link_flags = coarray_flags + get_option('coarray_link_flags')
  coarray_check_code = '''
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
'''
  if coarray_flags.length() == 0
    msg = 'no default coarray flags known for @0@ @1@, set the option coarray_flags'.format(
      fc.get_id(), fc.version())
  elif meson.can_run_host_binaries()
    # The output is checked as well, as some coarray runtimes stop silently (exit code 0) at
    # unsupported features (e.g. gfortran with -fcoarray=single at FORM TEAM).
    coarray_check = fc.run(
      coarray_check_code,
      args: coarray_link_flags,
      name: 'coarray teams',
    )
    coarray_found = (coarray_check.compiled() and coarray_check.returncode() == 0
      and coarray_check.stdout().contains('coarray teams work'))
    msg = 'building and running a program with coarray teams failed with the flags @0@'.format(
      coarray_link_flags)
  else
    coarray_found = fc.links(coarray_check_code, args: coarray_link_flags, name: 'coarray teams')
    msg = 'linking a program with coarray teams failed with the flags @0@'.format(
      coarray_link_flags)
  endif
  if coarray_found
    message('Coarray flags: @0@'.format(coarray_link_flags))
    coarray_dep = declare_dependency(compile_args: coarray_flags, link_args: coarray_link_flags)
    coarray_compile_dep = coarray_dep.partial_dependency(compile_args: true)
    lib_override_options = ['b_lundef=false']
  elif get_option('coarray').enabled()
    error('Coarray support: ' + msg)
  else
    message('Coarray support disabled: ' + msg)
  endif
endif

fexcept_lib = library(
  'fexcept',
  'src/fexcept.f90',
  'src/fexcept_helpers.f90',
  'src/fexcept_impl.f90',
  dependencies: coarray_compile_dep,
  override_options: lib_override_options,
  version: meson.project_version(),
  soversion: soversion,
  install: true,
)
fexcept_dep = declare_dependency(
  link_with: fexcept_lib,
  dependencies: coarray_dep,
  include_directories: include_directories('include'),
  variables: {'includedir': includedir},
)
meson.override_dependency('fexcept', fexcept_dep)

# Used to build the further FExcept libraries (without the coarray link flags)
fexcept_lib_dep = declare_dependency(link_with: fexcept_lib, dependencies: coarray_compile_dep)

mpi_dep = dependency('mpi', language: 'fortran', required: get_option('mpi'))
if mpi_dep.found()
  fexcept_mpi_lib = library(
    'fexcept_mpi',
    'src/fexcept_mpi.F90',
    'src/fexcept_mpi_impl.F90',
    dependencies: [fexcept_lib_dep, mpi_dep],
    override_options: lib_override_options,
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

if coarray_found
  fexcept_coarray_lib = library(
    'fexcept_coarray',
    'src/fexcept_coarray.F90',
    'src/fexcept_coarray_impl.F90',
    dependencies: fexcept_lib_dep,
    override_options: lib_override_options,
    # Enables the coarray sources (guarded, as fpm compiles all sources)
    fortran_args: ['-DFEXCEPT_WITH_COARRAY'],
    version: meson.project_version(),
    soversion: soversion,
    install: true,
  )
  fexcept_coarray_dep = declare_dependency(
    link_with: fexcept_coarray_lib,
    dependencies: fexcept_dep,
    variables: {'includedir': includedir},
  )
  meson.override_dependency('fexcept_coarray', fexcept_coarray_dep)
endif
