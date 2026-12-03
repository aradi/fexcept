! Licensed under the BSD Zero Clause License:
! may be freely copied, modified and used without attribution.
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: 0BSD

#include "fexcept_mpi.fpp"

!> Demonstrates the basic usage of MPI exceptions
!!
!! The even ranks raise an exception, the odd ones obtain a placeholder. Run it with at least 2
!! processes, e.g. mpirun -np 2 example_mpi_simple
!!
program example_mpi_simple
  use mpi_f08
  use fexcept_mpi, only : exception_t, error_t, general_error_t, mpi_exception_frame_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_FRAME_TYPE
  implicit none (type, external)

  type(MPI_Comm) :: comm
  type(exception_t), allocatable :: exc
  character(1024) :: buffer

  call mpi_init()
  comm = MPI_COMM_WORLD

  ! The block construct ensures that the exception frame goes out of scope before the program
  ! finishes. This makes sure that you get an error (in DEBUG mode) if the frame was not checked for
  ! an exception. The error occurs independently of whether the frame actually contained
  ! an exception or not.
  guard: block
    type(mpi_down_frame_t) :: excf_down
    call main(excf_down, comm)
    FEXCEPT_MPI_CATCH(excf_down, exc)
  end block guard

  if (allocated(exc)) then
    call write_rank_message(comm, "Exception occurred: ")
    call write_rank_message(comm, "Message: " // exc%error%as_string())
    write(buffer, "(2a)") "Location: ", exc%location%as_string()
    call write_rank_message(comm, trim(buffer))
  end if

  call mpi_finalize()

  if (allocated(exc)) stop 1, quiet=.true.

contains


  !> The main routine
  subroutine main(excf, comm)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> MPI communicator
    type(mpi_comm), intent(in) :: comm

    ! Exception frame to be passed downstream (to the routines called from here)
    type(mpi_down_frame_t) :: excf_down

    ! The upstream exception frame must be initialized as the first statement of the routine
    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call write_rank_message(&
        & comm, "Calling a routine which might raise an exception, but actually will not")
    call routine_with_exception(excf_down, comm, raise=.false.)
    FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)

    call write_rank_message(&
        & comm, "Calling the same routine with the exception actually being raised on some ranks")
    call routine_with_exception(excf_down, comm, raise=.true.)
    FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)

    call write_rank_message(&
        & comm, "You should not see this, as the raised exception has already been propagated")

  end subroutine main


  !> A routine that raises an exception on request
  subroutine routine_with_exception(excf, comm, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> MPI communicator
    type(MPI_Comm), intent(in) :: comm

    !> Whether the routine should raise an exception
    logical, intent(in) :: raise

    ! Rank-local exception (unallocated if there is none)
    type(exception_t), allocatable :: exc

    integer :: rank
    logical :: is_raising_rank

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    is_raising_rank = modulo(rank, 2) == 0

    if (raise .and. is_raising_rank) then
      ! No synchronization possible here, as this branch is not executed on all ranks.
      ! The exception is kept locally and synchronized at the next opportunity. Do not return before
      ! the synchronization, as the exception would be lost.
      call write_rank_message(comm, "Creating exception")
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="Exception raised for demonstration"))
    else
      call write_rank_message(comm, "No error on this rank")
    end if

    ! This line is executed by all ranks: synchronize and raise if an error occurred (an exc
    ! instance was allocated) on any of them.
    call write_rank_message(comm, "Before raising")
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)
    call write_rank_message(comm, "After raising (only seen if no rank raised an error)")

  end subroutine routine_with_exception


  !> Writes a message prefixed with the rank and a message counter
  subroutine write_rank_message(comm, msg)

    !> Communicator to determine the rank from
    type(MPI_Comm), intent(in) :: comm

    !> Message to write
    character(*), intent(in) :: msg

    integer :: rank
    integer, save :: counter = 0

    counter = counter + 1
    call MPI_Comm_rank(comm, rank)
    write(*, "(i2.2, a, i3.3, 2a)") rank, ".", counter, "| ", msg
  
  end subroutine write_rank_message

end program example_mpi_simple
