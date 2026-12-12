! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_coarray.fpp"

!> Test cases for the coarray exception frames
!!
!! Usage: test_coarray_cases <case>
!!
!! Positive cases verify the kind of the exception on each image (own exception on the raising
!! images, peer_request_t on all others) at the top level and print "All images passed" if it is as
!! expected on all images. Negative cases (prefixed with "fail_") contain a misuse that must be
!! detected in debug mode, independent of whether an error was raised or not.
!!
!! Teams are formed with explicit image indices (NEW_INDEX), so that the image indices within the
!! teams are well defined. Image i of the initial team corresponds to rank i - 1 of the MPI tests.
!!
module coarray_cases
  use iso_fortran_env, only : team_type
  use fexcept_coarray, only : caf_down_frame_t => FEXCEPT_CAF_FRAME_TYPE, caf_exception_frame_t,&
      & down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, exception_t, general_error_t,&
      & peer_request_t, propagation_info_t, stop_request_t
  implicit none (type, external)

  private
  public :: expectation_t, run_case

  !> Kinds of the exception status on an image (as determined by exc_kind())
  type :: kind_enum_t_
    !> No exception
    integer :: none = 0
    !> Placeholder due to an exception on a peer (peer_request_t)
    integer :: peer = 1
    !> Stop request (stop_request_t)
    integer :: stop = 2
    !> Any other error
    integer :: error = 3
  end type kind_enum_t_

  !> Enumeration of the exception status kinds
  type(kind_enum_t_), parameter :: kinds = kind_enum_t_()

  !> Image (in the initial team) raising the error in the test cases
  integer, parameter :: raising_image = 1

  !> Number of the team containing the raising image, if the images are distributed over two teams
  !! by form_round_robin_teams()
  integer, parameter :: raising_team = modulo(raising_image - 1, 2) + 1

  !> Image index of the raising image within raising_team
  integer, parameter :: raising_team_image = (raising_image - 1) / 2 + 1

  !> Expected result of a test case on the actual image
  type :: expectation_t

    !> Expected kind of the exception status (component of kinds)
    integer :: kind = kinds%none

    !> Expected number of recorded propagation steps (negative: not checked)
    integer :: nsteps = -1

  contains

    !> Checks the caught exception and reports any mismatch
    procedure :: check => check_expectation

  end type expectation_t

contains


  !-------------------------------------------------------------------------------------------------
  ! Test driver
  !-------------------------------------------------------------------------------------------------


  !> Runs a given test case, returns the result expected on the actual image
  subroutine run_case(excf, case, expected)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    !> Name of the test case to run
    character(*), intent(in) :: case

    !> Result expected on the actual image (default: no exception)
    type(expectation_t), intent(out) :: expected

    type(caf_down_frame_t) :: excf_down
    integer :: image

    FEXCEPT_CAF_INIT_FRAME(excf)

    image = this_image()

    select case (case)

    case ("no_error")
      call raise_on_image(excf_down, -1)

    case ("single_level")
      expected%kind = raised_kind(error_image=raising_image)
      call raise_on_image(excf_down, raising_image)

    case ("double_create")
      ! Two exceptions created before synchronization: the first one must be kept
      expected%kind = raised_kind(error_image=raising_image)
      call double_create(excf_down)

    case ("two_sync_points")
      ! Error after a first (error-free) synchronization point
      expected%kind = raised_kind(error_image=raising_image)
      call two_sync_points(excf_down)

    case ("pass_through")
      ! Error passed up through multiple levels in the same team
      expected%kind = raised_kind(error_image=raising_image)
      call pass_through(excf_down, 3)

    case ("full_sub_team")
      ! Downstream routine works in a sub-team containing all images (no communication needed)
      expected%kind = raised_kind(error_image=raising_image)
      call full_sub_team(excf_down)

    case ("sub_team")
      ! Error only in one sub-team: it must be propagated to all images of the parent team
      expected%kind = raised_kind(error_image=raising_image)
      call sub_team(excf_down)

    case ("nested_teams")
      ! Error in a sub-team of a sub-team: it must be propagated through both levels
      expected%kind = raised_kind(error_image=raising_image)
      call nested_teams(excf_down)

    case ("stop_request")
      ! Stop request on one image: all others must obtain a placeholder
      expected%kind = raised_kind(stop_image=raising_image)
      call raise_on_image(excf_down, raising_image, stop=.true.)

    case ("stop_sub_team")
      ! Stop request only in one sub-team: it must be propagated to all images of the parent team
      expected%kind = raised_kind(stop_image=raising_image)
      call sub_team(excf_down, stop=.true.)

    case ("stop_and_error")
      ! Error and stop request in different teams: each image must keep its own exception
      expected%kind = raised_kind(error_image=raising_image, stop_image=raising_image + 1)
      call stop_and_error(excf_down)

    case ("catch_and_reraise")
      ! As stop_and_error, but caught and re-raised, as an error is present on some image
      expected%kind = raised_kind(error_image=raising_image, stop_image=raising_image + 1)
      call catch_and_reraise(excf_down)

    case ("catch_in_team")
      ! Exception caught within the CHANGE TEAM construct and re-raised after it
      expected%kind = raised_kind(error_image=raising_image)
      call catch_in_team(excf_down)

    case ("serial_callee")
      ! Error raised in a serial routine on one image only
      expected%kind = raised_kind(error_image=raising_image)
      call serial_callee(excf_down)

    case ("serial_callee_some_images")
      ! Serial routine raising an error, called on some images only
      expected%kind = raised_kind(error_image=raising_image)
      call serial_callee_some_images(excf_down)

    case ("serial_round_trip")
      ! Error in a sub-team, passed through a serial routine to the parent team
      expected%kind = raised_kind(error_image=raising_image)
      ! Propagation steps are recorded by checked frames only
