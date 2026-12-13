<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# Serial exceptions

## How it works

FExcept uses the following types (provided by the module `fexcept`):

* `error_t`: abstract base type of all errors. Errors carry the information
  about the failure, and users can extend the type to pass on any details
  needed to handle the error.
  FExcept itself provides three extensions of the abstract base type:

  - `general_error_t`: generic error with a message and an error code (see
    [Error types](#error-types)).

  - `stop_request_t`: can be used to signal a normal termination.

  - `peer_request_t`: placeholder error for an error which occurred on another
    peer (e.g. on a different MPI rank or coarray image).

* `exception_t`: an error together with the location where it was raised and
  (in debug mode) its propagation path.

* `exception_frame_t`: the object passed between routines. It holds an
  exception if one was raised and a flag indicating whether the frame needs
  handling.

* `checked_exception_frame_t`: extension of `exception_frame_t` used for the
  frames declared in code compiled in debug mode. It carries out various
  checks to enforce correct exception handling.

Every routine which may raise an exception receives an exception frame as a
formal argument (the *upstream* frame, `up_frame` in the examples). It
initializes this upstream frame as its very first statement
(`FEXCEPT_INIT_UP_FRAME`). From then on, the frame *needs handling*: the caller
must catch or propagate it, whether an exception was raised or not.

The caller declares a local *downstream* frame (`down_frame`), passes it as the
actual argument, and handles it afterwards. Downstream frames are declared with
the type `FEXCEPT_DOWN_FRAME_TYPE`, which is usually imported under the name
`down_frame_t` (see [Usage](#usage)). This is the only place where the mode
makes a difference.

In **debug mode**, the macro variable `FEXCEPT_DOWN_FRAME_TYPE` expands to
`checked_exception_frame_t`, which checks every operation on the frame and stops
the program with `error stop` in the following cases:

* Initializing a frame which still needs handling (`FEXCEPT_INIT_UP_FRAME`),
  i.e. which was passed to the routine without having been handled after a
  previous call, or which is the upstream frame of the caller passed on
  directly.

* Raising an exception in a frame which has not been initialized (missing
  `FEXCEPT_INIT_UP_FRAME`) or in a frame which already contains an exception.

* Catching or propagating from a frame which has not been initialized by the
  called routine (missing `FEXCEPT_INIT_UP_FRAME`). When propagating, an error
  stop is also triggered by an upstream frame which has not been initialized
  (missing `FEXCEPT_INIT_UP_FRAME` in the current routine) or which already
  contains an exception.

* Going out of scope while still needing handling (checked by its finalizer).

In **production mode**, `FEXCEPT_DOWN_FRAME_TYPE` expands to
`exception_frame_t`, which carries out no checks and has no finalizer.
Propagation moves the exception (if present) to the upstream frame, with the
same code as in debug mode.


## Usage

In order to keep your code concise and to provide source location information,
the exception handling functionality is implemented as lightweight macros
provided in the include file `fexcept.fpp` (or `fexcept.fypp` for Fypp-based
projects). The following macros are provided for serial exceptions:

| Macro                                     | Purpose                                                               |
|-------------------------------------------|-----------------------------------------------------------------------|
| `FEXCEPT_DOWN_FRAME_TYPE`                 | Type of the downstream exception frames (import it as `down_frame_t`) |
| `FEXCEPT_INIT_UP_FRAME(up_frame)`         | Initializes the upstream exception frame (first statement of the routine) |
| `FEXCEPT_RAISE_ERROR(up_frame, error)`    | Stores an exception created from an error in the upstream frame and returns |
| `FEXCEPT_RAISE_EXCEPTION(up_frame, exc)`  | Moves an `exception_t, allocatable` variable into the upstream frame and returns if it was allocated (continues otherwise) |
| `FEXCEPT_PROPAGATE(down_frame, up_frame)` | Transfers the status of a downstream exception frame into the upstream one, marks the downstream frame as handled and returns if it contained an exception |
| `FEXCEPT_CATCH(down_frame, exc)`          | Moves the exception (if any) from the exception frame into an `exception_t, allocatable` variable for local handling and marks the frame as handled |
| `FEXCEPT_CREATE_EXCEPTION(exc, error)`    | Creates an exception from an error in an `exception_t, allocatable` variable, unless it holds one already (in that case, the first one is kept) |

The upstream frame is declared as `class(exception_frame_t), intent(inout)`. The
type of the downstream frames depends on the mode. It is recommended to import
it once, as `down_frame_t => FEXCEPT_DOWN_FRAME_TYPE` in the `use` statement, so
that the declarations themselves need no macro:

```fortran
#include "fexcept.fpp"

module my_routines
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, general_error_t
  implicit none (type, external)

  private
  public :: routine_with_exception, pass_through

contains

  subroutine pass_through(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame

    ! Initialize upstream exception frame as first statement
    FEXCEPT_INIT_UP_FRAME(up_frame)
    ! ...
    ! Pass downstream exception frame to first routine
    call routine_with_exception(down_frame, raise=.false.)
    FEXCEPT_PROPAGATE(down_frame, up_frame)
    ! ...
    ! Pass downstream exception frame to second routine
    call routine_with_exception(down_frame, raise=.true.)
    FEXCEPT_PROPAGATE(down_frame, up_frame)

  end subroutine pass_through


  subroutine routine_with_exception(up_frame, raise)
    class(exception_frame_t), intent(inout) :: up_frame
    logical, intent(in) :: raise

    ! Initialize upstream exception frame as first statement
    FEXCEPT_INIT_UP_FRAME(up_frame)

    ! Raise an exception (if requested)
    if (raise) then
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Something went wrong"))
    end if

  end subroutine routine_with_exception

end module my_routines
```

At the top level, the exception is caught and reported:

```fortran
#include "fexcept.fpp"

program main
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, exception_t
  use my_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc

  ! The BLOCK ensures that the exception frame is finalized (and checked) before
  ! the program ends
  frame_guard: block
    type(down_frame_t) :: down_frame
    call pass_through(down_frame)
    FEXCEPT_CATCH(down_frame, exc)
  end block frame_guard

  if (allocated(exc)) then
    write(*, "(2a)") "Error: ", exc%error%as_string()
    write(*, "(2a)") "Location: ", exc%location%as_string()
    stop 1, quiet=.true.
  end if

end program main
```

See [example/serial/app/simple.F90](../example/serial/app/simple.F90)
for a complete, runnable example.

An already existing exception (`type(exception_t), allocatable`) can be raised
with `FEXCEPT_RAISE_EXCEPTION`. It keeps its own location, and the routine only
returns if the exception was allocated. This allows creating an exception at
the point of failure and raising it later, or catching, inspecting and
re-raising an exception of a called routine:

```fortran
  subroutine rethrow(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    type(down_frame_t) :: down_frame
    type(exception_t), allocatable :: exc

    FEXCEPT_INIT_UP_FRAME(up_frame)

    call routine_with_exception(down_frame, raise=.true.)
    FEXCEPT_CATCH(down_frame, exc)
    if (allocated(exc)) then
      ! ... inspect exc, handle some of the errors and deallocate exc for those
    end if
    ! Re-raises the exception if it is still allocated
    FEXCEPT_RAISE_EXCEPTION(up_frame, exc)

  end subroutine rethrow
```


## Error types

The errors provided by FExcept are created with their structure constructors:

* `general_error_t(message=..., code=...)`: generic error. The integer `code`
  is optional (default: 0) and is meant for wrapping status values in simple
  cases.

* `stop_request_t(message=...)`: request to stop the program normally. The
  `message` is optional.

Errors which callers are expected to distinguish and handle should be
represented by dedicated types instead. Extend `error_t`, add the components
carrying the details and implement the deferred `as_string()` method, which
must be a `pure` function returning a `character(:), allocatable` string:

```fortran
module my_errors
  use fexcept, only : error_t
  implicit none (type, external)

  private
  public :: file_error_t

  !> Error signaling that a file could not be opened
  type, extends(error_t) :: file_error_t
    character(:), allocatable :: file_name
    integer :: iostat = 0
  contains
    procedure :: as_string => file_error_as_string
  end type file_error_t

contains

  pure function file_error_as_string(this) result(str)
    class(file_error_t), intent(in) :: this
    character(:), allocatable :: str

    ! Large enough for all digits and the sign of a default integer
    character(range(1) + 2) :: buffer

    write(buffer, "(i0)") this%iostat
    str = "Could not open file '" // this%file_name // "' (iostat = " // trim(buffer) // ")"

  end function file_error_as_string

end module my_errors
```

The custom error is raised like any other error, e.g.

```fortran
    open(newunit=unit, file=file_name, action="read", iostat=iostat)
    if (iostat /= 0) then
      FEXCEPT_RAISE_ERROR(up_frame, file_error_t(file_name=file_name, iostat=iostat))
    end if
```

and can be identified by the code handling the exception via `select type` (see
[below](#analyzing-exception-types)).


## Analyzing exception types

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
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, exception_t,&
      & stop_request_t
  use my_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc

  frame_guard: block
    type(down_frame_t) :: down_frame
    call pass_through(down_frame)
    FEXCEPT_CATCH(down_frame, exc)
  end block frame_guard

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


## Propagation information

In debug mode, the exception records each step of its way upwards: every
propagation (`FEXCEPT_PROPAGATE`) and every re-raise of an exception which
already has a location (`FEXCEPT_RAISE_EXCEPTION`) adds the file name and line
number of the macro to the exception. The method `as_string()` of the exception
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
location where the frame was initialized (`FEXCEPT_INIT_UP_FRAME` in the called
routine) and the exception contained in the frame (if any) are reported as
well:

```
ERROR STOP Unhandled exception frame (neither caught nor propagated) went out of scope
initialized at serial_cases.F90:112
contained exception: Raised error
-> raised at serial_cases.F90:116
```


## Converting code using error arguments

Code signaling errors via status arguments (e.g. `integer, intent(out) ::
ierr`) can be converted routine by routine:

```fortran
  ! Before: error status returned via ierr
  subroutine read_config(file_name, config, ierr)
    character(*), intent(in) :: file_name
    type(config_t), intent(out) :: config
    integer, intent(out) :: ierr

    integer :: unit

    call open_file(file_name, unit, ierr)
    if (ierr /= 0) return
    call parse_config(unit, config, ierr)
    if (ierr /= 0) return
    if (config%nsteps < 1) then
      ierr = 3
      return
    end if

  end subroutine read_config
```

```fortran
  ! After: errors raised as exceptions
  subroutine read_config(up_frame, file_name, config)
    class(exception_frame_t), intent(inout) :: up_frame
    character(*), intent(in) :: file_name
    type(config_t), intent(out) :: config

    type(down_frame_t) :: down_frame
    integer :: unit

    FEXCEPT_INIT_UP_FRAME(up_frame)

    call open_file(down_frame, file_name, unit)
    FEXCEPT_PROPAGATE(down_frame, up_frame)
    call parse_config(down_frame, unit, config)
    FEXCEPT_PROPAGATE(down_frame, up_frame)
    if (config%nsteps < 1) then
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t("Number of steps must be positive", code=3))
    end if

  end subroutine read_config
```

The conversion steps are:

1. Replace the status argument by the upstream frame `class(exception_frame_t),
   intent(inout) :: up_frame` (by convention the first argument) and add
   `FEXCEPT_INIT_UP_FRAME(up_frame)` as the first executable statement.

2. Replace setting the status and returning by `FEXCEPT_RAISE_ERROR`. Use
   `general_error_t` (keeping the old status value as `code`, if needed) or a
   dedicated error type (see [Error types](#error-types)).

3. Declare one local downstream frame `type(down_frame_t) :: down_frame` and
   pass it to every converted routine called. It can be reused for consecutive
   calls. Replace the status checks after the calls (`if (ierr /= 0) return`)
   by `FEXCEPT_PROPAGATE`.

4. Where the caller handled the status (e.g. by checking for a specific value),
   use `FEXCEPT_CATCH` and analyze the caught exception instead (see [Analyzing
   exception types](#analyzing-exception-types)).

5. Calls of external routines returning a status (e.g. `iostat=` or the status
   arguments of libraries) remain unchanged. Convert the status into an
   exception right after the call.

6. Compile in debug mode (`FEXCEPT_DEBUG=1`) and run the tests: missing
   initializations and unhandled frames stop the program and report their
   location, even if no exception is raised.

Routines which have not been converted yet can call converted ones by catching
the exception and turning it back into a status value:

```fortran
    type(down_frame_t) :: down_frame
    type(exception_t), allocatable :: exc
    ...
    call read_config(down_frame, file_name, config)
    FEXCEPT_CATCH(down_frame, exc)
    ierr = 0
    if (allocated(exc)) then
      select type (error => exc%error)
      type is (general_error_t)
        ierr = error%code
      class default
        ierr = -1
      end select
    end if
```

For MPI or coarray code, the same steps apply with the corresponding frames
and macros. Rank- or image-local errors are then collected via
`FEXCEPT_CREATE_EXCEPTION` and synchronized via the `SYNC_RAISE_EXCEPTION`
macros (see [MPI exceptions](mpi.md#usage) and [Coarray
exceptions](coarray.md#usage)).


## Functions, pure and elemental procedures

Exception frames can only be passed to subroutines which are neither `pure` nor
`elemental` (see [Rules and limitations](#rules-and-limitations)). Routines
which must be functions or pure or elemental procedures return their errors in
other ways. The calling routine, which receives an exception frame, then raises
them as exceptions.

**Pure subroutines** receive an exception variable (`type(exception_t),
allocatable, intent(inout)`), create the exception in it via
`FEXCEPT_CREATE_EXCEPTION` and return:

```fortran
  pure subroutine sqrt_checked(x, y, exc)
    real, intent(in) :: x
    real, intent(out) :: y
    type(exception_t), allocatable, intent(inout) :: exc

    if (x < 0.0) then
      FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Negative argument"))
      return
    end if
    y = sqrt(x)

  end subroutine sqrt_checked
```

The calling routine passes an unallocated exception variable and raises it via
`FEXCEPT_RAISE_EXCEPTION` right after the call (which does nothing if no
exception was created):

```fortran
    type(exception_t), allocatable :: exc
    ...
    call sqrt_checked(x, y, exc)
    FEXCEPT_RAISE_EXCEPTION(up_frame, exc)
```

The exception keeps the location where it was created in the pure routine, and
it can contain any error type. This is the same mechanism as for the rank-local
exceptions of the [MPI exceptions](mpi.md#usage). Pure routines calling other
pure routines pass the exception variable on and return if it was allocated
(`if (allocated(exc)) return`). The exception variable is declared as
`intent(inout)`, as polymorphic data (the error in the exception) can not be
passed as `intent(out)` in pure procedures. If it is allocated already on entry,
`FEXCEPT_CREATE_EXCEPTION` keeps the existing exception.

Pure routines may only create the exception (`FEXCEPT_CREATE_EXCEPTION`), test
it (`allocated(exc)`) and pass it on. They must never deallocate or assign to
it: statements which might deallocate polymorphic data (the error in the
exception) are not allowed in pure procedures, but not all compilers detect
them.

The debug checks of FExcept do not cover the exception variables: an exception
which is not raised by the caller is lost silently. Therefore, keep the layer of
pure routines thin and raise the exception right after calling it from code
using exception frames.

**Elemental procedures** can not have allocatable arguments. Return an integer
status for each element instead and let the calling routine create an
exception if any of them signals an error:

```fortran
    integer :: stats(size(xx))
    ! Large enough for all digits and the sign of a default integer
    character(range(1) + 2) :: buffer
    ...
    call sqrt_elemental(xx, yy, stats)
    if (any(stats /= 0)) then
      write(buffer, "(i0)") findloc(stats /= 0, .true., dim=1)
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t("Negative argument at index " // trim(buffer)))
    end if
```

**Functions** can not return errors via arguments if they are pure (all their
arguments are `intent(in)`), and should not receive exception frames otherwise
(see [Rules and limitations](#rules-and-limitations)). The options are:

* Turn a function which may fail into a pure subroutine, as shown above.

* Return a derived type containing the value and an error component of a
  concrete type (e.g. `type(general_error_t), allocatable :: error`). The
  calling routine raises the error via `FEXCEPT_RAISE_ERROR` if it is allocated.
  (An `exception_t` component created via `FEXCEPT_CREATE_EXCEPTION` is not
  portable, as some compilers reject its allocation in the result of a pure
  function.)

* Check the conditions for a successful evaluation before calling the function,
  so that the function itself can not fail.

**Unrecoverable errors**, like programming errors or violated preconditions,
which no caller is expected to handle, can be signaled via `error stop`, which
is allowed in pure procedures as well.


## OpenMP parallel regions

FExcept does not synchronize the exception frames of different threads. Within
an OpenMP parallel region, each thread must use its own downstream frames and
exception variables, and the exceptions must be collected explicitly. The macros
which may return (all macros except `FEXCEPT_INIT_UP_FRAME`, `FEXCEPT_CATCH` and
`FEXCEPT_CREATE_EXCEPTION`) must not be used directly within the region, as
leaving it via `return` is not allowed. Instead, catch the exceptions within the
region and raise them after it:

```fortran
  subroutine process_all(up_frame, nitems)
    class(exception_frame_t), intent(inout) :: up_frame
    integer, intent(in) :: nitems

    type(exception_t), allocatable :: exc_shared
    integer :: item

    FEXCEPT_INIT_UP_FRAME(up_frame)

    !$omp parallel do default(none) shared(exc_shared, nitems)
    do item = 1, nitems
      call process_and_collect(item, exc_shared)
    end do
    !$omp end parallel do

    ! Raise the collected exception (if any) after the region
    FEXCEPT_RAISE_EXCEPTION(up_frame, exc_shared)

  end subroutine process_all


  !> Processes an item and stores its exception in exc_shared, unless it contains one already
  subroutine process_and_collect(item, exc_shared)
    integer, intent(in) :: item
    type(exception_t), allocatable, intent(inout) :: exc_shared

    type(down_frame_t) :: down_frame
    type(exception_t), allocatable :: exc

    call process_item(down_frame, item)
    FEXCEPT_CATCH(down_frame, exc)
    if (allocated(exc)) then
      !$omp critical (process_all_exc)
      if (.not. allocated(exc_shared)) call move_alloc(exc, exc_shared)
      !$omp end critical (process_all_exc)
    end if

  end subroutine process_and_collect
```

* **The frames are local to the threads,** as they are local variables of the
  routine called within the parallel region. The debug checks work for them as
  usual. Declaring them within a `block` in the region instead is also
  possible, but some compilers (e.g. ifx 2026) fail to compile it.

* **The first exception is kept.** The `critical` construct moves the first
  exception into the shared variable and discards the later ones, as
  `FEXCEPT_CREATE_EXCEPTION` does. Which exception comes first depends on the
  timing of the threads.

* **The other threads continue their work** after an exception, as there is no
  cancellation. If that matters, let them check a shared flag and skip their
  remaining work.


## Rules and limitations

The debug checks rely on the initialization of the frames and on Fortran
finalization, which leads to the following rules:

* **Use a local downstream exception frame for every call.** Passing your own
  upstream frame `up_frame` directly to another routine is an error in debug
  mode.

* **Initialize the upstream exception frame with `FEXCEPT_INIT_UP_FRAME` as the
  first statement** of every routine receiving one. A missing initialization
  is detected when the caller catches or propagates the exception.

* **Declare the downstream exception frames as `type(down_frame_t)`**
  (imported as `down_frame_t => FEXCEPT_DOWN_FRAME_TYPE`). The checks are
  carried out by the frames themselves, so a frame declared as
  `type(exception_frame_t)` is never checked.

* **Expose `down_frame_t` only within the project.** Its meaning depends on
  the mode of the source file importing it. A central module may re-export it
  to the other modules of the same project, as they are all built together in
  the same mode. These modules must keep it private (e.g. by declaring the
  module `private` by default), and the central module must not be part of the
  public interface of the project. Otherwise code compiled separately (e.g. a
  project using the library, possibly in a different mode) might pick up the
  wrong frame type.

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

* **Pass exception frames to subroutines, not to functions.** A function
  reference might not be evaluated at all if its value is not needed to
  determine the value of an expression (e.g. in `x > 0 .and. f(up_frame)`), and
  the macros may return before the function result has been defined (see
  [Functions, pure and elemental
  procedures](#functions-pure-and-elemental-procedures) for alternatives).

* **Routines operating on exception frames can not be `pure` or `elemental`.**
  The operations on the frames are impure (debug checks, finalization). See
  [Functions, pure and elemental
  procedures](#functions-pure-and-elemental-procedures) for passing errors out
  of such routines.

* **Exception frame arguments can not be optional.** The macros access the
  frames unconditionally. Callers not interested in the exceptions must still
  pass a frame and catch it.

* **Use separate frames for the threads of OpenMP parallel regions and raise
  their exceptions after the region.** FExcept does not synchronize between
  threads, and the macros which may return must not be used directly within a
  parallel region (see [OpenMP parallel regions](#openmp-parallel-regions)).


## Mixing debug and production code

The library and the type layouts are the same in both modes. The mode
(`FEXCEPT_DEBUG`) only determines how the macros expand in the code using them,
so code compiled in debug mode and code compiled in production mode can be
linked into the same executable. The responsibility for handling a frame lies
with the code declaring it, and the checks follow this responsibility: they are
carried out by the frame itself, independent of the mode of the code operating
on it.
