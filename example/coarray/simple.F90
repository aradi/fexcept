! Licensed under the BSD Zero Clause License:
! may be freely copied, modified and used without attribution.
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: 0BSD

#include "fexcept_coarray.fpp"

!> Demonstrates the basic usage of coarray exceptions
!!
!! The odd images raise an exception, the even ones obtain a placeholder. Run it with at least 2
!! images (e.g. GFORTRAN_NUM_IMAGES=2 for gfortran, FOR_COARRAY_NUM_IMAGES=2 for ifx).
!!
program example_coarray_simple
  use fexcept_coarray, only : exception_t, error_t, general_error_t, coarray_exception_frame_t,&
      & coarray_down_frame_t => FEXCEPT_COARRAY_FRAME_TYPE
  implicit none (type, external)

  type(exception_t), allocatable :: exc
  character(1024) :: buffer

  ! The block construct ensures that the exception frame goes out of scope before the program
  ! finishes. This makes sure that you get an error (in DEBUG mode) if the frame was not checked for
  ! an exception. The error occurs independently of whether the frame actually contained
  ! an exception or not.
  guard: block
    type(coarray_down_frame_t) :: excf_down
    call main(excf_down)
    FEXCEPT_COARRAY_CATCH(excf_down, exc)
  end block guard

  if (allocated(exc)) then
    call write_image_message("Exception occurred: ")
    call write_image_message("Message: " // exc%error%as_string())
    write(buffer, "(2a)") "Location: ", exc%location%as_string()
    call write_image_message(trim(buffer))
  end if

  if (allocated(exc)) stop 1, quiet=.true.

contains


  !> The main routine
  subroutine main(excf)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(coarray_exception_frame_t), intent(inout) :: excf

    ! Exception frame to be passed downstream (to the routines called from here)
    type(coarray_down_frame_t) :: excf_down

    ! The upstream exception frame must be initialized as the first statement of the routine. It is
    ! associated with the current team (here the initial team containing all images).
    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call write_image_message(&
        & "Calling a routine which might raise an exception, but actually will not")
    call routine_with_exception(excf_down, raise=.false.)
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

    call write_image_message(&
        & "Calling the same routine with the exception actually being raised on some images")
    call routine_with_exception(excf_down, raise=.true.)
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

    call write_image_message(&
        & "You should not see this, as the raised exception has already been propagated")

  end subroutine main


  !> A routine that raises an exception on request
  subroutine routine_with_exception(excf, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(coarray_exception_frame_t), intent(inout) :: excf

    !> Whether the routine should raise an exception
    logical, intent(in) :: raise

    ! Image-local exception (unallocated if there is none)
    type(exception_t), allocatable :: exc

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    if (raise .and. modulo(this_image(), 2) == 1) then
      ! No synchronization possible here, as this branch is not executed on all images.
      ! The exception is kept locally and synchronized at the next opportunity. Do not return before
      ! the synchronization, as the exception would be lost.
      call write_image_message("Creating exception")
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="Exception raised for demonstration"))
    else
      call write_image_message("No error on this image")
    end if

    ! This line is executed by all images: synchronize and raise if an error occurred (an exc
    ! instance was allocated) on any of them.
    call write_image_message("Before raising")
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)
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
