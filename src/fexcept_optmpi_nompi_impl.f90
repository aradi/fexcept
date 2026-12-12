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

    has_exception = this%excf_%has_exception()

  end function optmpi_exception_frame_has_exception


  module subroutine optmpi_exception_frame_init(this, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%init(file, line)

  end subroutine optmpi_exception_frame_init


  module subroutine checked_optmpi_exception_frame_init(this, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_init_(this%excf_, frame_kinds%nompi, this%init_location, file, line)
    this%init_location = source_location_t(file, line)
    call this%optmpi_exception_frame_t%init(file, line)

  end subroutine checked_optmpi_exception_frame_init


  module subroutine optmpi_exception_frame_sync_raise_exc(this, exc, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%raise_exc(exc, file, line)

  end subroutine optmpi_exception_frame_sync_raise_exc


  module subroutine checked_optmpi_exception_frame_sync_raise_exc(this, exc, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: had_location

    call check_raise_(this%excf_, frame_kinds%nompi, this%init_location, file, line)
    had_location = allocated(exc)
    if (had_location) had_location = allocated(exc%location%file)
    call this%optmpi_exception_frame_t%sync_raise_exc(exc, file, line)
    if (had_location) call this%excf_%record_propagation(file, line)

  end subroutine checked_optmpi_exception_frame_sync_raise_exc


  module subroutine optmpi_exception_frame_sync_propagate(this, upstream, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    class(optmpi_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%propagate(upstream%excf_, file, line)

  end subroutine optmpi_exception_frame_sync_propagate


  module subroutine checked_optmpi_exception_frame_sync_propagate(this, upstream, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    class(optmpi_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_propagation_(&
        & this%excf_, upstream%excf_, frame_kinds%nompi, frame_kinds%nompi, file, line)
    call this%optmpi_exception_frame_t%sync_propagate(upstream, file, line)
    if (upstream%excf_%has_exception()) call upstream%excf_%record_propagation(file, line)

  end subroutine checked_optmpi_exception_frame_sync_propagate


  module subroutine optmpi_exception_frame_catch(this, exc, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%catch(exc, file, line)

  end subroutine optmpi_exception_frame_catch


  module subroutine checked_optmpi_exception_frame_catch(this, exc, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_catch_(this%excf_, frame_kinds%nompi, file, line)
    call this%optmpi_exception_frame_t%catch(exc, file, line)

  end subroutine checked_optmpi_exception_frame_catch


  module subroutine optmpi_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(optmpi_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%propagate(upstream, file, line)

  end subroutine optmpi_exception_frame_propagate_to_serial


  module subroutine checked_optmpi_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(checked_optmpi_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_propagation_(this%excf_, upstream, frame_kinds%nompi, frame_kinds%serial, file, line)
    call this%optmpi_exception_frame_t%propagate_to_serial(upstream, file, line)
    call upstream%record_propagation(file, line)

  end subroutine checked_optmpi_exception_frame_propagate_to_serial


  module subroutine optmpi_exception_frame_sync_propagate_from_serial(excf_down, this, file, line)
    class(exception_frame_t), intent(inout) :: excf_down
    class(optmpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    ! The checks and the recording of the propagation step are done by the propagate() method of the
    ! serial downstream frame, if it is a checked one. The frames are checked here before, so that
    ! the diagnostics refer to the actual kind of the upstream frame.
    select type (excf_down)
    class is (checked_exception_frame_t)
      call check_propagation_(&
          & excf_down, this%excf_, frame_kinds%serial, frame_kinds%nompi, file, line)
    end select
    call excf_down%propagate(this%excf_, file, line)

  end subroutine optmpi_exception_frame_sync_propagate_from_serial


  module subroutine checked_optmpi_exception_frame_final(this)
    type(checked_optmpi_exception_frame_t), intent(in) :: this

    call check_final_(this%excf_, frame_kinds%nompi, this%init_location)

  end subroutine checked_optmpi_exception_frame_final

end submodule fexcept_optmpi_nompi_impl
