! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_coarray.fpp"

!> Project B: compiled in debug mode (FEXCEPT_DEBUG=1), using coarray routines of project A
!! (production mode)
!!
!! Usage: test_coarray_mixed <case>
!!
!! Positive cases print the exception arriving at the top level on image 1 (or "No exception"),
!! negative cases (prefixed with "fail_") must be detected via ERROR STOP.
!!
module coarray_proj_b
  use fexcept_coarray, only : coarray_down_frame_t => FEXCEPT_COARRAY_DOWN_FRAME_TYPE,&
      & coarray_exception_frame_t
  use coarray_proj_a, only : a_missing_init, a_raise_on_image1, a_sloppy
  implicit none (type, external)

  private
  public :: run_case

contains


  !> Runs a given test case
  subroutine run_case(up_frame, case)
    class(coarray_exception_frame_t), intent(inout) :: up_frame
    character(*), intent(in) :: case

    type(coarray_down_frame_t) :: down_frame

    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)

    select case (case)

    case ("no_error")
      call a_raise_on_image1(down_frame, .false.)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    case ("error_from_a")
      ! B calls A, A raises on image 1, B propagates
      call a_raise_on_image1(down_frame, .true.)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    case ("a_sloppy")
      ! A violates the rules internally (on its own frames): must not stop
      call a_sloppy(down_frame)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    case ("fail_reuse")
      ! B passes its unhandled frame to A again: detected in A's FEXCEPT_COARRAY_INIT_UP_FRAME
      call a_raise_on_image1(down_frame, .false.)
      call a_raise_on_image1(down_frame, .false.)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    case ("fail_a_missing_init")
      ! A misses FEXCEPT_COARRAY_INIT_UP_FRAME on B's frame: detected at B's propagation
      call a_missing_init(down_frame)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    case default
      error stop "Unknown test case"

    end select

  end subroutine run_case

end module coarray_proj_b


!> Runs the mixed-mode coarray test case given as command line argument
program test_coarray_mixed
  use fexcept_coarray, only : coarray_down_frame_t => FEXCEPT_COARRAY_DOWN_FRAME_TYPE, exception_t
  use coarray_proj_b, only : run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc

  call get_command_argument(1, case)

  frame_guard: block
    type(coarray_down_frame_t) :: down_frame
    call run_case(down_frame, trim(case))
    FEXCEPT_COARRAY_CATCH(down_frame, exc)
  end block frame_guard

  if (this_image() == 1) then
    if (allocated(exc)) then
      write(*, "(4a)") "Exception: ", exc%error%as_string(), " @ ", exc%location%as_string()
    else
      write(*, "(a)") "No exception"
    end if
  end if

end program test_coarray_mixed
