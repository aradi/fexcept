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
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, exception_t,&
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
  subroutine run_case(excf, case)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    !> Name of the test case to run
    character(*), intent(in) :: case

    type(down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)
    ! Propagation steps are appended by the test routines
    expected_trace = [integer ::]

    select case (case)

    case ("no_error")
      call raise_error(excf_down, .false.)

    case ("raise_error")
      call raise_error(excf_down, .true.)

    case ("raise_exc")
      call raise_exc(excf_down, .true.)

    case ("raise_exc_unallocated")
      call raise_exc(excf_down, .false.)

    case ("rethrow")
      call rethrow(excf_down)

    case ("error_code")
      call raise_error_code(excf_down)

    case ("stop_request")
      call request_stop(excf_down)

    case ("fail_missing_init_frame")
      ! Raising (an unallocated exception) into a non-initialized frame
      call missing_init_frame(excf_down)

    case ("fail_unhandled")
      ! Frame goes out of scope without having been handled
      call unhandled(excf_down)

    case ("fail_reuse")
      ! Frame passed to a routine again without having been handled
      call raise_error(excf_down, .false.)
      call raise_error(excf_down, .false.)

    case ("fail_pass_upstream")
      ! Upstream frame passed on directly instead of a local downstream frame
      call pass_upstream(excf_down)

    case ("fail_unhandled_exception")
      ! Frame containing an exception goes out of scope without having been handled
      call unhandled_exception(excf_down)

    case default
      error stop "Unknown test case"

    end select

    ! Propagating an exception is recorded as propagation step (macro in the next line)
    if (excf_down%has_exception()) expected_trace = [expected_trace, __LINE__ + 1]
    FEXCEPT_PROPAGATE(excf_down, excf)

  end subroutine run_case


  !-------------------------------------------------------------------------------------------------
  ! Test cases
  !-------------------------------------------------------------------------------------------------


  !> Raises an error on request
  subroutine raise_error(excf, raise)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    !> Whether an error should be raised
    logical, intent(in) :: raise

    FEXCEPT_INIT_FRAME(excf)

    if (raise) then
      expected_message = "Raised error"
      expected_line = __LINE__; FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Raised error"))
      error stop "raise_error: Passed FEXCEPT_RAISE_ERROR"
    end if

  end subroutine raise_error


  !> Raises an error with an error code
  subroutine raise_error_code(excf)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    FEXCEPT_INIT_FRAME(excf)

    ! The code must be part of the string representation
    expected_message = "Coded error (code: 42)"
    expected_line = __LINE__; FEXCEPT_RAISE_ERROR(excf, general_error_t("Coded error", 42))
    error stop "raise_error_code: Passed FEXCEPT_RAISE_ERROR"

  end subroutine raise_error_code


  !> Raises a stop request
  subroutine request_stop(excf)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    FEXCEPT_INIT_FRAME(excf)

    expected_message = "Converged"
    expected_stop = .true.
    expected_line = __LINE__; FEXCEPT_RAISE_ERROR(excf, stop_request_t(message="Converged"))
    error stop "request_stop: Passed FEXCEPT_RAISE_ERROR"

  end subroutine request_stop


  !> Creates an exception on request and raises it (returns only if it was created)
  subroutine raise_exc(excf, create)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    !> Whether an exception should be created (and raised)
    logical, intent(in) :: create

    type(exception_t), allocatable :: exc

    FEXCEPT_INIT_FRAME(excf)

    if (create) then
      expected_message = "Created error"
      ! The exception must keep the location of its creation
      expected_line = __LINE__; FEXCEPT_CREATE_EXC(exc, general_error_t(message="Created error"))
    end if
    ! Raising an exception with a location is recorded as propagation step
    if (create) expected_trace = [expected_trace, __LINE__]; FEXCEPT_RAISE_EXC(excf, exc)
    if (create) error stop "raise_exc: Passed FEXCEPT_RAISE_EXC with allocated exception"
    if (allocated(exc)) error stop "raise_exc: Exception allocated after FEXCEPT_RAISE_EXC"

  end subroutine raise_exc


  !> Catches an exception of a downstream routine, inspects it and raises it again
  subroutine rethrow(excf)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc

    FEXCEPT_INIT_FRAME(excf)

    call raise_error(excf_down, .true.)
    FEXCEPT_CATCH(excf_down, exc)
    if (.not. allocated(exc)) error stop "rethrow: No exception caught"
    ! The exception must keep the location of the original raise, re-raising is recorded
    expected_trace = [expected_trace, __LINE__]; FEXCEPT_RAISE_EXC(excf, exc)
    error stop "rethrow: Passed FEXCEPT_RAISE_EXC"

  end subroutine rethrow


  !-------------------------------------------------------------------------------------------------
  ! Misuse cases
  !-------------------------------------------------------------------------------------------------


  !> Misuse: upstream exception frame not initialized
  subroutine missing_init_frame(excf)

    !> Upstream exception frame (intentionally not initialized)
    class(exception_frame_t), intent(inout) :: excf

    type(exception_t), allocatable :: exc

    ! Missing: FEXCEPT_INIT_FRAME(excf)
    FEXCEPT_RAISE_EXC(excf, exc)

  end subroutine missing_init_frame


  !> Misuse: downstream frame not handled
  subroutine unhandled(excf)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)
    call raise_error(excf_down, .false.)
    ! Missing: handling of excf_down

  end subroutine unhandled


  !> Misuse: downstream frame containing an exception not handled
  subroutine unhandled_exception(excf)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)
    call raise_error(excf_down, .true.)
    ! Missing: handling of excf_down

  end subroutine unhandled_exception


  !> Misuse: upstream frame passed on directly
  subroutine pass_upstream(excf)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    FEXCEPT_INIT_FRAME(excf)
    call raise_error(excf, .false.)

  end subroutine pass_upstream

end module serial_cases


!> Runs the serial test case given as command line argument and checks the result
program test_serial_cases
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_t, propagation_info_t,&
      & stop_request_t
  use serial_cases, only : expected_line, expected_message, expected_stop, expected_trace, run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc
  logical :: ok, is_stop

  call get_command_argument(1, case)

  excf_guard: block
    type(down_frame_t) :: excf_down
    call run_case(excf_down, trim(case))
    FEXCEPT_CATCH(excf_down, exc)
  end block excf_guard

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