#if FEXCEPT_DEBUG
      if (image == raising_image) then
        ! Sync raise, propagation to serial, propagation from serial and final propagation
        expected%nsteps = 4
      else if (modulo(image - 1, 2) + 1 == raising_team) then
        ! Placeholder created at the sync raise in the sub-team
        expected%nsteps = 3
      else
        ! Placeholder created at the propagation from serial
        expected%nsteps = 1
      end if
#else
      expected%nsteps = 0
#endif
      call serial_round_trip(excf_down)

    ! Misuse cases: no error raised, the misuse must be detected in debug mode

    case ("fail_missing_init_frame")
      ! Called routine does not initialize its upstream exception frame
      call missing_init_frame(excf_down)

    case ("fail_unhandled_reuse")
      ! Downstream exception frame passed again without having been propagated
      call raise_on_image(excf_down, -1)
      call raise_on_image(excf_down, -1)

    case ("fail_unhandled")
      ! Downstream exception frame goes out of scope without having been handled
      call unhandled(excf_down)

    case ("fail_unhandled_in_team")
      ! Downstream frame declared within the CHANGE TEAM construct goes out of scope unhandled
      call unhandled_in_team(excf_down)

    case ("fail_pass_upstream")
      ! Upstream frame passed on directly instead of a local downstream frame
      call pass_upstream(excf_down)

    case ("fail_serial_missing_init")
      ! Serial routine does not initialize its upstream frame
      call serial_missing_init(excf_down)

    case ("fail_upstream_missing_init")
      ! Routine propagating from a serial frame does not initialize its upstream frame
      call upstream_missing_init(excf_down)

    case ("fail_wrong_team")
      ! Frame initialized within a CHANGE TEAM construct, synchronized after it
      call wrong_team(excf_down)

    case ("fail_larger_team")
      ! Frame of the parent team propagated into a frame of a sub-team
      call larger_team(excf_down)

#ifdef FEXCEPT_TEST_RETURN_IN_TEAM
    case ("fail_sync_in_team")
      ! Propagation within the CHANGE TEAM construct (only compiles if the compiler accepts RETURN
      ! within CHANGE TEAM, which the standard forbids)
      call sync_in_team(excf_down)
