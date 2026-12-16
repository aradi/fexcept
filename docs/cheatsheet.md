<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# FExcept at a glance

Compact overview of the entities and rules of FExcept. See the detailed
documents ([serial](serial.md), [MPI](mpi.md), [optional MPI](optmpi.md),
[coarray](coarray.md)) for the explanations.


## Entities

| | Serial | MPI | Optional MPI | Coarray |
|---|---|---|---|---|
| Include file | `fexcept.fpp` | `fexcept_mpi.fpp` | `fexcept_optmpi.fpp` | `fexcept_coarray.fpp` |
| Module | `fexcept` | `fexcept_mpi` | `FEXCEPT_OPTMPI_MODULE` | `fexcept_coarray` |
| Upstream frame (formal argument) | `class(exception_frame_t), intent(inout)` | `class(mpi_exception_frame_t), intent(inout)` | `class(optmpi_exception_frame_t), intent(inout)` | `class(coarray_exception_frame_t), intent(inout)` |
| Downstream frame type (import as) | `down_frame_t => FEXCEPT_DOWN_FRAME_TYPE` | `mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE` | `optmpi_down_frame_t => FEXCEPT_OPTMPI_DOWN_FRAME_TYPE` | `coarray_down_frame_t => FEXCEPT_COARRAY_DOWN_FRAME_TYPE` |
| Initialize upstream frame | `FEXCEPT_INIT_UP_FRAME(up_frame)` | `FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)` | `FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm)` | `FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)` |
| Raise | `FEXCEPT_RAISE_ERROR(up_frame, error)`, `FEXCEPT_RAISE_EXCEPTION(up_frame, exc)` | `FEXCEPT_CREATE_EXCEPTION(exc, error)`, then `FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)` | `FEXCEPT_CREATE_EXCEPTION(exc, error)`, then `FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION(up_frame, exc)` | `FEXCEPT_CREATE_EXCEPTION(exc, error)`, then `FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, exc)` |
| Propagate | `FEXCEPT_PROPAGATE(down_frame, up_frame)` | `FEXCEPT_MPI_SYNC_PROPAGATE(down_frame, up_frame)` | `FEXCEPT_OPTMPI_SYNC_PROPAGATE(down_frame, up_frame)` | `FEXCEPT_COARRAY_SYNC_PROPAGATE(down_frame, up_frame)` |
| Catch | `FEXCEPT_CATCH(down_frame, exc)` | `FEXCEPT_MPI_CATCH(down_frame, exc)` | `FEXCEPT_OPTMPI_CATCH(down_frame, exc)` | `FEXCEPT_COARRAY_CATCH(down_frame, exc)` |
| From a serial downstream frame | | `FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL` | `FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL` | `FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL` |
| To a serial upstream frame | | `FEXCEPT_MPI_PROPAGATE_TO_SERIAL` | `FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL` | `FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL` |

The exceptions are stored in variables declared as `type(exception_t),
allocatable :: exc`. Errors are extensions of `error_t` (`general_error_t`,
`stop_request_t` or [custom types](serial.md#error-types)).

The debug checks are enabled by defining `FEXCEPT_DEBUG=1` when compiling the
code using FExcept. The optional MPI exceptions additionally need
`FEXCEPT_OPTMPI_WITH_MPI` defined as 1 (with MPI) or 0 (without MPI).


## Rules

All kinds of exceptions:

1. Initialize the upstream frame as the first statement of every routine
   receiving one.
2. Pass a local downstream frame (never your own upstream frame) to the called
   routines and propagate or catch it after every call. A downstream frame can
   be reused for consecutive calls.
3. Declare the downstream frames with the imported type alias and expose the
   alias only within the project (never in its public interface).
4. Declare the downstream frames of the main program within a `block`.
5. Do not use the macros as the action of a one-line `if`.
6. Pass frames to subroutines only (not to functions), never as optional
   arguments, and not to `pure` or `elemental` routines (see [Functions, pure
   and elemental procedures](serial.md#functions-pure-and-elemental-procedures)
   for alternatives).
7. Use the same FExcept library for all code of an executable.

([Details](serial.md#rules-and-limitations))

Additionally, for the MPI, optional MPI and coarray exceptions:

8. Execute the `SYNC` macros on all ranks of the communicator (all images of
   the team) of the upstream frame.
9. Do not return between creating a rank-local (image-local) exception and
   passing it to the `SYNC_RAISE_EXCEPTION` macro.
10. Use serial frames for rank-local (image-local) routines, even if all ranks
    (images) call them, and MPI (coarray) frames only for collective routines.

([Details for MPI](mpi.md#rules-and-limitations), [details for optional
MPI](optmpi.md#rules-and-limitations))

Additionally, for the coarray exceptions:

11. Initialize the frame before any `CHANGE TEAM` construct, and propagate the
    frames passed to routines called within the construct after its `END TEAM`
    statement.
12. Compile and link all code using FExcept with the same coarray flags.

([Details](coarray.md#rules-and-limitations))
