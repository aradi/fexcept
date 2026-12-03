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
  use mpi_f08, only : MPI_LOGICAL, MPI_LOR, MPI_Allreduce, operator(/=)
  implicit none (type, external)

contains


  pure module function mpi_exception_frame_has_exception(this) result(has_exception)
    class(mpi_exception_frame_t), intent(in) :: this
    logical :: has_exception

    has_exception = this%excf_%has_exception()

  end function mpi_exception_frame_has_exception


  module subroutine mpi_exception_frame_init(this, comm, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    type(MPI_Comm), intent(in) :: comm
    character(*), intent(in) :: file
    integer, intent(in) :: line

    this%comm_ = comm
    call this%excf_%init(file, line)

  end subroutine mpi_exception_frame_init


  module subroutine checked_mpi_exception_frame_init(this, comm, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    type(MPI_Comm), intent(in) :: comm
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (this%excf_%needs_handling()) then
      call stop_("MPI exception frame which still needs handling passed to a routine (not handled&
          & after a previous call, or upstream frame passed on instead of a local downstream frame)"&
          & // detail_("detected at", source_location_t(file, line))&
          & // detail_("previously initialized at", this%init_location)&
          & // exception_detail_(this%excf_))
    end if
    this%init_location = source_location_t(file, line)
    call this%mpi_exception_frame_t%init(comm, file, line)

  end subroutine checked_mpi_exception_frame_init


  module subroutine mpi_exception_frame_sync_raise_exc(this, exc, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%raise_exc(exc, file, line)
    call sync_(this, file, line)

  end subroutine mpi_exception_frame_sync_raise_exc


  module subroutine checked_mpi_exception_frame_sync_raise_exc(this, exc, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: had_location

    if (.not. this%excf_%needs_handling()) then
      call stop_("Raising an exception in an MPI exception frame which has not been initialized&
          & (missing FEXCEPT_MPI_INIT_FRAME?)"&
          & // detail_("detected at", source_location_t(file, line)))
    end if
    if (this%excf_%has_exception()) then
      call stop_("Raising an exception in an MPI exception frame which already contains one"&
          & // detail_("detected at", source_location_t(file, line))&
          & // detail_("initialized at", this%init_location)&
          & // exception_detail_(this%excf_))
    end if
    had_location = allocated(exc)
    if (had_location) had_location = allocated(exc%location%file)
    call this%mpi_exception_frame_t%sync_raise_exc(exc, file, line)
    ! If the exception had a location already, this point is recorded as propagation point
    if (had_location) call this%excf_%record_propagation(file, line)

  end subroutine checked_mpi_exception_frame_sync_raise_exc


  module subroutine mpi_exception_frame_sync_propagate(this, upstream, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    class(mpi_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%propagate(upstream%excf_, file, line)
    if (this%comm_ /= upstream%comm_) call sync_(upstream, file, line)

  end subroutine mpi_exception_frame_sync_propagate


  module subroutine checked_mpi_exception_frame_sync_propagate(this, upstream, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    class(mpi_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: had_exception

    call check_propagation_(this%excf_, upstream%excf_, file, line)
    had_exception = this%excf_%has_exception()
    call this%mpi_exception_frame_t%sync_propagate(upstream, file, line)
    ! Placeholders created by the synchronization start here and need no record
    if (had_exception) call upstream%excf_%record_propagation(file, line)

  end subroutine checked_mpi_exception_frame_sync_propagate


  module subroutine mpi_exception_frame_catch(this, exc, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%catch(exc, file, line)

  end subroutine mpi_exception_frame_catch


  module subroutine checked_mpi_exception_frame_catch(this, exc, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (.not. this%excf_%needs_handling()) then
      call stop_("Catching from an MPI exception frame which has not been initialized (missing&
          & FEXCEPT_MPI_INIT_FRAME in the called routine?)" // detail_("detected at", source_location_t(file, line)))
    end if
    call this%mpi_exception_frame_t%catch(exc, file, line)

  end subroutine checked_mpi_exception_frame_catch


  module subroutine mpi_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%excf_%propagate(upstream, file, line)

  end subroutine mpi_exception_frame_propagate_to_serial


  module subroutine checked_mpi_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(checked_mpi_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_propagation_(this%excf_, upstream, file, line)
    call this%mpi_exception_frame_t%propagate_to_serial(upstream, file, line)
    call upstream%record_propagation(file, line)

  end subroutine checked_mpi_exception_frame_propagate_to_serial


  module subroutine mpi_exception_frame_sync_propagate_from_serial(excf_down, this, file, line)
    class(exception_frame_t), intent(inout) :: excf_down
    class(mpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    ! The checks and the recording of the propagation step are done by the propagate() method of the
    ! serial downstream frame, if it is a checked one.
    call excf_down%propagate(this%excf_, file, line)
    call sync_(this, file, line)

  end subroutine mpi_exception_frame_sync_propagate_from_serial


  module subroutine checked_mpi_exception_frame_final(this)
    type(checked_mpi_exception_frame_t), intent(in) :: this

    if (this%excf_%needs_handling()) then
      call stop_("Unhandled MPI exception frame (neither caught nor propagated) went out of scope"&
          & // detail_("initialized at", this%init_location)&
          & // exception_detail_(this%excf_))
    end if

  end subroutine checked_mpi_exception_frame_final


  !! Checks the (wrapped) frames of a propagation from a checked MPI frame
  subroutine check_propagation_(excf_down, excf_up, file, line)
    type(exception_frame_t), intent(in) :: excf_down
    class(exception_frame_t), intent(in) :: excf_up
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (.not. excf_down%needs_handling()) then
      call stop_("Propagating from an MPI exception frame which has not been initialized (missing&
          & FEXCEPT_MPI_INIT_FRAME in the called routine?)"&
          & // detail_("detected at", source_location_t(file, line)))
    end if
    if (.not. excf_up%needs_handling()) then
      call stop_("Propagating into an exception frame which has not been initialized (missing&
          & FEXCEPT_[MPI_]INIT_FRAME in the current routine?)"&
          & // detail_("detected at", source_location_t(file, line)))
    end if
    if (excf_up%has_exception()) then
      call stop_("Propagating exception status would overwrite an already existing one in the&
          & upstream exception frame"&
          & // detail_("detected at", source_location_t(file, line))&
          & // exception_detail_(excf_up))
    end if

  end subroutine check_propagation_


  !! Synchronizes the exception status over the communicator of the frame.
  subroutine sync_(this, file, line)
    class(mpi_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: has_exception_local, has_exception_global

    has_exception_local = this%excf_%has_exception()
    call MPI_Allreduce(has_exception_local, has_exception_global, 1, MPI_LOGICAL, MPI_LOR,&
        & this%comm_)
    if (has_exception_global .and. .not. has_exception_local) then
      call this%excf_%raise_error(peer_request_t(), file=file, line=line)
    end if

  end subroutine sync_


  ! Line with a labeled location for diagnostic messages
  pure function detail_(label, location) result(str)
    character(*), intent(in) :: label
    type(source_location_t), intent(in) :: location
    character(:), allocatable :: str

    str = new_line("a") // label // " " // location%as_string()

  end function detail_


  ! Lines describing the exception of a frame for diagnostic messages (empty if there is none)
  pure function exception_detail_(excf) result(str)
    class(exception_frame_t), intent(in) :: excf
    character(:), allocatable :: str

    str = ""
    if (excf%has_exception()) then
      str = new_line("a") // "contained exception: " // excf%exception_as_string()
    end if

  end function exception_detail_


  ! Stops the program with a (non-constant) message
  subroutine stop_(msg)
    character(*), intent(in) :: msg

    error stop msg

  end subroutine stop_

end submodule fexcept_mpi_impl

#endif
