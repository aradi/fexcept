! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_coarray.fpp"

!> Project A: always compiled in production mode (FEXCEPT_DEBUG=0), coarray routines
module coarray_proj_a
  use fexcept_coarray, only : caf_down_frame_t => FEXCEPT_CAF_FRAME_TYPE, caf_exception_frame_t,&
      & exception_t, general_error_t
  implicit none (type, external)

  private
  public :: a_raise_on_image1, a_missing_init, a_sloppy

contains


  !> Raises an error on image 1 (of the current team) on request
  subroutine a_raise_on_image1(excf, raise)
    class(caf_exception_frame_t), intent(inout) :: excf
    logical, intent(in) :: raise

    type(exception_t), allocatable :: exc

    FEXCEPT_CAF_INIT_FRAME(excf)
    if (raise .and. this_image() == 1) then
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="Error from A"))
    end if
    FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)

  end subroutine a_raise_on_image1


  !> Bug in A: missing FEXCEPT_CAF_INIT_FRAME
  subroutine a_missing_init(excf)
    class(caf_exception_frame_t), intent(inout) :: excf

  end subroutine a_missing_init


  !> Bug in A: ignores exceptions of called routines and reuses an unhandled frame
  subroutine a_sloppy(excf)
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down

    FEXCEPT_CAF_INIT_FRAME(excf)
    call a_raise_on_image1(excf_down, .true.)
    ! Missing: handling of excf_down, reusing the unhandled frame
    call a_raise_on_image1(excf_down, .false.)
    ! Missing: handling of excf_down, frame goes out of scope

  end subroutine a_sloppy

end module coarray_proj_a
