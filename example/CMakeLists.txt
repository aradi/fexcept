# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Each example is a standalone project, which uses here the FExcept targets of this build
add_subdirectory(serial)
add_subdirectory(optmpi)
if (FEXCEPT_WITH_MPI)
  add_subdirectory(mpi)
endif ()
if (FEXCEPT_WITH_COARRAY)
  add_subdirectory(coarray)
endif ()
