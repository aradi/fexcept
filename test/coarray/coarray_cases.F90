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
  use fexcept_coarray, only : exception_t, general_error_t, stop_request_t, peer_request_t,&
      & exception_frame_t, down_frame_t => FEXCEPT_FRAME_TYPE, coarray_exception_frame_t,&
      & coarray_down_frame_t => FEXCEPT_COARRAY_FRAME_TYPE
  implicit none (type, external)

  private
  public :: run_case, exc_kind, raising_image
  public :: kinds

  !> Kinds of the exception status on an image (as determined by exc_kind())
  type :: kind_enum
    !> No exception
    integer :: none = 0
    !> Placeholder due to an exception on a peer (peer_request_t)
    integer :: peer = 1
    !> Stop request (stop_request_t)
    integer :: stop = 2
    !> Any other error
    integer :: error = 3
  end type kind_enum

  !> Enumeration of the exception status kinds
  type(kind_enum), parameter :: kinds = kind_enum()

  !> Image (in the initial team) raising the error in the test cases
  integer, parameter :: raising_image = 1

contains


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


  !> Runs a given test case, returns the kind of the exception status expected on the actual image
  subroutine run_case(excf, case, expected_kind)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    !> Name of the test case to run
    character(*), intent(in) :: case

    !> Expected kind of the exception status on the actual image (component of kinds)
    integer, intent(out) :: expected_kind

    type(coarray_down_frame_t) :: excf_down
    integer :: image
    logical :: raised_globally, expect_stop

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    image = this_image()
    raised_globally = .true.
    expect_stop = .false.

    select case (case)

    case ("no_error")
      raised_globally = .false.
      call raise_on_image(excf_down, -1)

    case ("single_level")
      call raise_on_image(excf_down, raising_image)

    case ("double_create")
      ! Two exceptions created before synchronization: the first one must be kept
      call double_create(excf_down)

    case ("two_sync_points")
      ! Error after a first (error-free) synchronization point
      call two_sync_points(excf_down)

    case ("pass_through")
      ! Error passed up through multiple levels in the same team
      call pass_through(excf_down, 3)

    case ("full_sub_team")
      ! Downstream routine works in a sub-team containing all images (no communication needed)
      call full_sub_team(excf_down)

    case ("sub_team")
      ! Error only in one sub-team: it must be propagated to all images of the parent team
      call sub_team(excf_down)

    case ("nested_teams")
      ! Error in a sub-team of a sub-team: it must be propagated through both levels
      call nested_teams(excf_down)

    case ("stop_request")
      ! Stop request on one image: all others must obtain a placeholder
      expect_stop = .true.
      call raise_on_image(excf_down, raising_image, stop=.true.)

    case ("stop_sub_team")
      ! Stop request only in one sub-team: it must be propagated to all images of the parent team
      expect_stop = .true.
      call sub_team(excf_down, stop=.true.)

    case ("stop_and_error")
      ! Error and stop request in different teams: each image must keep its own exception
      call stop_and_error(excf_down)

    case ("catch_and_reraise")
      ! As stop_and_error, but caught and re-raised, as an error is present on some image
      call catch_and_reraise(excf_down)

    case ("catch_in_team")
      ! Exception caught within the CHANGE TEAM construct and re-raised after it
      call catch_in_team(excf_down)

    case ("serial_callee")
      ! Error raised in a serial routine on one image only
      call serial_callee(excf_down)

    case ("serial_callee_some_images")
      ! Serial routine raising an error, called on some images only
      call serial_callee_some_images(excf_down)

    case ("serial_round_trip")
      ! Error in a sub-team, passed through a serial routine to the parent team
      call serial_round_trip(excf_down)

    case ("fail_missing_init_frame")
      ! Called routine does not initialize its upstream exception frame (no error raised)
      raised_globally = .false.
      call missing_init_frame(excf_down)

    case ("fail_unhandled_reuse")
      ! Downstream exception frame passed again without having been propagated (no error raised)
      raised_globally = .false.
      call raise_on_image(excf_down, -1)
      call raise_on_image(excf_down, -1)

    case ("fail_unhandled")
      ! Downstream exception frame goes out of scope without having been handled (no error raised)
      raised_globally = .false.
      call unhandled(excf_down)

    case ("fail_unhandled_in_team")
      ! Downstream frame declared within the CHANGE TEAM construct goes out of scope unhandled
      raised_globally = .false.
      call unhandled_in_team(excf_down)

    case ("fail_pass_upstream")
      ! Upstream frame passed on directly instead of a local downstream frame (no error raised)
      raised_globally = .false.
      call pass_upstream(excf_down)

    case ("fail_serial_missing_init")
      ! Serial routine does not initialize its upstream frame (no error raised)
      raised_globally = .false.
      call serial_missing_init(excf_down)

    case ("fail_wrong_team")
      ! Frame initialized within a CHANGE TEAM construct, synchronized after it (no error raised)
      raised_globally = .false.
      call wrong_team(excf_down)

    case ("fail_larger_team")
      ! Frame of the parent team propagated into a frame of a sub-team (no error raised)
      raised_globally = .false.
      call larger_team(excf_down)

