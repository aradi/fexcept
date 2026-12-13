! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_optmpi.fpp"

!> Test cases for the optional MPI exception frames (compiled with MPI enabled and disabled)
!!
!! Usage: test_optmpi_<mode>_cases <case>
!!
!! In the positive cases (except no_error), rank 0 raises an error, which must arrive at the top
!! level as its own exception (with the location of its creation) on rank 0 and as a placeholder on
!! all other ranks. Negative cases (prefixed with "fail_") contain a misuse that must be detected in
!! debug mode via ERROR STOP.
!!
module optmpi_cases
#if FEXCEPT_OPTMPI_WITH_MPI
  use mpi_f08, only : MPI_Comm
#endif
  use FEXCEPT_OPTMPI_MODULE, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t,&
      & exception_t, general_error_t, optmpi_down_frame_t => FEXCEPT_OPTMPI_DOWN_FRAME_TYPE,&
      & optmpi_exception_frame_t
  implicit none (type, external)

  private
  public :: comm_t, run_case, expected_line

  !> Communicator wrapper existing in both modes (as provided by the client code)
  type :: comm_t
#if FEXCEPT_OPTMPI_WITH_MPI
    type(MPI_Comm) :: comm
#endif
    integer :: rank = 0
  end type comm_t

  !> Source line of the exception expected on rank 0
  integer :: expected_line = 0

contains


  !-------------------------------------------------------------------------------------------------
  ! Test driver
  !-------------------------------------------------------------------------------------------------


  !> Runs a given test case
  subroutine run_case(up_frame, comm, case)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm
    character(*), intent(in) :: case

    type(optmpi_down_frame_t) :: down_frame
    type(down_frame_t) :: serial_down_frame

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)

    select case (case)
    case ("no_error")
      call raise_on_rank(down_frame, comm, -1)
    case ("sync_raise")
      call pass_through(down_frame, comm)
    case ("serial_callee")
      ! Serial routine called on all ranks
      call serial_raise(serial_down_frame, comm%rank == 0)
      FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL(serial_down_frame, up_frame)
      call raise_on_rank(down_frame, comm, -1)
    case ("serial_callee_some_ranks")
      call serial_callee_some_ranks(down_frame, comm)
    case ("fixed_serial_interface")
      ! Collective routine with a serial frame in its interface
      call collective_with_serial_frame(serial_down_frame, comm)
      FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL(serial_down_frame, up_frame)
      call raise_on_rank(down_frame, comm, -1)
    case ("fail_missing_init")
      call missing_init(down_frame)
    case ("fail_unhandled")
      call unhandled(down_frame, comm)
    case ("fail_upstream_missing_init")
      call upstream_missing_init(down_frame)
    case default
      error stop "Unknown test case"
    end select
    FEXCEPT_OPTMPI_SYNC_PROPAGATE(down_frame, up_frame)

  end subroutine run_case


  !-------------------------------------------------------------------------------------------------
  ! Test cases
  !-------------------------------------------------------------------------------------------------


  !> Passes an error raised on rank 0 upwards
  subroutine pass_through(up_frame, comm)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm

    type(optmpi_down_frame_t) :: down_frame

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)
    call raise_on_rank(down_frame, comm, 0)
    FEXCEPT_OPTMPI_SYNC_PROPAGATE(down_frame, up_frame)
    error stop "pass_through: Passed FEXCEPT_OPTMPI_SYNC_PROPAGATE"

  end subroutine pass_through


  !> Calls a serial routine on rank 0 only
  subroutine serial_callee_some_ranks(up_frame, comm)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm

    type(exception_t), allocatable :: exc

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)
    if (comm%rank == 0) then
      block
        type(down_frame_t) :: down_frame
        call serial_raise(down_frame, .true.)
        FEXCEPT_CATCH(down_frame, exc)
      end block
    end if
    FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION(up_frame, exc)
    error stop "serial_callee_some_ranks: Passed FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION"

  end subroutine serial_callee_some_ranks


  !> Collective routine with a serial frame in its interface
  subroutine collective_with_serial_frame(up_frame, comm)
    class(exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm

    type(optmpi_down_frame_t) :: down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call raise_on_rank(down_frame, comm, 0)
    FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL(down_frame, up_frame)
    error stop "collective_with_serial_frame: Passed FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL"

  end subroutine collective_with_serial_frame


  !-------------------------------------------------------------------------------------------------
  ! Misuse cases
  !-------------------------------------------------------------------------------------------------


  !> Misuse: the frame is not initialized
  subroutine missing_init(up_frame)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame

  end subroutine missing_init


  !> Misuse: a local frame goes out of scope without having been handled
  subroutine unhandled(up_frame, comm)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)
    block
      type(optmpi_down_frame_t) :: down_frame
      call raise_on_rank(down_frame, comm, -1)
    end block

  end subroutine unhandled


  !> Misuse: the frame is not initialized before propagating from a serial frame into it
  subroutine upstream_missing_init(up_frame)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame

    call serial_raise(down_frame, .false.)
    FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL(down_frame, up_frame)

  end subroutine upstream_missing_init


  !-------------------------------------------------------------------------------------------------
  ! Helpers
  !-------------------------------------------------------------------------------------------------


  !> Raises an error on a given rank (on none, if the rank does not exist)
  subroutine raise_on_rank(up_frame, comm, raiser)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm
    integer, intent(in) :: raiser

    type(exception_t), allocatable :: exc

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)
    if (comm%rank == raiser) then
      expected_line = __LINE__ + 1
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Raised error"))
    end if
    FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine raise_on_rank


  !> Serial routine raising an error if requested
  subroutine serial_raise(up_frame, raise)
    class(exception_frame_t), intent(inout) :: up_frame
    logical, intent(in) :: raise

    FEXCEPT_INIT_UP_FRAME(up_frame)
    if (raise) then
      expected_line = __LINE__ + 1
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Raised error"))
    end if

  end subroutine serial_raise

