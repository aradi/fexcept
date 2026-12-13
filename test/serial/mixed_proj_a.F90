! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept.fpp"

!> Project A: always compiled in production mode (FEXCEPT_DEBUG=0)
!!
!! Contains correct routines, a routine with a missing FEXCEPT_INIT_UP_FRAME and a routine violating
!! the catch-or-propagate rule internally. The latter must never stop the program, as production
!! code never aborts on its own, even if it is called from debug code.
!!
module proj_a
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, exception_t,&
      & general_error_t
  implicit none (type, external)

  private
  public :: a_raise, a_missing_init, a_raise_missing_init, a_sloppy, a_call_callback, callback_i


  abstract interface
    !> Callback called by project A (can be implemented in either mode)
    subroutine callback_i(up_frame)
      import :: exception_frame_t
      class(exception_frame_t), intent(inout) :: up_frame
    end subroutine callback_i
  end interface

contains


  !> Raises an error on request
  subroutine a_raise(up_frame, raise)
    class(exception_frame_t), intent(inout) :: up_frame
    logical, intent(in) :: raise

    FEXCEPT_INIT_UP_FRAME(up_frame)
    if (raise) then
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Error from A"))
    end if

  end subroutine a_raise


  !> Bug in A: missing FEXCEPT_INIT_UP_FRAME
  subroutine a_missing_init(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

  end subroutine a_missing_init


  !> Bug in A: missing FEXCEPT_INIT_UP_FRAME before raising
  subroutine a_raise_missing_init(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Error from A without init"))

  end subroutine a_raise_missing_init


  !> Bug in A: ignores exceptions of called routines and reuses an unhandled frame
  subroutine a_sloppy(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call a_raise(down_frame, .true.)
    ! Missing: handling of down_frame, reusing the unhandled frame
    call a_raise(down_frame, .false.)
    ! Missing: handling of down_frame, frame goes out of scope

  end subroutine a_sloppy


  !> Calls a callback and propagates its exception or (bug in A) ignores it
  subroutine a_call_callback(up_frame, callback, handle)
    class(exception_frame_t), intent(inout) :: up_frame
    procedure(callback_i) :: callback
    logical, intent(in) :: handle

    type(down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call callback(down_frame)
    if (handle) then
      FEXCEPT_PROPAGATE(down_frame, up_frame)
    end if

  end subroutine a_call_callback

end module proj_a
