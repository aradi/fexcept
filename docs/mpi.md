<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# MPI exceptions

MPI exceptions build on the serial ones. Read [Serial exceptions](serial.md)
first, as the concepts, macros and rules described there apply here as well.


## How it works

An MPI exception frame (`mpi_exception_frame_t`) is associated with a
communicator. It keeps the following invariant: **whether an exception is
present is the same on all ranks of its communicator.** The exceptions
themselves are never communicated, so error types can be extended freely without
any serialization. A rank which raised an exception keeps its own exception. All
other ranks obtain an exception with a neutral placeholder (`peer_request_t`)
instead. As all ranks then agree on whether an exception is present, they all return
together, and no rank is left waiting in a collective operation.

The checks work in the same way as for the [serial
exceptions](serial.md#how-it-works). The downstream MPI frames are declared
with the type `FEXCEPT_MPI_DOWN_FRAME_TYPE` (imported as `mpi_down_frame_t`),
which expands to `checked_mpi_exception_frame_t` in debug mode and to
`mpi_exception_frame_t` (without checks) in production mode. The upstream MPI
frame is declared as `class(mpi_exception_frame_t), intent(inout)`. Debug and
production code can be mixed as described for the [serial
exceptions](serial.md#mixing-debug-and-production-code).


## Usage

The macros for MPI exceptions are provided in the include file
`fexcept_mpi.fpp`, which also includes the macros for serial exceptions
(`fexcept.fpp`). Similarly, the module `fexcept_mpi` re-exports all entities of
the module `fexcept` (error, exception and serial exception frame types). MPI
code therefore only needs `fexcept_mpi.fpp` and `fexcept_mpi`, even when it
crosses between serial and MPI frames (see
[below](#crossing-between-serial-and-mpi-frames)).

Every macro with an MPI exception frame argument starts with `FEXCEPT_MPI_`.
Macros and methods containing `SYNC` are **collective operations** and must be
executed by all ranks of the communicator of the MPI exception frame. All other
macros are rank-local. The macro `FEXCEPT_CREATE_EXCEPTION`, which takes no
frame argument, is used in the same way as for serial exceptions.

| Macro                                              | Purpose                                                               |
|----------------------------------------------------|-----------------------------------------------------------------------|
| `FEXCEPT_MPI_DOWN_FRAME_TYPE`                      | Type of the downstream MPI exception frames (import it as `mpi_down_frame_t`) |
| `FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)`        | Initializes the upstream MPI exception frame with its communicator (first statement of the routine) |
| `FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)`  | Moves a rank-local exception (if allocated) into the upstream frame, synchronizes and returns if any rank had an exception (collective) |
| `FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)` | Passes a downstream exception frame upwards, marks it as handled and returns if it contained an exception (collective, but communicates only if the communicators differ) |
| `FEXCEPT_MPI_CATCH(down_frame, exc)`               | Moves the exception (real one or placeholder) into an `exception_t, allocatable` variable for local handling and marks the frame as handled (rank-local) |

The following example raises an exception on some of the ranks, which is then
passed through by another routine:

```fortran
#include "fexcept_mpi.fpp"

module my_mpi_routines
  use mpi_f08, only : MPI_Comm, MPI_Comm_rank
  use fexcept_mpi, only : exception_t, general_error_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE, mpi_exception_frame_t
  implicit none (type, external)

  private
  public :: raise_on_some_ranks, pass_through

contains

  subroutine pass_through(up_frame, comm)
    class(mpi_exception_frame_t), intent(inout) :: up_frame
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: down_frame

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call raise_on_some_ranks(down_frame, comm)
    FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)

  end subroutine pass_through


  subroutine raise_on_some_ranks(up_frame, comm)
    class(mpi_exception_frame_t), intent(inout) :: up_frame
    type(MPI_Comm), intent(in) :: comm

    ! Rank-local exception, unallocated if there is none
    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

    call MPI_Comm_rank(comm, rank)
    if (rank == 0) then
      ! Executed on some ranks only: keep the exception, do not return here
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Something went wrong on rank 0"))
    end if

    ! Executed on all ranks: synchronize and return if any rank had an exception
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine raise_on_some_ranks

end module my_mpi_routines
```

At the top level, the exception is caught on all ranks. Decisions based on the
exception type are similar to the serial case. However, as different ranks might
have different exceptions (e.g. most of them only a placeholder one, and only
one or a few of them a real one), additional collective calls might be necessary
to find out which rank has the most relevant information.

```fortran
#include "fexcept_mpi.fpp"

program main
  use mpi_f08, only : MPI_2INTEGER, MPI_Allreduce, MPI_Comm_rank, MPI_COMM_WORLD, MPI_Finalize,&
      & MPI_IN_PLACE, MPI_Init, MPI_MAXLOC
  use fexcept_mpi, only : error_t, exception_t, mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE,&
      & peer_request_t, stop_request_t
  use my_mpi_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc
  integer :: myrank, highest, reporting_rank
  integer :: severity_rank(2)

  call MPI_Init()
  call MPI_Comm_rank(MPI_COMM_WORLD, myrank)

  frame_guard: block
    type(mpi_down_frame_t) :: down_frame
    call pass_through(down_frame, MPI_COMM_WORLD)
    FEXCEPT_MPI_CATCH(down_frame, exc)
  end block frame_guard

  ! Since all ranks of the communicator (MPI_COMM_WORLD) always agree on whether they have an
  ! exception or not (but not necessarily on the type of the actual exception), this branch is
  ! executed either by all ranks or by none of them, so collective calls are safe within it.
  highest = -1
  if (allocated(exc)) then
    ! Find the highest severity over all ranks and the lowest rank having it
    severity_rank = [error_severity(exc%error), myrank]
    call MPI_Allreduce(MPI_IN_PLACE, severity_rank, 1, MPI_2INTEGER, MPI_MAXLOC, MPI_COMM_WORLD)
    highest = severity_rank(1)
    reporting_rank = severity_rank(2)

    ! Only that rank prints its message
    if (myrank == reporting_rank) then
      if (highest == 2) then
        write(*, "(2a)") "Error: ", exc%error%as_string()
        write(*, "(2a)") "Location: ", exc%location%as_string()
      else if (highest == 1) then
        write(*, "(2a)") "Stopping: ", exc%error%as_string()
      end if
    end if
  end if

  call MPI_Finalize()

  ! All ranks exit with failure if any of them had a real error
  if (highest == 2) stop 1, quiet=.true.

contains

  !> Returns a severity index for the error on this rank
  !!
  !! Values: 0 (peer request)
  !!         1 (stop request)
  !!         2 (none of those -> a real error)
  !!
  pure function error_severity(error) result(severity)
    class(error_t), intent(in) :: error
    integer :: severity

    select type (error)
    type is (peer_request_t)
      severity = 0
    class is (stop_request_t)
      severity = 1
    class default
      severity = 2
    end select

  end function error_severity

end program main
```

See [example/mpi/app/simple.F90](../example/mpi/app/simple.F90) for a complete,
runnable example. The example
[example/mpi/app/groups.F90](../example/mpi/app/groups.F90)
demonstrates the propagation of an exception from a sub-communicator (process
group) to the parent communicator.


## Crossing between serial and MPI frames

Propagation between frames of the same kind uses `FEXCEPT_PROPAGATE` (serial)
or `FEXCEPT_MPI_SYNC_PROPAGATE` (MPI). Where the frame type changes, dedicated
macros mark the boundary.

The following macros are available for the crossing:

| Macro                                                                     | Purpose |
|---------------------------------------------------------------------------|---------|
| `FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(serial_down_frame, mpi_up_frame)` | Propagates the exception status of a serial frame to an MPI frame and synchronizes it among the ranks (e.g. after **all** ranks of a communicator called a serial routine passing back a serial exception frame) |
| `FEXCEPT_MPI_PROPAGATE_TO_SERIAL(mpi_down_frame, serial_up_frame)`        | Propagates the exception status of an MPI frame to a serial frame (e.g. if serial code calls a routine expecting a serial frame, but the underlying routine uses MPI to carry out the actual task) |

Typical use cases are:

**All ranks calling a serial routine.** You can use the
`FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL()` macro to propagate the exception
status.

```fortran
    type(down_frame_t) :: serial_down_frame
    ...
    call read_input(serial_down_frame, ...)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(serial_down_frame, up_frame)
```

**Subset of ranks calling a serial routine.** If only a subset of the MPI ranks
calls a serial routine, the method above does not work, as `serial_down_frame`
has not been initialized on the ranks not calling the serial routine. You should
combine the serial `FEXCEPT_CATCH` with the MPI-parallel
`FEXCEPT_MPI_SYNC_RAISE_EXCEPTION` to propagate the exception instead:

```fortran
    type(down_frame_t) :: serial_down_frame
    type(exception_t), allocatable :: exc
    ...
    if (rank == 0) then
      call write_input(serial_down_frame, ...)
      FEXCEPT_CATCH(serial_down_frame, exc)
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)
```

**Serial routine calling an MPI routine.** This might be needed when a serial
interface cannot be changed, e.g. a callback of an external library (with an
`exception_frame_t` argument), which performs a parallel calculation
internally:

```fortran
  subroutine callback(up_frame, ...)
    class(exception_frame_t), intent(inout) :: up_frame

    type(mpi_down_frame_t) :: mpi_down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)
    call parallel_calculation(mpi_down_frame, comm)
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(mpi_down_frame, up_frame)

  end subroutine callback
```


## Choosing the frame type

Choose the frame type of a routine according to whether the routine itself is
collective, not according to which ranks happen to call it:

* **Collective routines** (carrying out collective operations on a
  communicator, directly or via the routines they call) receive an MPI frame
  associated with that communicator. They must be called by all ranks of it,
  which may be a subset of the ranks of the caller (e.g. a sub-communicator).
  The frame type in the interface documents that they are collective.

* **Rank-local routines** keep serial frames, even if all ranks call them. An
  MPI frame would make them collective: they could no longer be called on some
  of the ranks only (deadlock), they would need a communicator argument, and
  they would synchronize unnecessarily.

Use the [crossing macros](#crossing-between-serial-and-mpi-frames) where the
frame type changes.


## Rules and limitations

All [rules of the serial exceptions](serial.md#rules-and-limitations) apply
(with `mpi_down_frame_t` for the downstream MPI frames). Additionally:

* **Execute the collective macros on all ranks.** The macros containing `SYNC`
  (`FEXCEPT_MPI_SYNC_RAISE_EXCEPTION`, `FEXCEPT_MPI_SYNC_PROPAGATE` and
  `FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL`) must be reached by all ranks of the
  communicator of the upstream MPI exception frame, like any other collective
  MPI operation. Never place them in a branch which is only executed on some of the
  ranks.

* **Do not return between creating a rank-local exception and synchronizing
  it.** A rank-local exception which never reaches
  `FEXCEPT_MPI_SYNC_RAISE_EXCEPTION` (e.g. due to an explicit `return` in a
  rank-local branch) is lost silently. This cannot be detected by the library,
  neither in debug nor in production mode.

* **Declare the rank-local exception as `type(exception_t), allocatable`.**
  Passing anything else to `FEXCEPT_MPI_SYNC_RAISE_EXCEPTION` is not possible.
  The variable is unallocated after `FEXCEPT_MPI_SYNC_RAISE_EXCEPTION`, so it
  can be reused for the next synchronization point. If
  `FEXCEPT_CREATE_EXCEPTION` is executed several times before a synchronization
  point, the first exception is kept and the later errors are discarded (in
  debug and production mode alike), as the first error is usually the cause of
  the later ones.

* **Pass the same communicator on all ranks.** Whether
  `FEXCEPT_MPI_SYNC_PROPAGATE` communicates is decided by comparing the
  communicator handles of the downstream and the upstream exception frame (no
  MPI call). The handle of the downstream frame may refer to an already freed
  communicator. A duplicate of the upstream communicator counts as a different
  communicator and causes one (unnecessary, but harmless) synchronization.

* **Production cost.** In addition to the cost of the serial exceptions, each
  executed `FEXCEPT_MPI_SYNC_RAISE_EXCEPTION`, each
  `FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL` and each propagation across a
  communicator change costs one `MPI_Allreduce` of a single logical, whether an
  exception occurred or not.
