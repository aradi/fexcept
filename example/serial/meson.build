# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Example for a Meson project using the serial exceptions of FExcept
#
# FExcept is built as subproject (see subprojects/fexcept.wrap), unless an installed FExcept is
# found via pkg-config. Build it with "meson setup _build && meson compile -C _build".

project('fexcept_example_serial', 'fortran', meson_version: '>=1.1')

fexcept_dep = dependency('fexcept', fallback: ['fexcept', 'fexcept_dep'])

# Enable the FExcept debug checks in debug builds (and disable them otherwise)
debug = get_option('debug') ? 1 : 0

executable(
  'simple',
  'app/simple.F90',
  dependencies: fexcept_dep,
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
  executable('simple_fypp', simple_fypp_source, dependencies: fexcept_dep)
endif
