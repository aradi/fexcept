! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_mpi.fpp"

!> Test cases for the MPI exception frames
!!
!! Usage: test_mpi_cases <case>
!!
!! Positive cases verify the kind of the exception on each rank (own exception on the raising ranks,
!! peer_request_t on all others) at the top level, and stop with a non-zero exit code if it is not
!! as expected on any of the ranks. Negative cases (prefixed with "fail_") contain a misuse that
!! must be detected in debug mode via ERROR STOP, independent of whether an error was raised or not.
!!
module mpi_cases
  use mpi_f08
  use fexcept_mpi, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, exception_t,&
      & general_error_t, mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE, mpi_exception_frame_t,&
      & peer_request_t, propagation_info_t, stop_request_t
  implicit none (type, external)

  private
  public :: expectation_t, run_case

  !> Kinds of the exception status on a rank (as determined by exc_kind())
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

  !> Rank raising the error in the test cases
  integer, parameter :: raising_rank = 0

  !> Group (color) containing the raising rank, if the ranks are split into two groups by
  !! modulo(rank, 2)
  integer, parameter :: raising_group = modulo(raising_rank, 2)

  !> Rank of the raising rank within the sub-communicator of raising_group
  integer, parameter :: raising_group_rank = raising_rank / 2

  !> Expected result of a test case on the actual rank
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


  !> Runs a given test case, returns the result expected on the actual rank
  subroutine run_case(up_frame, comm, case, expected)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Name of the test case to run
    character(*), intent(in) :: case

    !> Result expected on the actual rank (default: no exception)
    type(expectation_t), intent(out) :: expected

    type(mpi_down_frame_t) :: down_frame
    integer :: rank

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_rank(comm, rank)

    select case (case)

    case ("no_error")
      call raise_on_rank(down_frame, comm, -1)

    case ("single_level")
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      call raise_on_rank(down_frame, comm, raising_rank)

    case ("double_create")
      ! Two exceptions created before synchronization: the first one must be kept
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      call double_create(down_frame, comm)

    case ("two_sync_points")
      ! Error after a first (error-free) synchronization point
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      call two_sync_points(down_frame, comm)

    case ("pass_through")
      ! Error passed up through multiple levels on the same communicator
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      call pass_through(down_frame, comm, 3)

    case ("dup_comm")
      ! Downstream routine uses a duplicate (congruent) communicator
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      call dup_comm(down_frame, comm)

    case ("sub_comm")
      ! Error only on one sub-communicator: it must be propagated to all ranks of the parent
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      call sub_comm(down_frame, comm)

    case ("stop_request")
      ! Stop request on one rank: all others must obtain a placeholder
      expected%kind = raised_kind(rank, stop_rank=raising_rank)
      call raise_on_rank(down_frame, comm, raising_rank, stop=.true.)

    case ("stop_sub_comm")
      ! Stop request only on one sub-communicator: it must be propagated to all ranks of the parent
      expected%kind = raised_kind(rank, stop_rank=raising_rank)
      call sub_comm(down_frame, comm, stop=.true.)

    case ("stop_and_error")
      ! Error and stop request in different groups: each rank must keep its own exception
      expected%kind = raised_kind(rank, error_rank=raising_rank, stop_rank=raising_rank + 1)
      call stop_and_error(down_frame, comm)

    case ("catch_and_reraise")
      ! As stop_and_error, but caught and re-raised, as an error is present on some rank
      expected%kind = raised_kind(rank, error_rank=raising_rank, stop_rank=raising_rank + 1)
      call catch_and_reraise(down_frame, comm)

    case ("serial_callee")
      ! Error raised in a serial routine on one rank only
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      call serial_callee(down_frame, comm)

    case ("serial_callee_some_ranks")
      ! Serial routine raising an error, called on some ranks only
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      call serial_callee_some_ranks(down_frame, comm)

    case ("serial_round_trip")
      ! Error on a sub-communicator, passed through a serial routine to the parent communicator
      expected%kind = raised_kind(rank, error_rank=raising_rank)
      ! Propagation steps are recorded by checked frames only
#if FEXCEPT_DEBUG
      if (rank == raising_rank) then
        ! Sync raise, propagation to serial, propagation from serial and final propagation
        expected%nsteps = 4
      else if (modulo(rank, 2) == raising_group) then
        ! Placeholder created at the sync raise in the sub-communicator
        expected%nsteps = 3
      else
        ! Placeholder created at the propagation from serial
        expected%nsteps = 1
      end if
#else
      expected%nsteps = 0
