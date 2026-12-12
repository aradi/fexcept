! Licensed under the BSD Zero Clause License
! May be freely copied, modified and used without attribution.
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: 0BSD

#include "fexcept.fpp"

!> Demonstrates the basic exception usage in a serial program
program example_serial_simple
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, exception_t,&
      & general_error_t
  implicit none (type, external)

  type(exception_t), allocatable :: exc

  ! The block construct ensures that the exception frame goes out of scope before the program
  ! finishes. This makes sure that you get an error (in DEBUG mode) if the frame was not checked for
  ! an exception. The error occurs independently of whether the frame actually contained
  ! an exception or not.
  excf_guard: block
    type(down_frame_t) :: excf_down
    call main(excf_down)
    FEXCEPT_CATCH(excf_down, exc)
  end block excf_guard

  ! Check whether an exception occurred or not
  if (allocated(exc)) then
    write(*, "(a)") "Exception occurred: "
    write(*, "(2a)") "Message: ", exc%error%as_string()
    write(*, "(2a)") "Location: ", exc%location%as_string()
    stop 1, quiet=.true.
  end if

contains


  !> The main routine
  subroutine main(excf)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(exception_frame_t), intent(inout) :: excf

    ! Exception frame to be passed downstream (to the routines called from here)
    type(down_frame_t) :: excf_down

    ! The upstream exception frame must be initialized as the first statement of the routine
    FEXCEPT_INIT_FRAME(excf)

    write(*, "(a)") "Calling a routine which might raise an exception, but actually will not"
    call routine_with_exception(excf_down, raise=.false.)
    FEXCEPT_PROPAGATE(excf_down, excf)

    write(*, "(a)") "Calling the same routine with the exception actually being raised"
    call routine_with_exception(excf_down, raise=.true.)
    FEXCEPT_PROPAGATE(excf_down, excf)

    write(*, "(a)") "You should not see this, as the raised exception has already been propagated"

  end subroutine main


  !> A routine that raises an exception on request
  subroutine routine_with_exception(excf, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(exception_frame_t), intent(inout) :: excf

    !> Whether the routine should raise an exception
    logical, intent(in) :: raise

    FEXCEPT_INIT_FRAME(excf)

    if (raise) then
      write(*, "(a)") "Before raising"
      FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Exception raised for demonstration"))
      write(*, "(a)") "After raising (you should not see it)"
    else
      write(*, "(a)") "Not raising an exception this time"
    end if

  end subroutine routine_with_exception

end program example_serial_simple
