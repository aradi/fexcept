! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

!> Implementation of the optional MPI exception frames for builds without MPI
!!
!! Mirrors the implementation of the MPI exception frames (fexcept_mpi_impl) without communication.
!!
submodule (fexcept_optmpi_nompi) fexcept_optmpi_nompi_impl
  use fexcept_helpers, only : check_catch_, check_final_, check_init_, check_propagation_,&
      & check_raise_, frame_kinds
  implicit none (type, external)

contains


  pure module function optmpi_exception_frame_has_exception(this) result(has_exception)
    class(optmpi_exception_frame_t), intent(in) :: this
    logical :: has_exception

    has_exception = this%serial_frame_%has_exception()

  end function optmpi_exception_frame_has_exception


  module subroutine optmpi_exception_frame_init(this, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%init(file, line)

  end subroutine optmpi_exception_frame_init


  module subroutine checked_optmpi_exception_frame_init(this, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_init_(this%serial_frame_, frame_kinds%nompi, this%init_location, file, line)
    this%init_location = source_location_t(file, line)
    call this%optmpi_exception_frame_t%init(file, line)

  end subroutine checked_optmpi_exception_frame_init


  module subroutine optmpi_exception_frame_sync_raise_exception(this, exc, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%raise_exception(exc, file, line)

  end subroutine optmpi_exception_frame_sync_raise_exception


  module subroutine checked_optmpi_exception_frame_sync_raise_exception(this, exc, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: had_location

    call check_raise_(this%serial_frame_, frame_kinds%nompi, this%init_location, file, line)
    had_location = allocated(exc)
    if (had_location) had_location = allocated(exc%location%file)
    call this%optmpi_exception_frame_t%sync_raise_exception(exc, file, line)
    if (had_location) call this%serial_frame_%record_propagation(file, line)

  end subroutine checked_optmpi_exception_frame_sync_raise_exception


  module subroutine optmpi_exception_frame_sync_propagate(this, upstream, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    class(optmpi_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%propagate(upstream%serial_frame_, file, line)

  end subroutine optmpi_exception_frame_sync_propagate


  module subroutine checked_optmpi_exception_frame_sync_propagate(this, upstream, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    class(optmpi_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_propagation_(this%serial_frame_, upstream%serial_frame_, frame_kinds%nompi,&
        & frame_kinds%nompi, file, line)
    call this%optmpi_exception_frame_t%sync_propagate(upstream, file, line)
    if (upstream%serial_frame_%has_exception()) then
      call upstream%serial_frame_%record_propagation(file, line)
    end if

  end subroutine checked_optmpi_exception_frame_sync_propagate


  module subroutine optmpi_exception_frame_catch(this, exc, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%catch(exc, file, line)

  end subroutine optmpi_exception_frame_catch


  module subroutine checked_optmpi_exception_frame_catch(this, exc, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_catch_(this%serial_frame_, frame_kinds%nompi, file, line)
    call this%optmpi_exception_frame_t%catch(exc, file, line)

  end subroutine checked_optmpi_exception_frame_catch


  module subroutine optmpi_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%propagate(upstream, file, line)

  end subroutine optmpi_exception_frame_propagate_to_serial


  module subroutine checked_optmpi_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_propagation_(&
        & this%serial_frame_, upstream, frame_kinds%nompi, frame_kinds%serial, file, line)
    call this%optmpi_exception_frame_t%propagate_to_serial(upstream, file, line)
    call upstream%record_propagation(file, line)

  end subroutine checked_optmpi_exception_frame_propagate_to_serial


  module subroutine optmpi_exception_frame_sync_propagate_from_serial(down_frame, this, file, line)
    class(exception_frame_t), intent(inout) :: down_frame
    class(optmpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    ! The checks and the recording of the propagation step are done by the propagate() method of the
    ! serial downstream frame, if it is a checked one. The frames are checked here before, so that
    ! the diagnostics refer to the actual kind of the upstream frame.
    select type (down_frame)
    class is (checked_exception_frame_t)
      call check_propagation_(&
          & down_frame, this%serial_frame_, frame_kinds%serial, frame_kinds%nompi, file, line)
    end select
    call down_frame%propagate(this%serial_frame_, file, line)

  end subroutine optmpi_exception_frame_sync_propagate_from_serial


  module subroutine checked_optmpi_exception_frame_final(this)
    type(checked_optmpi_exception_frame_t), intent(in) :: this

    call check_final_(this%serial_frame_, frame_kinds%nompi, this%init_location)

  end subroutine checked_optmpi_exception_frame_final

end submodule fexcept_optmpi_nompi_impl
