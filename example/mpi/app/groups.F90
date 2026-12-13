! Licensed under the BSD Zero Clause License
! May be freely copied, modified and used without attribution.
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: 0BSD

#include "fexcept_mpi.fpp"

!> Demonstrates MPI exceptions with process groups.
!!
!! The processes are split into two groups, each working with its own sub-communicator. An error
!! raised on some ranks of group 0 is synchronized within the group first (all ranks of group 0
!! return). When propagating to the routine working on the global communicator, the error status is
!! synchronized over the global communicator, so that the ranks of group 1 (which did not have any
!! error) return as well.
!!
!! Run it with at least 2 processes. With 3 or more processes, group 0 also contains ranks without
!! an error, which obtain a placeholder already within the group.
!!
program example_mpi_groups
  use mpi_f08
  use fexcept_mpi, only : error_t, exception_t, general_error_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE, mpi_exception_frame_t
  implicit none (type, external)

  !> Number of groups to create
  integer, parameter :: ngroups = 2

  type(MPI_Comm) :: comm
  type(exception_t), allocatable :: exc

  call MPI_Init()
  comm = MPI_COMM_WORLD

  ! The block construct ensures that the exception frame goes out of scope before the program
  ! finishes. This makes sure that you get an error (in DEBUG mode) if the frame was not checked for
  ! an exception. The error occurs independently of whether the frame actually contained
  ! an exception or not.
  frame_guard: block
    type(mpi_down_frame_t) :: down_frame
    call main(down_frame, comm)
    FEXCEPT_MPI_CATCH(down_frame, exc)
  end block frame_guard

  if (allocated(exc)) then
    call write_rank_message("Exception occurred: ")
    call write_rank_message("Message: " // exc%error%as_string())
    call write_rank_message("Location: " // exc%location%as_string())
  end if

  call MPI_Finalize()
  if (allocated(exc)) stop 1, quiet=.true.

contains


  !> The main routine, working on the global communicator
  subroutine main(up_frame, globalcomm)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Global MPI communicator
    type(MPI_Comm), intent(in) :: globalcomm

    ! Exception frame to be passed downstream (to the routines called from here)
    type(mpi_down_frame_t) :: down_frame

    type(MPI_Comm) :: groupcomm
    integer :: igroup

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, globalcomm)

    ! Create subgroups of ranks
    call split_into_groups(globalcomm, ngroups, groupcomm, igroup)
    call write_rank_message("Working in group " // str(igroup))

    ! Only group 0 raises an error, group 1 finishes its work without any error
    call group_main(down_frame, groupcomm, igroup, raise=(igroup == 0))

    ! The sub-communicator can be freed before propagating the exception
    call MPI_Comm_free(groupcomm)

    ! Downstream (down_frame) and upstream (up_frame) exception frames have different communicators:
    ! the error status is synchronized over the global communicator (stored in up_frame) here.
    ! Ranks of group 1, which have had no exception so far, obtain a placeholder exception.
    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

    call write_rank_message("You should not see this, as group 0 raised an error")

  end subroutine main


  !> Group-level routine, working on the communicator of the group
  subroutine group_main(up_frame, groupcomm, igroup, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator of the group
    type(MPI_Comm), intent(in) :: groupcomm

    !> Index of the group
    integer, intent(in) :: igroup

    !> Whether an error should be raised on some ranks of the group
    logical, intent(in) :: raise

    ! Exception frame to be passed downstream (to the routines called from here)
    type(mpi_down_frame_t) :: down_frame

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, groupcomm)

    call routine_with_exception(down_frame, groupcomm, igroup, raise=.false.)
    ! Same communicator in up_frame and down_frame: no communication will actually happen
    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

    call routine_with_exception(down_frame, groupcomm, igroup, raise=raise)
    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

    call write_rank_message("Group " // str(igroup) // " finished without error")

  end subroutine group_main


  !> A routine that raises an error on the even ranks of the group on request
  subroutine routine_with_exception(up_frame, groupcomm, igroup, raise)

    !> Exception frame carrying the exception upstream (must be initialized here)
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator of the group
    type(MPI_Comm), intent(in) :: groupcomm

    !> Index of the group
    integer, intent(in) :: igroup

    !> Whether the routine should raise an error
    logical, intent(in) :: raise

    ! Rank-local exception (unallocated if there is none)
    type(exception_t), allocatable :: exc

    integer :: grouprank
    character(:), allocatable :: message

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, groupcomm)

    call MPI_Comm_rank(groupcomm, grouprank)
    if (raise .and. modulo(grouprank, 2) == 0) then
      ! Executed on some ranks of the group only: keep the error, do not return here
      message = "Error on rank " // str(grouprank) // " of group " // str(igroup)
      call write_rank_message("Creating error")
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message=message))
    end if

    ! Executed on all ranks of the group: synchronize within the group and return if necessary
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine routine_with_exception


  !> Splits the processes into (almost) equally sized groups of consecutive ranks
  subroutine split_into_groups(comm, ngroups, groupcomm, igroup)

    !> Communicator to split
    type(MPI_Comm), intent(in) :: comm

    !> Number of groups
    integer, intent(in) :: ngroups

    !> Communicator of the group the actual process belongs to
    type(MPI_Comm), intent(out) :: groupcomm

    !> Index of the group the actual process belongs to
    integer, intent(out) :: igroup

    integer :: commsize, rank

    call MPI_Comm_size(comm, commsize)
    call MPI_Comm_rank(comm, rank)
    igroup = (rank * ngroups) / commsize
    call MPI_Comm_split(comm, igroup, rank, groupcomm)

  end subroutine split_into_groups


  !> Writes a message prefixed with the world rank and a message counter
  subroutine write_rank_message(msg)

    !> Message to write
    character(*), intent(in) :: msg

    integer :: rank
    ! Add a counter to each message so that sorting shows them in the correct order
    integer, save :: counter = 0

    counter = counter + 1
    call MPI_Comm_rank(MPI_COMM_WORLD, rank)
    write(*, "(i2.2, a, i3.3, 2a)") rank, ".", counter, "| ", msg

  end subroutine write_rank_message


  !> Converts an integer to a string
  pure function str(val) result(res)

    !> Integer to convert
    integer, intent(in) :: val

    !> String representation of the integer
    character(:), allocatable :: res

    character(range(val) + 2) :: buffer

    write(buffer, "(i0)") val
    res = trim(buffer)

  end function str

end program example_mpi_groups
