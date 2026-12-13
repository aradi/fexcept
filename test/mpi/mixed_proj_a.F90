! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_mpi.fpp"

!> Project A: always compiled in production mode (FEXCEPT_DEBUG=0), MPI routines
module mpi_proj_a
  use mpi_f08, only : MPI_Comm, MPI_Comm_rank
  use fexcept_mpi, only : exception_t, general_error_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE, mpi_exception_frame_t
  implicit none (type, external)

  private
  public :: a_raise_on_rank0, a_missing_init, a_sloppy

contains


  !> Raises an error on rank 0 on request
  subroutine a_raise_on_rank0(up_frame, comm, raise)
    class(mpi_exception_frame_t), intent(inout) :: up_frame
    type(MPI_Comm), intent(in) :: comm
    logical, intent(in) :: raise

    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)
    call MPI_Comm_rank(comm, rank)
    if (raise .and. rank == 0) then
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Error from A"))
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine a_raise_on_rank0


  !> Bug in A: missing FEXCEPT_MPI_INIT_UP_FRAME
  subroutine a_missing_init(up_frame, comm)
    class(mpi_exception_frame_t), intent(inout) :: up_frame
    type(MPI_Comm), intent(in) :: comm

  end subroutine a_missing_init


  !> Bug in A: ignores exceptions of called routines and reuses an unhandled frame
  subroutine a_sloppy(up_frame, comm)
    class(mpi_exception_frame_t), intent(inout) :: up_frame
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: down_frame

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)
    call a_raise_on_rank0(down_frame, comm, .true.)
    ! Missing: handling of down_frame, reusing the unhandled frame
    call a_raise_on_rank0(down_frame, comm, .false.)
    ! Missing: handling of down_frame, frame goes out of scope

  end subroutine a_sloppy

end module mpi_proj_a
