! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

! Compiled only if MPI support is requested (the build systems define FEXCEPT_WITH_MPI then)
#ifdef FEXCEPT_WITH_MPI


!> Implementation of the FExcept library (MPI parallel builds)
!!
!! The documentation of the procedures is in the parent module fexcept_mpi.
!!
submodule (fexcept_mpi) fexcept_mpi_impl
  use mpi_f08, only : MPI_Allreduce, MPI_LOGICAL, MPI_LOR, operator(/=)
  use fexcept_helpers, only : check_catch_, check_final_, check_init_, check_propagation_,&
      & check_raise_, frame_kinds
  implicit none (type, external)

contains


  pure module function mpi_exception_frame_has_exception(this) result(has_exception)
    class(mpi_exception_frame_t), intent(in) :: this
    logical :: has_exception

    has_exception = this%serial_frame_%has_exception()

  end function mpi_exception_frame_has_exception


  module subroutine mpi_exception_frame_init(this, comm, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    type(MPI_Comm), intent(in) :: comm
    character(*), intent(in) :: file
    integer, intent(in) :: line

    this%comm_ = comm
    call this%serial_frame_%init(file, line)

  end subroutine mpi_exception_frame_init


  module subroutine checked_mpi_exception_frame_init(this, comm, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    type(MPI_Comm), intent(in) :: comm
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_init_(this%serial_frame_, frame_kinds%mpi, this%init_location, file, line)
    this%init_location = source_location_t(file, line)
    call this%mpi_exception_frame_t%init(comm, file, line)

  end subroutine checked_mpi_exception_frame_init


  module subroutine mpi_exception_frame_sync_raise_exception(this, exc, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%raise_exception(exc, file, line)
    call sync_(this, file, line)

  end subroutine mpi_exception_frame_sync_raise_exception


  module subroutine checked_mpi_exception_frame_sync_raise_exception(this, exc, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: had_location

    call check_raise_(this%serial_frame_, frame_kinds%mpi, this%init_location, file, line)
    had_location = allocated(exc)
    if (had_location) had_location = allocated(exc%location%file)
    call this%mpi_exception_frame_t%sync_raise_exception(exc, file, line)
    ! If the exception had a location already, this point is recorded as propagation point
    if (had_location) call this%serial_frame_%record_propagation(file, line)

  end subroutine checked_mpi_exception_frame_sync_raise_exception


  module subroutine mpi_exception_frame_sync_propagate(this, upstream, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    class(mpi_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%propagate(upstream%serial_frame_, file, line)
    if (this%comm_ /= upstream%comm_) call sync_(upstream, file, line)

  end subroutine mpi_exception_frame_sync_propagate


  module subroutine checked_mpi_exception_frame_sync_propagate(this, upstream, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    class(mpi_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: had_exception

    call check_propagation_(&
        & this%serial_frame_, upstream%serial_frame_, frame_kinds%mpi, frame_kinds%mpi, file, line)
    had_exception = this%serial_frame_%has_exception()
    call this%mpi_exception_frame_t%sync_propagate(upstream, file, line)
    ! Placeholders created by the synchronization start here and need no record
    if (had_exception) call upstream%serial_frame_%record_propagation(file, line)

  end subroutine checked_mpi_exception_frame_sync_propagate


  module subroutine mpi_exception_frame_catch(this, exc, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%catch(exc, file, line)

  end subroutine mpi_exception_frame_catch


  module subroutine checked_mpi_exception_frame_catch(this, exc, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_catch_(this%serial_frame_, frame_kinds%mpi, file, line)
    call this%mpi_exception_frame_t%catch(exc, file, line)

  end subroutine checked_mpi_exception_frame_catch


  module subroutine mpi_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%propagate(upstream, file, line)

  end subroutine mpi_exception_frame_propagate_to_serial


  module subroutine checked_mpi_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_propagation_(&
        & this%serial_frame_, upstream, frame_kinds%mpi, frame_kinds%serial, file, line)
    call this%mpi_exception_frame_t%propagate_to_serial(upstream, file, line)
    call upstream%record_propagation(file, line)

  end subroutine checked_mpi_exception_frame_propagate_to_serial


  module subroutine mpi_exception_frame_sync_propagate_from_serial(down_frame, this, file, line)
    class(exception_frame_t), intent(inout) :: down_frame
    class(mpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    ! The checks and the recording of the propagation step are done by the propagate() method of the
    ! serial downstream frame, if it is a checked one. The frames are checked here before, so that
    ! the diagnostics refer to the actual kind of the upstream frame.
    select type (down_frame)
    class is (checked_exception_frame_t)
      call check_propagation_(&
          & down_frame, this%serial_frame_, frame_kinds%serial, frame_kinds%mpi, file, line)
    end select
    call down_frame%propagate(this%serial_frame_, file, line)
    call sync_(this, file, line)

  end subroutine mpi_exception_frame_sync_propagate_from_serial


  module subroutine checked_mpi_exception_frame_final(this)
    type(checked_mpi_exception_frame_t), intent(in) :: this

    call check_final_(this%serial_frame_, frame_kinds%mpi, this%init_location)

  end subroutine checked_mpi_exception_frame_final


  !! Synchronizes the exception status over the communicator of the frame.
  subroutine sync_(this, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: has_exception_local, has_exception_global

    has_exception_local = this%serial_frame_%has_exception()
    call MPI_Allreduce(has_exception_local, has_exception_global, 1, MPI_LOGICAL, MPI_LOR,&
        & this%comm_)
    if (has_exception_global .and. .not. has_exception_local) then
      call this%serial_frame_%raise_error(peer_request_t(), file=file, line=line)
    end if

  end subroutine sync_

end submodule fexcept_mpi_impl

#endif
