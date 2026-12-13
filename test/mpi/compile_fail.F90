! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept.fpp"
#include "fexcept_mpi.fpp"

!> Misuses of MPI exception frames that must be rejected at compile time.
!!
!! Exactly one of the FAIL_* macros must be defined. Except FAIL_NONE (correct usage), every case
!! would lead to a rank-local return (or a rank-local exception status) or would violate the
!! interface of the macros and must therefore not compile.
!!
!! Uses both the serial and the MPI module (and include file) on purpose, although fexcept_mpi
!! (fexcept_mpi.fpp) alone would suffice, so that this combination is covered as well (FAIL_NONE).
!!
module compile_fail
  use mpi_f08
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t
  use fexcept_mpi, only : error_t, exception_t, general_error_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_DOWN_FRAME_TYPE, mpi_exception_frame_t
  implicit none (type, external)

  private
  public :: misuse, serial_calling_mpi

contains


  !> Contains the (mis)use selected by the FAIL_* macro
  subroutine misuse(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(exception_t), allocatable :: exc
    type(down_frame_t) :: serial_down_frame
    type(mpi_down_frame_t) :: mpi_down_frame

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

#if defined(FAIL_NONE)
    ! Correct usage, must compile (guards against the other cases failing for unrelated reasons)
    call serial_raise(serial_down_frame)
    FEXCEPT_CATCH(serial_down_frame, exc)
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)
    call serial_raise(serial_down_frame)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(serial_down_frame, up_frame)
    call mpi_raise(mpi_down_frame, comm)
    FEXCEPT_MPI_SYNC_PROPAGATE(mpi_down_frame, up_frame)
    FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Rank-local exception"))
#elif defined(FAIL_RAISE_ERROR_MPI)
    ! Rank-local raise into an MPI exception frame
    FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Rank-local raise of MPI exception"))
#elif defined(FAIL_RAISE_EXCEPTION_MPI)
    ! Rank-local raise of an existing exception into an MPI exception frame
    FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Rank-local exception"))
    FEXCEPT_RAISE_EXCEPTION(up_frame, exc)
#elif defined(FAIL_PROPAGATE_SERIAL)
    ! Rank-local propagation of a serial frame into an MPI exception frame
    FEXCEPT_PROPAGATE(serial_down_frame, up_frame)
#elif defined(FAIL_SYNC_PROPAGATE_WITH_SERIAL)
    ! A serial frame must be propagated via FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL
    FEXCEPT_MPI_SYNC_PROPAGATE(serial_down_frame, up_frame)
#elif defined(FAIL_PROPAGATE_FROM_SERIAL_WITH_MPI)
    ! An MPI exception frame must be propagated via FEXCEPT_MPI_SYNC_PROPAGATE
    call mpi_raise(mpi_down_frame, comm)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(mpi_down_frame, up_frame)
#elif defined(FAIL_PROPAGATE_TO_SERIAL_WITH_MPI)
    ! Rank-local propagation between MPI exception frames
    call mpi_raise(mpi_down_frame, comm)
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(mpi_down_frame, up_frame)
#elif defined(FAIL_SET_COMM)
    ! The communicator of a frame can only be set via FEXCEPT_MPI_INIT_UP_FRAME
    up_frame%comm_ = MPI_COMM_SELF
#elif defined(FAIL_SYNC_RAISE_EXCEPTION_WITH_FRAME)
    ! A serial frame must be caught into an exception first
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, serial_down_frame)
#elif defined(FAIL_SYNC_RAISE_EXCEPTION_WITH_ERROR)
    ! An error must be turned into an exception (FEXCEPT_CREATE_EXCEPTION) first
    block
      class(error_t), allocatable :: error
      FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, error)
    end block
#elif defined(FAIL_SYNC_RAISE_EXCEPTION_NONALLOC)
    ! The exception variable must be declared as type(exception_t), allocatable
    block
      type(exception_t) :: nonalloc_exc
      FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, nonalloc_exc)
    end block
#else
#error "No FAIL_* case defined"
#endif
    FEXCEPT_MPI_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine misuse


  !> Serial routine (not raising anything, only its interface matters)
  subroutine serial_raise(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

  end subroutine serial_raise


  !> MPI-aware routine (not raising anything, only its interface matters)
  subroutine mpi_raise(up_frame, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    FEXCEPT_MPI_INIT_UP_FRAME(up_frame, comm)

  end subroutine mpi_raise


  !> Correct usage of FEXCEPT_MPI_PROPAGATE_TO_SERIAL in a serial routine
  subroutine serial_calling_mpi(up_frame, comm)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: mpi_down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

    call mpi_raise(mpi_down_frame, comm)
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(mpi_down_frame, up_frame)

  end subroutine serial_calling_mpi

end module compile_fail
