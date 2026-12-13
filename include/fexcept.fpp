! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#ifndef FEXCEPT_FPP_
#define FEXCEPT_FPP_

!
! Macros for interacting with exceptions and serial exception frames
!

! Actual frame type
#if FEXCEPT_DEBUG
#define FEXCEPT_DOWN_FRAME_TYPE checked_exception_frame_t
#else
#define FEXCEPT_DOWN_FRAME_TYPE exception_frame_t
#endif

! Creates an exception (type(exception_t), allocatable) from an error, recording the location of
! the macro. If the exception is already allocated, it is kept unchanged (the first error wins) and
! ERROR is not evaluated. Rank-local operation. The exception can be raised via
! FEXCEPT_RAISE_EXCEPTION in serial code. In MPI code, it must be passed to
! FEXCEPT_MPI_SYNC_RAISE_EXCEPTION on all ranks.
#define FEXCEPT_CREATE_EXCEPTION(EXC, ERROR) \
block;\
  if (.not. allocated(EXC)) then;\
    allocate(EXC);\
    allocate(EXC%error, source=ERROR);\
    EXC%location%file = __FILE__;\
    EXC%location%line = __LINE__;\
  end if;\
end block

! Initializes the upstream exception frame, which then needs handling by the caller. Must be the
! first statement of every routine receiving an exception frame as formal argument. Stops the
! program if a checked frame still needs handling (passed on without having been handled).
#define FEXCEPT_INIT_UP_FRAME(UP_FRAME) \
block;\
  call UP_FRAME%init(file=__FILE__, line=__LINE__);\
end block

! Raises an exception created from an error (class(error_t)) in the upstream exception frame and
! returns. The exception gets the location of the macro.
#define FEXCEPT_RAISE_ERROR(UP_FRAME, ERROR) \
block;\
  call UP_FRAME%raise_error(ERROR, file=__FILE__, line=__LINE__);\
  return;\
end block

! Raises an existing exception (type(exception_t), allocatable, e.g. created via
! FEXCEPT_CREATE_EXCEPTION or caught via FEXCEPT_CATCH) in the upstream exception frame and returns
! if it is allocated. Otherwise execution continues normally. The exception keeps its own location
! (the location of the macro is used only if it has none). The exception is unallocated on exit.
#define FEXCEPT_RAISE_EXCEPTION(UP_FRAME, EXC) \
block;\
  call UP_FRAME%raise_exception(EXC, file=__FILE__, line=__LINE__);\
  if (UP_FRAME%has_exception()) return;\
end block

! Propagates the exception status of a downstream exception frame into the upstream exception
! frame and returns if there was an exception.
#define FEXCEPT_PROPAGATE(DOWN_FRAME, UP_FRAME) \
block;\
  call DOWN_FRAME%propagate(UP_FRAME, file=__FILE__, line=__LINE__);\
  if (UP_FRAME%has_exception()) return;\
end block

! Moves the exception (if any) of a downstream exception frame into an exception
! (type(exception_t), allocatable) for local handling.
#define FEXCEPT_CATCH(DOWN_FRAME, EXC) \
block;\
  call DOWN_FRAME%catch(EXC, file=__FILE__, line=__LINE__);\
end block

#endif
