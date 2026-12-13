# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a Meson project using the coarray exceptions of FExcept
#
# FExcept is built as subproject (see subprojects/fexcept.wrap), unless an installed FExcept is
# found via pkg-config. Build it with "meson setup _build && meson compile -C _build" and set the
# number of images via the environment of the coarray runtime when running the examples (e.g.
# GFORTRAN_NUM_IMAGES=4 for gfortran, FOR_COARRAY_NUM_IMAGES=4 for ifx).

project('fexcept_example_coarray', 'fortran', meson_version: '>=1.1')

# The coarray flags are chosen by the project, which must compile and link all its code with them
# and pass them to FExcept
fc = meson.get_compiler('fortran')
if fc.get_id() == 'gcc'
  coarray_flags = ['-fcoarray=shared']
elif fc.get_id() in ['intel-llvm', 'intel']
  coarray_flags = ['-coarray=shared']
elif fc.get_id() == 'nagfor'
  coarray_flags = ['-coarray']
else
  error('No coarray flags known for the compiler @0@'.format(fc.get_id()))
endif
add_project_arguments(coarray_flags, language: 'fortran')
add_project_link_arguments(coarray_flags, language: 'fortran')

# The coarray exceptions are only built if the option coarray of the subproject is set
fexcept_dep = dependency(
  'fexcept',
  fallback: ['fexcept', 'fexcept_dep'],
  default_options: ['coarray=true', 'coarray_flags=' + ','.join(coarray_flags)],
)
fexcept_coarray_dep = dependency('fexcept_coarray', fallback: ['fexcept', 'fexcept_coarray_dep'])

# Enable the FExcept debug checks in debug builds (and disable them otherwise)
debug = get_option('debug') ? 1 : 0

executable(
  'simple',
  'app/simple.F90',
  dependencies: fexcept_coarray_dep,
  fortran_args: ['-DFEXCEPT_DEBUG=@0@'.format(debug)],
)

executable(
  'teams',
  'app/teams.F90',
  dependencies: fexcept_coarray_dep,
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
  executable('simple_fypp', simple_fypp_source, dependencies: fexcept_coarray_dep)
endif
