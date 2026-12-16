<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# Converting existing projects

The examples below assume that you are familiar with the exception frames and
macros described in [Serial exceptions](serial.md#usage).


## Preparing the build

Before converting any routine, set up the project so that it can use FExcept:

1. Add FExcept as a dependency (see [Using
   FExcept](../README.md#using-fexcept)).

2. Make sure that all source files using FExcept are preprocessed: give them the
   `.F90` extension (capital F) or pass the preprocessor flag of the compiler.

3. Define `FEXCEPT_DEBUG=1` in the debug builds of the project (or in all
   builds while converting).

4. If the project enforces a language standard with gfortran (e.g.
   `-std=f2018`), add `-ffree-line-length-none`, as the expanded macros may
   exceed 132 characters.

See [General remarks on compiling code using
FExcept](../README.md#general-remarks-on-compiling-code-using-fexcept) for
details.

It is convenient to import the FExcept entities in one project-internal module,
which all other modules of the project use:

```fortran
#include "fexcept.fpp"

!> Project-internal access to FExcept (never part of the public interface)
module myproj_exceptions
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, error_t, exception_frame_t,&
      & exception_t, general_error_t, stop_request_t
  implicit none

end module myproj_exceptions
```

The other modules import the entities from it (`use myproj_exceptions, only :
down_frame_t, ...`) and keep them private (e.g. by declaring the module
`private` by default). They still need `#include "fexcept.fpp"` for the
macros. As the meaning of `down_frame_t` depends on the mode,
`myproj_exceptions` must not be exposed to code outside the project (see [Rules
and limitations](serial.md#rules-and-limitations)).


## Planning the conversion

* **Which routines get a frame.** Every routine which can fail receives an
  upstream frame, and so does every routine calling it, up to the point where
  the exception is caught. Routines which can not fail need no frame.

* **Where exceptions are caught.** Typically, exceptions are caught in the main
  program (with the frame declared within a `block`, see
  [Usage](serial.md#usage)) or where the error can actually be handled (e.g.
  by retrying with different parameters). A library keeping a status-based
  public interface catches them at that interface (see [Calling between
  converted and unconverted code](#calling-between-converted-and-unconverted-code)).

* **Order.** Convert bottom-up, starting with the routines which raise errors
  and moving towards their callers. The project stays compilable and testable
  after each step, if the boundaries between converted and unconverted code are
  bridged as shown below.


## General conversion recipe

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
   intent(inout) :: up_frame` and add `FEXCEPT_INIT_UP_FRAME(up_frame)` as the
   first executable statement. By convention, the frame is the first argument,
   or the second one after the passed-object argument of type-bound procedures
   (e.g. `subroutine solve(this, up_frame, ...)`).

2. Replace setting the status and returning by `FEXCEPT_RAISE_ERROR`. Use
   `general_error_t` (keeping the old status value as `code`, if needed) or a
   dedicated error type (see [Error types](serial.md#error-types)). Put the
   error message, which the old code may have printed before setting the
   status, into the error instead.

3. Declare one local downstream frame `type(down_frame_t) :: down_frame` and
   pass it to every converted routine called. It can be reused for consecutive
   calls. Replace the status checks after the calls (`if (ierr /= 0) return`)
   by `FEXCEPT_PROPAGATE`. If the old code cleaned up before returning, see
   [Cleaning up before returning](#cleaning-up-before-returning).

4. Where the caller handled the status (e.g. by checking for a specific value),
   use `FEXCEPT_CATCH` and analyze the caught exception instead (see [Analyzing
   exception types](serial.md#analyzing-exception-types)).

5. Calls of external routines returning a status (e.g. `iostat=` or the status
   arguments of libraries) remain unchanged. Convert the status into an
   exception right after the call. The same applies to project routines which
   have not been converted yet.

6. Check the converted code as described in [Verifying the
   conversion](#verifying-the-conversion).


## Calling between converted and unconverted code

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

Converted routines call unconverted ones like external routines, converting
the status into an exception right after the call:

```fortran
    call parse_config_old(unit, config, ierr)
    if (ierr /= 0) then
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t("Parsing config failed", code=ierr))
    end if
```


## Special cases

### Cleaning up before returning

All macros, except `FEXCEPT_INIT_UP_FRAME`, `FEXCEPT_CATCH` and
`FEXCEPT_CREATE_EXCEPTION`, return immediately if there is an exception. Code
which releases resources before returning (closing units, deallocating
pointers, freeing MPI communicators, restoring a global state) must therefore
catch the exception, clean up and re-raise it via `FEXCEPT_RAISE_EXCEPTION`:

```fortran
    ! Before
    call parse_config(unit, config, ierr)
    close(unit)
    if (ierr /= 0) return
```

```fortran
    ! After
    type(exception_t), allocatable :: exc
    ...
    call parse_config(down_frame, unit, config)
    FEXCEPT_CATCH(down_frame, exc)
    close(unit)
    ! Re-raises the exception if there was one, continues otherwise
    FEXCEPT_RAISE_EXCEPTION(up_frame, exc)
```

The exception keeps its original location. Allocatable local variables are
deallocated automatically when the routine returns, so they need no cleanup.

In the long term, consider moving such resources into derived types with a
finalizer, which frees the resource when the variable goes out of scope. The
exception can then be propagated immediately, without catching and re-raising
it.


### Output arguments after a caught exception

If a routine raises an exception, its output arguments may be undefined or set
only partially. Code catching the exception must not use them (unless the
routine documents their state in that case). Status-based code sometimes relied
on partial results returned along with a non-zero status. Such results must be
returned in a different way after the conversion, e.g. as a component of a
dedicated error type (see [Error types](serial.md#error-types)).


### Optional status arguments

Status arguments are often optional, with the routine stopping the program if
the argument is absent:

```fortran
    ! Before
    integer, intent(out), optional :: ierr
    ...
    if (failed) then
      if (.not. present(ierr)) error stop "Solver failed"
      ierr = 1
      return
    end if
```

Exception frames can not be optional, so the frame becomes a mandatory
argument and the raise is unconditional. Callers which passed the status
argument are converted as usual. Callers which omitted it propagate the
exception if they have an upstream frame. Otherwise, they keep the old behavior
by catching the exception and stopping:

```fortran
    call solve(down_frame, ...)
    FEXCEPT_CATCH(down_frame, exc)
    if (allocated(exc)) error stop exc%as_string()
```


### Status values which are not errors

Only failures become exceptions. Raising an exception returns immediately, so
converting a status value which signals a regular outcome would change the
control flow. Examples are reaching the end of a file (`iostat_end`) in a read
loop, a "not converged" flag the caller reacts to, or warnings (e.g. a status
value which signals that a result is less accurate than requested). Keep such
values as regular output arguments (ideally with a more descriptive name than
`ierr`), and raise exceptions only for the values signaling a failure.


### Error routines and stop statements

The existing code may signal errors in other ways than status arguments:

* **Error routines** which print a message and stop the program (e.g. `call
  error("...")`): if the error is recoverable, replace each call by
  `FEXCEPT_RAISE_ERROR` with the message in the error. The error routine itself
  can not raise the exception on behalf of its caller, as the macros return
  from the routine containing them.

* **`stop` statements** signaling a regular early end (e.g. after printing the
  version): replace them by raising a `stop_request_t` and let the main program
  end normally when it catches one (see [Analyzing exception
  types](serial.md#analyzing-exception-types)).

* **`error stop` statements** signaling programming errors or violated
  preconditions, which no caller is expected to handle, can stay as they are.

* **`MPI_Abort` calls** or error stops executed on some of the ranks only: in
  rank-local routines, replace them by `FEXCEPT_RAISE_ERROR`. In collective
  routines, create a rank-local exception (`FEXCEPT_CREATE_EXCEPTION`) instead
  and raise it on all ranks via `FEXCEPT_MPI_SYNC_RAISE_EXCEPTION` (see [MPI
  exceptions](mpi.md#usage) and [MPI and coarray code](#mpi-and-coarray-code)).


### Functions, pure and elemental procedures

Exception frames can only be passed to subroutines which are neither `pure` nor
`elemental`. Functions, pure and elemental procedures which can fail return
their errors in other ways, and their callers raise them (see [Functions, pure
and elemental procedures](serial.md#functions-pure-and-elemental-procedures)).
A function which can fail may also be converted into a subroutine receiving an
exception frame, unless it must stay pure.


### OpenMP parallel regions

Routines called within an OpenMP parallel region must not propagate their
exceptions directly. Catch them within the region and raise them after it (see
[OpenMP parallel regions](serial.md#openmp-parallel-regions)).


### Performance-critical loops

Every call passing a frame executes the initialization of the frame in the
called routine and the propagation (or catch) in the caller, and in debug mode
each of these operations carries out checks. Passing frames to small routines
called very often within the innermost loops therefore adds a noticeable
overhead, especially in debug mode. Keep the frames out of such loops: check
the conditions for a successful evaluation before the loop, or let the routines
called within the loop return a status (or an exception variable, see
[Functions, pure and elemental
procedures](serial.md#functions-pure-and-elemental-procedures)) and raise an
exception after the loop.


### Procedure interfaces, callbacks and C bindings

Adding a frame to a routine changes its interface. Update all routines sharing
it as well: the abstract interface and all procedures associated with it via
procedure pointers or dummy procedures, and all overriding type-bound
procedures. If an interface is fixed by an external library (e.g. a callback
with a status argument), keep it and convert the status at the boundary (see
[Calling between converted and unconverted
code](#calling-between-converted-and-unconverted-code)).

Exception frames can not be passed through C-interoperable (`bind(c)`)
interfaces, as polymorphic arguments are not interoperable. Routines called
from C (or from other languages via C) keep their status arguments and catch the
exceptions of the converted routines they call, turning them into status values
as shown in [Calling between converted and unconverted
code](#calling-between-converted-and-unconverted-code).


## MPI and coarray code

For MPI or coarray code, the same steps apply with the corresponding frames
and macros. Rank- or image-local errors are then collected via
`FEXCEPT_CREATE_EXCEPTION` and synchronized via the `SYNC_RAISE_EXCEPTION`
macros (see [MPI exceptions](mpi.md#usage) and [Coarray
exceptions](coarray.md#usage)).

Choose the frame type of each routine according to whether the routine itself
is collective, not according to which ranks (images) happen to call it (see
[Choosing the frame type](mpi.md#choosing-the-frame-type); the same applies to
coarray code with teams in place of communicators). Use the crossing macros
where the frame type changes (see [Crossing between serial and MPI
frames](mpi.md#crossing-between-serial-and-mpi-frames) and [Crossing between
serial and coarray frames](coarray.md#crossing-between-serial-and-coarray-frames)).


## Verifying the conversion

* **Run the tests in debug mode** (`FEXCEPT_DEBUG=1`). Missing initializations
  and unhandled frames stop the program and report their location, even if no
  exception is raised. Only code paths which are executed are checked, so the
  tests should cover the converted routines.

* **Test the error paths.** Add tests which trigger the converted errors and
  check the type (and details) of the caught exception. These also verify the
  cleanup code on the error paths. Existing tests checking specific status
  values (e.g. `ierr == 3`) must be converted accordingly, e.g. by checking the
  error type via `select type` or the `code` component of a `general_error_t`.

* **Build in production mode as well**, to make sure that the code compiles
  without the debug checks.

* **Search for leftovers** in the converted routines: status arguments, status
  checks (e.g. `if (ierr /= 0)`), calls of error routines and `stop`
  statements, and calls of routines receiving a frame which are not directly
  followed by `FEXCEPT_PROPAGATE` or `FEXCEPT_CATCH`.

* **For MPI and coarray code**, run the tests with at least two ranks
  (images).
