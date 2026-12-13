! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_coarray.fpp"

!> Project A: always compiled in production mode (FEXCEPT_DEBUG=0), coarray routines
module coarray_proj_a
  use fexcept_coarray, only : coarray_down_frame_t => FEXCEPT_COARRAY_DOWN_FRAME_TYPE,&
      & coarray_exception_frame_t, exception_t, general_error_t
  implicit none (type, external)

  private
  public :: a_raise_on_image1, a_missing_init, a_sloppy

contains


  !> Raises an error on image 1 (of the current team) on request
  subroutine a_raise_on_image1(up_frame, raise)
    class(coarray_exception_frame_t), intent(inout) :: up_frame
    logical, intent(in) :: raise

    type(exception_t), allocatable :: exc

    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)
    if (raise .and. this_image() == 1) then
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Error from A"))
    end if
    FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine a_raise_on_image1


  !> Bug in A: missing FEXCEPT_COARRAY_INIT_UP_FRAME
  subroutine a_missing_init(up_frame)
    class(coarray_exception_frame_t), intent(inout) :: up_frame

  end subroutine a_missing_init


  !> Bug in A: ignores exceptions of called routines and reuses an unhandled frame
  subroutine a_sloppy(up_frame)
    class(coarray_exception_frame_t), intent(inout) :: up_frame

    type(coarray_down_frame_t) :: down_frame

    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)
    call a_raise_on_image1(down_frame, .true.)
    ! Missing: handling of down_frame, reusing the unhandled frame
    call a_raise_on_image1(down_frame, .false.)
    ! Missing: handling of down_frame, frame goes out of scope

  end subroutine a_sloppy

end module coarray_proj_a
