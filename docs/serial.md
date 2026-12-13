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

  - `general_error_t`: generic error with a message and an error code.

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


## Usage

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
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, general_error_t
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
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, exception_t
  use my_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc

  ! The BLOCK ensures that the exception frame is finalized (and checked) before
  ! the program ends
  excf_guard: block
    type(down_frame_t) :: excf_down
    call pass_through(excf_down)
    FEXCEPT_CATCH(excf_down, exc)
  end block excf_guard

  if (allocated(exc)) then
    write(*, "(2a)") "Error: ", exc%error%as_string()
    write(*, "(2a)") "Location: ", exc%location%as_string()
    stop 1, quiet=.true.
  end if

end program main
```

See [example/serial/app/simple.F90](../example/serial/app/simple.F90)
for a complete, runnable example. Custom error types can be created by extending `error_t` and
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
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, exception_t,&
      & stop_request_t
  use my_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc

  excf_guard: block
    type(down_frame_t) :: excf_down
    call pass_through(excf_down)
    FEXCEPT_CATCH(excf_down, exc)
  end block excf_guard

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


## Rules and limitations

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


## Mixing debug and production code

The library and the type layouts are the same in both modes. The mode
(`FEXCEPT_DEBUG`) only determines how the macros expand in the code using them,
so code compiled in debug mode and code compiled in production mode can be
linked into the same executable. The responsibility for handling a frame lies
with the code declaring it, and the checks follow this responsibility: they are
carried out by the frame itself, independent of the mode of the code operating
on it.
