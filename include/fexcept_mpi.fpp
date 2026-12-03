! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#ifndef _FEXCEPT_MPI_FPP_
#define _FEXCEPT_MPI_FPP_

! Macros for the MPI exception frames (module fexcept_mpi). Includes the macros for the serial
! exception frames (fexcept.fpp), so that MPI code only needs to include this file, also when
! crossing between serial and MPI frames.

#include "fexcept.fpp"

#if FEXCEPT_DEBUG
#define FEXCEPT_MPI_FRAME_TYPE checked_mpi_exception_frame_t
#else
#define FEXCEPT_MPI_FRAME_TYPE mpi_exception_frame_t
#endif

! Initializes the upstream MPI exception frame. Must be the first statement of every routine
! receiving an MPI exception frame as a dummy argument. The communicator must be the one over which
! the error status should be consistent (same on all ranks of the communicator).
#define FEXCEPT_MPI_INIT_FRAME(EXCF, COMM) \
block;\
  call EXCF%init(COMM, file=__FILE__, line=__LINE__);\
end block

! Moves a rank-local exception into the upstream MPI exception frame, synchronizes the status over
! its communicator and returns if any of the ranks had an error. Collective operation, must be
! executed by all ranks of the communicator.
#define FEXCEPT_MPI_SYNC_RAISE_EXC(EXCF, EXC) \
block;\
  call EXCF%sync_raise_exc(EXC, file=__FILE__, line=__LINE__);\
  if (EXCF%has_exception()) return;\
end block

! Propagates the exception status of a downstream MPI exception frame into the upstream
! MPI exception frame and returns if there was an error. Collective operation, but communicates only
! if the communicators of the two exception frames differ.
#define FEXCEPT_MPI_SYNC_PROPAGATE(EXCF_DOWN, EXCF) \
block;\
  call EXCF_DOWN%sync_propagate(EXCF, file=__FILE__, line=__LINE__);\
  if (EXCF%has_exception()) return;\
end block

! Propagates the exception status of a downstream serial exception frame (passed to a serial
! routine) into the upstream MPI exception frame, synchronizes it and returns if any rank had an
! exception. Collective operation, must be executed by all ranks of the communicator (always
! communicates). If the serial routine is called on some ranks only, use FEXCEPT_CATCH within the
! rank-local branch and FEXCEPT_MPI_SYNC_RAISE_EXC after it instead.
#define FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(EXCF_DOWN, EXCF) \
block;\
  call EXCF%sync_propagate_from_serial(EXCF_DOWN, file=__FILE__, line=__LINE__);\
  if (EXCF%has_exception()) return;\
end block

! Propagates the exception status of a downstream MPI exception frame (passed to an MPI-aware
! routine) into an upstream serial exception frame and returns if there was an exception.
! Rank-local operation (no communication), as the exception status is already consistent.
#define FEXCEPT_MPI_PROPAGATE_TO_SERIAL(EXCF_DOWN, EXCF) \
block;\
  call EXCF_DOWN%propagate_to_serial(EXCF, file=__FILE__, line=__LINE__);\
  if (EXCF%has_exception()) return;\
end block

! Moves the exception (if any) of an MPI exception frame into an exception for local handling.
#define FEXCEPT_MPI_CATCH(EXCF_DOWN, EXC) \
block;\
  call EXCF_DOWN%catch(EXC, file=__FILE__, line=__LINE__);\
end block

#endif
