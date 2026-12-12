! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept.fpp"

!> Project B: compiled in debug mode (FEXCEPT_DEBUG=1), using project A (production mode)
!!
!! Usage: test_serial_mixed <case>
!!
!! Positive cases print the exception arriving at the top level (or "No exception"), negative
!! cases (prefixed with "fail_") contain a misuse in B (or a bug of A affecting B's frames) which
!! must be detected via ERROR STOP.
!!
module proj_b
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, exception_t,&
      & general_error_t
  use proj_a, only : a_call_callback, a_missing_init, a_raise, a_raise_missing_init, a_sloppy
  implicit none (type, external)

  private
  public :: run_case

contains


  !> Runs a given test case
  subroutine run_case(excf, case)
    class(exception_frame_t), intent(inout) :: excf
    character(*), intent(in) :: case

    type(down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)

    select case (case)

    case ("no_error")
      ! B calls A, no error
      call a_raise(excf_down, .false.)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("error_from_a")
      ! B calls A, A raises, B propagates
      call a_raise(excf_down, .true.)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("a_sloppy")
      ! A violates the rules internally (on its own frames): must not stop
      call a_sloppy(excf_down)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("error_from_callback")
      ! B -> A -> B (callback raising), A propagates
      call a_call_callback(excf_down, b_callback_raise, handle=.true.)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("callback_ignored_by_a")
      ! A ignores the exception of the callback (A's frame): must not stop, exception is lost
      call a_call_callback(excf_down, b_callback_raise, handle=.false.)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("fail_unhandled")
      ! B does not handle the frame passed to A: detected at scope exit (finalizer)
      call fail_unhandled(excf_down)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("fail_reuse")
      ! B passes its unhandled frame to A again: detected in A's FEXCEPT_INIT_FRAME
      call a_raise(excf_down, .false.)
      call a_raise(excf_down, .false.)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("fail_a_missing_init")
      ! A misses FEXCEPT_INIT_FRAME on B's frame: detected at B's propagation
      call a_missing_init(excf_down)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("fail_a_raise_missing_init")
      ! A raises into B's frame without FEXCEPT_INIT_FRAME: detected at A's raise (B's frame)
      call a_raise_missing_init(excf_down)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("fail_callback_missing_init")
      ! B's callback misses FEXCEPT_INIT_FRAME on A's frame: detected at B's propagation, as the
      ! propagation is carried out on B's (checked) downstream frame
      call a_call_callback(excf_down, b_callback_missing_init, handle=.true.)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case ("fail_callback_unhandled")
      ! B's callback (called from A) does not handle its own frame: detected at scope exit
      call a_call_callback(excf_down, b_callback_unhandled, handle=.true.)
      FEXCEPT_PROPAGATE(excf_down, excf)

    case default
      error stop "Unknown test case"

    end select

  end subroutine run_case


  !> Does not handle the frame passed to A
  subroutine fail_unhandled(excf)
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)
    call a_raise(excf_down, .false.)
    ! Missing: handling of excf_down

  end subroutine fail_unhandled


  !> Callback raising an error
  subroutine b_callback_raise(excf)
    class(exception_frame_t), intent(inout) :: excf

    FEXCEPT_INIT_FRAME(excf)
    FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Error from B callback"))

  end subroutine b_callback_raise


  !> Callback missing FEXCEPT_INIT_FRAME
  subroutine b_callback_missing_init(excf)
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    ! Missing: FEXCEPT_INIT_FRAME(excf)
    call a_raise(excf_down, .false.)
    FEXCEPT_PROPAGATE(excf_down, excf)

  end subroutine b_callback_missing_init


  !> Callback not handling its own downstream frame
  subroutine b_callback_unhandled(excf)
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)
    call a_raise(excf_down, .false.)
    ! Missing: handling of excf_down

  end subroutine b_callback_unhandled

end module proj_b


!> Runs the mixed-mode test case given as command line argument
program test_mixed
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, exception_t
  use proj_b, only : run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc

  call get_command_argument(1, case)

  excf_guard: block
    type(down_frame_t) :: excf_down
    call run_case(excf_down, trim(case))
    FEXCEPT_CATCH(excf_down, exc)
  end block excf_guard

  if (allocated(exc)) then
    write(*, "(4a)") "Exception: ", exc%error%as_string(), " @ ", exc%location%as_string()
  else
    write(*, "(a)") "No exception"
  end if

end program test_mixed
