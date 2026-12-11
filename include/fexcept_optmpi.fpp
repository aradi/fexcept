! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#ifndef _FEXCEPT_OPTMPI_FPP_
#define _FEXCEPT_OPTMPI_FPP_

! Macros for code, in which the MPI parallelism is optional (enabled at compile time via
! FEXCEPT_OPTMPI_WITH_MPI = 0 or 1). The optional MPI frames are provided by the modules
! fexcept_optmpi_mpi (MPI enabled) and fexcept_optmpi_nompi (MPI disabled), which export the same
! names. As the optional MPI frames have the methods of the MPI exception frames in both modes, the
! macros map to the MPI macros (only the initialization differs). Includes the macros for the
! serial and the MPI exception frames (fexcept.fpp, fexcept_mpi.fpp).
!
! Note: the SYNC macros are collective operations if MPI is enabled. Calling them on a subset of the
! ranks deadlocks, which builds without MPI do not detect.

#include "fexcept_mpi.fpp"

#ifndef FEXCEPT_OPTMPI_WITH_MPI
#error "FExcept: FEXCEPT_OPTMPI_WITH_MPI must be defined as 0 or 1"
#elif FEXCEPT_OPTMPI_WITH_MPI == 1
#define FEXCEPT_OPTMPI_MODULE fexcept_optmpi_mpi
#define FEXCEPT_OPTMPI_INIT_FRAME(EXCF, COMM) FEXCEPT_MPI_INIT_FRAME(EXCF, COMM)
#elif FEXCEPT_OPTMPI_WITH_MPI == 0
#define FEXCEPT_OPTMPI_MODULE fexcept_optmpi_nompi
#define FEXCEPT_OPTMPI_INIT_FRAME(EXCF, COMM) FEXCEPT_INIT_FRAME(EXCF)
#else
#error "FExcept: FEXCEPT_OPTMPI_WITH_MPI must be defined as 0 or 1"
#endif

#if FEXCEPT_DEBUG
#define FEXCEPT_OPTMPI_FRAME_TYPE checked_optmpi_exception_frame_t
#else
#define FEXCEPT_OPTMPI_FRAME_TYPE optmpi_exception_frame_t
#endif

#define FEXCEPT_OPTMPI_SYNC_RAISE_EXC(EXCF, EXC) FEXCEPT_MPI_SYNC_RAISE_EXC(EXCF, EXC)
#define FEXCEPT_OPTMPI_SYNC_PROPAGATE(EXCF_DOWN, EXCF) FEXCEPT_MPI_SYNC_PROPAGATE(EXCF_DOWN, EXCF)
#define FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL(EXCF_DOWN, EXCF)\
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(EXCF_DOWN, EXCF)
#define FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL(EXCF_DOWN, EXCF)\
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(EXCF_DOWN, EXCF)
#define FEXCEPT_OPTMPI_CATCH(EXCF_DOWN, EXC) FEXCEPT_MPI_CATCH(EXCF_DOWN, EXC)

#endif
