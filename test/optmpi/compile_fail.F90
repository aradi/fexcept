! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept_optmpi.fpp"

!> Misuses of optional MPI exception frames that must be rejected at compile time in both modes.
!!
!! Exactly one of the FAIL_* macros must be defined. FAIL_NONE is the correct usage.
!!
module compile_fail
#if FEXCEPT_OPTMPI_WITH_MPI
  use mpi_f08, only : MPI_Comm
#endif
  use FEXCEPT_OPTMPI_MODULE, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t,&
      & exception_t, general_error_t, optmpi_down_frame_t => FEXCEPT_OPTMPI_DOWN_FRAME_TYPE,&
      & optmpi_exception_frame_t
  implicit none (type, external)

  private
  public :: misuse

  !> Communicator wrapper existing in both modes (as provided by the client code)
  type :: comm_t
#if FEXCEPT_OPTMPI_WITH_MPI
    type(MPI_Comm) :: comm
#endif
  end type comm_t

contains


  !> Contains the (mis)use selected by the FAIL_* macro
  subroutine misuse(up_frame, comm)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm

    type(exception_t), allocatable :: exc
    type(down_frame_t) :: serial_down_frame
    type(optmpi_down_frame_t) :: optmpi_down_frame

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)

#if defined(FAIL_NONE)
    call serial(serial_down_frame)
    FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL(serial_down_frame, up_frame)
    call collective(optmpi_down_frame, comm)
    FEXCEPT_OPTMPI_SYNC_PROPAGATE(optmpi_down_frame, up_frame)
    FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Error"))
#elif defined(FAIL_RAISE_ERROR)
    ! Rank-local raise
    FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Error"))
#elif defined(FAIL_PROPAGATE_SERIAL)
    ! Rank-local propagation of a serial frame
    FEXCEPT_PROPAGATE(serial_down_frame, up_frame)
#elif defined(FAIL_PROPAGATE_OPTMPI)
    ! Serial propagation macro used for optional MPI frames
    call collective(optmpi_down_frame, comm)
    FEXCEPT_PROPAGATE(optmpi_down_frame, up_frame)
#elif defined(FAIL_SYNC_PROPAGATE_WITH_SERIAL)
    ! A serial frame must be propagated via FEXCEPT_OPTMPI_SYNC_PROPAGATE_FROM_SERIAL
    FEXCEPT_OPTMPI_SYNC_PROPAGATE(serial_down_frame, up_frame)
#elif defined(FAIL_PASS_TO_SERIAL)
    ! An optional MPI frame passed to a serial routine
    call serial(up_frame)
#else
#error "No FAIL_* case defined"
#endif
    FEXCEPT_OPTMPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine misuse


  !> Serial routine (only its interface matters)
  subroutine serial(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

  end subroutine serial


  !> Collective routine (only its interface matters)
  subroutine collective(up_frame, comm)
    class(optmpi_exception_frame_t), intent(inout) :: up_frame
    type(comm_t), intent(in) :: comm

    FEXCEPT_OPTMPI_INIT_UP_FRAME(up_frame, comm%comm)

  end subroutine collective

end module compile_fail
