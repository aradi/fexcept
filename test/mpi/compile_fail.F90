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
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t
  use fexcept_mpi, only : error_t, exception_t, general_error_t,&
      & mpi_down_frame_t => FEXCEPT_MPI_FRAME_TYPE, mpi_exception_frame_t
  implicit none (type, external)

  private
  public :: misuse, serial_calling_mpi

contains


  !> Contains the (mis)use selected by the FAIL_* macro
  subroutine misuse(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(exception_t), allocatable :: exc
    type(down_frame_t) :: serial_excf_down
    type(mpi_down_frame_t) :: mpi_excf_down

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

#if defined(FAIL_NONE)
    ! Correct usage, must compile (guards against the other cases failing for unrelated reasons)
    call serial_raise(serial_excf_down)
    FEXCEPT_CATCH(serial_excf_down, exc)
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)
    call serial_raise(serial_excf_down)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(serial_excf_down, excf)
    call mpi_raise(mpi_excf_down, comm)
    FEXCEPT_MPI_SYNC_PROPAGATE(mpi_excf_down, excf)
    FEXCEPT_CREATE_EXC(exc, general_error_t(message="Rank-local exception"))
#elif defined(FAIL_RAISE_ERROR_MPI)
    ! Rank-local raise into an MPI exception frame
    FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Rank-local raise of MPI exception"))
#elif defined(FAIL_RAISE_EXC_MPI)
    ! Rank-local raise of an existing exception into an MPI exception frame
    FEXCEPT_CREATE_EXC(exc, general_error_t(message="Rank-local exception"))
    FEXCEPT_RAISE_EXC(excf, exc)
#elif defined(FAIL_PROPAGATE_SERIAL)
    ! Rank-local propagation of a serial frame into an MPI exception frame
    FEXCEPT_PROPAGATE(serial_excf_down, excf)
#elif defined(FAIL_SYNC_PROPAGATE_WITH_SERIAL)
    ! A serial frame must be propagated via FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL
    FEXCEPT_MPI_SYNC_PROPAGATE(serial_excf_down, excf)
#elif defined(FAIL_PROPAGATE_FROM_SERIAL_WITH_MPI)
    ! An MPI exception frame must be propagated via FEXCEPT_MPI_SYNC_PROPAGATE
    call mpi_raise(mpi_excf_down, comm)
    FEXCEPT_MPI_SYNC_PROPAGATE_FROM_SERIAL(mpi_excf_down, excf)
#elif defined(FAIL_PROPAGATE_TO_SERIAL_WITH_MPI)
    ! Rank-local propagation between MPI exception frames
    call mpi_raise(mpi_excf_down, comm)
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(mpi_excf_down, excf)
#elif defined(FAIL_SET_COMM)
    ! The communicator of a frame can only be set via FEXCEPT_MPI_INIT_FRAME
    excf%comm_ = MPI_COMM_SELF
#elif defined(FAIL_SYNC_RAISE_EXC_WITH_FRAME)
    ! A serial frame must be caught into an exception first
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, serial_excf_down)
#elif defined(FAIL_SYNC_RAISE_EXC_WITH_ERROR)
    ! An error must be turned into an exception (FEXCEPT_CREATE_EXC) first
    block
      class(error_t), allocatable :: error
      FEXCEPT_MPI_SYNC_RAISE_EXC(excf, error)
    end block
#elif defined(FAIL_SYNC_RAISE_EXC_NONALLOC)
    ! The exception variable must be declared as type(exception_t), allocatable
    block
      type(exception_t) :: nonalloc_exc
      FEXCEPT_MPI_SYNC_RAISE_EXC(excf, nonalloc_exc)
    end block
#else
#error "No FAIL_* case defined"
#endif
    FEXCEPT_MPI_SYNC_RAISE_EXC(excf, exc)

  end subroutine misuse


  !> Serial routine (not raising anything, only its interface matters)
  subroutine serial_raise(excf)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    FEXCEPT_INIT_FRAME(excf)

  end subroutine serial_raise


  !> MPI-aware routine (not raising anything, only its interface matters)
  subroutine mpi_raise(excf, comm)

    !> Upstream exception frame
    class(mpi_exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    FEXCEPT_MPI_INIT_FRAME(excf, comm)

  end subroutine mpi_raise


  !> Correct usage of FEXCEPT_MPI_PROPAGATE_TO_SERIAL in a serial routine
  subroutine serial_calling_mpi(excf, comm)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: excf

    !> Communicator over which the exception status must be consistent
    type(MPI_Comm), intent(in) :: comm

    type(mpi_down_frame_t) :: mpi_excf_down

    FEXCEPT_INIT_FRAME(excf)

    call mpi_raise(mpi_excf_down, comm)
    FEXCEPT_MPI_PROPAGATE_TO_SERIAL(mpi_excf_down, excf)

  end subroutine serial_calling_mpi

end module compile_fail
