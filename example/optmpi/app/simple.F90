! Licensed under the BSD Zero Clause License
! May be freely copied, modified and used without attribution.
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: 0BSD

#include "fexcept_optmpi.fpp"

!> Demonstrates the basic usage of exceptions in code with optional MPI support
!!
!! Compile it with FEXCEPT_OPTMPI_WITH_MPI defined as 1 (if building with MPI) or 0 (if building
!! without MPI). Link it against FExcept::fexcept_mpi in the MPI case and against FExcept::fexcept
!! in the non-MPI case.
!!
!! The even ranks raise an exception, the odd ones automatically obtain a placeholder. Without MPI,
!! the only process (rank 0) raises an exception.
!!
!! Run the MPI-enabled version with at least 2 processes.
!!
program example_optmpi_simple
#if FEXCEPT_OPTMPI_WITH_MPI
  use mpi_f08, only : MPI_Comm, MPI_Comm_rank, MPI_COMM_WORLD, MPI_Finalize, MPI_Init
#endif
  ! The module is named explicitly in both branches, as fpm determines the module dependencies
  ! without expanding macros. With CMake or Meson, a single statement using the macro
  ! FEXCEPT_OPTMPI_MODULE as module name would suffice instead.
#if FEXCEPT_OPTMPI_WITH_MPI
  use fexcept_optmpi_mpi, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t,&
      & exception_t, general_error_t, optmpi_down_frame_t => FEXCEPT_OPTMPI_DOWN_FRAME_TYPE,&
      & optmpi_exception_frame_t
#else
  use fexcept_optmpi_nompi, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t,&
      & exception_t, general_error_t, optmpi_down_frame_t => FEXCEPT_OPTMPI_DOWN_FRAME_TYPE,&
      & optmpi_exception_frame_t
#endif
  implicit none (type, external)

  !> Communicator wrapper, existing with and without MPI
  type :: comm_t
#if FEXCEPT_OPTMPI_WITH_MPI
    !> MPI communicator
    type(MPI_Comm) :: comm
#endif
    !> Rank of the process (always 0 without MPI)
    integer :: rank = 0
  end type comm_t

  type(comm_t) :: comm
  type(exception_t), allocatable :: exc

#if FEXCEPT_OPTMPI_WITH_MPI
  call MPI_Init()
  comm%comm = MPI_COMM_WORLD
  call MPI_Comm_rank(comm%comm, comm%rank)
#endif

  ! The block construct ensures that the exception frame goes out of scope before the program
  ! finishes. This makes sure that you get an error (in DEBUG mode) if the frame was not checked for
  ! an exception. The error occurs independently of whether the frame actually contained
  ! an exception or not.
  frame_guard: block
    type(optmpi_down_frame_t) :: down_frame
    call main(down_frame, comm)
    FEXCEPT_OPTMPI_CATCH(down_frame, exc)
  end block frame_guard

  if (allocated(exc)) then
    call write_rank_message(comm, "Exception occurred: ")
    call write_rank_message(comm, "Message: " // exc%error%as_string())
    call write_rank_message(comm, "Location: " // exc%location%as_string())
  end if

#if FEXCEPT_OPTMPI_WITH_MPI
  call MPI_Finalize()
#endif
  if (allocated(exc)) stop 1, quiet=.true.

contains


  !> The main routine (collective, as it calls collective routines)
  subroutine main(up_frame, comm)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator wrapper
    type(comm_t), intent(in) :: comm

    ! Exception frames to be passed downstream to collective and to serial routines
    type(optmpi_down_frame_t) :: down_frame
    type(down_frame_t) :: serial_down_frame

    ! The upstream exception frame must be initialized as the first statement of the routine. The
    ! communicator is only used if MPI is enabled.
    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)

    call write_rank_message(comm, "Calling a serial routine, which might raise an exception")
    call serial_routine(serial_down_frame, raise=.false.)
    ! Synchronizes the status of the serial frame over all ranks (if MPI is enabled)
    FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL(serial_down_frame, up_frame)

    call write_rank_message(&
        & comm, "Calling a collective routine with the exception being raised on some ranks")
    call collective_routine(down_frame, comm)
    FEXCEPT_OPTMPI_SYNC_PROPAGATE(down_frame, up_frame)

    call write_rank_message(&
        & comm, "You should not see this, as the raised exception has already been propagated")

  end subroutine main


  !> A serial (rank-local) routine, which raises an exception on request. It keeps a serial frame,
  !! as it may be called on any subset of the ranks.
  subroutine serial_routine(up_frame, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(exception_frame_t), intent(inout) :: up_frame

    !> Whether the routine should raise an exception
    logical, intent(in) :: raise

    FEXCEPT_INIT_UP_FRAME(up_frame)

    if (raise) then
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Exception raised in serial routine"))
    end if

  end subroutine serial_routine


  !> A collective routine, which raises an exception on the even ranks
  subroutine collective_routine(up_frame, comm)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator wrapper
    type(comm_t), intent(in) :: comm

    ! Rank-local exception (unallocated if there is none)
    type(exception_t), allocatable :: exc

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)

    if (modulo(comm%rank, 2) == 0) then
      ! The exception is kept locally and synchronized at the next opportunity. Do not return before
      ! the synchronization, as the exception would be lost.
      call write_rank_message(comm, "Creating exception")
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Exception raised for demonstration"))
    else
      call write_rank_message(comm, "No error on this rank")
    end if

    ! This line is executed by all ranks: synchronize and raise if an error occurred (an exc
    ! instance was allocated) on any of them.
    FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION(up_frame, exc)
    call write_rank_message(comm, "After raising (only seen if no rank raised an error)")

  end subroutine collective_routine


  !> Writes a message prefixed with the rank and a message counter
  subroutine write_rank_message(comm, msg)

    !> Communicator wrapper
    type(comm_t), intent(in) :: comm

    !> Message to write
    character(*), intent(in) :: msg

    integer, save :: counter = 0

    counter = counter + 1
    write(*, "(i2.2, a, i3.3, 2a)") comm%rank, ".", counter, "| ", msg

  end subroutine write_rank_message

end program example_optmpi_simple