#ifdef FEXCEPT_TEST_RETURN_IN_TEAM
    case ("fail_sync_in_team")
      ! Propagation within the CHANGE TEAM construct (only compiles if the compiler accepts RETURN
      ! within CHANGE TEAM, which the standard forbids)
      raised_globally = .false.
      call sync_in_team(excf_down)
#endif

    case default
      error stop "Unknown test case"

    end select

    if (.not. raised_globally) then
      expected_kind = kinds%none
    else if (image == raising_image) then
      expected_kind = merge(kinds%stop, kinds%error, expect_stop)
    else if ((case == "stop_and_error" .or. case == "catch_and_reraise")&
        & .and. image == raising_image + 1) then
      ! Image requesting the stop in stop_and_error
      expected_kind = kinds%stop
    else
      expected_kind = kinds%peer
    end if
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

  end subroutine run_case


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


  !> Raises an error (or a stop request) on a given image of the current team (nothing if not
  !! present)
  subroutine raise_on_image(excf, raiser, stop)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    !> Image (within the current team) raising the exception (non-positive: no image raises)
    integer, intent(in) :: raiser

    !> Whether a stop request should be raised instead of an error (default: .false.)
    logical, optional, intent(in) :: stop

    type(exception_t), allocatable :: exc
    logical :: stop_

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    stop_ = .false.
    if (present(stop)) stop_ = stop
    if (this_image() == raiser) then
      if (stop_) then
        FEXCEPT_CREATE_EXC(exc, stop_request_t(message="Stop requested on raising image"))
      else
        FEXCEPT_CREATE_EXC(exc, general_error_t(message="Error on raising image"))
      end if
    end if
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)

  end subroutine raise_on_image


  !> Creates two exceptions before synchronizing; the first one must be kept
  !!
  !! The second error is a peer_request_t, so that keeping it (instead of the first one) on the
  !! raising image is detected by the error status check of the main program.
  !!
  subroutine double_create(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(exception_t), allocatable :: exc

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    if (this_image() == raising_image) then
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="First error"))
      FEXCEPT_CREATE_EXC(exc, peer_request_t())
    end if
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)
    error stop "double_create: Passed FEXCEPT_COARRAY_SYNC_RAISE_EXC"

  end subroutine double_create


  !> Raises an error after an error-free synchronization point
  subroutine two_sync_points(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(exception_t), allocatable :: exc

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)

    if (this_image() == raising_image) then
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="Error after first sync point"))
    end if
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)
    error stop "two_sync_points: Passed second FEXCEPT_COARRAY_SYNC_RAISE_EXC"

  end subroutine two_sync_points


  !> Passes the exception through multiple levels in the same team
  recursive subroutine pass_through(excf, levels)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    !> Number of further levels to pass the exception through
    integer, intent(in) :: levels

    type(coarray_down_frame_t) :: excf_down

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    if (levels > 0) then
      call pass_through(excf_down, levels - 1)
    else
      call raise_on_image(excf_down, raising_image)
    end if
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)
    error stop "pass_through: Passed FEXCEPT_COARRAY_SYNC_PROPAGATE"

  end subroutine pass_through


  !> Raises an error in a routine working in a sub-team containing all images
  subroutine full_sub_team(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call form_round_robin_teams(1, team)
    change team (team)
      call raise_on_image(excf_down, raising_image)
    end team
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)
    error stop "full_sub_team: Passed FEXCEPT_COARRAY_SYNC_PROPAGATE"

  end subroutine full_sub_team


  !> Raises an error in one of two sub-teams
  subroutine sub_team(excf, stop)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    !> Whether a stop request should be raised instead of an error (default: .false.)
    logical, optional, intent(in) :: stop

    type(coarray_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call form_round_robin_teams(2, team)
    change team (team)
      ! Only the team containing the raising image raises
      if (team_number() == modulo(raising_image - 1, 2) + 1) then
        call raise_on_image(excf_down, (raising_image - 1) / 2 + 1, stop=stop)
      else
        call raise_on_image(excf_down, -1)
      end if
    end team
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)
    error stop "sub_team: Passed FEXCEPT_COARRAY_SYNC_PROPAGATE"

  end subroutine sub_team


  !> Raises an error in a sub-team of one of two sub-teams
  subroutine nested_teams(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call form_round_robin_teams(2, team)
    change team (team)
      if (team_number() == modulo(raising_image - 1, 2) + 1) then
        call sub_team(excf_down)
      else
        call raise_on_image(excf_down, -1)
      end if
    end team
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)
    error stop "nested_teams: Passed FEXCEPT_COARRAY_SYNC_PROPAGATE"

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
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)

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
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)
    error stop "stop_and_error: Passed FEXCEPT_COARRAY_SYNC_PROPAGATE"

  end subroutine stop_and_error


  !> Catches the exceptions of stop_and_error and re-raises them, if any of them is an error
  !!
  !! The kinds of the caught exceptions differ from image to image, so the decision whether to
  !! re-raise is based on a reduction over all images, in order to be the same everywhere.
  !!
  subroutine catch_and_reraise(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc
    integer :: has_error

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call stop_and_error(excf_down)
    FEXCEPT_COARRAY_CATCH(excf_down, exc)
    has_error = merge(1, 0, exc_kind(exc) == kinds%error)
    call co_max(has_error)
    if (has_error == 1) then
      FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)
      error stop "catch_and_reraise: Passed FEXCEPT_COARRAY_SYNC_RAISE_EXC"
    end if
    error stop "catch_and_reraise: No error found on any image"

  end subroutine catch_and_reraise


  !> Catches the exception of a sub-team within the CHANGE TEAM construct, re-raises it after it
  !!
  !! Placeholders are dropped, so that only the raising image re-raises.
  !!
  subroutine catch_in_team(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc
    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call form_round_robin_teams(2, team)
    change team (team)
      if (team_number() == modulo(raising_image - 1, 2) + 1) then
        call raise_on_image(excf_down, (raising_image - 1) / 2 + 1)
      else
        call raise_on_image(excf_down, -1)
      end if
      FEXCEPT_COARRAY_CATCH(excf_down, exc)
      if (exc_kind(exc) == kinds%peer) deallocate(exc)
    end team
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)
    error stop "catch_in_team: Passed FEXCEPT_COARRAY_SYNC_RAISE_EXC"

  end subroutine catch_in_team


  !> Calls a serial routine raising an error on one image only
  subroutine serial_callee(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call serial_raise(excf_down, this_image() == raising_image)
    FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)
    error stop "serial_callee: Passed FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL"

  end subroutine serial_callee


  !> Calls a serial routine raising an error on some images only
  subroutine serial_callee_some_images(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    if (this_image() == raising_image) then
      ! Image-local branch: catch the exception, synchronize after the branch
      call serial_raise(excf_down, .true.)
      FEXCEPT_CATCH(excf_down, exc)
    end if
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)
    error stop "serial_callee_some_images: Passed FEXCEPT_COARRAY_SYNC_RAISE_EXC"

  end subroutine serial_callee_some_images


  !> Raises an error in a sub-team and passes it to the parent team via a serial routine
  subroutine serial_round_trip(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call form_round_robin_teams(2, team)
    change team (team)
      ! Only the team containing the raising image raises
      if (team_number() == modulo(raising_image - 1, 2) + 1) then
        call serial_calling_coarray(excf_down, (raising_image - 1) / 2 + 1)
      else
        call serial_calling_coarray(excf_down, -1)
      end if
    end team
    ! Images of the other team (no error in the serial routine) obtain a placeholder here
    FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)
    error stop "serial_round_trip: Passed FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL"

  end subroutine serial_round_trip


  !> Serial routine (e.g. a callback with a fixed interface) calling a coarray-aware routine
  subroutine serial_calling_coarray(excf, raiser)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    !> Image (within the current team) raising the exception (non-positive: no image raises)
    integer, intent(in) :: raiser

    type(coarray_down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)

    call raise_on_image(excf_down, raiser)
    FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL(excf_down, excf)
    if (raiser > 0) error stop "serial_calling_coarray: Passed FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL"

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


  !> Misuse: upstream exception frame not initialized
  subroutine missing_init_frame(excf)

    !> Upstream exception frame (intentionally not initialized)
    class(coarray_exception_frame_t), intent(inout) :: excf

    ! Missing: FEXCEPT_COARRAY_INIT_FRAME(excf)

  end subroutine missing_init_frame


  !> Misuse: downstream frame not handled
  subroutine unhandled(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down

    FEXCEPT_COARRAY_INIT_FRAME(excf)
    call raise_on_image(excf_down, -1)
    ! Missing: handling of excf_down

  end subroutine unhandled


  !> Misuse: downstream frame declared within the CHANGE TEAM construct not handled
  subroutine unhandled_in_team(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)
    call form_round_robin_teams(2, team)
    change team (team)
      block
        type(coarray_down_frame_t) :: excf_down
        call raise_on_image(excf_down, -1)
        ! Missing: handling of excf_down
      end block
    end team

  end subroutine unhandled_in_team


  !> Misuse: upstream frame passed on directly
  subroutine pass_upstream(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    FEXCEPT_COARRAY_INIT_FRAME(excf)
    call raise_on_image(excf, -1)

  end subroutine pass_upstream


  !> Misuse: serial callee does not initialize its upstream frame (on the raising image only)
  !!
  !! The misuse happens on one image only, as the serial frames stop with ERROR STOP and a message,
  !! which some coarray runtimes interleave character-wise if several images stop at the same time.
  !!
  subroutine serial_missing_init(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_COARRAY_INIT_FRAME(excf)
    if (this_image() == raising_image) then
      call serial_no_init(excf_down)
    else
      call serial_raise(excf_down, .false.)
    end if
    FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)

  end subroutine serial_missing_init


  !> Serial routine missing the initialization of its upstream frame
  subroutine serial_no_init(excf)

    !> Upstream exception frame (intentionally not initialized)
    class(exception_frame_t), intent(inout) :: excf

  end subroutine serial_no_init


  !> Misuse: upstream frame initialized within a CHANGE TEAM construct, synchronized after it
  subroutine wrong_team(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(exception_t), allocatable :: exc
    type(team_type) :: team

    call form_round_robin_teams(2, team)
    change team (team)
      FEXCEPT_COARRAY_INIT_FRAME(excf)
    end team
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)

  end subroutine wrong_team


  !> Misuse: frame of the parent team handed into a sub-team and propagated there
  subroutine larger_team(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down, excf_down_team
    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)
    call raise_on_image(excf_down, -1)
    call form_round_robin_teams(2, team)
    change team (team)
      call propagate_into_team(excf_down_team, excf_down)
    end team
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down_team, excf)

  end subroutine larger_team


  !> Propagates a frame obtained from the caller (of the parent team) into its upstream frame
  subroutine propagate_into_team(excf, excf_down)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    !> Frame initialized in the parent team (should have been propagated there)
    class(coarray_exception_frame_t), intent(inout) :: excf_down

    FEXCEPT_COARRAY_INIT_FRAME(excf)
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

  end subroutine propagate_into_team


#ifdef FEXCEPT_TEST_RETURN_IN_TEAM
  !> Misuse: propagation within the CHANGE TEAM construct
  subroutine sync_in_team(excf)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down
    type(team_type) :: team

    FEXCEPT_COARRAY_INIT_FRAME(excf)
    call form_round_robin_teams(2, team)
    change team (team)
      call raise_on_image(excf_down, -1)
      FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)
    end team

  end subroutine sync_in_team
