! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

!> Implementation of the FExcept library (serial builds)
!!
!! The documentation of the (public) procedures is in the parent module fexcept.
!!
submodule (fexcept) fexcept_impl
  use fexcept_helpers, only : check_catch_, check_final_, check_init_, check_propagation_,&
      & check_raise_, frame_kinds
  implicit none

contains


  pure module function general_error_as_string(this) result(str)
    class(general_error_t), intent(in) :: this
    character(:), allocatable :: str

    character(range(this%code) + 2) :: buffer

    if (allocated(this%message)) then
      str = this%message
    else
      str = "<No failure message available>"
    end if
    if (this%code /= 0) then
      write(buffer, "(i0)") this%code
      str = str // " (code: " // trim(buffer) // ")"
    end if

  end function general_error_as_string


  pure module function stop_request_as_string(this) result(str)
    class(stop_request_t), intent(in) :: this
    character(:), allocatable :: str

    if (allocated(this%message)) then
      str = this%message
    else
      str = "<Stop requested>"
    end if

  end function stop_request_as_string


  pure module function peer_request_as_string(this) result(str)
    class(peer_request_t), intent(in) :: this
    character(:), allocatable :: str

    str = "<Placeholder due to an exception on a peer>"

  end function peer_request_as_string


  pure module function source_location_as_string(this) result(str)
    class(source_location_t), intent(in) :: this
    character(:), allocatable :: str

    character(range(this%line) + 2) :: buffer

    if (allocated(this%file)) then
      if (this%line /= 0) then
        write(buffer, "(i0)") this%line
        str = this%file // ":" // trim(buffer)
      else
        str = this%file
      end if
    else
      str = "<No source location available>"
    end if

  end function source_location_as_string


  pure module function propagation_path_get_length(this) result(length)
    class(propagation_path_t), intent(in) :: this
    integer :: length

    length = this%nsteps

  end function propagation_path_get_length


  pure module function propagation_path_get_location(this, ind) result(location)
    class(propagation_path_t), intent(in) :: this
    integer, intent(in) :: ind
    type(source_location_t) :: location

    if (ind < 1 .or. ind > this%nsteps) then
      error stop "FExcept: Propagation step index out of bounds"
    end if
    location = this%locations(ind)

  end function propagation_path_get_location


  pure module subroutine propagation_path_add_step(this, location)
    class(propagation_path_t), intent(inout) :: this
    type(source_location_t), intent(in) :: location

    ! Initial capacity of the location buffer in propagation paths (doubled whenever it is full)
    integer, parameter :: initial_path_capacity = 4

    type(source_location_t), allocatable :: locations(:)

    if (.not. allocated(this%locations)) then
      allocate(this%locations(initial_path_capacity))
    else if (this%nsteps == size(this%locations)) then
      allocate(locations(2 * size(this%locations)))
      locations(1 : this%nsteps) = this%locations
      call move_alloc(locations, this%locations)
    end if
    this%nsteps = this%nsteps + 1
    this%locations(this%nsteps) = location

  end subroutine propagation_path_add_step


  pure module function propagation_path_as_string(this) result(str)
    class(propagation_path_t), intent(in) :: this
    character(:), allocatable :: str

    integer :: ii

    str = ""
    do ii = 1, this%nsteps
      if (ii > 1) str = str // new_line("a")
      str = str // "-> propagated at " // this%locations(ii)%as_string()
    end do

  end function propagation_path_as_string


  pure module function exception_as_string(this) result(str)
    class(exception_t), intent(in) :: this
    character(:), allocatable :: str

    if (allocated(this%error)) then
      str = this%error%as_string()
    else
      str = "<No error available>"
    end if
    str = str // new_line("a") // "-> raised at " // this%location%as_string()
    if (this%propagation_path%get_length() > 0) then
      str = str // new_line("a") // this%propagation_path%as_string()
    end if

  end function exception_as_string


  pure module function exception_frame_has_exception(this) result(has_exception)
    class(exception_frame_t), intent(in) :: this
    logical :: has_exception

    has_exception = allocated(this%exc_)

  end function exception_frame_has_exception


  pure module function exception_frame_needs_handling(this) result(needs_handling)
    class(exception_frame_t), intent(in) :: this
    logical :: needs_handling

    needs_handling = this%needs_handling_

  end function exception_frame_needs_handling


  module subroutine exception_frame_init(this, file, line)
    class(exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    this%needs_handling_ = .true.

  end subroutine exception_frame_init


  module subroutine checked_exception_frame_init(this, file, line)
    class(checked_exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_init_(this, frame_kinds%serial, this%init_location, file, line)
    this%init_location = source_location_t(file, line)
    call this%exception_frame_t%init(file, line)

  end subroutine checked_exception_frame_init


  module subroutine exception_frame_raise_error(this, error, file, line)
    class(exception_frame_t), intent(inout) :: this
    class(error_t), intent(in) :: error
    character(*), intent(in) :: file
    integer, intent(in) :: line

    type(exception_t), allocatable :: exc

    allocate(exc)
    allocate(exc%error, source=error)
    call this%raise_exception(exc, file, line)

  end subroutine exception_frame_raise_error


  module subroutine exception_frame_raise_exception(this, exc, file, line)
    class(exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (allocated(exc)) then
      if (.not. allocated(exc%location%file)) exc%location = source_location_t(file, line)
    end if
    call move_alloc(exc, this%exc_)

  end subroutine exception_frame_raise_exception


  module subroutine checked_exception_frame_raise_exception(this, exc, file, line)
    class(checked_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(inout) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_raise_(this, frame_kinds%serial, this%init_location, file, line)
    ! Re-raising an exception, which already has a location, is a propagation step
    if (allocated(exc)) then
      if (allocated(exc%location%file)) then
        call exc%propagation_path%add_step(source_location_t(file, line))
      end if
    end if
    call this%exception_frame_t%raise_exception(exc, file, line)

  end subroutine checked_exception_frame_raise_exception


  module subroutine exception_frame_propagate(this, upstream, file, line)
    class(exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call move_alloc(this%exc_, upstream%exc_)
    this%needs_handling_ = .false.

  end subroutine exception_frame_propagate


  module subroutine checked_exception_frame_propagate(this, upstream, file, line)
    class(checked_exception_frame_t), intent(inout) :: this
    class(exception_frame_t), intent(inout) :: upstream
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_propagation_(this, upstream, frame_kinds%serial, frame_kinds%serial, file, line)
    call this%exception_frame_t%propagate(upstream, file, line)
    call upstream%record_propagation(file, line)

  end subroutine checked_exception_frame_propagate


  module subroutine exception_frame_catch(this, exc, file, line)
    class(exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call move_alloc(this%exc_, exc)
    this%needs_handling_ = .false.

  end subroutine exception_frame_catch


  module subroutine checked_exception_frame_catch(this, exc, file, line)
    class(checked_exception_frame_t), intent(inout) :: this
    type(exception_t), allocatable, intent(out) :: exc
    character(*), intent(in) :: file
    integer, intent(in) :: line

    call check_catch_(this, frame_kinds%serial, file, line)
    call this%exception_frame_t%catch(exc, file, line)

  end subroutine checked_exception_frame_catch


  module subroutine exception_frame_record_propagation(this, file, line)
    class(exception_frame_t), intent(inout) :: this
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (allocated(this%exc_)) then
      call this%exc_%propagation_path%add_step(source_location_t(file, line))
    end if

  end subroutine exception_frame_record_propagation


  pure module function exception_frame_exception_as_string(this) result(str)
    class(exception_frame_t), intent(in) :: this
    character(:), allocatable :: str

    if (allocated(this%exc_)) then
      str = this%exc_%as_string()
    else
      str = ""
    end if

  end function exception_frame_exception_as_string


  module subroutine checked_exception_frame_final(this)
    type(checked_exception_frame_t), intent(in) :: this

    call check_final_(this, frame_kinds%serial, this%init_location)

  end subroutine checked_exception_frame_final

end submodule fexcept_impl
