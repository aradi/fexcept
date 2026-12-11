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
  use fexcept, only : error_t, general_error_t, stop_request_t, peer_request_t, exception_t,&
      & source_location_t, propagation_info_t, exception_frame_t, checked_exception_frame_t
  implicit none (type, external)

  private
  public :: error_t, general_error_t, stop_request_t, peer_request_t, exception_t
  public :: source_location_t, propagation_info_t
  public :: exception_frame_t, checked_exception_frame_t
  public :: optmpi_exception_frame_t, checked_optmpi_exception_frame_t


  !> Optional MPI exception frame in builds without MPI (counterpart of mpi_exception_frame_t)
  type :: optmpi_exception_frame_t

    !> Underlying serial exception frame carrying the exception and the handling status
    type(exception_frame_t), private :: excf_

  contains
    procedure :: has_exception => optmpi_exception_frame_has_exception
    procedure :: init => optmpi_exception_frame_init
    procedure :: sync_raise_exc => optmpi_exception_frame_sync_raise_exc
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

    !> Location of the last initialization (FEXCEPT_OPTMPI_INIT_FRAME in the called routine)
    type(source_location_t), private :: init_location

  contains
    procedure :: init => checked_optmpi_exception_frame_init
    procedure :: sync_raise_exc => checked_optmpi_exception_frame_sync_raise_exc
    procedure :: sync_propagate => checked_optmpi_exception_frame_sync_propagate
    procedure :: catch => checked_optmpi_exception_frame_catch
    procedure :: propagate_to_serial => checked_optmpi_exception_frame_propagate_to_serial
    final :: checked_optmpi_exception_frame_final
  end type checked_optmpi_exception_frame_t


  ! The procedures behave as their counterparts in fexcept_mpi, without any communication
  interface

    !> Whether the frame contains an exception
    pure module function optmpi_exception_frame_has_exception(this) result(has_exception)
      class(optmpi_exception_frame_t), intent(in) :: this
      logical :: has_exception
    end function optmpi_exception_frame_has_exception

    !> Initializes the (upstream) frame (FEXCEPT_OPTMPI_INIT_FRAME)
    module subroutine optmpi_exception_frame_init(this, file, line)
      class(optmpi_exception_frame_t), intent(inout) :: this
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine optmpi_exception_frame_init

    !> Raises an exception, if allocated (FEXCEPT_OPTMPI_SYNC_RAISE_EXC)
    module subroutine optmpi_exception_frame_sync_raise_exc(this, exc, file, line)
      class(optmpi_exception_frame_t), intent(inout) :: this
      type(exception_t), allocatable, intent(inout) :: exc
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine optmpi_exception_frame_sync_raise_exc

    !> Propagates the exception status to the upstream frame (FEXCEPT_OPTMPI_SYNC_PROPAGATE)
    module subroutine optmpi_exception_frame_sync_propagate(this, upstream, file, line)
      class(optmpi_exception_frame_t), intent(inout) :: this
      class(optmpi_exception_frame_t), intent(inout) :: upstream
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine optmpi_exception_frame_sync_propagate

    !> Catches the exception, if any (FEXCEPT_OPTMPI_CATCH)
    module subroutine optmpi_exception_frame_catch(this, exc, file, line)
      class(optmpi_exception_frame_t), intent(inout) :: this
      type(exception_t), allocatable, intent(out) :: exc
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine optmpi_exception_frame_catch

    !> Propagates the exception status to an upstream serial frame
    !! (FEXCEPT_OPTMPI_PROPAGATE_TO_SERIAL)
    module subroutine optmpi_exception_frame_propagate_to_serial(this, upstream, file, line)
      class(optmpi_exception_frame_t), intent(inout) :: this
      class(exception_frame_t), intent(inout) :: upstream
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine optmpi_exception_frame_propagate_to_serial

    !> Propagates the exception status of a downstream serial frame
    !! (FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL)
    module subroutine optmpi_exception_frame_sync_propagate_from_serial(excf_down, this, file,&
        & line)
      class(exception_frame_t), intent(inout) :: excf_down
      class(optmpi_exception_frame_t), intent(inout) :: this
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine optmpi_exception_frame_sync_propagate_from_serial

    module subroutine checked_optmpi_exception_frame_init(this, file, line)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine checked_optmpi_exception_frame_init

    module subroutine checked_optmpi_exception_frame_sync_raise_exc(this, exc, file, line)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this
      type(exception_t), allocatable, intent(inout) :: exc
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine checked_optmpi_exception_frame_sync_raise_exc

    module subroutine checked_optmpi_exception_frame_sync_propagate(this, upstream, file, line)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this
      class(optmpi_exception_frame_t), intent(inout) :: upstream
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine checked_optmpi_exception_frame_sync_propagate

    module subroutine checked_optmpi_exception_frame_catch(this, exc, file, line)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this
      type(exception_t), allocatable, intent(out) :: exc
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine checked_optmpi_exception_frame_catch

    module subroutine checked_optmpi_exception_frame_propagate_to_serial(this, upstream, file,&
        & line)
      class(checked_optmpi_exception_frame_t), intent(inout) :: this
      class(exception_frame_t), intent(inout) :: upstream
      character(*), intent(in) :: file
      integer, intent(in) :: line
    end subroutine checked_optmpi_exception_frame_propagate_to_serial

    !> Finalizer, triggering ERROR STOP if the frame still needs handling
    module subroutine checked_optmpi_exception_frame_final(this)
      type(checked_optmpi_exception_frame_t), intent(in) :: this
    end subroutine checked_optmpi_exception_frame_final

  end interface

end module fexcept_optmpi_nompi
