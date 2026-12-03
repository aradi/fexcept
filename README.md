<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# FExcept

Library offering robust exception-like error handling for serial and
MPI-parallel Fortran projects.

Fortran has no built-in exceptions. The usual workaround, returning an error
argument, is fragile because nothing forces the caller to look at it: an error
can be ignored silently, and that may go unnoticed until it actually happens in
a production run. FExcept fixes this by providing exception frames, which are
passed to all routines that can fail. The frames check at run time that the
exceptions are handled correctly, even when no exception actually occurs.


## Design principles

1. **Catch or propagate.** A routine that can raise an exception receives an
   exception frame as an argument, which holds the exception if one was raised.
   After the routine returns, the caller must handle the exception frame, either
   by *catching* it (extracting the exception, if any, and handling it locally)
   or by *propagating* it (transferring the frame's status upwards to its own
   caller).

2. **Violations are detected independently of whether an exception occurred.**
   If an exception frame is not handled, the program stops with a run-time error
   in debug mode. This happens either when the exception frame goes out of scope
   or when it is passed to the next routine. It does not matter whether an
   exception was actually raised or not: running a code path once in debug mode
   is enough to verify that its exception handling is complete. This is the key
   advantage of FExcept over allocate-on-error approaches (e.g.
   [ErrorFx](https://github.com/aradi/errorfx)), which detect missing handling
   only when an error actually occurs.

3. **Debug and production modes behave the same.** The exception-handling paths
   are the same in both modes. If a code path has passed the debug checks, it
   handles exceptions correctly in production too, including actual exceptions
   which never occurred during the debug run.

4. **Production mode is cheap and never aborts on its own.** In production mode,
   the checks are skipped, and the library itself never turns exceptions into
   run-time errors: they propagate upwards and arrive at the top level with
   their message, source file and line number.

5. **Debug and production code can be mixed.** The library is the same for
   both modes; only the code using it is compiled in one mode or the other. A
   project can check its own exception handling in debug mode, while using other
   projects which were compiled against the same FExcept library in production
   mode (see [Mixing debug and production
   code](#mixing-debug-and-production-code)).


## Building

FExcept is built with CMake. The relevant options are:

| Option | Default | Meaning |
|--------|---------|---------|
| `CMAKE_BUILD_TYPE` | `RelWithDebInfo` | `Debug` enables the debug checks in the tests and examples. **Note:** Use `Debug` only when developing FExcept itself. Consumers should use a production build of the library, whether or not they enable the debug checks in their own code. |
| `FEXCEPT_WITH_MPI`          | `OFF`                      | Builds the MPI exceptions (`fexcept_mpi`)                   |
| `FEXCEPT_BUILD_EXAMPLES`    | `ON` for the top-level project | Builds the examples                                         |
| `FEXCEPT_BUILD_TESTS`       | `ON` for the top-level project | Builds the tests (MPI tests only with `FEXCEPT_WITH_MPI`)   |
| `FEXCEPT_INSTALL`           | `ON` for the top-level project | Installs the libraries, module files and package files      |

### Building and installing FExcept

```sh
cmake -B _build -DCMAKE_BUILD_TYPE=Release -DFEXCEPT_WITH_MPI=ON -DCMAKE_INSTALL_PREFIX=<prefix>
cmake --build _build
cmake --install _build
```

The installation contains the libraries (`fexcept`, and `fexcept_mpi` if
built with MPI), the module files (in `<libdir>/modules`, adjustable via
`FEXCEPT_INSTALL_MODULEDIR`), the include files `fexcept.fpp` and
`fexcept.fypp` (and `fexcept_mpi.fpp` and `fexcept_mpi.fypp` if built with MPI)
in `<prefix>/include`, CMake package files and pkg-config files.


### Using FExcept in a CMake project

Either install FExcept and find it as a package

```cmake
find_package(FExcept REQUIRED)                  # serial exceptions only
find_package(FExcept REQUIRED COMPONENTS mpi)   # with MPI exceptions
```

or include its source tree into your project (e.g. via `FetchContent` or
`add_subdirectory()`). Then link your targets against `FExcept::fexcept` or
`FExcept::fexcept_mpi` (which includes the former):

```cmake
target_link_libraries(my_target PRIVATE FExcept::fexcept_mpi)
```

The FExcept targets provide the library, the module files and the include
directory containing the include files to the targets linking against them. You
can enable the debug-mode checks for your target by defining `FEXCEPT_DEBUG`.
Typically, they are enabled in Debug builds and disabled otherwise:

```cmake
# Enable exception handling checks for my_target in Debug builds
target_compile_definitions(my_target PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)
```

The projects in [example/serial](example/serial) and [example/mpi](example/mpi)
show complete setups. They can be built standalone against an installed FExcept
(e.g. `cmake -S example/mpi -B build -DCMAKE_PREFIX_PATH=<prefix>`).


### Using FExcept via pkg-config

```sh
mpifort $(pkg-config --cflags fexcept_mpi) my_code.F90 $(pkg-config --libs fexcept_mpi)
```

Use `fexcept` instead of `fexcept_mpi` for the serial exceptions only. The
flags contain the module and include directories. Add `-DFEXCEPT_DEBUG=1` to
compile your code in debug mode. The MPI flags are not included; use the
compiler wrapper of your MPI implementation (e.g. `mpifort`) when compiling and
linking against `fexcept_mpi`.


### Using FExcept with the Fypp preprocessor

Projects using the [Fypp](https://github.com/aradi/fypp) preprocessor can use
the include files `fexcept.fypp` and `fexcept_mpi.fypp` instead of the fpp
include files. They provide the same macros and variables as their fpp-based
counterparts. The debug mode is selected via the Fypp variable `FEXCEPT_DEBUG`
when preprocessing (e.g. `fypp -DFEXCEPT_DEBUG=1`).


## Serial exceptions

### How it works

FExcept uses the following types (provided by the module `fexcept`):

* `error_t`: abstract base type of all errors. Errors carry the information
  about the failure, and users can extend the type to pass on any details
  needed to handle the error.
  FExcept itself provides three extensions of the abstract base type:

  - `general_error_t`: generic error with a message and an error code.

  - `stop_request_t`: can be used to signal a normal termination.

  - `peer_request_t`: placeholder error for an error which occurred on another
    peer (e.g. on a different MPI rank).

* `exception_t`: an error together with the location where it was raised and
  (in debug mode) its propagation path.

* `exception_frame_t`: the object passed between routines. It holds an
  exception if one was raised and a flag indicating whether the frame needs
  handling.

* `checked_exception_frame_t`: extension of `exception_frame_t` used for the
  frames declared in code compiled in debug mode. It carries out various
  checks to enforce correct exception handling.

Every routine which may raise an exception receives an exception frame as a
formal argument (the *upstream* frame, `excf` in the examples). It initializes
this upstream frame as its very first statement (`FEXCEPT_INIT_FRAME`). From
then on, the frame *needs handling*: the caller must catch or propagate it,
whether an exception was raised or not.

The caller declares a local *downstream* frame (`excf_down`), passes it as the
actual argument, and handles it afterwards. Downstream frames are declared with
the type `FEXCEPT_FRAME_TYPE`, which is usually imported under the name
`down_frame_t` (see [Usage](#usage)). This is the only place where the mode
makes a difference.

In **debug mode**, the macro variable `FEXCEPT_FRAME_TYPE` expands to
`checked_exception_frame_t`, which checks every operation on the frame and stops
the program with `error stop` in the following cases:

* Initializing a frame which still needs handling (`FEXCEPT_INIT_FRAME`), i.e.
  which was passed to the routine without having been handled after a previous
  call, or which is the upstream frame of the caller passed on directly.

* Raising an exception in a frame which has not been initialized (missing
  `FEXCEPT_INIT_FRAME`) or in a frame which already contains an exception.

* Catching or propagating from a frame which has not been initialized by the
  called routine (missing `FEXCEPT_INIT_FRAME`). When propagating, an error stop
  is also triggered by an upstream frame which has not been initialized
  (missing `FEXCEPT_INIT_FRAME` in the current routine) or which already
  contains an exception.

* Going out of scope while still needing handling (checked by its finalizer).

In **production mode**, `FEXCEPT_FRAME_TYPE` expands to `exception_frame_t`,
which carries out no checks and has no finalizer. Propagation moves the
exception (if present) to the upstream frame, with the same code as in debug
mode.


### Usage

In order to keep your code concise and to provide source location information,
the exception handling functionality is implemented as lightweight macros
provided in the include file `fexcept.fpp` (or `fexcept.fypp` for Fypp-based
projects). The following macros are provided for serial exceptions:

| Macro                                  | Purpose                                                               |
|----------------------------------------|-----------------------------------------------------------------------|
| `FEXCEPT_FRAME_TYPE`                   | Type of the downstream exception frames (import it as `down_frame_t`) |
| `FEXCEPT_INIT_FRAME(excf)`             | Initializes the upstream exception frame (first statement of the routine) |
| `FEXCEPT_RAISE_ERROR(excf, error)`     | Stores an exception created from an error in the upstream frame and returns |
| `FEXCEPT_RAISE_EXC(excf, exc)`         | Moves an `exception_t, allocatable` variable into the upstream frame and returns if it was allocated (continues otherwise) |
| `FEXCEPT_PROPAGATE(excf_down, excf)`   | Transfers the status of a downstream exception frame into the upstream one, marks the downstream frame as handled and returns if it contained an exception |
| `FEXCEPT_CATCH(excf_down, exc)`        | Moves the exception (if any) from the exception frame into an `exception_t, allocatable` variable for local handling and marks the frame as handled |
| `FEXCEPT_CREATE_EXC(exc, error)`       | Creates an exception from an error in an `exception_t, allocatable` variable, unless it holds one already (in that case, the first one is kept) |

The upstream frame is declared as `class(exception_frame_t), intent(inout)`. The
type of the downstream frames depends on the mode. It is recommended to import
it once, as `down_frame_t => FEXCEPT_FRAME_TYPE` in the `use` statement, so that
the declarations themselves need no macro:

```fortran
#include "fexcept.fpp"

module my_routines
  use fexcept, only : exception_frame_t, down_frame_t => FEXCEPT_FRAME_TYPE, general_error_t
  implicit none (type, external)

  private
  public :: routine_with_exception, pass_through

contains

  subroutine pass_through(excf)
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down

    ! Initialize upstream exception frame as first statement
    FEXCEPT_INIT_FRAME(excf)
    ! ...
    ! Pass downstream exception frame to first routine
    call routine_with_exception(excf_down, raise=.false.)
    FEXCEPT_PROPAGATE(excf_down, excf)
    ! ...
    ! Pass downstream exception frame to second routine
    call routine_with_exception(excf_down, raise=.true.)
    FEXCEPT_PROPAGATE(excf_down, excf)

  end subroutine pass_through


  subroutine routine_with_exception(excf, raise)
    class(exception_frame_t), intent(inout) :: excf
    logical, intent(in) :: raise

    ! Initialize upstream exception frame as first statement
    FEXCEPT_INIT_FRAME(excf)

    ! Raise an exception (if requested)
    if (raise) then
      FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Something went wrong"))
    end if

  end subroutine routine_with_exception

end module my_routines
```

At the top level, the exception is caught and reported:

```fortran
#include "fexcept.fpp"

program main
  use fexcept, only : exception_t, exception_frame_t, down_frame_t => FEXCEPT_FRAME_TYPE
  use my_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc

  ! The BLOCK ensures that the exception frame is finalized (and checked) before
  ! the program ends
  guard: block
    type(down_frame_t) :: excf_down
    call pass_through(excf_down)
    FEXCEPT_CATCH(excf_down, exc)
  end block guard

  if (allocated(exc)) then
    write(*, "(2a)") "Error: ", exc%error%as_string()
    write(*, "(2a)") "Location: ", exc%location%as_string()
    stop 1, quiet=.true.
  end if

end program main
```

See [example/serial/simple.F90](example/serial/simple.F90) for a complete,
runnable example. Custom error types can be created by extending `error_t` and
implementing the (pure) `as_string()` method.

An already existing exception (`type(exception_t), allocatable`) can be raised
with `FEXCEPT_RAISE_EXC`. It keeps its own location, and the routine only
returns if the exception was allocated. This allows creating an exception at
the point of failure and raising it later, or catching, inspecting and
re-raising an exception of a called routine:

```fortran
  subroutine rethrow(excf)
    class(exception_frame_t), intent(inout) :: excf

    type(down_frame_t) :: excf_down
    type(exception_t), allocatable :: exc

    FEXCEPT_INIT_FRAME(excf)

    call routine_with_exception(excf_down, raise=.true.)
    FEXCEPT_CATCH(excf_down, exc)
    if (allocated(exc)) then
      ! ... inspect exc, handle some of the errors and deallocate exc for those
    end if
    ! Re-raises the exception if it is still allocated
    FEXCEPT_RAISE_EXC(excf, exc)

  end subroutine rethrow
```


### Analyzing exception types

At some point (typically at the top level, to which the exceptions are
propagated), you might need to take action depending on the actual type of the
exception you received. You can use Fortran's `select type`
construct on the error of the exception to find out which kind of error reached
that point. For example, if you use `general_error_t` to signal real errors and
`stop_request_t` to enforce an early (but otherwise normal) stop, you could use
the following main program:

```fortran
#include "fexcept.fpp"

program main
  use fexcept, only : exception_t, exception_frame_t, stop_request_t,&
      & down_frame_t => FEXCEPT_FRAME_TYPE
  use my_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc

  guard: block
    type(down_frame_t) :: excf_down
    call pass_through(excf_down)
    FEXCEPT_CATCH(excf_down, exc)
  end block guard

  if (allocated(exc)) then
    select type (error => exc%error)
    class is (stop_request_t)
      write(*, "(2a)") "Stopping: ", error%as_string()
    class default
      write(*, "(2a)") "Error: ", error%as_string()
      write(*, "(2a)") "Location: ", exc%location%as_string()
      stop 1, quiet=.true.
    end select
  end if

end program main
```


### Propagation information

In debug mode, the exception records each step of its way upwards: every
propagation (`FEXCEPT_PROPAGATE`) and every re-raise of an exception which
already has a location (`FEXCEPT_RAISE_EXC`) adds the file name and line number
of the macro to the exception. The method `as_string()` of the exception
returns the error, its origin and the recorded propagation steps:

```
Raised error
-> raised at serial_cases.F90:116
-> propagated at serial_cases.F90:196
-> propagated at serial_cases.F90:98
```

The propagation steps are recorded by the checked frames, so only code compiled
in debug mode records them. In production mode, `as_string()` only returns the
error and its origin.

In debug mode, the error stops triggered by a misuse also report the location
of the macro which detected it. If a frame is passed to a routine while it
still needs handling or goes out of scope without having been handled, the
location where the frame was initialized (`FEXCEPT_INIT_FRAME` in the called
routine) and the exception contained in the frame (if any) are reported as
well:

```
ERROR STOP Unhandled exception frame (neither caught nor propagated) went out of scope
initialized at serial_cases.F90:112
contained exception: Raised error
-> raised at serial_cases.F90:116
```


### Rules and limitations

The debug checks rely on the initialization of the frames and on Fortran
finalization, which leads to the following rules:

* **Use a local downstream exception frame for every call.** Passing your own
  upstream frame `excf` directly to another routine is an error in debug mode.

* **Initialize the upstream exception frame with `FEXCEPT_INIT_FRAME` as the
  first statement** of every routine receiving one. A missing initialization
  is detected when the caller catches or propagates the exception.

* **Declare the downstream exception frames as `type(down_frame_t)`**
  (imported as `down_frame_t => FEXCEPT_FRAME_TYPE`). The checks are
  carried out by the frames themselves, so a frame declared as
  `type(exception_frame_t)` is never checked.

* **Do not re-export `down_frame_t`.** Its meaning depends on the
  mode of the source file importing it. Keep it private in modules (e.g. by
  declaring the module `private` by default), otherwise code compiled in a
  different mode might pick up the wrong frame type via that module.

* **Declare the upstream exception frame as `class(exception_frame_t),
  intent(inout)`.** The declaration is the same in debug and production
  mode.

* **Handle exceptions with `FEXCEPT_CATCH`, not by inspecting the frame.**
  For example, calling the `has_exception()` method of the frame alone does not
  count as handling.

* **Do not use the macros as the action of a one-line `if`.** All macros expand
  to a `block` construct, so `if (x) FEXCEPT_RAISE_ERROR(...)` is rejected at
  compile time. Use an `if ... then ... end if` construct instead.

* **Wrap the exception frame in the main program in a `block`.** Variables of
  the main program are not finalized, so it would escape the check.

* **Only executed code is checked.** The checks run when a call takes place.
  Code paths never run in debug mode stay unchecked. In production mode, an
  ignored exception on such a path is lost when the frame goes out of scope,
  or it surfaces as a (stale) exception at the next propagation if the frame
  is reused.


### Mixing debug and production code

The library and the type layouts are the same in both modes. The mode
(`FEXCEPT_DEBUG`) only determines how the macros expand in the code using them,
so code compiled in debug mode and code compiled in production mode can be
linked into the same executable. The responsibility for handling a frame lies
with the code declaring it, and the checks follow this responsibility: they are
carried out by the frame itself, independent of the mode of the code operating
on it.


## MPI exceptions

### How it works

An MPI exception frame (`mpi_exception_frame_t`) is associated with a
communicator. It keeps the following invariant: **whether an exception is
present is the same on all ranks of its communicator.** The exceptions
themselves are never communicated, so error types can be extended freely without
any serialization. A rank which raised an exception keeps its own exception. All
other ranks obtain an exception with a neutral placeholder (`peer_request_t`)
instead. As all ranks then agree on whether an exception is present, they all return
together, and no rank is left waiting in a collective operation.

The checks work in the same way as for the serial exceptions. The downstream
MPI frames are declared with the type `FEXCEPT_MPI_FRAME_TYPE` (imported
as `mpi_down_frame_t`), which expands to `checked_mpi_exception_frame_t` in
debug mode and to `mpi_exception_frame_t` (without checks) in production mode.
The upstream MPI frame is declared as `class(mpi_exception_frame_t),
intent(inout)`. Debug and production code can be mixed as described for the
serial exceptions.

The propagation information is recorded in the same way as for the serial
exceptions. All MPI macros which pass an exception upwards record a
propagation step, as does `FEXCEPT_MPI_SYNC_RAISE_EXC` for the rank-local
exception. The recording of a placeholder exception starts at the
synchronization point where it was created.


### Usage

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
macros are rank-local. The macro `FEXCEPT_CREATE_EXC`, which takes no frame
argument, is used in the same way as for serial exceptions.

| Macro                                          | Purpose                                                               |
|------------------------------------------------|-----------------------------------------------------------------------|
| `FEXCEPT_MPI_FRAME_TYPE`                       | Type of the downstream MPI exception frames (import it as `mpi_down_frame_t`) |
| `FEXCEPT_MPI_INIT_FRAME(excf, comm)`           | Initializes the upstream MPI exception frame with its communicator (first statement of the routine) |
| `FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)`        | Moves a rank-local exception (if allocated) into the upstream frame, synchronizes and returns if any rank had an exception (collective) |
| `FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)`  | Passes a downstream exception frame upwards, marks it as handled and returns if it contained an exception (collective, but communicates only if the communicators differ) |
| `FEXCEPT_MPI_CATCH(excf_down, exc)`            | Moves the exception (real one or placeholder) into an `exception_t, allocatable` variable for local handling and marks the frame as handled (rank-local) |

The following example raises an exception on some of the ranks, which is then
passed through by another routine:

```fortran
#include "fexcept_mpi.fpp"

module my_mpi_routines
  use mpi_f08, only : MPI_Comm, MPI_Comm_rank
  use fexcept_mpi, only : exception_t, general_error_t, mpi_exception_frame_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_FRAME_TYPE
  implicit none (type, external)

  private
  public :: raise_on_some_ranks, pass_through

contains

  subroutine pass_through(excf, comm)
    class(mpi_exception_frame_t), intent(inout) :: excf
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: excf_down

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call raise_on_some_ranks(excf_down, comm)
    FEXCEPT_MPI_SYNC_PROPAGATE(excf_down, excf)

  end subroutine pass_through


  subroutine raise_on_some_ranks(excf, comm)
    class(mpi_exception_frame_t), intent(inout) :: excf
    type(MPI_Comm), intent(in) :: comm

    ! Rank-local exception, unallocated if there is none
    type(exception_t), allocatable :: exc
    integer :: rank

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

    call MPI_Comm_rank(comm, rank)
    if (rank == 0) then
      ! Executed on some ranks only: keep the exception, do not return here
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="Something went wrong on rank 0"))
    end if

    ! Executed on all ranks: synchronize and return if any rank had an exception
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)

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
  use mpi_f08, only : MPI_Init, MPI_Finalize, MPI_Comm_rank, MPI_Allreduce, MPI_COMM_WORLD,&
      & MPI_IN_PLACE, MPI_2INTEGER, MPI_MAXLOC
  use fexcept_mpi, only : error_t, exception_t, peer_request_t, stop_request_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_FRAME_TYPE
  use my_mpi_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc
  integer :: myrank, highest, reporting_rank
  integer :: severity_rank(2)

  call MPI_Init()
  call MPI_Comm_rank(MPI_COMM_WORLD, myrank)

  guard: block
    type(mpi_down_frame_t) :: excf_down
    call pass_through(excf_down, MPI_COMM_WORLD)
    FEXCEPT_MPI_CATCH(excf_down, exc)
  end block guard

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

See [example/mpi/simple.F90](example/mpi/simple.F90) for a complete, runnable
example. The example [example/mpi/groups.F90](example/mpi/groups.F90)
demonstrates the propagation of an exception from a sub-communicator (process
group) to the parent communicator.


### Crossing between serial and MPI frames

Propagation between frames of the same kind uses `FEXCEPT_PROPAGATE` (serial)
or `FEXCEPT_MPI_SYNC_PROPAGATE` (MPI). Where the frame type changes, dedicated
macros mark the boundary.

The following macros are available for the crossing:

| Macro                                                                | Purpose |
|----------------------------------------------------------------------|---------|
| `FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(excf_down_serial, excf_mpi)` | Propagates the exception status of a serial frame to an MPI frame and synchronizes it among the ranks (e.g. after **all** ranks of a communicator called a serial routine passing back a serial exception frame) |
| `FEXCEPT_MPI_PROPAGATE_TO_SERIAL(excf_down_mpi, excf_serial)`        | Propagates the exception status of an MPI frame to a serial frame (e.g. if serial code calls a routine expecting a serial frame, but the underlying routine uses MPI to carry out the actual task) |

Typical use cases are:

**All ranks calling a serial routine.** You can use the
`FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL()` macro to propagate the exception
status.

```fortran
    type(down_frame_t) :: serial_excf_down
    ...
    call read_input(serial_excf_down, ...)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(serial_excf_down, excf)
```

**Subset of ranks calling a serial routine.** If only a subset of the MPI ranks
calls a serial routine, the method above does not work, as `serial_excf_down`
has not been initialized on the ranks not calling the serial routine. You should
combine the serial `FEXCEPT_CATCH` with the MPI-parallel
`FEXCEPT_MPI_SYNC_RAISE_EXC` to propagate the exception instead:

```fortran
    type(down_frame_t) :: serial_excf_down
    type(exception_t), allocatable :: exc
    ...
    if (rank == 0) then
      call write_input(serial_excf_down, ...)
      FEXCEPT_CATCH(serial_excf_down, exc)
    end if
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)
```

**Serial routine calling an MPI routine.** This might be needed when a serial
interface cannot be changed, e.g. a callback of an external library (with an
`exception_frame_t` argument), which performs a parallel calculation
internally:

```fortran
  subroutine callback(excf, ...)
    class(exception_frame_t), intent(inout) :: excf

    type(mpi_down_frame_t) :: mpi_excf_down

    FEXCEPT_INIT_FRAME(excf)
    call parallel_calculation(mpi_excf_down, comm)
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(mpi_excf_down, excf)

  end subroutine callback
```


### Rules and limitations

All rules of the serial exceptions apply (with `mpi_down_frame_t` for the
downstream MPI frames). Additionally:

* **Execute the collective macros on all ranks.** The macros containing `SYNC`
  (`FEXCEPT_MPI_SYNC_RAISE_EXC`, `FEXCEPT_MPI_SYNC_PROPAGATE` and
  `FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL`) must be reached by all ranks of the
  communicator of the upstream MPI exception frame, like any other collective
  MPI operation. Never place them in a branch which is only executed on some of the
  ranks.

* **Do not return between creating a rank-local exception and synchronizing
  it.** A rank-local exception which never reaches `FEXCEPT_MPI_SYNC_RAISE_EXC`
  (e.g. due to an explicit `return` in a rank-local branch) is lost silently.
  This cannot be detected by the library, neither in debug nor in production
  mode.

* **Declare the rank-local exception as `type(exception_t), allocatable`.**
  Passing anything else to `FEXCEPT_MPI_SYNC_RAISE_EXC` is not possible.
  The variable is unallocated after `FEXCEPT_MPI_SYNC_RAISE_EXC`, so it can be
  reused for the next synchronization point. If `FEXCEPT_CREATE_EXC` is
  executed several times before a synchronization point, the first exception
  is kept and the later errors are discarded (in debug and production mode
  alike), as the first error is usually the cause of the later ones.

* **Pass the same communicator on all ranks.** Whether
  `FEXCEPT_MPI_SYNC_PROPAGATE` communicates is decided by comparing the
  communicator handles of the downstream and the upstream exception frame (no
  MPI call). The handle of the downstream frame may refer to an already freed
  communicator. A duplicate of the upstream communicator counts as a different
  communicator and causes one (unnecessary, but harmless) synchronization.

* **Production cost.** In addition to the cost of the serial exceptions, each
  executed `FEXCEPT_MPI_SYNC_RAISE_EXC` and each propagation across a
  communicator change costs one `MPI_Allreduce` of a single logical, whether an
  exception occurred or not.


## General notes

* **Debug mode per source file.** Client code is compiled in debug mode with
  extra exception checks if `FEXCEPT_DEBUG` is defined with a non-zero value
  when the macros are expanded.

* **One FExcept library per executable.** All code linked into an executable
  must use the same FExcept library (same version, compiled with the same
  compiler), as there can be only one `fexcept` (and `fexcept_mpi`) module.

* **Preprocessing.** The macros are fpp-style macros provided in the include
  files `fexcept.fpp` (serial exceptions) and `fexcept_mpi.fpp` (MPI
  exceptions, includes `fexcept.fpp`). All popular Fortran compilers can
  handle those macros intrinsically, so no extra preprocessing step is
  necessary. Make sure that your source files are preprocessed: either give
  them the `.F90` (capital F) extension or pass the preprocessor flag of your
  compiler. Projects using Fypp can use the include files `fexcept.fypp` and
  `fexcept_mpi.fypp` instead (see [Using FExcept with the Fypp
  preprocessor](#using-fexcept-with-the-fypp-preprocessor)).

* **Line length.** The expanded fpp macros may result in lines longer than 132
  characters. When enforcing a language standard (e.g. `-std=f2018`), gfortran
  rejects them unless `-ffree-line-length-none` is also given. (The Fypp macros
  are folded by Fypp, if necessary, so no extra options are needed there.)


## License

FExcept is licensed under the [BSD-2-Clause Plus Patent](LICENSE) license (SPDX
identifier `BSD-2-Clause-Patent`). The copyright holders are the FExcept authors
(see [AUTHORS](AUTHORS)). The examples in [example/](example) are licensed under
the [BSD Zero Clause License](LICENSES/0BSD.txt) (SPDX identifier `0BSD`), so
they can be freely copied into your own projects without attribution. The texts
of all licenses used can be found in the [LICENSES/](LICENSES) directory.
