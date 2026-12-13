! Licensed under the BSD Zero Clause License
! May be freely copied, modified and used without attribution.
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: 0BSD

#include "fexcept_coarray.fpp"

!> Demonstrates the basic usage of coarray exceptions
!!
!! The odd images raise an exception, the even ones obtain automatically a placeholder. Run it with
!! at least 2 images.
!!
program example_coarray_simple
  use fexcept_coarray, only : coarray_down_frame_t => FEXCEPT_COARRAY_DOWN_FRAME_TYPE,&
      & coarray_exception_frame_t, error_t, exception_t, general_error_t
  implicit none (type, external)

  type(exception_t), allocatable :: exc

  ! The block construct ensures that the exception frame goes out of scope before the program
  ! finishes. This makes sure that you get an error (in DEBUG mode) if the frame was not checked for
  ! an exception. The error occurs independently of whether the frame actually contained
  ! an exception or not.
  frame_guard: block
    type(coarray_down_frame_t) :: down_frame
    call main(down_frame)
    FEXCEPT_COARRAY_CATCH(down_frame, exc)
  end block frame_guard

  if (allocated(exc)) then
    call write_image_message("Exception occurred: ")
    call write_image_message("Message: " // exc%error%as_string())
    call write_image_message("Location: " // exc%location%as_string())
    stop 1, quiet=.true.
  end if

contains


  !> The main routine
  subroutine main(up_frame)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(coarray_exception_frame_t), intent(inout) :: up_frame

    ! Exception frame to be passed downstream (to the routines called from here)
    type(coarray_down_frame_t) :: down_frame

    ! The upstream exception frame must be initialized as the first statement of the routine. It is
    ! associated with the current team (here the initial team containing all images).
    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)

    call write_image_message(&
        & "Calling a routine which might raise an exception, but actually will not")
    call routine_with_exception(down_frame, raise=.false.)
    FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    call write_image_message(&
        & "Calling the same routine with the exception actually being raised on some images")
    call routine_with_exception(down_frame, raise=.true.)
    FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    call write_image_message(&
        & "You should not see this, as the raised exception has already been propagated")

  end subroutine main


  !> A routine that raises an exception on request
  subroutine routine_with_exception(up_frame, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(coarray_exception_frame_t), intent(inout) :: up_frame

    !> Whether the routine should raise an exception
    logical, intent(in) :: raise

    ! Image-local exception (unallocated if there is none)
    type(exception_t), allocatable :: exc

    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)

    if (raise .and. modulo(this_image(), 2) == 1) then
      ! No synchronization possible here, as this branch is not executed on all images.
      ! The exception is kept locally and synchronized at the next opportunity. Do not return before
      ! the synchronization, as the exception would be lost.
      call write_image_message("Creating exception")
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Exception raised for demonstration"))
    else
      call write_image_message("No error on this image")
    end if

    ! This line is executed by all images: synchronize and raise if an error occurred (an exc
    ! instance was allocated) on any of them.
    call write_image_message("Before raising")
    FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, exc)
    call write_image_message("After raising (only seen if no image raised an error)")

  end subroutine routine_with_exception


  !> Writes a message prefixed with the image index (in the initial team) and a message counter
  subroutine write_image_message(msg)

    !> Message to write
    character(*), intent(in) :: msg

    ! Add a counter to each message so that sorting shows them in the correct order
    integer, save :: counter = 0

    counter = counter + 1
    write(*, "(i2.2, a, i3.3, 2a)") this_image(), ".", counter, "| ", msg

  end subroutine write_image_message

end program example_coarray_simple
