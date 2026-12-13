! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_mpi.fpp"

!> Project B: compiled in debug mode (FEXCEPT_DEBUG=1), using MPI routines of project A
!! (production mode)
!!
!! Usage: test_mpi_mixed <case>
!!
!! Positive cases print the exception arriving at the top level on rank 0 (or "No exception"),
!! negative cases (prefixed with "fail_") must be detected via ERROR STOP.
!!
module mpi_proj_b
  use mpi_f08, only : MPI_Comm
  use fexcept_mpi, only : mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE, mpi_exception_frame_t
  use mpi_proj_a, only : a_missing_init, a_raise_on_rank0, a_sloppy
  implicit none (type, external)

  private
  public :: run_case

contains


  !> Runs a given test case
  subroutine run_case(up_frame, comm, case)
    class(mpi_exception_frame_t), intent(inout) :: up_frame
    type(MPI_Comm), intent(in) :: comm
    character(*), intent(in) :: case

    type(mpi_down_frame_t) :: down_frame

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    select case (case)

    case ("no_error")
      call a_raise_on_rank0(down_frame, comm, .false.)
      FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

    case ("error_from_a")
      ! B calls A, A raises on rank 0, B propagates
      call a_raise_on_rank0(down_frame, comm, .true.)
      FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

    case ("a_sloppy")
      ! A violates the rules internally (on its own frames): must not stop
      call a_sloppy(down_frame, comm)
      FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

    case ("fail_reuse")
      ! B passes its unhandled frame to A again: detected in A's FEXCEPT_MPI_INIT_UP_FRAME
      call a_raise_on_rank0(down_frame, comm, .false.)
      call a_raise_on_rank0(down_frame, comm, .false.)
      FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

    case ("fail_a_missing_init")
      ! A misses FEXCEPT_MPI_INIT_UP_FRAME on B's frame: detected at B's propagation
      call a_missing_init(down_frame, comm)
      FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

    case default
      error stop "Unknown test case"

    end select

  end subroutine run_case

end module mpi_proj_b


!> Runs the mixed-mode MPI test case given as command line argument
program test_mpi_mixed
  use mpi_f08, only : MPI_Comm_rank, MPI_COMM_WORLD, MPI_Finalize, MPI_Init
  use fexcept_mpi, only : exception_t, mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE
  use mpi_proj_b, only : run_case
  implicit none (type, external)

  character(100) :: case
  type(exception_t), allocatable :: exc
  integer :: rank

  call MPI_Init()
  call MPI_Comm_rank(MPI_COMM_WORLD, rank)
  call get_command_argument(1, case)

  frame_guard: block
    type(mpi_down_frame_t) :: down_frame
    call run_case(down_frame, MPI_COMM_WORLD, trim(case))
    FEXCEPT_MPI_CATCH(down_frame, exc)
  end block frame_guard

  if (rank == 0) then
    if (allocated(exc)) then
      write(*, "(4a)") "Exception: ", exc%error%as_string(), " @ ", exc%location%as_string()
    else
      write(*, "(a)") "No exception"
    end if
  end if

  call MPI_Finalize()

end program test_mpi_mixed
