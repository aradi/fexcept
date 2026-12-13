! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept.fpp"

!> Test cases for the serial exception frames
!!
!! Usage: test_serial_cases <case>
!!
!! Positive cases verify the exception (message and source line) after catching it at the top
!! level and stop with a non-zero exit code if it is not as expected. Negative cases (prefixed with
!! "fail_") contain a misuse that must be detected in debug mode via ERROR STOP.
!!
module serial_cases
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, exception_t,&
      & general_error_t, stop_request_t
  implicit none (type, external)

  private
  public :: run_case, expected_message, expected_line, expected_stop, expected_trace

  !> Message of the exception expected at top level (unallocated if no exception is expected)
  character(:), allocatable :: expected_message

  !> Source line of the exception expected at top level
  integer :: expected_line = 0

  !> Whether the exception expected at top level is a stop request (instead of an error)
  logical :: expected_stop = .false.

  !> Source lines of the propagation steps expected to be recorded (in debug mode only)
  integer, allocatable :: expected_trace(:)

contains


  !-------------------------------------------------------------------------------------------------
  ! Test driver
  !-------------------------------------------------------------------------------------------------


  !> Runs a given test case
  subroutine run_case(up_frame, case)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    !> Name of the test case to run
    character(*), intent(in) :: case

    type(down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    ! Propagation steps are appended by the test routines
    expected_trace = [integer ::]

    select case (case)

    case ("no_error")
      call raise_error(down_frame, .false.)

    case ("raise_error")
      call raise_error(down_frame, .true.)

    case ("raise_exception")
      call raise_exception(down_frame, .true.)

    case ("raise_exception_unallocated")
      call raise_exception(down_frame, .false.)

    case ("rethrow")
      call rethrow(down_frame)

    case ("error_code")
      call raise_error_code(down_frame)

    case ("stop_request")
      call request_stop(down_frame)

    case ("fail_missing_init_frame")
      ! Raising (an unallocated exception) into a non-initialized frame
      call missing_init_frame(down_frame)

    case ("fail_unhandled")
      ! Frame goes out of scope without having been handled
      call unhandled(down_frame)

    case ("fail_reuse")
      ! Frame passed to a routine again without having been handled
      call raise_error(down_frame, .false.)
      call raise_error(down_frame, .false.)

    case ("fail_pass_upstream")
      ! Upstream frame passed on directly instead of a local downstream frame
      call pass_upstream(down_frame)

    case ("fail_unhandled_exception")
      ! Frame containing an exception goes out of scope without having been handled
      call unhandled_exception(down_frame)

    case default
      error stop "Unknown test case"

    end select

    ! Propagating an exception is recorded as propagation step (macro in the next line)
    if (down_frame%has_exception()) expected_trace = [expected_trace, __LINE__ + 1]
    FEXCEPT_PROPAGATE(down_frame, up_frame)

  end subroutine run_case


  !-------------------------------------------------------------------------------------------------
  ! Test cases
  !-------------------------------------------------------------------------------------------------


  !> Raises an error on request
  subroutine raise_error(up_frame, raise)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    !> Whether an error should be raised
    logical, intent(in) :: raise

    FEXCEPT_INIT_UP_FRAME(up_frame)

    if (raise) then
      expected_message = "Raised error"
      expected_line = __LINE__ + 1
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Raised error"))
      error stop "raise_error: Passed FEXCEPT_RAISE_ERROR"
    end if

  end subroutine raise_error


  !> Raises an error with an error code
  subroutine raise_error_code(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

    ! The code must be part of the string representation
    expected_message = "Coded error (code: 42)"
    expected_line = __LINE__; FEXCEPT_RAISE_ERROR(up_frame, general_error_t("Coded error", 42))
    error stop "raise_error_code: Passed FEXCEPT_RAISE_ERROR"

  end subroutine raise_error_code


  !> Raises a stop request
  subroutine request_stop(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

    expected_message = "Converged"
    expected_stop = .true.
    expected_line = __LINE__; FEXCEPT_RAISE_ERROR(up_frame, stop_request_t(message="Converged"))
    error stop "request_stop: Passed FEXCEPT_RAISE_ERROR"

  end subroutine request_stop


  !> Creates an exception on request and raises it (returns only if it was created)
  subroutine raise_exception(up_frame, create)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    !> Whether an exception should be created (and raised)
    logical, intent(in) :: create

    type(exception_t), allocatable :: exc

    FEXCEPT_INIT_UP_FRAME(up_frame)

    if (create) then
      expected_message = "Created error"
      ! The exception must keep the location of its creation
      expected_line = __LINE__ + 1
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Created error"))
    end if
    ! Raising an exception with a location is recorded as propagation step
    if (create) expected_trace = [expected_trace, __LINE__]; FEXCEPT_RAISE_EXCEPTION(up_frame, exc)
    if (create) then
      error stop "raise_exception: Passed FEXCEPT_RAISE_EXCEPTION with allocated exception"
    end if
    if (allocated(exc)) then
      error stop "raise_exception: Exception allocated after FEXCEPT_RAISE_EXCEPTION"
    end if

  end subroutine raise_exception


  !> Catches an exception of a downstream routine, inspects it and raises it again
  subroutine rethrow(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame
    type(exception_t), allocatable :: exc

    FEXCEPT_INIT_UP_FRAME(up_frame)

    call raise_error(down_frame, .true.)
    FEXCEPT_CATCH(down_frame, exc)
    if (.not. allocated(exc)) error stop "rethrow: No exception caught"
    ! The exception must keep the location of the original raise, re-raising is recorded
    expected_trace = [expected_trace, __LINE__]; FEXCEPT_RAISE_EXCEPTION(up_frame, exc)
    error stop "rethrow: Passed FEXCEPT_RAISE_EXCEPTION"

  end subroutine rethrow


  !-------------------------------------------------------------------------------------------------
  ! Misuse cases
  !-------------------------------------------------------------------------------------------------


  !> Misuse: upstream exception frame not initialized
  subroutine missing_init_frame(up_frame)

    !> Upstream exception frame (intentionally not initialized)
    class(exception_frame_t), intent(inout) :: up_frame

    type(exception_t), allocatable :: exc

    ! Missing: FEXCEPT_INIT_UP_FRAME(up_frame)
    FEXCEPT_RAISE_EXCEPTION(up_frame, exc)

  end subroutine missing_init_frame


  !> Misuse: downstream frame not handled
  subroutine unhandled(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call raise_error(down_frame, .false.)
    ! Missing: handling of down_frame

  end subroutine unhandled


  !> Misuse: downstream frame containing an exception not handled
  subroutine unhandled_exception(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call raise_error(down_frame, .true.)
    ! Missing: handling of down_frame

  end subroutine unhandled_exception


  !> Misuse: upstream frame passed on directly
  subroutine pass_upstream(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call raise_error(up_frame, .false.)

  end subroutine pass_upstream

end module serial_cases


!> Runs the serial test case given as command line argument and checks the result
program test_serial_cases
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_t, propagation_info_t,&
      & stop_request_t
  use serial_cases, only : expected_line, expected_message, expected_stop, expected_trace, run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc
  logical :: ok, is_stop

  call get_command_argument(1, case)

  frame_guard: block
    type(down_frame_t) :: down_frame
    call run_case(down_frame, trim(case))
    FEXCEPT_CATCH(down_frame, exc)
  end block frame_guard

  if (allocated(exc)) then
    ! The kind of the exception (stop request or error) is determined by its type
    select type (error => exc%error)
    class is (stop_request_t)
      is_stop = .true.
    class default
      is_stop = .false.
    end select
    ok = allocated(expected_message)
    if (ok) then
      ok = (is_stop .eqv. expected_stop) .and. exc%error%as_string() == expected_message&
          & .and. exc%location%line == expected_line
    end if
    if (.not. ok) write(*, "(3a, i0)") "Unexpected exception: ", exc%error%as_string(), " @ ",&
        & exc%location%line
    ! Propagation steps are only recorded by checked frames (debug mode)
#if FEXCEPT_DEBUG
    if (allocated(exc%propinfo)) then
      ok = ok .and. trace_matches(exc%propinfo, expected_trace)
    else
      ok = ok .and. size(expected_trace) == 0
    end if
#else
    ok = ok .and. .not. allocated(exc%propinfo)
#endif
    if (.not. ok) write(*, "(a)") "Unexpected propagation info"
    write(*, "(a)") exc%as_string()
  else
    ok = .not. allocated(expected_message)
    if (.not. ok) write(*, "(a)") "Missing exception"
  end if
  if (.not. ok) error stop 1

contains


  !> Whether the propagation records (most recent first) match the expected lines (oldest first)
  recursive function trace_matches(propinfo, lines) result(matches)

    !> Most recent propagation record
    type(propagation_info_t), intent(in) :: propinfo

    !> Expected source lines of the propagation steps
    integer, intent(in) :: lines(:)

    !> Whether the records match
    logical :: matches

    integer :: nn

    nn = size(lines)
    matches = nn > 0
    if (.not. matches) return
    matches = propinfo%location%line == lines(nn) .and. propinfo%location%file == __FILE__
    if (.not. matches) return
    if (allocated(propinfo%previous)) then
      matches = trace_matches(propinfo%previous, lines(1 : nn - 1))
    else
      matches = nn == 1
    end if

  end function trace_matches

end program test_serial_cases
