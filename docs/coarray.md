<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# Coarray exceptions

Coarray exceptions build on the serial ones. Read [Serial exceptions](serial.md)
first, as the concepts, macros and rules described there apply here as well.
They work like the [MPI exceptions](mpi.md), with teams in place of
communicators. If you know the MPI exceptions already, read the sections about
[teams](#teams) and the [rules](#rules-and-limitations) below. How they relate to
`ERROR STOP`, failed images and the `stat=` arguments of the language is
described in [Relation to the error handling of the coarray
runtime](#relation-to-the-error-handling-of-the-coarray-runtime).


## How it works

A coarray exception frame (`coarray_exception_frame_t`) is associated with a
team of images. It keeps the following invariant: **whether an exception is
present is the same on all images of its team.** The exceptions themselves are
never communicated, so error types can be extended freely. An image which raised
an exception keeps its own exception. All other images obtain an exception with
a neutral placeholder (`peer_request_t`) instead. As all images then agree on
whether an exception is present, they all return together, and no image is left
waiting in a collective operation or an image control statement.

A frame is associated with the team which is **current when the frame is
initialized** (`FEXCEPT_COARRAY_INIT_FRAME`). It takes no team argument: the
collective subroutines of Fortran (`co_max()` etc.) always act on the current
team, so the team of a frame is necessarily the team the routine receiving it was
called in. Initially, this is the initial team containing all images.

The checks work in the same way as for the [serial
exceptions](serial.md#how-it-works). The downstream coarray frames are declared
with the type `FEXCEPT_COARRAY_FRAME_TYPE` (imported as `coarray_down_frame_t`),
which expands to `checked_coarray_exception_frame_t` in debug mode and to
`coarray_exception_frame_t` (without checks) in production mode. The upstream
coarray frame is declared as `class(coarray_exception_frame_t), intent(inout)`.
Debug and production code can be mixed as described for the [serial
exceptions](serial.md#mixing-debug-and-production-code).

The propagation information is recorded in the same way as for the serial
exceptions. All coarray macros which pass an exception upwards record a
propagation step, as does `FEXCEPT_COARRAY_SYNC_RAISE_EXC` for the image-local
exception. The recording of a placeholder exception starts at the
synchronization point where it was created.


## Relation to the error handling of the coarray runtime

Fortran has its own mechanisms for errors in coarray programs:

* `ERROR STOP` ends the whole program.
* `STOP` and `FAIL IMAGE` end single images.
* The `stat=` and `errmsg=` arguments of image control statements and
  collective subroutines report stopped images (`STAT_STOPPED_IMAGE`), failed
  images (`STAT_FAILED_IMAGE`) and other runtime conditions.
* The functions `failed_images()`, `stopped_images()` and `image_status()` query
  the state of the images.

These mechanisms deal with the **state of images**: whether an image is still
running. None of them can pass on an error raised by the program itself (e.g. an
iteration that did not converge) so that the calling routine can decide how to
react. To use them for this, the image having the error would have to stop or
fail. It would then be gone for good, together with its data and its error
message. The team would shrink permanently, and every other image would still
have to return from its routines by hand.

The coarray exception frames deal with **errors raised by the program on
running images**. All images of the team stay alive and agree on whether an
exception is present. The exception can be caught or propagated as in serial
code, and it keeps its type and message on the images that raised it.

The two mechanisms complement each other:

* **Use exceptions for errors the caller may want to handle.** Raise them on the
  images where the error occurs. The next synchronization point makes all images
  of the team return.
* **Use `ERROR STOP` for errors that can't be recovered from.** This includes
  programming errors, as found by the debug checks of the library.
* **The runtime is in charge of stopped, failed and stuck images.** The
  synchronization points are collective operations, which can't complete if an
  image of the team never reaches them. That happens when an image is stopped,
  has failed, or is stuck in an infinite loop. The library calls the collective
  subroutines without `stat=`. A stopped or failed image is therefore an error
  condition, which starts error termination of the program on a
  standard-conforming runtime. Current runtimes do not always manage this. Some
  images may hang instead (see [Rules and limitations](#rules-and-limitations)).
  An image stuck in an infinite loop makes the others wait at the next
  synchronization point, as it would at any other collective operation.


## Usage

The macros for coarray exceptions are provided in the include file
`fexcept_coarray.fpp`, which also includes the macros for serial exceptions
(`fexcept.fpp`). Similarly, the module `fexcept_coarray` re-exports all entities
of the module `fexcept` (error, exception and serial exception frame types).
Coarray code therefore only needs `fexcept_coarray.fpp` and `fexcept_coarray`,
even when it crosses between serial and coarray frames (see
[below](#crossing-between-serial-and-coarray-frames)).

Every macro with a coarray exception frame argument starts with
`FEXCEPT_COARRAY_`. Macros and methods containing `SYNC` are **collective
operations** and must be executed by all images of the team of the coarray
exception frame. All other macros are image-local. The macro
`FEXCEPT_CREATE_EXC`, which takes no frame argument, is used in the same way as
for serial exceptions.

| Macro                                              | Purpose                                                               |
|----------------------------------------------------|-----------------------------------------------------------------------|
| `FEXCEPT_COARRAY_FRAME_TYPE`                       | Type of the downstream coarray exception frames (import it as `coarray_down_frame_t`) |
| `FEXCEPT_COARRAY_INIT_FRAME(excf)`                 | Initializes the upstream coarray exception frame and associates it with the current team (first statement of the routine) |
| `FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)`        | Moves an image-local exception (if allocated) into the upstream frame, synchronizes and returns if any image had an exception (collective) |
| `FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)`  | Passes a downstream exception frame upwards, marks it as handled and returns if it contained an exception (collective, but communicates only if the team of the downstream frame is smaller) |
| `FEXCEPT_COARRAY_CATCH(excf_down, exc)`            | Moves the exception (real one or placeholder) into an `exception_t, allocatable` variable for local handling and marks the frame as handled (image-local) |

The following example raises an exception on some of the images, which is then
passed through by another routine:

```fortran
#include "fexcept_coarray.fpp"

module my_coarray_routines
  use fexcept_coarray, only : exception_t, general_error_t, coarray_exception_frame_t,&
      & coarray_down_frame_t => FEXCEPT_COARRAY_FRAME_TYPE
  implicit none (type, external)

  private
  public :: raise_on_some_images, pass_through

contains

  subroutine pass_through(excf)
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    call raise_on_some_images(excf_down)
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

  end subroutine pass_through


  subroutine raise_on_some_images(excf)
    class(coarray_exception_frame_t), intent(inout) :: excf

    ! Image-local exception, unallocated if there is none
    type(exception_t), allocatable :: exc

    FEXCEPT_COARRAY_INIT_FRAME(excf)

    if (this_image() == 1) then
      ! Executed on some images only: keep the exception, do not return here
      FEXCEPT_CREATE_EXC(exc, general_error_t(message="Something went wrong on image 1"))
    end if

    ! Executed on all images: synchronize and return if any image had an exception
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)

  end subroutine raise_on_some_images

end module my_coarray_routines
```

At the top level, the exception is caught on all images. As for the MPI
exceptions, different images might have different exceptions (most of them
usually only a placeholder), so additional collective calls might be necessary
to find out which image has the most relevant information:

```fortran
#include "fexcept_coarray.fpp"

program main
  use fexcept_coarray, only : error_t, exception_t, peer_request_t, stop_request_t,&
      & coarray_down_frame_t => FEXCEPT_COARRAY_FRAME_TYPE
  use my_coarray_routines, only : pass_through
  implicit none (type, external)

  type(exception_t), allocatable :: exc
  integer :: severity, highest, reporting_image

  guard: block
    type(coarray_down_frame_t) :: excf_down
    call pass_through(excf_down)
    FEXCEPT_COARRAY_CATCH(excf_down, exc)
  end block guard

  ! Since all images of the team (here the initial team) always agree on whether they have an
  ! exception or not (but not necessarily on the type of the actual exception), this branch is
  ! executed either by all images or by none of them, so collective calls are safe within it.
  highest = -1
  if (allocated(exc)) then
    ! Find the highest severity over all images and the lowest image having it
    severity = error_severity(exc%error)
    highest = severity
    call co_max(highest)
    reporting_image = merge(this_image(), num_images() + 1, severity == highest)
    call co_min(reporting_image)

    ! Only that image prints its message
    if (this_image() == reporting_image) then
      if (highest == 2) then
        write(*, "(2a)") "Error: ", exc%error%as_string()
        write(*, "(2a)") "Location: ", exc%location%as_string()
      else if (highest == 1) then
        write(*, "(2a)") "Stopping: ", exc%error%as_string()
      end if
    end if
  end if

  ! All images exit with failure if any of them had a real error
  if (highest == 2) stop 1, quiet=.true.

contains

  !> Returns a severity index for the error on this image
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

See [example/coarray/simple.F90](../example/coarray/simple.F90) for a complete,
runnable example.


## Teams

A routine called within a `CHANGE TEAM` construct initializes its upstream frame
in the new team, so its exception status is consistent over that team only. The
frame is propagated **after** the `END TEAM` statement, when the parent team is
current again. `FEXCEPT_COARRAY_SYNC_PROPAGATE` then synchronizes the status
over the parent team (the team of the upstream frame), so that the images of
the other teams return as well:

```fortran
  subroutine main(excf)
    class(coarray_exception_frame_t), intent(inout) :: excf

    type(coarray_down_frame_t) :: excf_down
    type(team_type) :: team

    ! Associates excf with the current team (e.g. the initial team)
    FEXCEPT_COARRAY_INIT_FRAME(excf)

    form team (mod(this_image() - 1, 2) + 1, team)
    change team (team)
      ! work_in_team() initializes excf_down in the new team
      call work_in_team(excf_down)
      ! No propagation here: RETURN is not allowed within CHANGE TEAM
    end team

    ! Synchronizes the status over the team of excf
    FEXCEPT_COARRAY_SYNC_PROPAGATE(excf_down, excf)

  end subroutine main
```

All macros which may return (`FEXCEPT_COARRAY_SYNC_RAISE_EXC`,
`FEXCEPT_COARRAY_SYNC_PROPAGATE`, `FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL`
and `FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL`) must therefore not be used within a
`CHANGE TEAM` construct, as the Fortran standard does not allow returning from
it. (Some compilers, e.g. gfortran, reject this at compile time; others, e.g.
ifx, accept it, but the misuse is detected at run time in debug mode.)
`FEXCEPT_COARRAY_CATCH` does not return and can be used within the construct, if
the exception should be handled within the team (or re-raised via
`FEXCEPT_COARRAY_SYNC_RAISE_EXC` after `END TEAM`).

`FEXCEPT_COARRAY_SYNC_PROPAGATE` communicates only if the team of the downstream
frame contains fewer images than the team of the upstream frame. The team of the
downstream frame is always the team of the upstream frame or a team formed
(directly or indirectly) from it, so teams with the same number of images
contain the same images, and the status is already consistent. Propagation
through several levels of nested teams works in the same way, one level at a
time.

See [example/coarray/teams.F90](../example/coarray/teams.F90) for a complete,
runnable example.


## Crossing between serial and coarray frames

Propagation between frames of the same kind uses `FEXCEPT_PROPAGATE` (serial)
or `FEXCEPT_COARRAY_SYNC_PROPAGATE` (coarray). Where the frame type changes,
dedicated macros mark the boundary. They are used exactly like their [MPI
counterparts](mpi.md#crossing-between-serial-and-mpi-frames):

| Macro                                                                        | Purpose |
|------------------------------------------------------------------------------|---------|
| `FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL(excf_down_serial, excf_coarray)` | Propagates the exception status of a serial frame to a coarray frame and synchronizes it among the images (e.g. after **all** images of a team called a serial routine passing back a serial exception frame) |
| `FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL(excf_down_coarray, excf_serial)`        | Propagates the exception status of a coarray frame to a serial frame (e.g. if serial code calls a routine expecting a serial frame, but the underlying routine uses coarrays to carry out the actual task) |

If only some images call a serial routine, catch its frame with `FEXCEPT_CATCH`
within the image-local branch and pass the exception to
`FEXCEPT_COARRAY_SYNC_RAISE_EXC` after it:

```fortran
    type(down_frame_t) :: serial_excf_down
    type(exception_t), allocatable :: exc
    ...
    if (this_image() == 1) then
      call write_output(serial_excf_down, ...)
      FEXCEPT_CATCH(serial_excf_down, exc)
    end if
    FEXCEPT_COARRAY_SYNC_RAISE_EXC(excf, exc)
```

Crossing directly between MPI and coarray frames is not supported.


## Building code using coarray exceptions

Coarray support must be enabled when building FExcept (see the
[README](../README.md#building-and-installing-fexcept)). The library is compiled
with the coarray flags of the compiler (by default `-fcoarray=shared` for
gfortran 16 or newer, `-coarray=shared` for the Intel compilers and `-coarray`
for NAG), and **all code using FExcept must be compiled and linked with the same
flags**. This includes code using only the serial exceptions: some compilers
(e.g. gfortran) change the memory layout of derived types with allocatable
components in coarray mode, so that objects compiled with and without coarray
support can not be mixed. The CMake targets and the Meson dependencies of FExcept
carry the flags, so that they are applied to the code linking against them
automatically. With fpm, the flags must be set by the project using FExcept (see
the [README](../README.md#using-fexcept-in-an-fpm-project)).

The number of images is set at run time in a compiler specific way, e.g. via the
environment variable `GFORTRAN_NUM_IMAGES` (gfortran), `FOR_COARRAY_NUM_IMAGES`
(Intel) or `NAGFORTRAN_NUM_IMAGES` (NAG).


## Rules and limitations

All [rules of the serial exceptions](serial.md#rules-and-limitations) apply
(with `coarray_down_frame_t` for the downstream coarray frames). Additionally:

* **Execute the collective macros on all images of the team.** The macros
  containing `SYNC` (`FEXCEPT_COARRAY_SYNC_RAISE_EXC`,
  `FEXCEPT_COARRAY_SYNC_PROPAGATE` and
  `FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL`) must be reached by all images
  of the team of the upstream coarray exception frame, like any other collective
  subroutine. Never place them in a branch which is only executed on some of the
  images.

* **Do not use the returning macros within `CHANGE TEAM`.** Propagate frames
  passed to routines called within the construct after its `END TEAM`
  statement (see [Teams](#teams)). In debug mode, synchronizing a frame while a
  team other than its own is current stops the program.

* **Initialize the frame at the start of the routine.** As the frame is
  associated with the team which is current at its initialization,
  `FEXCEPT_COARRAY_INIT_FRAME` must be executed before any `CHANGE TEAM`
  construct of the routine (and as its first statement anyway).

* **Do not return between creating an image-local exception and synchronizing
  it.** An image-local exception which never reaches
  `FEXCEPT_COARRAY_SYNC_RAISE_EXC` (e.g. due to an explicit `return` in an
  image-local branch) is lost silently. This cannot be detected by the library,
  neither in debug nor in production mode.

* **Declare the image-local exception as `type(exception_t), allocatable`.**
  Passing anything else to `FEXCEPT_COARRAY_SYNC_RAISE_EXC` is not possible. The
  variable is unallocated after `FEXCEPT_COARRAY_SYNC_RAISE_EXC`, so it can be
  reused for the next synchronization point. If `FEXCEPT_CREATE_EXC` is executed
  several times before a synchronization point, the first exception is kept.

* **Failed and stopped images are not handled.** The collective subroutines are
  called without `stat=` argument, so a failed or stopped image in the team
  should terminate the program with an error (see [Relation to the error
  handling of the coarray runtime](#relation-to-the-error-handling-of-the-coarray-runtime)).
  With gfortran 16 (`-fcoarray=shared`) and ifx 2026, the remaining images hang
  at the next synchronization point instead. Do not use `STOP` or `FAIL IMAGE`
  on single images while frames of their team are still active.

* **Debug checks firing on some images only may hang with gfortran.** The
  checks stop the program via `ERROR STOP`. With the coarray runtime of gfortran
  16 (`-fcoarray=shared`), an `ERROR STOP` on one image does not terminate the
  other images if they wait in a collective operation. All checks of the coarray
  frames fire on all images of the team, but a misused serial frame on a single
  image (e.g. a missing `FEXCEPT_INIT_FRAME` in a serial routine called on some
  images only) may make the program hang instead of stopping. The error message
  is printed nevertheless.

* **Production cost.** In addition to the cost of the serial exceptions, each
  executed `FEXCEPT_COARRAY_SYNC_RAISE_EXC` and each propagation into a frame of
  a larger team costs one `co_max()` of a single integer, whether an exception
  occurred or not.
