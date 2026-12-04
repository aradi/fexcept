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
  use fexcept_coarray, only : coarray_exception_frame_t,&
      & coarray_down_frame_t => FEXCEPT_COARRAY_FRAME_TYPE
  use coarray_proj_a, only : a_raise_on_image1, a_missing_init, a_sloppy
  implicit none (type, external)

  private
  public :: run_case

contains


  !> Runs a given test case
  subroutine run_case(excf, case)
    class(coarray_exception_frame_t), intent(inout) :: excf
    character(*), intent(in) :: case

    type(coarray_down_frame_t) :: excf_down

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    select case (case)

    case ("no_error")
      call a_raise_on_image1(excf_down, .false.)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

    case ("error_from_a")
      ! B calls A, A raises on image 1, B propagates
      call a_raise_on_image1(excf_down, .true.)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

    case ("a_sloppy")
      ! A violates the rules internally (on its own frames): must not stop
      call a_sloppy(excf_down)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

    case ("fail_reuse")
      ! B passes its unhandled frame to A again: detected in A's FEXCEPT_COARRAY_INIT_FRAME
      call a_raise_on_image1(excf_down, .false.)
      call a_raise_on_image1(excf_down, .false.)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

    case ("fail_a_missing_init")
      ! A misses FEXCEPT_COARRAY_INIT_FRAME on B's frame: detected at B's propagation
      call a_missing_init(excf_down)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

    case default
      error stop "Unknown test case"

    end select

  end subroutine run_case

end module coarray_proj_b


!> Runs the mixed-mode coarray test case given as command line argument
program test_coarray_mixed
  use fexcept_coarray, only : exception_t, coarray_down_frame_t => FEXCEPT_COARRAY_FRAME_TYPE
  use coarray_proj_b, only : run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc

  call get_command_argument(1, case)

  guard: block
    type(coarray_down_frame_t) :: excf_down
    call run_case(excf_down, trim(case))
    FEXCEPT_COARRAY_CATCH(excf_down, exc)
  end block guard

  if (this_image() == 1) then
    if (allocated(exc)) then
      write(*, "(4a)") "Exception: ", exc%error%as_string(), " @ ", exc%location%as_string()
    else
      write(*, "(a)") "No exception"
    end if
  end if

end program test_coarray_mixed
