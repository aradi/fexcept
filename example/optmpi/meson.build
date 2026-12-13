# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a Meson project with optional MPI support using the optional MPI exceptions of FExcept
#
# FExcept is built as subproject (see subprojects/fexcept.wrap), unless an installed FExcept is
# found via pkg-config. Build it without MPI ("meson setup _build") or with MPI ("meson setup _build
# -Dmpi=true"), followed by "meson compile -C _build". Run the examples built with MPI via mpiexec
# (e.g. "mpiexec -n 4 _build/simple").

project('fexcept_example_optmpi', 'fortran', meson_version: '>=1.1')

with_mpi = get_option('mpi')

# The MPI exceptions are only built if the option mpi of the subproject is set. (The MPI dependency
# is needed explicitly, as fexcept_mpi does not contain the MPI flags if FExcept is installed.)
fexcept_dep = dependency(
  'fexcept',
  fallback: ['fexcept', 'fexcept_dep'],
  default_options: ['mpi=@0@'.format(with_mpi)],
)
if with_mpi
  deps = [
    dependency('fexcept_mpi', fallback: ['fexcept', 'fexcept_mpi_dep']),
    dependency('mpi', language: 'fortran'),
  ]
else
  deps = [fexcept_dep]
endif

# Select whether MPI is used and enable the FExcept debug checks in debug builds (and disable them
# otherwise)
with_mpi_flag = with_mpi ? 1 : 0
debug = get_option('debug') ? 1 : 0

executable(
  'simple',
  'app/simple.F90',
  dependencies: deps,
  fortran_args: [
    '-DFEXCEPT_OPTMPI_WITH_MPI=@0@'.format(with_mpi_flag),
    '-DFEXCEPT_DEBUG=@0@'.format(debug),
  ],
)

# Example using the Fypp macros (only built if Fypp is found)
fypp = find_program('fypp', required: false)
if fypp.found()
  simple_fypp_source = custom_target(
    'simple_fypp.f90',
    input: 'app/simple_fypp.fypp',
    output: 'simple_fypp.f90',
    command: [
      fypp, '-I' + fexcept_dep.get_variable('includedir'),
      '-DFEXCEPT_OPTMPI_WITH_MPI=@0@'.format(with_mpi_flag), '-DFEXCEPT_DEBUG=@0@'.format(debug),
      '@INPUT@', '@OUTPUT@',
    ],
  )
  executable('simple_fypp', simple_fypp_source, dependencies: deps)
endif
