# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a Meson project using the MPI exceptions of FExcept
#
# FExcept is built as subproject (see subprojects/fexcept.wrap), unless an installed FExcept is
# found via pkg-config. Build it with "meson setup _build && meson compile -C _build" and run the
# examples via mpiexec (e.g. "mpiexec -n 4 _build/simple").

project('fexcept_example_mpi', 'fortran', meson_version: '>=1.1')

# The MPI exceptions are only built if the option mpi of the subproject is set. (The MPI dependency
# is needed explicitly, as fexcept_mpi does not contain the MPI flags if FExcept is installed.)
fexcept_dep = dependency(
  'fexcept',
  fallback: ['fexcept', 'fexcept_dep'],
  default_options: ['mpi=true'],
)
fexcept_mpi_dep = dependency('fexcept_mpi', fallback: ['fexcept', 'fexcept_mpi_dep'])
mpi_dep = dependency('mpi', language: 'fortran')

# Enable the FExcept debug checks in debug builds (and disable them otherwise)
debug = get_option('debug') ? 1 : 0

executable(
  'simple',
  'app/simple.F90',
  dependencies: [fexcept_mpi_dep, mpi_dep],
  fortran_args: ['-DFEXCEPT_DEBUG=@0@'.format(debug)],
)

executable(
  'groups',
  'app/groups.F90',
  dependencies: [fexcept_mpi_dep, mpi_dep],
  fortran_args: ['-DFEXCEPT_DEBUG=@0@'.format(debug)],
)

# Example using the Fypp macros (only built if Fypp is found)
fypp = find_program('fypp', required: false)
if fypp.found()
  simple_fypp_source = custom_target(
    'simple_fypp.f90',
    input: 'app/simple_fypp.fypp',
    output: 'simple_fypp.f90',
    command: [
      fypp, '-I' + fexcept_dep.get_variable('includedir'), '-DFEXCEPT_DEBUG=@0@'.format(debug),
      '@INPUT@', '@OUTPUT@',
    ],
  )
  executable('simple_fypp', simple_fypp_source, dependencies: [fexcept_mpi_dep, mpi_dep])
endif