#endif

end module coarray_cases


!> Runs the coarray test case given as command line argument and checks the result on all images
program test_coarray_cases
  use fexcept_coarray, only : exception_t, propagation_info_t,&
      & coarray_down_frame_t => FEXCEPT_COARRAY_FRAME_TYPE
  use coarray_cases, only : run_case, exc_kind, raising_image
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc
  integer :: image, expected_kind, own_kind, expected_steps, all_ok
  logical :: ok

  image = this_image()
  call get_command_argument(1, case)

  guard: block
    type(coarray_down_frame_t) :: excf_down
    call run_case(excf_down, trim(case), expected_kind)
    FEXCEPT_COARRAY_CATCH(excf_down, exc)
  end block guard

  ! Kind of the own exception
  own_kind = exc_kind(exc)
  ok = own_kind == expected_kind
  if (.not. ok) write(*, "(a, i0, a, i0, a, i0)") "Image ", image, ": unexpected exception kind ",&
      & own_kind, " instead of ", expected_kind

  ! Number of recorded propagation steps (recorded by checked frames only)
  if (case == "serial_round_trip" .and. allocated(exc)) then
#if FEXCEPT_DEBUG
    if (image == raising_image) then
      ! Sync raise, propagation to serial, propagation from serial and final propagation
      expected_steps = 4
    else if (modulo(image - 1, 2) == modulo(raising_image - 1, 2)) then
      ! Placeholder created at the sync raise in the sub-team
      expected_steps = 3
    else
      ! Placeholder created at the propagation from serial
      expected_steps = 1
    end if
#else
    expected_steps = 0
#endif
    if (num_steps(exc) /= expected_steps) then
      ok = .false.
      write(*, "(a, i0, a, i0, a, i0)") "Image ", image, ": unexpected number of propagation&
          & steps ", num_steps(exc), " instead of ", expected_steps
    end if
  end if

  ! The test passes only if the result was as expected on all images. The result is also printed,
  ! as some coarray runtimes return a zero exit code even if an image fails.
  all_ok = merge(1, 0, ok)
  call co_min(all_ok)
  if (image == 1) then
    if (all_ok == 1) then
      write(*, "(a)") "All images passed"
    else
      write(*, "(a)") "Some images failed"
    end if
  end if
  if (all_ok /= 1) error stop 1

contains


  !> Number of recorded propagation steps of an exception
  function num_steps(exc) result(nsteps)

    !> Exception
    type(exception_t), intent(in) :: exc

    !> Number of propagation steps
    integer :: nsteps

    nsteps = 0
    if (allocated(exc%propinfo)) nsteps = count_steps(exc%propinfo)

  end function num_steps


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

end program test_coarray_cases