#endif

    case default
      error stop "Unknown test case"

    end select

    FEXCEPT_CAF_SYNC_PROPAGATE(excf_down, excf)

  end subroutine run_case


  !> Checks the exception caught on the actual image and reports any mismatch
  subroutine check_expectation(this, exc, failstat)

    !> Instance
    class(expectation_t), intent(in) :: this

    !> Exception caught at the top level (unallocated if there is none)
    type(exception_t), allocatable, intent(in) :: exc

    !> Failure status: 0 if the exception is as expected, 1 otherwise
    integer, intent(out) :: failstat

    integer :: image, kind, nsteps

    image = this_image()
    kind = exc_kind(exc)
    failstat = 0
    if (kind /= this%kind) then
      failstat = 1
      write(*, "(a, i0, a, i0, a, i0)") "Image ", image, ": unexpected exception kind ", kind,&
          & " instead of ", this%kind
    end if

    if (this%nsteps >= 0) then
      nsteps = 0
      if (allocated(exc)) then
        if (allocated(exc%propinfo)) nsteps = count_steps(exc%propinfo)
      end if
      if (nsteps /= this%nsteps) then
        failstat = 1
        write(*, "(a, i0, a, i0, a, i0)") "Image ", image, ": unexpected number of propagation&
            & steps ", nsteps, " instead of ", this%nsteps
      end if
    end if

  end subroutine check_expectation


  !-------------------------------------------------------------------------------------------------
  ! Test cases
  !-------------------------------------------------------------------------------------------------


  !> Creates two exceptions before synchronizing; the first one must be kept
  !!
  !! The second error is a peer_request_t, so that keeping it (instead of the first one) on the
  !! raising image is detected by the error status check of the main program.
  !!
  subroutine double_create(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(exception_t), allocatable :: exc

    FEXCEPT_CAF_INIT_FRAME(excf)

    ! Creating exceptions which map to different kinds, so that tester can distinguish between them
    if (this_image() == raising_image) then
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="First error"))
      FEXCEPT_CREATE_EXC(exc, peer_request_t())
    end if
    FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)
    error stop "double_create: Passed FEXCEPT_CAF_SYNC_RAISE_EXC"

  end subroutine double_create


  !> Raises an error after an error-free synchronization point
  subroutine two_sync_points(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(exception_t), allocatable :: exc

    FEXCEPT_CAF_INIT_FRAME(excf)

    FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)

    if (this_image() == raising_image) then
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="Error after first sync point"))
    end if
    FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)
    error stop "two_sync_points: Passed second FEXCEPT_CAF_SYNC_RAISE_EXC"

  end subroutine two_sync_points


  !> Passes the exception through multiple levels in the same team
  recursive subroutine pass_through(excf, levels)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    !> Number of further levels to pass the exception through
    integer, intent(in) :: levels

    type(caf_down_frame_t) :: excf_down

    FEXCEPT_CAF_INIT_FRAME(excf)

    if (levels > 0) then
      call pass_through(excf_down, levels - 1)
    else
      call raise_on_image(excf_down, raising_image)
    end if
    FEXCEPT_CAF_SYNC_PROPAGATE(excf_down, excf)
    error stop "pass_through: Passed FEXCEPT_CAF_SYNC_PROPAGATE"

  end subroutine pass_through


  !> Raises an error in a routine working in a sub-team containing all images
  subroutine full_sub_team(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)

    call form_round_robin_teams(1, team)
    change team (team)
      call raise_on_image(excf_down, raising_image)
    end team
    FEXCEPT_CAF_SYNC_PROPAGATE(excf_down, excf)
    error stop "full_sub_team: Passed FEXCEPT_CAF_SYNC_PROPAGATE"

  end subroutine full_sub_team


  !> Raises an error in one of two sub-teams
  subroutine sub_team(excf, stop)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    !> Whether a stop request should be raised instead of an error (default: .false.)
    logical, optional, intent(in) :: stop

    type(caf_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)

    call form_round_robin_teams(2, team)
    change team (team)
      ! Only the team containing the raising image raises
      if (team_number() == raising_team) then
        call raise_on_image(excf_down, raising_team_image, stop=stop)
      else
        call raise_on_image(excf_down, -1)
      end if
    end team
    FEXCEPT_CAF_SYNC_PROPAGATE(excf_down, excf)
    error stop "sub_team: Passed FEXCEPT_CAF_SYNC_PROPAGATE"

  end subroutine sub_team


  !> Raises an error in a sub-team of one of two sub-teams
  subroutine nested_teams(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)

    call form_round_robin_teams(2, team)
    change team (team)
      if (team_number() == raising_team) then
        call sub_team(excf_down)
      else
        call raise_on_image(excf_down, -1)
      end if
    end team
    FEXCEPT_CAF_SYNC_PROPAGATE(excf_down, excf)
    error stop "nested_teams: Passed FEXCEPT_CAF_SYNC_PROPAGATE"

  end subroutine nested_teams


  !> Error in one team, stop request in another one, no exception in the remaining ones
  !!
  !! The images are distributed over (up to) four teams. Team 1 (containing the raising image)
  !! raises an error, team 2 a stop request. After the synchronization over the parent team, the
  !! raising images of both teams must keep their own exceptions, all other images must have a
  !! peer_request_t.
  !!
  subroutine stop_and_error(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)

    ! Team 1 contains the raising image (as image 1), team 2 the next image of the parent team
    call form_round_robin_teams(4, team)
    change team (team)
      select case (team_number())
      case (1)
        call raise_on_image(excf_down, 1)
      case (2)
        call raise_on_image(excf_down, 1, stop=.true.)
      case default
        call raise_on_image(excf_down, -1)
      end select
    end team
    FEXCEPT_CAF_SYNC_PROPAGATE(excf_down, excf)
    error stop "stop_and_error: Passed FEXCEPT_CAF_SYNC_PROPAGATE"

  end subroutine stop_and_error


  !> Catches the exceptions of stop_and_error and re-raises them, if any of them is an error
  !!
  !! The kinds of the caught exceptions differ from image to image, so the decision whether to
  !! re-raise is based on a reduction over all images, in order to be the same everywhere.
  !!
  subroutine catch_and_reraise(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc
    integer :: failstat

    FEXCEPT_CAF_INIT_FRAME(excf)

    call stop_and_error(excf_down)
    FEXCEPT_CAF_CATCH(excf_down, exc)
    failstat = merge(1, 0, exc_kind(exc) == kinds%error)
    call co_max(failstat)
    if (failstat /= 0) then
      FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)
      error stop "catch_and_reraise: Passed FEXCEPT_CAF_SYNC_RAISE_EXC"
    end if
    error stop "catch_and_reraise: No error found on any image"

  end subroutine catch_and_reraise


  !> Catches the exception of a sub-team within the CHANGE TEAM construct, re-raises it after it
  !!
  !! Placeholders are dropped, so that only the raising image re-raises.
  !!
  subroutine catch_in_team(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc
    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)

    call form_round_robin_teams(2, team)
    change team (team)
      if (team_number() == raising_team) then
        call raise_on_image(excf_down, raising_team_image)
      else
        call raise_on_image(excf_down, -1)
      end if
      FEXCEPT_CAF_CATCH(excf_down, exc)
      if (exc_kind(exc) == kinds%peer) deallocate(exc)
    end team
    FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)
    error stop "catch_in_team: Passed FEXCEPT_CAF_SYNC_RAISE_EXC"

  end subroutine catch_in_team


  !> Calls a serial routine raising an error on one image only
  subroutine serial_callee(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_CAF_INIT_FRAME(excf)

    call serial_raise(excf_down, this_image() == raising_image)
    FEXCEPT_CAF_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)
    error stop "serial_callee: Passed FEXCEPT_CAF_SYNC_PROPAGATE_FROM_SERIAL"

  end subroutine serial_callee


  !> Calls a serial routine raising an error on some images only
  subroutine serial_callee_some_images(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc

    FEXCEPT_CAF_INIT_FRAME(excf)

    if (this_image() == raising_image) then
      ! Image-local branch: catch the exception, synchronize after the branch
      call serial_raise(excf_down, .true.)
      FEXCEPT_CATCH(excf_down, exc)
    end if
    FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)
    error stop "serial_callee_some_images: Passed FEXCEPT_CAF_SYNC_RAISE_EXC"

  end subroutine serial_callee_some_images


  !> Raises an error in a sub-team and passes it to the parent team via a serial routine
  subroutine serial_round_trip(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)

    call form_round_robin_teams(2, team)
    change team (team)
      ! Only the team containing the raising image raises
      if (team_number() == raising_team) then
        call serial_calling_coarray(excf_down, raising_team_image)
      else
        call serial_calling_coarray(excf_down, -1)
      end if
    end team
    ! Images of the other team (no error in the serial routine) obtain a placeholder here
    FEXCEPT_CAF_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)
    error stop "serial_round_trip: Passed FEXCEPT_CAF_SYNC_PROPAGATE_FROM_SERIAL"

  end subroutine serial_round_trip


  !-------------------------------------------------------------------------------------------------
  ! Misuse cases
  !-------------------------------------------------------------------------------------------------


  !> Misuse: upstream exception frame not initialized
  subroutine missing_init_frame(excf)

    !> Upstream exception frame (intentionally not initialized)
    class(caf_exception_frame_t), intent(inout) :: excf

    ! Missing: FEXCEPT_CAF_INIT_FRAME(excf)

  end subroutine missing_init_frame


  !> Misuse: downstream frame not handled
  subroutine unhandled(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down

    FEXCEPT_CAF_INIT_FRAME(excf)
    call raise_on_image(excf_down, -1)
    ! Missing: handling of excf_down

  end subroutine unhandled


  !> Misuse: downstream frame declared within the CHANGE TEAM construct not handled
  subroutine unhandled_in_team(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)
    call form_round_robin_teams(2, team)
    change team (team)
      block
        type(caf_down_frame_t) :: excf_down
        call raise_on_image(excf_down, -1)
        ! Missing: handling of excf_down
      end block
    end team

  end subroutine unhandled_in_team


  !> Misuse: upstream frame passed on directly
  subroutine pass_upstream(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    FEXCEPT_CAF_INIT_FRAME(excf)
    call raise_on_image(excf, -1)

  end subroutine pass_upstream


  !> Misuse: serial callee does not initialize its upstream frame (on the raising image only)
  !!
  !! The misuse happens on one image only, as the serial frames stop with ERROR STOP and a message,
  !! which some coarray runtimes interleave character-wise if several images stop at the same time.
  !!
  subroutine serial_missing_init(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_CAF_INIT_FRAME(excf)
    if (this_image() == raising_image) then
      call serial_no_init(excf_down)
    else
      call serial_raise(excf_down, .false.)
    end if
    FEXCEPT_CAF_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)

  end subroutine serial_missing_init


  !> Misuse: upstream frame not initialized before propagating from a serial frame into it
  subroutine upstream_missing_init(excf)

    !> Upstream exception frame (intentionally not initialized)
    class(caf_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    ! Missing: FEXCEPT_CAF_INIT_FRAME(excf)
    call serial_raise(excf_down, .false.)
    FEXCEPT_CAF_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)

  end subroutine upstream_missing_init


  !> Misuse: upstream frame initialized within a CHANGE TEAM construct, synchronized after it
  subroutine wrong_team(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(exception_t), allocatable :: exc
    type(team_type) :: team

    call form_round_robin_teams(2, team)
    change team (team)
      FEXCEPT_CAF_INIT_FRAME(excf)
    end team
    FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)

  end subroutine wrong_team


  !> Misuse: frame of the parent team handed into a sub-team and propagated there
  subroutine larger_team(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down, excf_down_team
    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)
    call raise_on_image(excf_down, -1)
    call form_round_robin_teams(2, team)
    change team (team)
      call propagate_into_team(excf_down_team, excf_down)
    end team
    FEXCEPT_CAF_SYNC_PROPAGATE(excf_down_team, excf)

  end subroutine larger_team


#ifdef FEXCEPT_TEST_RETURN_IN_TEAM
  !> Misuse: propagation within the CHANGE TEAM construct
  subroutine sync_in_team(excf)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    type(caf_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_CAF_INIT_FRAME(excf)
    call form_round_robin_teams(2, team)
    change team (team)
      call raise_on_image(excf_down, -1)
      FEXCEPT_CAF_SYNC_PROPAGATE(excf_down, excf)
    end team

  end subroutine sync_in_team
#endif


  !-------------------------------------------------------------------------------------------------
  ! Helpers
  !-------------------------------------------------------------------------------------------------


  !> Returns the kind of an exception (component of kinds), as determined by the type of its error
  pure function exc_kind(exc) result(res)

    !> Exception (unallocated if there is none)
    type(exception_t), allocatable, intent(in) :: exc

    !> Kind of the exception
    integer :: res

    if (.not. allocated(exc)) then
      res = kinds%none
      return
    end if
    select type (error => exc%error)
    class is (peer_request_t)
      res = kinds%peer
    class is (stop_request_t)
      res = kinds%stop
    class default
      res = kinds%error
    end select

  end function exc_kind


  !> Returns the kind of the exception status expected on the actual image (in the initial team)
  !!
  !! The images raising an error or a stop request get the kind corresponding to their own
  !! exceptions, all other images obtain the kind of the placeholder exception.
  !!
  pure function raised_kind(error_image, stop_image) result(res)

    !> Image raising an error (default: none)
    integer, optional, intent(in) :: error_image

    !> Image raising a stop request (default: none)
    integer, optional, intent(in) :: stop_image

    !> Expected kind of the exception status (component of kinds)
    integer :: res

    res = kinds%peer
    if (present(error_image)) then
      if (this_image() == error_image) res = kinds%error
    end if
    if (present(stop_image)) then
      if (this_image() == stop_image) res = kinds%stop
    end if

  end function raised_kind


  !> Raises an error (or a stop request) on a given image of the current team (nothing if not
  !! present)
  subroutine raise_on_image(excf, raiser, stop)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    !> Image (within the current team) raising the exception (non-positive: no image raises)
    integer, intent(in) :: raiser

    !> Whether a stop request should be raised instead of an error (default: .false.)
    logical, optional, intent(in) :: stop

    type(exception_t), allocatable :: exc
    logical :: stop_

    FEXCEPT_CAF_INIT_FRAME(excf)

    stop_ = .false.
    if (present(stop)) stop_ = stop
    if (this_image() == raiser) then
      if (stop_) then
        FEXCEPT_CREATE_EXC(exc, stop_request_t(message="Stop requested on raising image"))
      else
        FEXCEPT_CREATE_EXC(exc, general_error_t(message="Error on raising image"))
      end if
    end if
    FEXCEPT_CAF_SYNC_RAISE_EXC(excf, exc)

  end subroutine raise_on_image


  !> Forms teams of the images of the current team, distributing them round-robin
  !!
  !! Image i of the current team becomes image (i - 1) / nteams + 1 of team mod(i - 1, nteams) + 1.
  !!
  subroutine form_round_robin_teams(nteams, team)

    !> Number of teams to form
    integer, intent(in) :: nteams

    !> Team of the actual image
    type(team_type), intent(out) :: team

    integer :: image

    image = this_image()
    form team (modulo(image - 1, nteams) + 1, team, new_index=(image - 1) / nteams + 1)

  end subroutine form_round_robin_teams


  !> Serial routine (e.g. a callback with a fixed interface) calling a coarray-aware routine
  subroutine serial_calling_coarray(excf, raiser)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    !> Image (within the current team) raising the exception (non-positive: no image raises)
    integer, intent(in) :: raiser

    type(caf_down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)

    call raise_on_image(excf_down, raiser)
    FEXCEPT_CAF_PROPAGATE_TO_SERIAL(excf_down, excf)
    if (raiser > 0) error stop "serial_calling_coarray: Passed FEXCEPT_CAF_PROPAGATE_TO_SERIAL"

  end subroutine serial_calling_coarray


  !> Serial routine raising an error on demand
  subroutine serial_raise(excf, raise)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    !> Whether an error should be raised
    logical, intent(in) :: raise

    FEXCEPT_INIT_FRAME(excf)
    if (raise) then
      FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Error in serial routine"))
    end if

  end subroutine serial_raise


  !> Serial routine missing the initialization of its upstream frame
  subroutine serial_no_init(excf)

    !> Upstream exception frame (intentionally not initialized)
    class(exception_frame_t), intent(inout) :: excf

  end subroutine serial_no_init


  !> Propagates a frame obtained from the caller (of the parent team) into its upstream frame
  subroutine propagate_into_team(excf, excf_down)

    !> Upstream exception frame
    class(caf_exception_frame_t), intent(inout) :: excf

    !> Frame initialized in the parent team (should have been propagated there)
    class(caf_exception_frame_t), intent(inout) :: excf_down

    FEXCEPT_CAF_INIT_FRAME(excf)
    FEXCEPT_CAF_SYNC_PROPAGATE(excf_down, excf)

  end subroutine propagate_into_team


  !> Counts the propagation records starting with a given one
  recursive function count_steps(propinfo) result(nsteps)

    !> Most recent propagation record
    type(propagation_info_t), intent(in) :: propinfo

    !> Number of records
    integer :: nsteps

    if (allocated(propinfo%previous)) then
      nsteps = count_steps(propinfo%previous) + 1
    else
      nsteps = 1
    end if

  end function count_steps

end module coarray_cases


!> Runs the coarray test case given as command line argument and checks the result on all images
program test_coarray_cases
  use fexcept_coarray, only : caf_down_frame_t => FEXCEPT_CAF_FRAME_TYPE, exception_t
  use coarray_cases, only : expectation_t, run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc
  type(expectation_t) :: expected
  integer :: failstat

  call get_command_argument(1, case)
  excf_guard: block
    type(caf_down_frame_t) :: excf_down
    call run_case(excf_down, trim(case), expected)
    FEXCEPT_CAF_CATCH(excf_down, exc)
  end block excf_guard

  ! The test passes only if the result was as expected on all images (failure status 0 everywhere).
  ! The test result is printed, so that the test driver can check it. (Some coarray frameworks emit
  ! exit code 0 even if some images actually fail, so checking the output is the safer option to
  ! determine the test status.)
  call expected%check(exc, failstat)
  call co_max(failstat)
  if (this_image() == 1) then
    if (failstat == 0) then
      write(*, "(a)") "All images passed"
    else
      write(*, "(a)") "Some images failed"
    end if
  end if
  if (failstat /= 0) error stop 1

end program test_coarray_cases
