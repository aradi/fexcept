# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

add_subdirectory(serial)

if (FEXCEPT_WITH_MPI)
  add_subdirectory(mpi)
endif ()

# Tests of the examples as standalone projects (require the installation rules)
if (FEXCEPT_INSTALL)
  add_subdirectory(examples)
endif ()

# Tests of the Fypp macros, if the Fypp preprocessor is available (version 3.3 or newer is needed
# for the generation of dependency files)
find_program(FYPP_EXECUTABLE fypp)
if (FYPP_EXECUTABLE)
  execute_process(
    COMMAND ${FYPP_EXECUTABLE} --version
    OUTPUT_VARIABLE fypp_version
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  string(REGEX REPLACE "^fypp " "" fypp_version "${fypp_version}")
endif ()
if (NOT FYPP_EXECUTABLE)
  message(STATUS "Fypp preprocessor not found, skipping the tests of the Fypp macros")
elseif (fypp_version VERSION_LESS 3.3)
  message(STATUS "Fypp ${fypp_version} too old (3.3 needed), skipping the tests of the Fypp macros")
else ()
  add_subdirectory(fypp)
endif ()
