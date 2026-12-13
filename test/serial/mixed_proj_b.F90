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
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, exception_t,&
      & general_error_t
  use proj_a, only : a_call_callback, a_missing_init, a_raise, a_raise_missing_init, a_sloppy
  implicit none (type, external)

  private
  public :: run_case

contains


  !> Runs a given test case
  subroutine run_case(up_frame, case)
    class(exception_frame_t), intent(inout) :: up_frame
    character(*), intent(in) :: case

    type(down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

    select case (case)

    case ("no_error")
      ! B calls A, no error
      call a_raise(down_frame, .false.)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("error_from_a")
      ! B calls A, A raises, B propagates
      call a_raise(down_frame, .true.)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("a_sloppy")
      ! A violates the rules internally (on its own frames): must not stop
      call a_sloppy(down_frame)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("error_from_callback")
      ! B -> A -> B (callback raising), A propagates
      call a_call_callback(down_frame, b_callback_raise, handle=.true.)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("callback_ignored_by_a")
      ! A ignores the exception of the callback (A's frame): must not stop, exception is lost
      call a_call_callback(down_frame, b_callback_raise, handle=.false.)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("fail_unhandled")
      ! B does not handle the frame passed to A: detected at scope exit (finalizer)
      call fail_unhandled(down_frame)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("fail_reuse")
      ! B passes its unhandled frame to A again: detected in A's FEXCEPT_INIT_UP_FRAME
      call a_raise(down_frame, .false.)
      call a_raise(down_frame, .false.)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("fail_a_missing_init")
      ! A misses FEXCEPT_INIT_UP_FRAME on B's frame: detected at B's propagation
      call a_missing_init(down_frame)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("fail_a_raise_missing_init")
      ! A raises into B's frame without FEXCEPT_INIT_UP_FRAME: detected at A's raise (B's frame)
      call a_raise_missing_init(down_frame)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("fail_callback_missing_init")
      ! B's callback misses FEXCEPT_INIT_UP_FRAME on A's frame: detected at B's propagation, as the
      ! propagation is carried out on B's (checked) downstream frame
      call a_call_callback(down_frame, b_callback_missing_init, handle=.true.)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case ("fail_callback_unhandled")
      ! B's callback (called from A) does not handle its own frame: detected at scope exit
      call a_call_callback(down_frame, b_callback_unhandled, handle=.true.)
      FEXCEPT_PROPAGATE(down_frame, up_frame)

    case default
      error stop "Unknown test case"

    end select

  end subroutine run_case


  !> Does not handle the frame passed to A
  subroutine fail_unhandled(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call a_raise(down_frame, .false.)
    ! Missing: handling of down_frame

  end subroutine fail_unhandled


  !> Callback raising an error
  subroutine b_callback_raise(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Error from B callback"))

  end subroutine b_callback_raise


  !> Callback missing FEXCEPT_INIT_UP_FRAME
  subroutine b_callback_missing_init(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame

    ! Missing: FEXCEPT_INIT_UP_FRAME(up_frame)
    call a_raise(down_frame, .false.)
    FEXCEPT_PROPAGATE(down_frame, up_frame)

  end subroutine b_callback_missing_init


  !> Callback not handling its own downstream frame
  subroutine b_callback_unhandled(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call a_raise(down_frame, .false.)
    ! Missing: handling of down_frame

  end subroutine b_callback_unhandled

end module proj_b


!> Runs the mixed-mode test case given as command line argument
program test_mixed
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, exception_t
  use proj_b, only : run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc

  call get_command_argument(1, case)

  frame_guard: block
    type(down_frame_t) :: down_frame
    call run_case(down_frame, trim(case))
    FEXCEPT_CATCH(down_frame, exc)
  end block frame_guard

  if (allocated(exc)) then
    write(*, "(4a)") "Exception: ", exc%error%as_string(), " @ ", exc%location%as_string()
  else
    write(*, "(a)") "No exception"
  end if

end program test_mixed
