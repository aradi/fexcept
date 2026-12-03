! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept.fpp"

!> Project A: always compiled in production mode (FEXCEPT_DEBUG=0)
!!
!! Contains correct routines, a routine with a missing FEXCEPT_INIT_FRAME and a routine violating
!! the catch-or-propagate rule internally. The latter must never stop the program, as production
!! code never aborts on its own, even if it is called from debug code.
!!
module proj_a
  use fexcept, only : exception_t, exception_frame_t, general_error_t,&
      & down_frame_t => FEXCEPT_FRAME_TYPE
  implicit none (type, external)

  private
  public :: a_raise, a_missing_init, a_raise_missing_init, a_sloppy, a_call_callback, callback_i


  abstract interface
    !> Callback called by project A (can be implemented in either mode)
    subroutine callback_i(excf)
      import :: exception_frame_t
      class(exception_frame_t), intent(inout) :: excf
    end subroutine callback_i
  end interface

contains


  !> Raises an error on request
  subroutine a_raise(excf, raise)
    class(exception_frame_t), intent(inout) :: excf
    logical, intent(in) :: raise

    FEXCEPT_INIT_FRAME(excf)
    if (raise) then
      FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Error from A"))
    end if

  end subroutine a_raise


  !> Bug in A: missing FEXCEPT_INIT_FRAME
  subroutine a_missing_init(excf)
    class(exception_frame_t), intent(inout) :: excf

  end subroutine a_missing_init


  !> Bug in A: missing FEXCEPT_INIT_FRAME before raising
  subroutine a_raise_missing_init(excf)
    class(exception_frame_t), intent(inout) :: excf

    FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Error from A without init"))

  end subroutine a_raise_missing_init


  !> Bug in A: ignores exceptions of called routines and reuses an unhandled frame
  subroutine a_sloppy(excf)
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)
    call a_raise(excf_down, .true.)
    ! Missing: handling of excf_down, reusing the unhandled frame
    call a_raise(excf_down, .false.)
    ! Missing: handling of excf_down, frame goes out of scope

  end subroutine a_sloppy


  !> Calls a callback and propagates its exception or (bug in A) ignores it
  subroutine a_call_callback(excf, callback, handle)
    class(exception_frame_t), intent(inout) :: excf
    procedure(callback_i) :: callback
    logical, intent(in) :: handle

    type(down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)
    call callback(excf_down)
    if (handle) then
      FEXCEPT_PROPAGATE(excf_down, excf)
    end if

  end subroutine a_call_callback

end module proj_a
