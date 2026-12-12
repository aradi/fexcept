# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Test of the Meson build: builds the examples in a Meson project using FExcept as subproject and
# runs them.
#
# FExcept must be made available as subproject first. For local testing of the working tree,
# link it into the subprojects folder (from this directory):
#
#   mkdir -p subprojects && ln -s ../../../.. subprojects/fexcept
#   meson setup _build --wrap-mode forcefallback -Dmpi=true   # or -Dcoarray=true (not both)
#   meson test -C _build
#
# (The CI uses a wrap file cloning the tested commit instead, as Meson projects using FExcept do.)
# The option --wrap-mode forcefallback ensures that the subproject is used, even if FExcept is
# installed on the system.
#
# The examples end with an (intentionally) unhandled exception, so their output is checked instead
# of the exit code.

project('fexcept_meson_test', 'fortran', meson_version: '>=1.1')

fs = import('fs')
with_mpi = get_option('mpi')
with_coarray = get_option('coarray')

# Options must be passed at the first dependency() call of the subproject
fexcept_options = []
if with_mpi
  fexcept_options += ['mpi=true']
endif
if with_coarray
  # The coarray flags are chosen by the project using FExcept, which must compile and link all its
  # code with them and pass them to FExcept
  fc = meson.get_compiler('fortran')
  if fc.get_id() == 'gcc'
    coarray_flags = '-fcoarray=shared'
  elif fc.get_id() in ['intel-llvm', 'intel']
    coarray_flags = '-coarray=shared'
  elif fc.get_id() == 'nagfor'
    coarray_flags = '-coarray'
  else
    error('No coarray flags known for the compiler @0@'.format(fc.get_id()))
  endif
  add_project_arguments(coarray_flags, language: 'fortran')
  add_project_link_arguments(coarray_flags, language: 'fortran')
  fexcept_options += ['coarray=true', 'coarray_flags=' + coarray_flags]
endif
fexcept_dep = dependency(
  'fexcept',
  fallback: ['fexcept', 'fexcept_dep'],
  default_options: fexcept_options,
)
assert(
  fs.is_file(fexcept_dep.get_variable('includedir') / 'fexcept.fpp'),
  'Variable includedir does not point to the FExcept include files',
)

# Enable the FExcept debug checks in debug builds
fortran_args = ['-DFEXCEPT_DEBUG=@0@'.format(get_option('debug') ? 1 : 0)]

python = find_program('python3')
check_output = files('../../scripts/check_output.py')
exampledir = meson.project_source_root() / '..' / '..' / '..' / 'example'

# Number of images for the coarray runtimes (gfortran, Intel, NAG). In coarray enabled builds, all
# programs using FExcept are coarray programs, so the serial examples are run with one image.
image_vars = ['GFORTRAN_NUM_IMAGES', 'FOR_COARRAY_NUM_IMAGES', 'NAGFORTRAN_NUM_IMAGES']
serial_env = environment()
coarray_env = environment()
foreach var : image_vars
  serial_env.set(var, '1')
  coarray_env.set(var, get_option('coarray_nimages').to_string())
endforeach

serial_examples = {
  'simple': 'Message: Exception raised for demonstration\nLocation: [^\n]*simple.F90:[0-9]+',
}
foreach example, regex : serial_examples
  exe = executable(
    'example_serial_' + example,
    exampledir / 'serial' / example + '.F90',
    dependencies: fexcept_dep,
    fortran_args: fortran_args,
  )
  test('example_serial_' + example, python, args: [check_output, regex, exe], env: serial_env)
endforeach

if with_mpi
  fexcept_mpi_dep = dependency('fexcept_mpi', fallback: ['fexcept', 'fexcept_mpi_dep'])
  mpiexec = find_program('mpiexec')
  nprocs = get_option('mpi_nprocs').to_string()
  mpi_examples = {
    'simple': 'Message: Exception raised for demonstration',
    'groups': 'Message: Error on rank [0-9]+ of group [0-9]+',
  }
  foreach example, regex : mpi_examples
    exe = executable(
      'example_mpi_' + example,
      exampledir / 'mpi' / example + '.F90',
      dependencies: fexcept_mpi_dep,
      fortran_args: fortran_args,
    )
    test(
      'example_mpi_' + example,
      python,
      args: [check_output, regex, mpiexec.full_path(), '-n', nprocs, exe],
      is_parallel: false,
    )
  endforeach
endif

if with_coarray
  fexcept_coarray_dep = dependency('fexcept_coarray', fallback: ['fexcept', 'fexcept_coarray_dep'])
  coarray_examples = {
    'simple': 'Message: Exception raised for demonstration',
    'teams': 'Message: Error on image [0-9]+ of team [0-9]+',
  }
  foreach example, regex : coarray_examples
    exe = executable(
      'example_coarray_' + example,
      exampledir / 'coarray' / example + '.F90',
      dependencies: fexcept_coarray_dep,
      fortran_args: fortran_args,
    )
    test(
      'example_coarray_' + example,
      python,
      args: [check_output, regex, exe],
      env: coarray_env,
      # Images may hang if another one crashes (e.g. with gfortran)
      timeout: 60,
      is_parallel: false,
    )
  endforeach
endif