#endif
      call serial_round_trip(down_frame, comm)

    ! Misuse cases: no error raised, the misuse must be detected in debug mode

    case ("fail_missing_init_frame")
      ! Called routine does not initialize its upstream exception frame
      call missing_init_frame(down_frame, comm)

    case ("fail_unhandled_reuse")
      ! Downstream exception frame passed again without having been propagated
      call raise_on_rank(down_frame, comm, -1)
      call raise_on_rank(down_frame, comm, -1)

    case ("fail_unhandled")
      ! Downstream exception frame goes out of scope without having been handled
      call unhandled(down_frame, comm)

    case ("fail_pass_upstream")
      ! Upstream frame passed on directly instead of a local downstream frame
      call pass_upstream(down_frame, comm)

    case ("fail_serial_missing_init")
      ! Serial routine does not initialize its upstream frame
      call serial_missing_init(down_frame, comm)

    case ("fail_upstream_missing_init")
      ! Routine propagating from a serial frame does not initialize its upstream frame
      call upstream_missing_init(down_frame, comm)

    case default
      error stop "Unknown test case"

    end select

    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

  end subroutine run_case


  !> Checks the exception caught on the actual rank and reports any mismatch
  subroutine check_expectation(this, exc, comm, failstat)

    !> Instance
    class(expectation_t), intent(in) :: this

    !> Exception caught at the top level (unallocated if there is none)
    type(exception_t), allocatable, intent(in) :: exc

    !> Communicator the test case was run on (for reporting the rank)
    type(MPI_Comm), intent(in) :: comm

    !> Failure status: 0 if the exception is as expected, 1 otherwise
    integer, intent(out) :: failstat

    integer :: rank, kind, nsteps

    call MPI_Comm_rank(comm, rank)
    kind = exc_kind(exc)
    failstat = 0
    if (kind /= this%kind) then
      failstat = 1
      write(*, "(a, i0, a, i0, a, i0)") "Rank ", rank, ": unexpected exception kind ", kind,&
          & " instead of ", this%kind
    end if

    if (this%nsteps >= 0) then
      nsteps = 0
      if (allocated(exc)) then
        if (allocated(exc%propinfo)) nsteps = count_steps(exc%propinfo)
      end if
      if (nsteps /= this%nsteps) then
        failstat = 1
        write(*, "(a, i0, a, i0, a, i0)") "Rank ", rank, ": unexpected number of propagation&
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
  !! raising rank is detected by the error status check of the main program.
  !!
  subroutine double_create(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_rank(comm, rank)
    if (rank == raising_rank) then
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="First error"))
      FEXCEPT_CREATE_EXCEPTION(exc, peer_request_t())
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)
    error stop "double_create: Passed FEXCEPT_MPI_SYNC_RAISE_EXCEPTION"

  end subroutine double_create


  !> Raises an error after an error-free synchronization point
  subroutine two_sync_points(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)
    call MPI_Comm_rank(comm, rank)

    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

    if (rank == raising_rank) then
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Error after first sync point"))
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)
    error stop "two_sync_points: Passed second FEXCEPT_MPI_SYNC_RAISE_EXCEPTION"

  end subroutine two_sync_points


  !> Passes the exception through multiple levels on the same communicator
  recursive subroutine pass_through(up_frame, comm, levels)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Number of further levels to pass the exception through
    integer, intent(in) :: levels

    type(mpi_down_frame_t) :: down_frame

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    if (levels > 0) then
      call pass_through(down_frame, comm, levels - 1)
    else
      call raise_on_rank(down_frame, comm, raising_rank)
    end if
    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)
    error stop "pass_through: Passed FEXCEPT_MPI_SYNC_PROPAGATE"

  end subroutine pass_through


  !> Raises an error in a routine using a duplicate of the communicator
  subroutine dup_comm(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: down_frame
    type(MPI_Comm) :: dupcomm

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_dup(comm, dupcomm)
    call raise_on_rank(down_frame, dupcomm, raising_rank)
    call MPI_Comm_free(dupcomm)
    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)
    error stop "dup_comm: Passed FEXCEPT_MPI_SYNC_PROPAGATE"

  end subroutine dup_comm


  !> Raises an error in one of two sub-communicators
  subroutine sub_comm(up_frame, comm, stop)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Whether a stop request should be raised instead of an error (default: .false.)
    logical, optional, intent(in) :: stop

    type(mpi_down_frame_t) :: down_frame
    type(MPI_Comm) :: subcomm
    integer :: rank, color

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_rank(comm, rank)
    color = modulo(rank, 2)
    call MPI_Comm_split(comm, color, rank, subcomm)
    ! Only the group containing the raising rank raises
    if (color == raising_group) then
      call raise_on_rank(down_frame, subcomm, raising_group_rank, stop=stop)
    else
      call raise_on_rank(down_frame, subcomm, -1)
    end if
    call MPI_Comm_free(subcomm)
    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)
    error stop "sub_comm: Passed FEXCEPT_MPI_SYNC_PROPAGATE"

  end subroutine sub_comm


  !> Error in one group, stop request in another one, no exception in the remaining ones
  !!
  !! The ranks are split into (up to) four groups. Group 0 (containing the raising rank) raises an
  !! error, group 1 a stop request. After the synchronization over the parent communicator, the
  !! raising ranks of both groups must keep their own exceptions, all other ranks must have a
  !! peer_request_t.
  !!
  subroutine stop_and_error(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: down_frame
    type(MPI_Comm) :: subcomm
    integer :: rank, color

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_rank(comm, rank)
    color = modulo(rank - raising_rank, 4)
    call MPI_Comm_split(comm, color, rank, subcomm)
    select case (color)
    case (0)
      call raise_on_rank(down_frame, subcomm, 0)
    case (1)
      call raise_on_rank(down_frame, subcomm, 0, stop=.true.)
    case default
      call raise_on_rank(down_frame, subcomm, -1)
    end select
    call MPI_Comm_free(subcomm)
    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)
    error stop "stop_and_error: Passed FEXCEPT_MPI_SYNC_PROPAGATE"

  end subroutine stop_and_error


  !> Catches the exceptions of stop_and_error and re-raises them, if any of them is an error
  !!
  !! The kinds of the caught exceptions differ from rank to rank, so the decision whether to
  !! re-raise is based on a reduction over all ranks, in order to be the same everywhere.
  !!
  subroutine catch_and_reraise(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: down_frame
    type(exception_t), allocatable :: exc
    integer :: failstat

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call stop_and_error(down_frame, comm)
    FEXCEPT_MPI_CATCH(down_frame, exc)
    failstat = merge(1, 0, exc_kind(exc) == kinds%error)
    call MPI_Allreduce(MPI_IN_PLACE, failstat, 1, MPI_INTEGER, MPI_MAX, comm)
    if (failstat /= 0) then
      FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)
      error stop "catch_and_reraise: Passed FEXCEPT_MPI_SYNC_RAISE_EXCEPTION"
    end if
    error stop "catch_and_reraise: No error found on any rank"

  end subroutine catch_and_reraise


  !> Calls a serial routine raising an error on one rank only
  subroutine serial_callee(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: down_frame
    integer :: rank

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_rank(comm, rank)
    call serial_raise(down_frame, rank == raising_rank)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(down_frame, up_frame)
    error stop "serial_callee: Passed FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL"

  end subroutine serial_callee


  !> Calls a serial routine raising an error on some ranks only
  subroutine serial_callee_some_ranks(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: down_frame
    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_rank(comm, rank)
    if (rank == raising_rank) then
      ! Rank-local branch: catch the exception, synchronize after the branch
      call serial_raise(down_frame, .true.)
      FEXCEPT_CATCH(down_frame, exc)
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)
    error stop "serial_callee_some_ranks: Passed FEXCEPT_MPI_SYNC_RAISE_EXCEPTION"

  end subroutine serial_callee_some_ranks


  !> Raises an error on a sub-communicator and passes it to the parent via a serial routine
  subroutine serial_round_trip(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: down_frame
    type(MPI_Comm) :: subcomm
    integer :: rank, color, raiser

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_rank(comm, rank)
    color = modulo(rank, 2)
    call MPI_Comm_split(comm, color, rank, subcomm)
    ! Only the group containing the raising rank raises
    if (color == raising_group) then
      raiser = raising_group_rank
    else
      raiser = -1
    end if
    call serial_calling_mpi(down_frame, subcomm, raiser)
    call MPI_Comm_free(subcomm)
    ! Ranks of the other group (no error in the serial routine) obtain a placeholder here
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(down_frame, up_frame)
    error stop "serial_round_trip: Passed FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL"

  end subroutine serial_round_trip


  !-------------------------------------------------------------------------------------------------
  ! Misuse cases
  !-------------------------------------------------------------------------------------------------


  !> Misuse: upstream exception frame not initialized
  subroutine missing_init_frame(up_frame, comm)

    !> Upstream exception frame (intentionally not initialized)
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    ! Missing: FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

  end subroutine missing_init_frame


  !> Misuse: downstream frame not handled
  subroutine unhandled(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: down_frame

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)
    call raise_on_rank(down_frame, comm, -1)
    ! Missing: handling of down_frame

  end subroutine unhandled


  !> Misuse: upstream frame passed on directly
  subroutine pass_upstream(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)
    call raise_on_rank(up_frame, comm, -1)

  end subroutine pass_upstream


  !> Misuse: serial callee does not initialize its upstream frame
  subroutine serial_missing_init(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: down_frame

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)
    call serial_no_init(down_frame)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(down_frame, up_frame)

  end subroutine serial_missing_init


  !> Misuse: upstream frame not initialized before propagating from a serial frame into it
  subroutine upstream_missing_init(up_frame, comm)

    !> Upstream exception frame (intentionally not initialized)
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: down_frame

    ! Missing: FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)
    call serial_raise(down_frame, .false.)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(down_frame, up_frame)

  end subroutine upstream_missing_init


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


  !> Returns the kind of the exception status expected on a given rank
  !!
  !! The ranks raising an error or a stop request keep their own exceptions, all other ranks obtain
  !! a placeholder.
  !!
  pure function raised_kind(rank, error_rank, stop_rank) result(res)

    !> Rank for which the kind should be returned
    integer, intent(in) :: rank

    !> Rank raising an error (default: none)
    integer, optional, intent(in) :: error_rank

    !> Rank raising a stop request (default: none)
    integer, optional, intent(in) :: stop_rank

    !> Expected kind of the exception status (component of kinds)
    integer :: res

    res = kinds%peer
    if (present(error_rank)) then
      if (rank == error_rank) res = kinds%error
    end if
    if (present(stop_rank)) then
      if (rank == stop_rank) res = kinds%stop
    end if

  end function raised_kind


  !> Raises an error (or a stop request) on a given rank (nothing if rank is not present in the
  !! communicator)
  subroutine raise_on_rank(up_frame, comm, raiser, stop)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Rank (within comm) raising the exception (negative: no rank raises)
    integer, intent(in) :: raiser

    !> Whether a stop request should be raised instead of an error (default: .false.)
    logical, optional, intent(in) :: stop

    type(exception_t), allocatable :: exc
    integer :: rank
    logical :: stop_

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    stop_ = .false.
    if (present(stop)) stop_ = stop
    call MPI_Comm_rank(comm, rank)
    if (rank == raiser) then
      if (stop_) then
        FEXCEPT_CREATE_EXCEPTION(exc, stop_request_t(message="Stop requested on raising rank"))
      else
        FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Error on raising rank"))
      end if
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine raise_on_rank


  !> Serial routine (e.g. a callback with a fixed interface) calling an MPI-aware routine
  subroutine serial_calling_mpi(up_frame, comm, raiser)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Rank (within comm) raising the exception (negative: no rank raises)
    integer, intent(in) :: raiser

    type(mpi_down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

    call raise_on_rank(down_frame, comm, raiser)
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(down_frame, up_frame)
    if (raiser >= 0) error stop "serial_calling_mpi: Passed FEXCEPT_MPI_PROPAGATE_TO_SERIAL"

  end subroutine serial_calling_mpi


  !> Serial routine raising an error on demand
  subroutine serial_raise(up_frame, raise)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    !> Whether an error should be raised
    logical, intent(in) :: raise

    FEXCEPT_INIT_UP_FRAME(up_frame)
    if (raise) then
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Error in serial routine"))
    end if

  end subroutine serial_raise


  !> Serial routine missing the initialization of its upstream frame
  subroutine serial_no_init(up_frame)

    !> Upstream exception frame (intentionally not initialized)
    class(exception_frame_t), intent(inout) :: up_frame

  end subroutine serial_no_init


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

end module mpi_cases


!> Runs the MPI test case given as command line argument and checks the result on all ranks
program test_mpi_cases
  use mpi_f08
  use fexcept_mpi, only : exception_t, mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE
  use mpi_cases, only : expectation_t, run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc
  type(expectation_t) :: expected
  integer :: failstat

  call MPI_Init()
  call get_command_argument(1, case)

  frame_guard: block
    type(mpi_down_frame_t) :: down_frame
    call run_case(down_frame, MPI_COMM_WORLD, trim(case), expected)
    FEXCEPT_MPI_CATCH(down_frame, exc)
  end block frame_guard

  ! The test passes only if the result was as expected on all ranks (failure status 0 everywhere)
  call expected%check(exc, MPI_COMM_WORLD, failstat)
  call MPI_Allreduce(MPI_IN_PLACE, failstat, 1, MPI_INTEGER, MPI_MAX, MPI_COMM_WORLD)

  call MPI_Finalize()
  if (failstat /= 0) error stop 1

end program test_mpi_cases
