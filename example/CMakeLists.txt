# Licensed under the BSD Zero Clause License
# May be freely copied, modified and used without attribution.
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: 0BSD

# Each example is a standalone project, which uses here the FExcept targets of this build
add_subdirectory(serial)
# The optional MPI example is built with MPI enabled, if FExcept is built with MPI support
set(FEXCEPT_EXAMPLE_WITH_MPI ${FEXCEPT_WITH_MPI})
add_subdirectory(optmpi)
if (FEXCEPT_WITH_MPI)
  add_subdirectory(mpi)
endif ()
if (FEXCEPT_WITH_COARRAY)
  add_subdirectory(coarray)
endif ()
