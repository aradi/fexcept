! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#ifndef FEXCEPT_OPTMPI_FPP_
#define FEXCEPT_OPTMPI_FPP_

! Macros for code with optional MPI support, i.e. where the same source can be compiled with or
! without MPI (usually implemented via preprocessor branches in the code). When building the code,
! define the preprocessor macro FEXCEPT_OPTMPI_WITH_MPI as 0 or 1 to select the mode, and use the
! FEXCEPT_OPTMPI_* macros to handle the optional MPI exception frames. FEXCEPT_OPTMPI_MODULE expands
! to the name of the FExcept module to import, FEXCEPT_OPTMPI_DOWN_FRAME_TYPE to the type of the
! downstream exception frames. The communicator passed to FEXCEPT_OPTMPI_INIT_UP_FRAME is ignored if
! MPI is disabled. Includes the macros for the serial and the MPI exception frames (fexcept.fpp,
! fexcept_mpi.fpp).
!
! Note: the SYNC macros are collective operations if MPI is enabled. Calling them on a subset of the
! ranks deadlocks, which builds without MPI do not detect.

#include "fexcept_mpi.fpp"

#ifndef FEXCEPT_OPTMPI_WITH_MPI
#error "FExcept: FEXCEPT_OPTMPI_WITH_MPI must be defined as 0 or 1"
#elif FEXCEPT_OPTMPI_WITH_MPI == 1
#define FEXCEPT_OPTMPI_MODULE fexcept_optmpi_mpi
#define FEXCEPT_OPTMPI_INIT_UP_FRAME(UP_FRAME, COMM) FEXCEPT_MPI_INIT_UP_FRAME(UP_FRAME, COMM)
#elif FEXCEPT_OPTMPI_WITH_MPI == 0
#define FEXCEPT_OPTMPI_MODULE fexcept_optmpi_nompi
#define FEXCEPT_OPTMPI_INIT_UP_FRAME(UP_FRAME, COMM) FEXCEPT_INIT_UP_FRAME(UP_FRAME)
#else
#error "FExcept: FEXCEPT_OPTMPI_WITH_MPI must be defined as 0 or 1"
#endif

#if FEXCEPT_DEBUG
#define FEXCEPT_OPTMPI_DOWN_FRAME_TYPE checked_optmpi_exception_frame_t
#else
#define FEXCEPT_OPTMPI_DOWN_FRAME_TYPE optmpi_exception_frame_t
#endif

#define FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION(UP_FRAME, EXC)\
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(UP_FRAME, EXC)
#define FEXCEPT_OPTMPI_SYNC_PROPAGATE(DOWN_FRAME, UP_FRAME)\
    FEXCEPT_MPI_SYNC_PROPAGATE(DOWN_FRAME, UP_FRAME)
#define FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL(DOWN_FRAME, UP_FRAME)\
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(DOWN_FRAME, UP_FRAME)
#define FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL(DOWN_FRAME, UP_FRAME)\
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(DOWN_FRAME, UP_FRAME)
#define FEXCEPT_OPTMPI_CATCH(DOWN_FRAME, EXC) FEXCEPT_MPI_CATCH(DOWN_FRAME, EXC)

#endif
