! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept.fpp"

!> Misuses of serial exception frames that must be rejected at compile time.
!!
!! Exactly one of the FAIL_* macros must be defined. Except FAIL_NONE (correct usage), every case
!! mixes up the unconditional FEXCEPT_RAISE_ERROR macro, which takes an error, and the
!! conditional FEXCEPT_RAISE_EXCEPTION macro, which takes an allocatable exception, and must
!! therefore not compile.
!!
module compile_fail
  use fexcept, only : error_t, exception_frame_t, exception_t, general_error_t
  implicit none (type, external)

contains


  !> Contains the (mis)use selected by the FAIL_* macro
  subroutine misuse(up_frame, raise)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    !> Whether an error should be raised (correct usage only)
    logical, intent(in) :: raise

    type(exception_t), allocatable :: exc

    FEXCEPT_INIT_UP_FRAME(up_frame)

#if defined(FAIL_NONE)
    ! Correct usage, must compile (guards against the other cases failing for unrelated reasons)
    FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Created exception"))
    FEXCEPT_RAISE_EXCEPTION(up_frame, exc)
    if (raise) then
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Raised error"))
    end if
#elif defined(FAIL_RAISE_ERROR_WITH_EXCEPTION)
    ! Trying to raise from an error but passing an exception
    FEXCEPT_RAISE_ERROR(up_frame, exc)
#elif defined(FAIL_RAISE_EXCEPTION_WITH_ERROR)
    ! Trying to raise from an exception, but passing an error
    FEXCEPT_RAISE_EXCEPTION(up_frame, general_error_t(message="Raised error"))
#elif defined(FAIL_RAISE_EXCEPTION_NONALLOC)
    ! Trying to raise from an exception instance without the allocatable attribute.
    block
      type(exception_t) :: nonalloc_exc
      FEXCEPT_RAISE_EXCEPTION(up_frame, nonalloc_exc)
    end block
#else
#error "No FAIL_* case defined"
#endif

  end subroutine misuse

end module compile_fail
