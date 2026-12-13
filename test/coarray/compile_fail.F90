! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

#include "fexcept.fpp"
#include "fexcept_coarray.fpp"

!> Misuses of coarray exception frames that must be rejected at compile time.
!!
!! Exactly one of the FAIL_* macros must be defined. Except FAIL_NONE (correct usage), every case
!! would lead to an image-local return (or an image-local exception status) or would violate the
!! interface of the macros and must therefore not compile.
!!
!! Uses both the serial and the coarray module (and include file) on purpose, although
!! fexcept_coarray (fexcept_coarray.fpp) alone would suffice, so that this combination is covered as
!! well (FAIL_NONE).
!!
module compile_fail
  use iso_fortran_env, only : team_type
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t
  use fexcept_coarray, only : coarray_down_frame_t => FEXCEPT_COARRAY_DOWN_FRAME_TYPE,&
      & coarray_exception_frame_t, error_t, exception_t, general_error_t
  implicit none (type, external)

  private
  public :: misuse, serial_calling_coarray

contains


  !> Contains the (mis)use selected by the FAIL_* macro
  subroutine misuse(up_frame)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: up_frame

    type(exception_t), allocatable :: exc
    type(down_frame_t) :: serial_down_frame
    type(coarray_down_frame_t) :: coarray_down_frame

    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)

#if defined(FAIL_NONE)
    ! Correct usage, must compile (guards against the other cases failing for unrelated reasons)
    call serial_raise(serial_down_frame)
    FEXCEPT_CATCH(serial_down_frame, exc)
    FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, exc)
    call serial_raise(serial_down_frame)
    FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL(serial_down_frame, up_frame)
    block
      type(team_type) :: team
      form team (1, team)
      change team (team)
        call coarray_raise(coarray_down_frame)
        ! Catching (no return) is allowed within CHANGE TEAM
        FEXCEPT_COARRAY_CATCH(coarray_down_frame, exc)
      end team
    end block
    call coarray_raise(coarray_down_frame)
    FEXCEPT_COARRAY_SYNC_PROPAGATE(coarray_down_frame, up_frame)
    FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Image-local exception"))
#elif defined(FAIL_RAISE_ERROR_COARRAY)
    ! Image-local raise into a coarray exception frame
    FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Image-local raise of coarray exception"))
#elif defined(FAIL_RAISE_EXCEPTION_COARRAY)
    ! Image-local raise of an existing exception into a coarray exception frame
    FEXCEPT_CREATE_EXCEPTION(exc, general_error_t(message="Image-local exception"))
    FEXCEPT_RAISE_EXCEPTION(up_frame, exc)
#elif defined(FAIL_PROPAGATE_SERIAL)
    ! Image-local propagation of a serial frame into a coarray exception frame
    FEXCEPT_PROPAGATE(serial_down_frame, up_frame)
#elif defined(FAIL_SYNC_PROPAGATE_WITH_SERIAL)
    ! A serial frame must be propagated via FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL
    FEXCEPT_COARRAY_SYNC_PROPAGATE(serial_down_frame, up_frame)
#elif defined(FAIL_PROPAGATE_FROM_SERIAL_WITH_COARRAY)
    ! A coarray exception frame must be propagated via FEXCEPT_COARRAY_SYNC_PROPAGATE
    call coarray_raise(coarray_down_frame)
    FEXCEPT_COARRAY_SYNC_PROPAGATE_FROM_SERIAL(coarray_down_frame, up_frame)
#elif defined(FAIL_PROPAGATE_TO_SERIAL_WITH_COARRAY)
    ! Image-local propagation between coarray exception frames
    call coarray_raise(coarray_down_frame)
    FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL(coarray_down_frame, up_frame)
#elif defined(FAIL_SET_TEAM)
    ! The team of a frame can only be set via FEXCEPT_COARRAY_INIT_UP_FRAME
    up_frame%num_images_ = 1
#elif defined(FAIL_SYNC_RAISE_EXCEPTION_WITH_FRAME)
    ! A serial frame must be caught into an exception first
    FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, serial_down_frame)
#elif defined(FAIL_SYNC_RAISE_EXCEPTION_WITH_ERROR)
    ! An error must be turned into an exception (FEXCEPT_CREATE_EXCEPTION) first
    block
      class(error_t), allocatable :: error
      FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, error)
    end block
#elif defined(FAIL_SYNC_RAISE_EXCEPTION_NONALLOC)
    ! The exception variable must be declared as type(exception_t), allocatable
    block
      type(exception_t) :: nonalloc_exc
      FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, nonalloc_exc)
    end block
#elif defined(FAIL_SYNC_IN_CHANGE_TEAM)
    ! Propagation within a CHANGE TEAM construct (RETURN is not allowed there). Only tested with
    ! compilers which reject RETURN within CHANGE TEAM, the others are tested at run time.
    block
      type(team_type) :: team
      form team (1, team)
      change team (team)
        call coarray_raise(coarray_down_frame)
        FEXCEPT_COARRAY_SYNC_PROPAGATE(coarray_down_frame, up_frame)
      end team
    end block
#else
#error "No FAIL_* case defined"
#endif
    FEXCEPT_COARRAY_SYNC_RAISE_EXCEPTION(up_frame, exc)

  end subroutine misuse


  !> Serial routine (not raising anything, only its interface matters)
  subroutine serial_raise(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

  end subroutine serial_raise


  !> Coarray-aware routine (not raising anything, only its interface matters)
  subroutine coarray_raise(up_frame)

    !> Upstream exception frame
    class(coarray_exception_frame_t), intent(inout) :: up_frame

    FEXCEPT_COARRAY_INIT_UP_FRAME(up_frame)

  end subroutine coarray_raise


  !> Correct usage of FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL in a serial routine
  subroutine serial_calling_coarray(up_frame)

    !> Upstream exception frame
    class(exception_frame_t), intent(inout) :: up_frame

    type(coarray_down_frame_t) :: coarray_down_frame

    FEXCEPT_INIT_UP_FRAME(up_frame)

    call coarray_raise(coarray_down_frame)
    FEXCEPT_COARRAY_PROPAGATE_TO_SERIAL(coarray_down_frame, up_frame)

  end subroutine serial_calling_coarray

end module compile_fail
