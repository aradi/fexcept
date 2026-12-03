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
  use fexcept_mpi, only : exception_t, general_error_t, stop_request_t, peer_request_t,&
      & exception_frame_t, down_frame_t => FEXCEPT_FRAME_TYPE, mpi_exception_frame_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_FRAME_TYPE
  implicit none (type, external)

  private
  public :: run_case, exc_kind, raising_rank
  public :: kinds

  !> Kinds of the exception status on a rank (as determined by exc_kind())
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

  !> Rank raising the error in the test cases
  integer, parameter :: raising_rank = 0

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


  !> Runs a given test case, returns the kind of the exception status expected on the actual rank
  subroutine run_case(excf, comm, case, expected_kind)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Name of the test case to run
    character(*), intent(in) :: case

    !> Expected kind of the exception status on the actual rank (component of kinds)
    integer, intent(out) :: expected_kind

    type(mpi_down_frame_t) :: excf_down
    integer :: rank
    logical :: raised_globally, expect_stop

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    raised_globally = .true.
    expect_stop = .false.

    select case (case)

    case ("no_error")
      raised_globally = .false.
      call raise_on_rank(excf_down, comm, -1)

    case ("single_level")
      call raise_on_rank(excf_down, comm, raising_rank)

    case ("double_create")
      ! Two exceptions created before synchronization: the first one must be kept
      call double_create(excf_down, comm)

    case ("two_sync_points")
      ! Error after a first (error-free) synchronization point
      call two_sync_points(excf_down, comm)

    case ("pass_through")
      ! Error passed up through multiple levels on the same communicator
      call pass_through(excf_down, comm, 3)

    case ("dup_comm")
      ! Downstream routine uses a duplicate (congruent) communicator
      call dup_comm(excf_down, comm)

    case ("sub_comm")
      ! Error only on one sub-communicator: it must be propagated to all ranks of the parent
      call sub_comm(excf_down, comm)

    case ("stop_request")
      ! Stop request on one rank: all others must obtain a placeholder
      expect_stop = .true.
      call raise_on_rank(excf_down, comm, raising_rank, stop=.true.)

    case ("stop_sub_comm")
      ! Stop request only on one sub-communicator: it must be propagated to all ranks of the parent
      expect_stop = .true.
      call sub_comm(excf_down, comm, stop=.true.)

    case ("stop_and_error")
      ! Error and stop request in different groups: each rank must keep its own exception
      call stop_and_error(excf_down, comm)

    case ("catch_and_reraise")
      ! As stop_and_error, but caught and re-raised, as an error is present on some rank
      call catch_and_reraise(excf_down, comm)

    case ("serial_callee")
      ! Error raised in a serial routine on one rank only
      call serial_callee(excf_down, comm)

    case ("serial_callee_some_ranks")
      ! Serial routine raising an error, called on some ranks only
      call serial_callee_some_ranks(excf_down, comm)

    case ("serial_round_trip")
      ! Error on a sub-communicator, passed through a serial routine to the parent communicator
      call serial_round_trip(excf_down, comm)

    case ("fail_missing_init_frame")
      ! Called routine does not initialize its upstream exception frame (no error raised)
      raised_globally = .false.
      call missing_init_frame(excf_down, comm)

    case ("fail_unhandled_reuse")
      ! Downstream exception frame passed again without having been propagated (no error raised)
      raised_globally = .false.
      call raise_on_rank(excf_down, comm, -1)
      call raise_on_rank(excf_down, comm, -1)

    case ("fail_unhandled")
      ! Downstream exception frame goes out of scope without having been handled (no error raised)
      raised_globally = .false.
      call unhandled(excf_down, comm)

    case ("fail_pass_upstream")
      ! Upstream frame passed on directly instead of a local downstream frame (no error raised)
      raised_globally = .false.
      call pass_upstream(excf_down, comm)

    case ("fail_serial_missing_init")
      ! Serial routine does not initialize its upstream frame (no error raised)
      raised_globally = .false.
      call serial_missing_init(excf_down, comm)

    case default
      error stop "Unknown test case"

    end select

    if (.not. raised_globally) then
      expected_kind = kinds%none
    else if (rank == raising_rank) then
      expected_kind = merge(kinds%stop, kinds%error, expect_stop)
    else if ((case == "stop_and_error" .or. case == "catch_and_reraise")&
        & .and. rank == raising_rank + 1) then
      ! Rank requesting the stop in stop_and_error
      expected_kind = kinds%stop
    else
      expected_kind = kinds%peer
    end if
    FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)

  end subroutine run_case


  !> Raises an error (or a stop request) on a given rank (nothing if rank is not present in the
  !! communicator)
  subroutine raise_on_rank(excf, comm, raiser, stop)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Rank (within comm) raising the exception (negative: no rank raises)
    integer, intent(in) :: raiser

    !> Whether a stop request should be raised instead of an error (default: .false.)
    logical, optional, intent(in) :: stop

    type(exception_t), allocatable :: exc
    integer :: rank
    logical :: stop_

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    stop_ = .false.
    if (present(stop)) stop_ = stop
    call MPI_Comm_rank(comm, rank)
    if (rank == raiser) then
      if (stop_) then
        FEXCEPT_CREATE_EXC(exc, stop_request_t(message="Stop requested on raising rank"))
      else
        FEXCEPT_CREATE_EXC(exc, general_error_t(message="Error on raising rank"))
      end if
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)

  end subroutine raise_on_rank


  !> Creates two exceptions before synchronizing; the first one must be kept
  !!
  !! The second error is a peer_request_t, so that keeping it (instead of the first one) on the
  !! raising rank is detected by the error status check of the main program.
  !!
  subroutine double_create(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    if (rank == raising_rank) then
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="First error"))
      FEXCEPT_CREATE_EXC(exc, peer_request_t())
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)
    error stop "double_create: Passed FEXCEPT_MPI_SYNC_RAISE_EXC"

  end subroutine double_create


  !> Raises an error after an error-free synchronization point
  subroutine two_sync_points(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_FRAME(excf, comm)
    call MPI_Comm_rank(comm, rank)

    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)

    if (rank == raising_rank) then
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="Error after first sync point"))
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)
    error stop "two_sync_points: Passed second FEXCEPT_MPI_SYNC_RAISE_EXC"

  end subroutine two_sync_points


  !> Passes the exception through multiple levels on the same communicator
  recursive subroutine pass_through(excf, comm, levels)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Number of further levels to pass the exception through
    integer, intent(in) :: levels

    type(mpi_down_frame_t) :: excf_down

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    if (levels > 0) then
      call pass_through(excf_down, comm, levels - 1)
    else
      call raise_on_rank(excf_down, comm, raising_rank)
    end if
    FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)
    error stop "pass_through: Passed FEXCEPT_MPI_SYNC_PROPAGATE"

  end subroutine pass_through


  !> Raises an error in a routine using a duplicate of the communicator
  subroutine dup_comm(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: excf_down
    type(MPI_Comm) :: dupcomm

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_dup(comm, dupcomm)
    call raise_on_rank(excf_down, dupcomm, raising_rank)
    call MPI_Comm_free(dupcomm)
    FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)
    error stop "dup_comm: Passed FEXCEPT_MPI_SYNC_PROPAGATE"

  end subroutine dup_comm


  !> Raises an error in one of two sub-communicators
  subroutine sub_comm(excf, comm, stop)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Whether a stop request should be raised instead of an error (default: .false.)
    logical, optional, intent(in) :: stop

    type(mpi_down_frame_t) :: excf_down
    type(MPI_Comm) :: subcomm
    integer :: rank, color

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    color = modulo(rank, 2)
    call MPI_Comm_split(comm, color, rank, subcomm)
    ! Only the group containing the raising rank raises
    if (color == modulo(raising_rank, 2)) then
      call raise_on_rank(excf_down, subcomm, raising_rank / 2, stop=stop)
    else
      call raise_on_rank(excf_down, subcomm, -1)
    end if
    call MPI_Comm_free(subcomm)
    FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)
    error stop "sub_comm: Passed FEXCEPT_MPI_SYNC_PROPAGATE"

  end subroutine sub_comm


  !> Error in one group, stop request in another one, no exception in the remaining ones
  !!
  !! The ranks are split into (up to) four groups. Group 0 (containing the raising rank) raises an
  !! error, group 1 a stop request. After the synchronization over the parent communicator, the
  !! raising ranks of both groups must keep their own exceptions, all other ranks must have a
  !! peer_request_t.
  !!
  subroutine stop_and_error(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: excf_down
    type(MPI_Comm) :: subcomm
    integer :: rank, color

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    color = modulo(rank - raising_rank, 4)
    call MPI_Comm_split(comm, color, rank, subcomm)
    select case (color)
    case (0)
      call raise_on_rank(excf_down, subcomm, 0)
    case (1)
      call raise_on_rank(excf_down, subcomm, 0, stop=.true.)
    case default
      call raise_on_rank(excf_down, subcomm, -1)
    end select
    call MPI_Comm_free(subcomm)
    FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)
    error stop "stop_and_error: Passed FEXCEPT_MPI_SYNC_PROPAGATE"

  end subroutine stop_and_error


  !> Catches the exceptions of stop_and_error and re-raises them, if any of them is an error
  !!
  !! The kinds of the caught exceptions differ from rank to rank, so the decision whether to re-raise
  !! is based on a reduction over all ranks, in order to be the same everywhere.
  !!
  subroutine catch_and_reraise(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc
    logical :: has_error_local, has_error_global

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call stop_and_error(excf_down, comm)
    FEXCEPT_MPI_CATCH(excf_down, exc)
    has_error_local = exc_kind(exc) == kinds%error
    call MPI_Allreduce(has_error_local, has_error_global, 1, MPI_LOGICAL, MPI_LOR, comm)
    if (has_error_global) then
      FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)
      error stop "catch_and_reraise: Passed FEXCEPT_MPI_SYNC_RAISE_EXC"
    end if
    error stop "catch_and_reraise: No error found on any rank"

  end subroutine catch_and_reraise


  !> Calls a serial routine raising an error on one rank only
  subroutine serial_callee(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: excf_down
    integer :: rank

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    call serial_raise(excf_down, rank == raising_rank)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)
    error stop "serial_callee: Passed FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL"

  end subroutine serial_callee


  !> Calls a serial routine raising an error on some ranks only
  subroutine serial_callee_some_ranks(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    if (rank == raising_rank) then
      ! Rank-local branch: catch the exception, synchronize after the branch
      call serial_raise(excf_down, .true.)
      FEXCEPT_CATCH(excf_down, exc)
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)
    error stop "serial_callee_some_ranks: Passed FEXCEPT_MPI_SYNC_RAISE_EXC"

  end subroutine serial_callee_some_ranks


  !> Raises an error on a sub-communicator and passes it to the parent via a serial routine
  subroutine serial_round_trip(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: excf_down
    type(MPI_Comm) :: subcomm
    integer :: rank, color, raiser

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    color = modulo(rank, 2)
    call MPI_Comm_split(comm, color, rank, subcomm)
    ! Only the group containing the raising rank raises
    if (color == modulo(raising_rank, 2)) then
      raiser = raising_rank / 2
    else
      raiser = -1
    end if
    call serial_calling_mpi(excf_down, subcomm, raiser)
    call MPI_Comm_free(subcomm)
    ! Ranks of the other group (no error in the serial routine) obtain a placeholder here
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)
    error stop "serial_round_trip: Passed FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL"

  end subroutine serial_round_trip


  !> Serial routine (e.g. a callback with a fixed interface) calling an MPI-aware routine
  subroutine serial_calling_mpi(excf, comm, raiser)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    !> Rank (within comm) raising the exception (negative: no rank raises)
    integer, intent(in) :: raiser

    type(mpi_down_frame_t) :: excf_down

    FEXCEPT_INIT_FRAME(excf)

    call raise_on_rank(excf_down, comm, raiser)
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(excf_down, excf)
    if (raiser >= 0) error stop "serial_calling_mpi: Passed FEXCEPT_MPI_PROPAGATE_TO_SERIAL"

  end subroutine serial_calling_mpi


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
  subroutine missing_init_frame(excf, comm)

    !> Upstream exception frame (intentionally not initialized)
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    ! Missing: FEXCEPT_MPI_INIT_FRAME(excf, comm)

  end subroutine missing_init_frame


  !> Misuse: downstream frame not handled
  subroutine unhandled(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: excf_down

    FEXCEPT_MPI_INIT_FRAME(excf, comm)
    call raise_on_rank(excf_down, comm, -1)
    ! Missing: handling of excf_down

  end subroutine unhandled


  !> Misuse: upstream frame passed on directly
  subroutine pass_upstream(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    FEXCEPT_MPI_INIT_FRAME(excf, comm)
    call raise_on_rank(excf, comm, -1)

  end subroutine pass_upstream


  !> Misuse: serial callee does not initialize its upstream frame
  subroutine serial_missing_init(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(down_frame_t) :: excf_down

    FEXCEPT_MPI_INIT_FRAME(excf, comm)
    call serial_no_init(excf_down)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(excf_down, excf)

  end subroutine serial_missing_init


  !> Serial routine missing the initialization of its upstream frame
  subroutine serial_no_init(excf)

    !> Upstream exception frame (intentionally not initialized)
    class(exception_frame_t), intent(inout) :: excf

  end subroutine serial_no_init

end module mpi_cases


!> Runs the MPI test case given as command line argument and checks the result on all ranks
program test_mpi_cases
  use mpi_f08
  use fexcept_mpi, only : exception_t, propagation_info_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_FRAME_TYPE
  use mpi_cases, only : run_case, exc_kind, raising_rank
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc
  integer :: rank, expected_kind, own_kind, expected_steps
  logical :: ok, all_ok

  call MPI_Init()
  call MPI_Comm_rank(MPI_COMM_WORLD, rank)
  call get_command_argument(1, case)

  guard: block
    type(mpi_down_frame_t) :: excf_down
    call run_case(excf_down, MPI_COMM_WORLD, trim(case), expected_kind)
    FEXCEPT_MPI_CATCH(excf_down, exc)
  end block guard

  ! Kind of the own exception
  own_kind = exc_kind(exc)
  ok = own_kind == expected_kind
  if (.not. ok) write(*, "(a, i0, a, i0, a, i0)") "Rank ", rank, ": unexpected exception kind ",&
      & own_kind, " instead of ", expected_kind

  ! Number of recorded propagation steps (recorded by checked frames only)
  if (case == "serial_round_trip" .and. allocated(exc)) then
#if FEXCEPT_DEBUG
    if (rank == raising_rank) then
      ! Sync raise, propagation to serial, propagation from serial and final propagation
      expected_steps = 4
    else if (modulo(rank, 2) == modulo(raising_rank, 2)) then
      ! Placeholder created at the sync raise in the sub-communicator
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
      write(*, "(a, i0, a, i0, a, i0)") "Rank ", rank, ": unexpected number of propagation steps ",&
          & num_steps(exc), " instead of ", expected_steps
    end if
  end if

  ! The test passes only if the result was as expected on all ranks
  call MPI_Allreduce(ok, all_ok, 1, MPI_LOGICAL, MPI_LAND, MPI_COMM_WORLD)

  call MPI_Finalize()
  if (.not. all_ok) error stop 1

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

end program test_mpi_cases
