! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

!> API of the FExcept library for code with optional MPI parallelism, compiled without MPI
!!
!! Exports the same names as fexcept_optmpi_mpi. The optional MPI frames have the interface of the
!! MPI exception frames (without communicator) and carry out no communication. Being separate types,
!! they enforce the same rules as the MPI exception frames (e.g. no direct propagation into serial
!! frames). Consumers are supposed to interact with them via the macros in fexcept_optmpi.fpp only.
!!
module fexcept_optmpi_nompi
  use fexcept, only : checked_exception_frame_t, error_t, exception_frame_t, exception_t,&
      & general_error_t, peer_request_t, propagation_info_t, source_location_t, stop_request_t
  implicit none (type, external)

  private
  public :: error_t, general_error_t, stop_request_t, peer_request_t, exception_t
  public :: source_location_t, propagation_info_t
  public :: exception_frame_t, checked_exception_frame_t
  public :: optmpi_exception_frame_t, checked_optmpi_exception_frame_t


  !> Optional MPI exception frame in builds without MPI (counterpart of mpi_exception_frame_t)
  type :: optmpi_exception_frame_t

    !> Underlying serial exception frame carrying the exception and the handling status
    type(exception_frame_t), private :: serial_frame_

  contains
    procedure :: has_exception => optmpi_exception_frame_has_exception
    procedure :: init => optmpi_exception_frame_init
    procedure :: sync_raise_exception => optmpi_exception_frame_sync_raise_exception
    procedure :: sync_propagate => optmpi_exception_frame_sync_propagate
    procedure :: catch => optmpi_exception_frame_catch
    procedure :: propagate_to_serial => optmpi_exception_frame_propagate_to_serial
    procedure, pass(this) :: sync_propagate_from_serial =>&
        & optmpi_exception_frame_sync_propagate_from_serial
  end type optmpi_exception_frame_t


  !> Optional MPI exception frame declared in code compiled in debug mode
  !!
  !! Counterpart of checked_mpi_exception_frame_t, carrying out the same checks.
  !!
  type, extends(optmpi_exception_frame_t) :: checked_optmpi_exception_frame_t

    !> Location of the last initialization (FEXCEPT_OPTMPI_INIT_UP_FRAME in the called routine)
    type(source_location_t), private :: init_location

  contains
    procedure :: init => checked_optmpi_exception_frame_init
    procedure :: sync_raise_exception => checked_optmpi_exception_frame_sync_raise_exception
    procedure :: sync_propagate => checked_optmpi_exception_frame_sync_propagate
    procedure :: catch => checked_optmpi_exception_frame_catch
    procedure :: propagate_to_serial => checked_optmpi_exception_frame_propagate_to_serial
    final :: checked_optmpi_exception_frame_final
  end type checked_optmpi_exception_frame_t


  ! The procedures behave as their counterparts in fexcept_mpi, without any communication
  interface

    !> Whether the frame contains an exception
    pure module function optmpi_exception_frame_has_exception(this) result(has_exception)

      !> Instance
      class(optmpi_exception_frame_t), intent(in) :: this

      !> Whether an exception is present
      logical :: has_exception

    end function optmpi_exception_frame_has_exception


    !> Initializes the (upstream) frame (it then needs handling by the caller)
    !!
    !! Counterpart of mpi_exception_frame_t%init without communicator.
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_INIT_UP_FRAME
    !!
    module subroutine optmpi_exception_frame_init(this, file, line)

      !> Instance (upstream exception frame)
      class(optmpi_exception_frame_t), intent(inout) :: this

      !> File of the initialization
      character(*), intent(in) :: file

      !> Line of the initialization
      integer, intent(in) :: line

    end subroutine optmpi_exception_frame_init


    !> Raises an exception (if allocated)
    !!
    !! Counterpart of mpi_exception_frame_t%sync_raise_exception without synchronization.
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION
    !!
    module subroutine optmpi_exception_frame_sync_raise_exception(this, exc, file, line)

      !> Instance (upstream exception frame)
      class(optmpi_exception_frame_t), intent(inout) :: this

      !> Exception to raise (unallocated if there is none). Unallocated on exit.
      type(exception_t), allocatable, intent(inout) :: exc

      !> File of the raise, used as location only if the exception does not carry one yet
      character(*), intent(in) :: file

      !> Line of the raise, used as location only if the exception does not carry one yet
      integer, intent(in) :: line

    end subroutine optmpi_exception_frame_sync_raise_exception


    !> Propagates the exception status to the upstream frame (handling this frame)
    !!
    !! Counterpart of mpi_exception_frame_t%sync_propagate without synchronization.
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_SYNC_PROPAGATE
    !!
    module subroutine optmpi_exception_frame_sync_propagate(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(optmpi_exception_frame_t), intent(inout) :: this

      !> Upstream exception frame
      class(optmpi_exception_frame_t), intent(inout) :: upstream

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine optmpi_exception_frame_sync_propagate


    !> Catches the exception (if any) for local handling (handling the frame)
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_CATCH
    !!
    module subroutine optmpi_exception_frame_catch(this, exc, file, line)

      !> Instance (downstream exception frame)
      class(optmpi_exception_frame_t), intent(inout) :: this

      !> Exception on exit (unallocated if there was none)
      type(exception_t), allocatable, intent(out) :: exc

      !> File of the catch
      character(*), intent(in) :: file

      !> Line of the catch
      integer, intent(in) :: line

    end subroutine optmpi_exception_frame_catch


    !> Propagates the exception status to an upstream serial frame (handling this frame)
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL
    !!
    module subroutine optmpi_exception_frame_propagate_to_serial(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(optmpi_exception_frame_t), intent(inout) :: this

      !> Upstream serial exception frame
      class(exception_frame_t), intent(inout) :: upstream

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine optmpi_exception_frame_propagate_to_serial


    !> Propagates the exception status of a downstream serial frame
    !!
    !! Counterpart of mpi_exception_frame_t%sync_propagate_from_serial without synchronization. The
    !! propagation is checked by the serial downstream frame (if it is a checked one), as it was
    !! declared by the code carrying it out.
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL
    !!
    module subroutine optmpi_exception_frame_sync_propagate_from_serial(down_frame, this, file,&
        & line)

      !> Downstream serial exception frame
      class(exception_frame_t), intent(inout) :: down_frame

      !> Instance (upstream exception frame)
      class(optmpi_exception_frame_t), intent(inout) :: this

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine optmpi_exception_frame_sync_propagate_from_serial


    !> Initializes the frame after checking that it does not need handling
    !!
    !! Stops if a frame which still needs handling has been passed on (see the serial counterpart).
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_INIT_UP_FRAME
    !!
    module subroutine checked_optmpi_exception_frame_init(this, file, line)

      !> Instance (upstream exception frame)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this

      !> File of the initialization
      character(*), intent(in) :: file

      !> Line of the initialization
      integer, intent(in) :: line

    end subroutine checked_optmpi_exception_frame_init


    !> Raises an exception after checking the frame
    !!
    !! If the exception already carries a location (re-raise or exception created via
    !! FEXCEPT_CREATE_EXCEPTION), the location of the raise is recorded as a propagation step.
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION
    !!
    module subroutine checked_optmpi_exception_frame_sync_raise_exception(this, exc, file, line)

      !> Instance (upstream exception frame)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this

      !> Exception to raise (unallocated if there is none). Unallocated on exit.
      type(exception_t), allocatable, intent(inout) :: exc

      !> File of the raise, used as location only if the exception does not carry one yet
      character(*), intent(in) :: file

      !> Line of the raise, used as location only if the exception does not carry one yet
      integer, intent(in) :: line

    end subroutine checked_optmpi_exception_frame_sync_raise_exception


    !> Propagates the exception status after checking both frames
    !!
    !! The downstream frame (this) is declared by the code carrying out the propagation, so the
    !! checks of the upstream frame are carried out whenever that code was compiled in debug mode,
    !! independent of the type of the upstream frame. The propagation step is recorded in the
    !! propagated exception (if any).
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_SYNC_PROPAGATE
    !!
    module subroutine checked_optmpi_exception_frame_sync_propagate(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this

      !> Upstream exception frame
      class(optmpi_exception_frame_t), intent(inout) :: upstream

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine checked_optmpi_exception_frame_sync_propagate


    !> Catches the exception after checking the frame
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_CATCH
    !!
    module subroutine checked_optmpi_exception_frame_catch(this, exc, file, line)

      !> Instance (downstream exception frame)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this

      !> Exception on exit (unallocated if there was none)
      type(exception_t), allocatable, intent(out) :: exc

      !> File of the catch
      character(*), intent(in) :: file

      !> Line of the catch
      integer, intent(in) :: line

    end subroutine checked_optmpi_exception_frame_catch


    !> Propagates the exception status to an upstream serial frame after checking both frames
    !!
    !! The propagation step is recorded in the propagated exception (if any).
    !!
    !! Should be invoked through the macro FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL
    !!
    module subroutine checked_optmpi_exception_frame_propagate_to_serial(this, upstream, file,&
        & line)

      !> Instance (downstream exception frame)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this

      !> Upstream serial exception frame
      class(exception_frame_t), intent(inout) :: upstream

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine checked_optmpi_exception_frame_propagate_to_serial


    !> Finalizer of the checked optional MPI frame, triggering ERROR STOP if the frame still needs
    !! handling
    module subroutine checked_optmpi_exception_frame_final(this)

      !> Instance
      type(checked_optmpi_exception_frame_t), intent(in) :: this

    end subroutine checked_optmpi_exception_frame_final

  end interface

end module fexcept_optmpi_nompi
