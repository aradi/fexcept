! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#ifndef FEXCEPT_COARRAY_FPP_
#define FEXCEPT_COARRAY_FPP_

! Macros for the coarray exception frames (module fexcept_coarray). The macro names start with
! FEXCEPT_CAF_ (CAF: Coarray Fortran). Includes the macros for the serial exception frames
! (fexcept.fpp), so that coarray codes only need to include this file, also when crossing between
! serial and coarray frames.
!
! A coarray exception frame is associated with the team which is current at its initialization. The
! macros which may return (all except FEXCEPT_CAF_INIT_FRAME and FEXCEPT_CAF_CATCH) must not
! be used within a CHANGE TEAM construct. Propagate the frame passed to a routine called within the
! CHANGE TEAM construct after its END TEAM statement instead.

#include "fexcept.fpp"

#if FEXCEPT_DEBUG
#define FEXCEPT_CAF_FRAME_TYPE checked_caf_exception_frame_t
#else
#define FEXCEPT_CAF_FRAME_TYPE caf_exception_frame_t
#endif

! Initializes the upstream coarray exception frame. Must be the first statement of every routine
! receiving a coarray exception frame as a formal argument. The frame is associated with the current
! team, over which the error status will be consistent (same on all images of the team).
#define FEXCEPT_CAF_INIT_FRAME(EXCF) \
block;\
  call EXCF%init(file=__FILE__, line=__LINE__);\
end block

! Moves an image-local exception into the upstream coarray exception frame, synchronizes the status
! over its team and returns if any of the images had an error. Collective operation, must be
! executed by all images of the team.
#define FEXCEPT_CAF_SYNC_RAISE_EXC(EXCF, EXC) \
block;\
  call EXCF%sync_raise_exc(EXC, file=__FILE__, line=__LINE__);\
  if (EXCF%has_exception()) return;\
end block

! Propagates the exception status of a downstream coarray exception frame into the upstream
! coarray exception frame and returns if there was an error. Collective operation, but communicates
! only if the team of the downstream frame contains fewer images than the one of the upstream frame
! (e.g. if the downstream frame was passed to a routine called within a CHANGE TEAM construct).
#define FEXCEPT_CAF_SYNC_PROPAGATE(EXCF_DOWN, EXCF) \
block;\
  call EXCF_DOWN%sync_propagate(EXCF, file=__FILE__, line=__LINE__);\
  if (EXCF%has_exception()) return;\
end block

! Propagates the exception status of a downstream serial exception frame (passed to a serial
! routine) into the upstream coarray exception frame, synchronizes it and returns if any image had
! an exception. Collective operation, must be executed by all images of the team (always
! communicates). If the serial routine is called on some images only, use FEXCEPT_CATCH within the
! image-local branch and FEXCEPT_CAF_SYNC_RAISE_EXC after it instead.
#define FEXCEPT_CAF_SYNC_PROPAGATE_FROM_SERIAL(EXCF_DOWN, EXCF) \
block;\
  call EXCF%sync_propagate_from_serial(EXCF_DOWN, file=__FILE__, line=__LINE__);\
  if (EXCF%has_exception()) return;\
end block

! Propagates the exception status of a downstream coarray exception frame (passed to a
! coarray-aware routine) into an upstream serial exception frame and returns if there was an
! exception. Image-local operation (no communication), as the exception status is already
! consistent.
#define FEXCEPT_CAF_PROPAGATE_TO_SERIAL(EXCF_DOWN, EXCF) \
block;\
  call EXCF_DOWN%propagate_to_serial(EXCF, file=__FILE__, line=__LINE__);\
  if (EXCF%has_exception()) return;\
end block

! Moves the exception (if any) of a coarray exception frame into an exception for local handling.
! Image-local operation, may be also used within a CHANGE TEAM construct.
#define FEXCEPT_CAF_CATCH(EXCF_DOWN, EXC) \
block;\
  call EXCF_DOWN%catch(EXC, file=__FILE__, line=__LINE__);\
end block

#endif
