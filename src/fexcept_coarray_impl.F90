! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

! Compiled only if coarray support is requested (the build systems define FEXCEPT_WITH_COARRAY then)
#ifdef FEXCEPT_WITH_COARRAY


!> Implementation of the FExcept library (coarray parallel builds)
!!
!! The documentation of the procedures is in the parent module fexcept_coarray.
!!
submodule (fexcept_coarray) fexcept_coarray_impl
  use fexcept_helpers, only : check_catch_, check_final_, check_init_, check_propagation_,&
      & check_raise_, detail_, frame_kinds, stop_
  implicit none (type, external)

contains


  pure module function coarray_exception_frame_has_exception(this) result(has_exception)
    class(coarray_exception_frame_t), intent(in) :: this
    logical :: has_exception

    has_exception = this%serial_frame_%has_exception()

  end function coarray_exception_frame_has_exception


  module subroutine coarray_exception_frame_init(this, file, line)
    class(coarray_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    this%num_images_ = num_images()
    this%team_number_ = team_number()
    call this%serial_frame_%init(file, line)

  end subroutine coarray_exception_frame_init


  module subroutine checked_coarray_exception_frame_init(this, file, line)
    class(checked_coarray_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_init_(this%serial_frame_, frame_kinds%coarray, this%init_location, file, line)
    this%init_location = source_location_t(file, line)
    call this%coarray_exception_frame_t%init(file, line)

  end subroutine checked_coarray_exception_frame_init


  module subroutine coarray_exception_frame_sync_raise_exception(this, exc, file, line)
    class(coarray_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%raise_exception(exc, file, line)
    call sync_(this, file, line)

  end subroutine coarray_exception_frame_sync_raise_exception


  module subroutine checked_coarray_exception_frame_sync_raise_exception(this, exc, file, line)
    class(checked_coarray_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: had_location

    call check_raise_(this%serial_frame_, frame_kinds%coarray, this%init_location, file, line)
    call check_current_team_(this, file, line)
    had_location = allocated(exc)
    if (had_location) had_location = allocated(exc%location%file)
    call this%coarray_exception_frame_t%sync_raise_exception(exc, file, line)
    ! If the exception had a location already, this point is recorded as propagation point
    if (had_location) call this%serial_frame_%record_propagation(file, line)

  end subroutine checked_coarray_exception_frame_sync_raise_exception


  module subroutine coarray_exception_frame_sync_propagate(this, upstream, file, line)
    class(coarray_exception_frame_t), intent(inout) :: this
    class(coarray_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%propagate(upstream%serial_frame_, file, line)
    ! The team of the downstream frame is the team of the upstream frame or a team formed (directly
    ! or indirectly) from it. Equal sizes therefore mean identical sets of images, so that the
    ! exception status is already consistent over the team of the upstream frame.
    if (this%num_images_ /= upstream%num_images_) call sync_(upstream, file, line)

  end subroutine coarray_exception_frame_sync_propagate


  module subroutine checked_coarray_exception_frame_sync_propagate(this, upstream, file, line)
    class(checked_coarray_exception_frame_t), intent(inout) :: this
    class(coarray_exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: had_exception

    call check_propagation_(this%serial_frame_, upstream%serial_frame_, frame_kinds%coarray,&
        & frame_kinds%coarray, file, line)
    call check_current_team_(upstream, file, line)
    if (this%num_images_ > upstream%num_images_) then
      call stop_("Propagating from a coarray exception frame whose team contains more images than&
          & the team of the upstream frame"&
          & // detail_("detected at", source_location_t(file, line)))
    end if
    had_exception = this%serial_frame_%has_exception()
    call this%coarray_exception_frame_t%sync_propagate(upstream, file, line)
    ! Placeholders created by the synchronization start here and need no record
    if (had_exception) call upstream%serial_frame_%record_propagation(file, line)

  end subroutine checked_coarray_exception_frame_sync_propagate


  module subroutine coarray_exception_frame_catch(this, exc, file, line)
    class(coarray_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%catch(exc, file, line)

  end subroutine coarray_exception_frame_catch


  module subroutine checked_coarray_exception_frame_catch(this, exc, file, line)
    class(checked_coarray_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_catch_(this%serial_frame_, frame_kinds%coarray, file, line)
    call this%coarray_exception_frame_t%catch(exc, file, line)

  end subroutine checked_coarray_exception_frame_catch


  module subroutine coarray_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(coarray_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call this%serial_frame_%propagate(upstream, file, line)

  end subroutine coarray_exception_frame_propagate_to_serial


  module subroutine checked_coarray_exception_frame_propagate_to_serial(this, upstream, file, line)
    class(checked_coarray_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_propagation_(&
        & this%serial_frame_, upstream, frame_kinds%coarray, frame_kinds%serial, file, line)
    call this%coarray_exception_frame_t%propagate_to_serial(upstream, file, line)
    call upstream%record_propagation(file, line)

  end subroutine checked_coarray_exception_frame_propagate_to_serial


  module subroutine coarray_exception_frame_sync_propagate_from_serial(down_frame, this, file, line)
    class(exception_frame_t), intent(inout) :: down_frame
    class(coarray_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    ! The checks and the recording of the propagation step are done by the propagate() method of the
    ! serial downstream frame, if it is a checked one. The frames are checked here before, so that
    ! the diagnostics refer to the actual kind of the upstream frame.
    select type (down_frame)
    class is (checked_exception_frame_t)
      call check_propagation_(&
          & down_frame, this%serial_frame_, frame_kinds%serial, frame_kinds%coarray, file, line)
    end select
    call down_frame%propagate(this%serial_frame_, file, line)
    call sync_(this, file, line)

  end subroutine coarray_exception_frame_sync_propagate_from_serial


  module subroutine checked_coarray_exception_frame_final(this)
    type(checked_coarray_exception_frame_t), intent(in) :: this

    call check_final_(this%serial_frame_, frame_kinds%coarray, this%init_location)

  end subroutine checked_coarray_exception_frame_final


  !! Checks (as far as detectable) whether the team of the frame is the current team
  !!
  !! Team variables can not be compared, so the number of images and the team number are compared.
  !! This detects synchronizations within a CHANGE TEAM construct (e.g. with compilers accepting
  !! RETURN in it) and in a team different from the one in which the frame was initialized.
  !!
  subroutine check_current_team_(this, file, line)
    class(coarray_exception_frame_t), intent(in) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (num_images() /= this%num_images_ .or. team_number() /= this%team_number_) then
      call stop_("Synchronizing a coarray exception frame in a team different from the one it was&
          & initialized in (synchronization within a CHANGE TEAM construct?)"&
          & // detail_("detected at", source_location_t(file, line)))
    end if

  end subroutine check_current_team_


  !! Synchronizes the exception status over the current team (which must be the team of the frame)
  subroutine sync_(this, file, line)
    class(coarray_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    logical :: has_exception_local
    integer :: has_exception_global

    has_exception_local = this%serial_frame_%has_exception()
    has_exception_global = merge(1, 0, has_exception_local)
    call co_max(has_exception_global)
    if (has_exception_global == 1 .and. .not. has_exception_local) then
      call this%serial_frame_%raise_error(peer_request_t(), file=file, line=line)
    end if

  end subroutine sync_

end submodule fexcept_coarray_impl

#endif
