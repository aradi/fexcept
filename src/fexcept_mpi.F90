! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

! MPI and coarray support can not be combined: all programs using FExcept would then become coarray
! programs, which may start several images per MPI process.
#if defined(FEXCEPT_WITH_MPI) && defined(FEXCEPT_WITH_COARRAY)
#error "FExcept: MPI and coarray support can not be enabled at the same time"
#endif

! Compiled only if MPI support is requested (the build systems define FEXCEPT_WITH_MPI then)
#ifdef FEXCEPT_WITH_MPI

!> API of the FExcept library for MPI parallel builds
module fexcept_mpi
  use mpi_f08, only : MPI_Comm, MPI_COMM_NULL
  use fexcept, only : checked_exception_frame_t, error_t, exception_frame_t, exception_t,&
      & general_error_t, peer_request_t, propagation_info_t, source_location_t, stop_request_t
  implicit none (type, external)

  private
  public :: error_t, general_error_t, stop_request_t, peer_request_t, exception_t
  public :: source_location_t, propagation_info_t
  public :: exception_frame_t, checked_exception_frame_t
  public :: mpi_exception_frame_t, checked_mpi_exception_frame_t


  !> Exception frame associated with an MPI communicator
  !!
  !! Follows the method naming conventions of exception_frame_t. Additionally, all collective
  !! methods (and only those) start with sync_.
  !!
  !! This type carries out no checks. Code compiled in debug mode should declare its (downstream)
  !! frames as checked_mpi_exception_frame_t instead (via FEXCEPT_MPI_DOWN_FRAME_TYPE).
  !!
  !! Consumers are supposed to interact with the frames via the macros only.
  !!
  type :: mpi_exception_frame_t

    !> Communicator over which the parallel exception frame is synchronized (set via init() only)
    type(MPI_Comm), private :: comm_ = MPI_COMM_NULL

    !> Underlying serial exception frame carrying the exception and the handling status
    type(exception_frame_t), private :: serial_frame_

  contains
    procedure :: has_exception => mpi_exception_frame_has_exception
    procedure :: init => mpi_exception_frame_init
    procedure :: sync_raise_exception => mpi_exception_frame_sync_raise_exception
    procedure :: sync_propagate => mpi_exception_frame_sync_propagate
    procedure :: catch => mpi_exception_frame_catch
    procedure :: propagate_to_serial => mpi_exception_frame_propagate_to_serial
    procedure, pass(this) :: sync_propagate_from_serial =>&
        & mpi_exception_frame_sync_propagate_from_serial
  end type mpi_exception_frame_t


  !> MPI exception frame declared in code compiled in debug mode
  !!
  !! Checks every operation on the frame and stops the program on misuse. In particular, it stops
  !! the program if it is passed to a routine or goes out of scope while it still needs handling.
  !!
  type, extends(mpi_exception_frame_t) :: checked_mpi_exception_frame_t

    !> Location of the last initialization (FEXCEPT_MPI_INIT_UP_FRAME in the called routine)
    type(source_location_t), private :: init_location

  contains
    procedure :: init => checked_mpi_exception_frame_init
    procedure :: sync_raise_exception => checked_mpi_exception_frame_sync_raise_exception
    procedure :: sync_propagate => checked_mpi_exception_frame_sync_propagate
    procedure :: catch => checked_mpi_exception_frame_catch
    procedure :: propagate_to_serial => checked_mpi_exception_frame_propagate_to_serial
    final :: checked_mpi_exception_frame_final
  end type checked_mpi_exception_frame_t


  interface

    !> Whether the frame contains an exception
    !!
    !! Note: the frame must be synchronized before calling this query to ensure that all ranks
    !! respond identically.
    !!
    pure module function mpi_exception_frame_has_exception(this) result(has_exception)

      !> Instance
      class(mpi_exception_frame_t), intent(in) :: this

      !> Whether an exception is present
      logical :: has_exception

    end function mpi_exception_frame_has_exception


    !> Initializes the (upstream) frame with its communicator (it then needs handling by the caller)
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_INIT_UP_FRAME
    !!
    module subroutine mpi_exception_frame_init(this, comm, file, line)

      !> Instance (upstream exception frame)
      class(mpi_exception_frame_t), intent(inout) :: this

      !> Communicator over which the exception status must be consistent
      type(MPI_Comm), intent(in) :: comm

      !> File of the initialization
      character(*), intent(in) :: file

      !> Line of the initialization
      integer, intent(in) :: line

    end subroutine mpi_exception_frame_init


    !> Raises a rank-local exception (if allocated) and synchronizes the exception status
    !!
    !! Collective operation over the communicator of the frame.
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_SYNC_RAISE_EXCEPTION
    !!
    module subroutine mpi_exception_frame_sync_raise_exception(this, exc, file, line)

      !> Instance (upstream exception frame)
      class(mpi_exception_frame_t), intent(inout) :: this

      !> Rank-local exception (unallocated if there is none). Unallocated on exit.
      type(exception_t), allocatable, intent(inout) :: exc

      !> File name to use for the placeholder exception on peer ranks
      character(*), intent(in) :: file

      !> Line number to use for the placeholder exception on peer ranks
      integer, intent(in) :: line

    end subroutine mpi_exception_frame_sync_raise_exception


    !> Propagates the exception status to the upstream frame (handling this frame)
    !!
    !! Collective operation over the communicator of the upstream frame. It only communicates if the
    !! communicator of the upstream frame differs from the one of this frame. The communicators are
    !! compared by handle only, so the communicator of this frame may have been freed already.
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_SYNC_PROPAGATE
    !!
    module subroutine mpi_exception_frame_sync_propagate(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(mpi_exception_frame_t), intent(inout) :: this

      !> Upstream exception frame
      class(mpi_exception_frame_t), intent(inout) :: upstream

      !> File name to use for the placeholder exception on peer ranks
      character(*), intent(in) :: file

      !> Line number to use for the placeholder exception on peer ranks
      integer, intent(in) :: line

    end subroutine mpi_exception_frame_sync_propagate


    !> Catches the exception (if any) for local handling (handling the frame)
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_CATCH
    !!
    module subroutine mpi_exception_frame_catch(this, exc, file, line)

      !> Instance (downstream exception frame)
      class(mpi_exception_frame_t), intent(inout) :: this

      !> Exception on exit (real one or placeholder, unallocated if there was none)
      type(exception_t), allocatable, intent(out) :: exc

      !> File of the catch
      character(*), intent(in) :: file

      !> Line of the catch
      integer, intent(in) :: line

    end subroutine mpi_exception_frame_catch


    !> Propagates the exception status to an upstream serial frame (handling this frame)
    !!
    !! Note: the exception status is only consistent over the communicator of this frame. Ranks
    !! outside of this communicator only learn about the exception when the serial frame
    !! is propagated into an MPI exception frame again (FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL).
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_PROPAGATE_TO_SERIAL
    !!
    module subroutine mpi_exception_frame_propagate_to_serial(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(mpi_exception_frame_t), intent(inout) :: this

      !> Upstream serial exception frame
      class(exception_frame_t), intent(inout) :: upstream

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine mpi_exception_frame_propagate_to_serial


    !> Propagates the exception status of a downstream serial frame and synchronizes
    !!
    !! Note: this is a collective operation over the communicator of the upstream frame (this). It
    !! always communicates, as a serial frame does not carry any communicator. The propagation is
    !! checked by the serial downstream frame (if it is a checked one), as it was declared by the
    !! code carrying it out.
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL
    !!
    module subroutine mpi_exception_frame_sync_propagate_from_serial(down_frame, this, file, line)

      !> Downstream serial exception frame
      class(exception_frame_t), intent(inout) :: down_frame

      !> Instance (upstream exception frame)
      class(mpi_exception_frame_t), intent(inout) :: this

      !> File name to use for the placeholder exception on peer ranks
      character(*), intent(in) :: file

      !> Line number to use for the placeholder exception on peer ranks
      integer, intent(in) :: line

    end subroutine mpi_exception_frame_sync_propagate_from_serial


    !> Initializes the frame after checking that it does not need handling
    !!
    !! Stops if a frame which still needs handling has been passed on (see the serial counterpart).
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_INIT_UP_FRAME
    !!
    module subroutine checked_mpi_exception_frame_init(this, comm, file, line)

      !> Instance (upstream exception frame)
      class(checked_mpi_exception_frame_t), intent(inout) :: this

      !> Communicator over which the exception status must be consistent
      type(MPI_Comm), intent(in) :: comm


      !> File of the initialization
      character(*), intent(in) :: file

      !> Line of the initialization
      integer, intent(in) :: line

    end subroutine checked_mpi_exception_frame_init


    !> Raises a rank-local exception after checking the frame
    !!
    !! If the rank-local exception already carries a location (re-raise or exception created via
    !! FEXCEPT_CREATE_EXCEPTION), the location of the synchronization is recorded as a propagation
    !! step.
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_SYNC_RAISE_EXCEPTION
    !!
    module subroutine checked_mpi_exception_frame_sync_raise_exception(this, exc, file, line)

      !> Instance (upstream exception frame)
      class(checked_mpi_exception_frame_t), intent(inout) :: this

      !> Rank-local exception (unallocated if there is none). Unallocated on exit.
      type(exception_t), allocatable, intent(inout) :: exc

      !> File name to use for the placeholder exception on peer ranks
      character(*), intent(in) :: file

      !> Line number to use for the placeholder exception on peer ranks
      integer, intent(in) :: line

    end subroutine checked_mpi_exception_frame_sync_raise_exception


    !> Propagates the exception status after checking both frames
    !!
    !! The downstream frame (this) is declared by the code carrying out the propagation, so the
    !! checks of the upstream frame are carried out whenever that code was compiled in debug mode,
    !! independent of the type of the upstream frame. The propagation step is recorded in the
    !! propagated exception (but not in placeholders created by this synchronization).
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_SYNC_PROPAGATE
    !!
    module subroutine checked_mpi_exception_frame_sync_propagate(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(checked_mpi_exception_frame_t), intent(inout) :: this

      !> Upstream exception frame
      class(mpi_exception_frame_t), intent(inout) :: upstream

      !> File name to use for the placeholder exception on peer ranks
      character(*), intent(in) :: file

      !> Line number to use for the placeholder exception on peer ranks
      integer, intent(in) :: line

    end subroutine checked_mpi_exception_frame_sync_propagate


    !> Catches the exception after checking the frame
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_CATCH
    !!
    module subroutine checked_mpi_exception_frame_catch(this, exc, file, line)

      !> Instance (downstream exception frame)
      class(checked_mpi_exception_frame_t), intent(inout) :: this

      !> Exception on exit (real one or placeholder, unallocated if there was none)
      type(exception_t), allocatable, intent(out) :: exc

      !> File of the catch
      character(*), intent(in) :: file

      !> Line of the catch
      integer, intent(in) :: line

    end subroutine checked_mpi_exception_frame_catch


    !> Propagates the exception status to an upstream serial frame after checking both frames
    !!
    !! The propagation step is recorded in the propagated exception (if any).
    !!
    !! Should be invoked through the macro FEXCEPT_MPI_PROPAGATE_TO_SERIAL
    !!
    module subroutine checked_mpi_exception_frame_propagate_to_serial(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(checked_mpi_exception_frame_t), intent(inout) :: this

      !> Upstream serial exception frame
      class(exception_frame_t), intent(inout) :: upstream

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine checked_mpi_exception_frame_propagate_to_serial


    !> Finalizer of the checked MPI frame, triggering ERROR STOP if the frame still needs handling
    module subroutine checked_mpi_exception_frame_final(this)

      !> Instance
      type(checked_mpi_exception_frame_t), intent(in) :: this

    end subroutine checked_mpi_exception_frame_final

  end interface

end module fexcept_mpi

#endif
