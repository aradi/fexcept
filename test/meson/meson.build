# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Test of the Meson build: builds the examples in a Meson project using FExcept as subproject and
# runs them.
#
# FExcept must be made available as subproject first. For local testing of the working tree,
# link it into the subprojects folder (from this directory):
#
#   mkdir -p subprojects && ln -s ../../.. subprojects/fexcept
#   meson setup _build --wrap-mode forcefallback -Dmpi=true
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

# Options must be passed at the first dependency() call of the subproject
fexcept_dep = dependency(
  'fexcept',
  fallback: ['fexcept', 'fexcept_dep'],
  default_options: with_mpi ? ['mpi=enabled'] : [],
)
assert(
  fs.is_file(fexcept_dep.get_variable('includedir') / 'fexcept.fpp'),
  'Variable includedir does not point to the FExcept include files',
)

# Enable the FExcept debug checks in debug builds
fortran_args = ['-DFEXCEPT_DEBUG=@0@'.format(get_option('debug') ? 1 : 0)]

python = find_program('python3')
check_output = files('../scripts/check_output.py')
exampledir = meson.project_source_root() / '..' / '..' / 'example'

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
  test('example_serial_' + example, python, args: [check_output, regex, exe])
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
