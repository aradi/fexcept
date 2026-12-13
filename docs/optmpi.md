<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# Optional MPI exceptions

Optional MPI exceptions are meant for code with optional MPI support, which can
be compiled both with and without MPI. They avoid preprocessor branches at the
exception handling statements. Read [MPI exceptions](mpi.md) first, as the
concepts, macros and rules described there apply here as well.


## How it works

Whether MPI is used is selected by defining `FEXCEPT_OPTMPI_WITH_MPI` as 1 (MPI
enabled) or 0 (MPI disabled) when preprocessing. The include files stop with an error if
it is undefined or has any other value.

The frames are provided by two modules, which export the same names:

* `fexcept_optmpi_mpi` (MPI enabled, contained in the library `fexcept_mpi`):
  the optional MPI frames are the MPI exception frames. They can be passed to
  code using `fexcept_mpi` directly.

* `fexcept_optmpi_nompi` (MPI disabled, contained in the library `fexcept`):
  the optional MPI frames are separate types with the interface of the MPI
  exception frames but without storing a communicator. They carry out the same
  checks, but do not communicate.

As the optional MPI frames are never serial frames, misuses (e.g. raising an
error rank-locally via `FEXCEPT_RAISE_ERROR` or passing an optional MPI frame to
a serial routine) are rejected by the compiler with and without MPI.

Code compiled with MPI enabled should be linked against `fexcept_mpi`, code
compiled with MPI disabled against `fexcept`.


## Usage

The macros are provided in the include file `fexcept_optmpi.fpp`, which also
includes the macros for serial and MPI exceptions (`fexcept.fpp`,
`fexcept_mpi.fpp`). As the optional MPI frames have the methods of the MPI
exception frames with and without MPI, the macros map to their `FEXCEPT_MPI_`
counterparts (except the initialization), which do not communicate if MPI is
disabled.

| Macro                                                             | Purpose                                                    |
|-------------------------------------------------------------------|------------------------------------------------------------|
| `FEXCEPT_OPTMPI_MODULE`                                           | Module providing the frames, resolves either to `fexcept_optmpi_mpi` or to `fexcept_optmpi_nompi` |
| `FEXCEPT_OPTMPI_DOWN_FRAME_TYPE`                                  | Type of the downstream frames (import it as `optmpi_down_frame_t`) |
| `FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm)`                    | Initializes the upstream frame (the communicator is ignored if MPI is disabled) |
| `FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION(up_frame, exc)`              | See `FEXCEPT_MPI_SYNC_RAISE_EXCEPTION`                     |
| `FEXCEPT_OPTMPI_SYNC_PROPAGATE(down_frame, up_frame)`             | See `FEXCEPT_MPI_SYNC_PROPAGATE`                           |
| `FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL(down_frame, up_frame)` | See `FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL`               |
| `FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL(down_frame, up_frame)`        | See `FEXCEPT_MPI_PROPAGATE_TO_SERIAL`                      |
| `FEXCEPT_OPTMPI_CATCH(down_frame, exc)`                           | See `FEXCEPT_MPI_CATCH`                                    |

The upstream frame is declared as `class(optmpi_exception_frame_t),
intent(inout)`. If MPI is disabled, the communicator argument of
`FEXCEPT_OPTMPI_INIT_UP_FRAME` is removed by the preprocessor, so it may refer
to entities which only exist if MPI is enabled (e.g. `MPI_COMM_WORLD`). To keep
the interfaces of the collective routines the same with and without MPI, it is
nevertheless convenient to pass the communicator in a project-defined wrapper
type, which exists with and without MPI (as in the example below).

The following example raises an error on rank 0 and propagates it:

```fortran
#include "fexcept_optmpi.fpp"

module my_routines
#if FEXCEPT_OPTMPI_WITH_MPI
  use mpi_f08, only : MPI_Comm
#endif
  use FEXCEPT_OPTMPI_MODULE, only : exception_t, general_error_t,&
      & optmpi_down_frame_t => FEXCEPT_OPTMPI_DOWN_FRAME_TYPE, optmpi_exception_frame_t
  implicit none (type, external)

  !> Communicator wrapper (existing with and without MPI)
  type :: comm_t
#if FEXCEPT_OPTMPI_WITH_MPI
    type(MPI_Comm) :: comm
#endif
    integer :: rank = 0
  end type comm_t

contains

  subroutine raise_on_rank_zero(up_frame, comm)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm

    type(exception_t), allocatable :: exc

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)
    if (comm%rank == 0) then
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Error on rank 0"))
    end if
    FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine raise_on_rank_zero

  subroutine pass_through(up_frame, comm)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm

    type(optmpi_down_frame_t) :: down_frame

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)
    call raise_on_rank_zero(down_frame, comm)
    FEXCEPT_OPTMPI_SYNC_PROPAGATE(down_frame, up_frame)

  end subroutine pass_through

end module my_routines
```

