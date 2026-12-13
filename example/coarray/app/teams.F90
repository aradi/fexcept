! Licensed under the BSD Zero Clause License
! May be freely copied, modified and used without attribution.
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: 0BSD

#include "fexcept_coarray.fpp"

!> Demonstrates coarray exceptions with teams.
!!
!! The images are split into two teams, each working in its own CHANGE TEAM construct. An error
!! raised on some images of team 1 is synchronized within the team first (all images of team 1
!! return). When propagating after the CHANGE TEAM construct, the error status is synchronized over
!! the parent team, so that the images of team 2 (which did not have any error) return as well.
!!
!! Note: the macros which may return (FEXCEPT_COARRAY_SYNC_*, FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL)
!! must not be used within a CHANGE TEAM construct, as returning from it is not allowed.
!!
!! Run it with at least 2 images. With 3 or more images, team 1 also contains images without an
!! error, which obtain a placeholder already within the team.
!!
program example_coarray_teams
  use iso_fortran_env, only : INITIAL_TEAM, team_type
  use fexcept_coarray, only : coarray_down_frame_t => FEXCEPT_COARRAY_DOWN_FRAME_TYPE,&
      & coarray_exception_frame_t, error_t, exception_t, general_error_t
  implicit none (type, external)

  !> Number of teams to create
  integer, parameter :: nteams = 2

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


  !> The main routine, working in the initial team
  subroutine main(up_frame)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(coarray_exception_frame_t), intent(inout) :: up_frame

    ! Exception frame to be passed downstream (to the routines called from here)
    type(coarray_down_frame_t) :: down_frame

    type(team_type) :: team
    integer :: iteam, first

    ! Associates the frame with the current (initial) team
    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)

    ! Split the images into teams of consecutive images, keeping their order within the team
    iteam = (this_image() - 1) * nteams / num_images() + 1
    ! First image of this team
    first = ((iteam - 1) * num_images() + nteams - 1) / nteams + 1
    form team (iteam, team, new_index=this_image() - first + 1)

    change team (team)
      call write_image_message("Working in team " // str(team_number()))
      ! Only team 1 raises an error, team 2 finishes its work without any error
      call team_main(down_frame, raise=(team_number() == 1))
      ! No propagation (return) allowed here, the frame is propagated after END TEAM
    end team

    ! Downstream (down_frame) and upstream (up_frame) exception frames belong to different teams:
    ! the error status is synchronized over the initial team (the team of up_frame) here.
    ! Images of team 2, which have had no exception so far, obtain a placeholder exception.
    FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    call write_image_message("You should not see this, as team 1 raised an error")

  end subroutine main


  !> Team-level routine, called within the CHANGE TEAM construct
  subroutine team_main(up_frame, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(coarray_exception_frame_t), intent(inout) :: up_frame

    !> Whether an error should be raised on some images of the team
    logical, intent(in) :: raise

    ! Exception frame to be passed downstream (to the routines called from here)
    type(coarray_down_frame_t) :: down_frame

    ! Associates the frame with the current team (the team the routine was called in)
    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)

    call routine_with_exception(down_frame, raise=.false.)
    ! Same team in up_frame and down_frame: no communication will actually happen
    FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    call routine_with_exception(down_frame, raise=raise)
    ! Same team in up_frame and down_frame: no communication will actually happen
    FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)

    call write_image_message("Team " // str(team_number()) // " finished without error")

  end subroutine team_main


  !> A routine that raises an error on the odd images of the team on request
  subroutine routine_with_exception(up_frame, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(coarray_exception_frame_t), intent(inout) :: up_frame

    !> Whether the routine should raise an error
    logical, intent(in) :: raise

    ! Image-local exception (unallocated if there is none)
    type(exception_t), allocatable :: exc

    character(:), allocatable :: message

    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)

    if (raise .and. modulo(this_image(), 2) == 1) then
      ! Executed on some images of the team only: keep the error, do not return here
      message = "Error on image " // str(this_image()) // " of team " // str(team_number())
      call write_image_message("Creating error")
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message=message))
    end if

    ! Executed on all images of the team: synchronize within the team and return if necessary
    FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine routine_with_exception


  !> Writes a message prefixed with the image index (in the initial team) and a message counter
  subroutine write_image_message(msg)

    !> Message to write
    character(*), intent(in) :: msg

    type(team_type) :: init_team
    ! Add a counter to each message so that sorting shows them in the correct order
    integer, save :: counter = 0

    counter = counter + 1
    init_team = get_team(INITIAL_TEAM)
    write(*, "(i2.2, a, i3.3, 2a)") this_image(init_team), ".", counter, "| ", msg

  end subroutine write_image_message


  !> Converts an integer to a string
  pure function str(val) result(res)

    !> Integer to convert
    integer, intent(in) :: val

    !> String representation of the integer
    character(:), allocatable :: res

    character(range(val) + 2) :: buffer

    write(buffer, "(i0)") val
    res = trim(buffer)

  end function str

end program example_coarray_teams