end module optmpi_cases


!> Runs the test case given as command line argument and checks the result on all ranks
program test_optmpi_cases
#if FEXCEPT_OPTMPI_WITH_MPI
  use mpi_f08
#endif
  use FEXCEPT_OPTMPI_MODULE, only : exception_t, general_error_t,&
      & optmpi_down_frame_t => FEXCEPT_OPTMPI_DOWN_FRAME_TYPE, peer_request_t
  use optmpi_cases, only : comm_t, expected_line, run_case
  implicit none (type, external)

  character(100) :: case
  type(comm_t) :: comm
  type(exception_t), allocatable :: exc
  integer :: failstat
  logical :: ok

#if FEXCEPT_OPTMPI_WITH_MPI
  call MPI_Init()
  comm%comm = MPI_COMM_WORLD
  call MPI_Comm_rank(comm%comm, comm%rank)
#endif
  call get_command_argument(1, case)

  frame_guard: block
    type(optmpi_down_frame_t) :: down_frame
    call run_case(down_frame, comm, trim(case))
    FEXCEPT_OPTMPI_CATCH(down_frame, exc)
  end block frame_guard

  ok = allocated(exc) .neqv. (case == "no_error")
  if (ok .and. allocated(exc)) then
    select type (error => exc%error)
    type is (peer_request_t)
      ok = comm%rank /= 0
    type is (general_error_t)
      ok = comm%rank == 0 .and. exc%location%line == expected_line
    class default
      ok = .false.
    end select
  end if
  if (.not. ok) write(*, "(a, i0, a)") "Rank ", comm%rank, ": unexpected exception status"

  ! The test passes only if the result was as expected on all ranks (failure status 0 everywhere)
  failstat = merge(0, 1, ok)
#if FEXCEPT_OPTMPI_WITH_MPI
  call MPI_Allreduce(MPI_IN_PLACE, failstat, 1, MPI_INTEGER, MPI_MAX, comm%comm)
  call MPI_Finalize()
#endif
  if (failstat /= 0) error stop 1

end program test_optmpi_cases