Writing the module import as `use FEXCEPT_OPTMPI_MODULE` saves a preprocessor
branch, but code analysis tools working on the unpreprocessed source might have
problems to resolve it. Alternatively, import the entities in a preprocessor
branch choosing between `fexcept_optmpi_mpi` and `fexcept_optmpi_nompi`:

```fortran
#if FEXCEPT_OPTMPI_WITH_MPI
  use fexcept_optmpi_mpi, only : ...
#else
  use fexcept_optmpi_nompi, only : ...
#endif
```

Doing this once in a project-specific wrapper module, which all other files use,
keeps the number of such branches to one per project. The wrapper module may
also re-export `optmpi_down_frame_t` to the other modules of the project, but
must not be part of the public interface of the project, and the other modules
must keep `optmpi_down_frame_t` private (see the [rules of the serial
exceptions](serial.md#rules-and-limitations)).


## Choosing the frame type

The frame type of a routine depends on its behavior in the MPI build, not on
whether its source is identical with and without MPI:

| Routine (in the MPI build)                            | Frame                       | Macros             |
|-------------------------------------------------------|-----------------------------|--------------------|
| Rank-local (may be called on any subset of the ranks) | `exception_frame_t`         | `FEXCEPT_*`        |
| Collective                                            | `optmpi_exception_frame_t`  | `FEXCEPT_OPTMPI_*` |
| Only existing in the MPI build                        | `mpi_exception_frame_t`     | `FEXCEPT_MPI_*`    |

* **Serial routines keep serial frames.** An optional MPI frame would make them
  collective (deadlock if called on some ranks only), would need a communicator
  argument and would add unnecessary communication.

* **Collective routines use optional MPI frames**, also if their source contains
  no preprocessor branches (e.g. because they only call other collective
  routines). The frame type in the interface documents that they must be called
  on all ranks.

* **MPI-only code** uses `fexcept_mpi` and `fexcept_mpi.fpp` directly. As
  `optmpi_exception_frame_t` and `mpi_exception_frame_t` are the same type if
  MPI is enabled, no conversion is needed between both kinds of code.

Crossing between serial and optional MPI frames works as [crossing between
serial and MPI frames](mpi.md#crossing-between-serial-and-mpi-frames), using the
`FEXCEPT_OPTMPI_` macros. The crossing macros must be used with and without MPI,
although they do not communicate if MPI is disabled. A collective routine should
only offer a serial frame in its interface if the interface is fixed (e.g. a
callback), converting the status of its optional MPI frames via
`FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL`. Its documentation must then state that it
is collective.

See [example/optmpi/app/simple.F90](../example/optmpi/app/simple.F90)
for a complete, runnable example, which calls a serial and a collective routine and can be
compiled with and without MPI.


## Rules and limitations

* **Test both builds.** Builds without MPI can not detect collective operations
  executed on a subset of the ranks, and never exercise the handling of
  placeholder exceptions (`peer_request_t`). Build and test the code with and
  without MPI, the MPI build with at least two ranks.

* **Diagnostics in the MPI build** refer to the `FEXCEPT_MPI_` counterparts of
  the macros, as the frames are MPI exception frames then.

* **Fypp.** `fexcept_optmpi.fypp` provides the same macros and variables.
  Whether MPI is used is selected via the Fypp variable
  `FEXCEPT_OPTMPI_WITH_MPI` (e.g. `fypp -DFEXCEPT_OPTMPI_WITH_MPI=1`).

* **fpm** determines the module dependencies of the sources without expanding
  macros, so it can not resolve `use FEXCEPT_OPTMPI_MODULE`. Name the module
  explicitly in both branches of an `#if FEXCEPT_OPTMPI_WITH_MPI` construct
  (`fexcept_optmpi_mpi` and `fexcept_optmpi_nompi`) instead, as
  [example/optmpi/app/simple.F90](../example/optmpi/app/simple.F90) does. See
  the README for the corresponding fpm manifest. CMake and Meson handle the
  macro as module name.
