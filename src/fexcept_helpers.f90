! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

!> Helper routines shared by the implementations of the serial, MPI and coarray exception frames
!!
!! Internal module, only used by the implementation submodules.
!!
module fexcept_helpers
  use iso_fortran_env, only : error_unit
  use fexcept, only : exception_frame_t, source_location_t
  implicit none (type, external)

  private
  public :: frame_kind_t, frame_kinds
  public :: check_init_, check_raise_, check_catch_, check_propagation_, check_final_
  public :: detail_, exception_detail_, stop_


  !> Describes a kind of exception frames (serial, MPI, coarray) for diagnostic messages
  type :: frame_kind_t

    !> Name of the frame kind (in lower case, unless it starts with an abbreviation)
    character(32) :: name

    !> Indefinite article to use with the name
    character(2) :: article

    !> Infix of the frame initialization macro (FEXCEPT_<infix>INIT_FRAME)
    character(7) :: macro_infix

  end type frame_kind_t


  !> Enumeration of the frame kinds
  type :: frame_kinds_enum_

    !> Serial exception frames
    type(frame_kind_t) :: serial = frame_kind_t("exception frame", "an", "")

    !> MPI exception frames
    type(frame_kind_t) :: mpi = frame_kind_t("MPI exception frame", "an", "MPI_")

    !> Optional MPI exception frames in builds without MPI
    type(frame_kind_t) :: nompi = frame_kind_t("optional MPI exception frame", "an", "OPTMPI_")

    !> Coarray exception frames
    type(frame_kind_t) :: caf = frame_kind_t("coarray exception frame", "a", "CAF_")

  end type frame_kinds_enum_

  !> The frame kinds (frame_kinds%serial, frame_kinds%mpi, ...)
  type(frame_kinds_enum_), parameter :: frame_kinds = frame_kinds_enum_()

contains


  !> Checks a checked frame before its initialization
  subroutine check_init_(excf, frame_kind, init_location, file, line)
    class(exception_frame_t), intent(in) :: excf
    type(frame_kind_t), intent(in) :: frame_kind
    type(source_location_t), intent(in) :: init_location
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (excf%needs_handling()) then
      call stop_(capitalized_name_(frame_kind) // " which still needs handling passed to a routine&
          & (not handled after a previous call, or upstream frame passed on instead of a local&
          & downstream frame)"&
          & // detail_("detected at", source_location_t(file, line))&
          & // detail_("previously initialized at", init_location)&
          & // exception_detail_(excf))
    end if

  end subroutine check_init_


  !> Checks a checked frame before raising an exception in it
  subroutine check_raise_(excf, frame_kind, init_location, file, line)
    class(exception_frame_t), intent(in) :: excf
    type(frame_kind_t), intent(in) :: frame_kind
    type(source_location_t), intent(in) :: init_location
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (.not. excf%needs_handling()) then
      call stop_("Raising an exception in " // name_with_article_(frame_kind) // " which has not&
          & been initialized (missing " // init_macro_(frame_kind) // "?)"&
          & // detail_("detected at", source_location_t(file, line)))
    end if
    if (excf%has_exception()) then
      call stop_("Raising an exception in " // name_with_article_(frame_kind) // " which already&
          & contains one"&
          & // detail_("detected at", source_location_t(file, line))&
          & // detail_("initialized at", init_location)&
          & // exception_detail_(excf))
    end if

  end subroutine check_raise_


  !> Checks a checked frame before catching its exception
  subroutine check_catch_(excf, frame_kind, file, line)
    class(exception_frame_t), intent(in) :: excf
    type(frame_kind_t), intent(in) :: frame_kind
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (.not. excf%needs_handling()) then
      call stop_("Catching from " // name_with_article_(frame_kind) // " which has not been&
          & initialized (missing " // init_macro_(frame_kind) // " in the called routine?)"&
          & // detail_("detected at", source_location_t(file, line)))
    end if

  end subroutine check_catch_


  !> Checks the frames of a propagation from a checked frame
  !!
  !! The upstream frame may be a serial one or one of the same kind as the downstream frame, as
  !! specified by frame_kind_up.
  !!
  subroutine check_propagation_(excf_down, excf_up, frame_kind_down, frame_kind_up, file, line)
    class(exception_frame_t), intent(in) :: excf_down
    class(exception_frame_t), intent(in) :: excf_up
    type(frame_kind_t), intent(in) :: frame_kind_down
    type(frame_kind_t), intent(in) :: frame_kind_up
    character(*), intent(in) :: file
    integer, intent(in) :: line

    if (.not. excf_down%needs_handling()) then
      call stop_("Propagating from " // name_with_article_(frame_kind_down) // " which has not been&
          & initialized (missing " // init_macro_(frame_kind_down) // " in the called routine?)"&
          & // detail_("detected at", source_location_t(file, line)))
    end if
    if (.not. excf_up%needs_handling()) then
      call stop_("Propagating into " // name_with_article_(frame_kind_up) // " which has not been&
          & initialized (missing " // init_macro_(frame_kind_up) // " in the current routine?)"&
          & // detail_("detected at", source_location_t(file, line)))
    end if
    if (excf_up%has_exception()) then
      call stop_("Propagating exception status would overwrite an already existing one in the&
          & upstream exception frame"&
          & // detail_("detected at", source_location_t(file, line))&
          & // exception_detail_(excf_up))
    end if

  end subroutine check_propagation_


  !> Checks a checked frame going out of scope
  subroutine check_final_(excf, frame_kind, init_location)
    class(exception_frame_t), intent(in) :: excf
    type(frame_kind_t), intent(in) :: frame_kind
    type(source_location_t), intent(in) :: init_location

    if (excf%needs_handling()) then
      call stop_("Unhandled " // trim(frame_kind%name) // " (neither caught nor propagated) went&
          & out of scope"&
          & // detail_("initialized at", init_location)&
          & // exception_detail_(excf))
    end if

  end subroutine check_final_


  !> Line with a labeled location for diagnostic messages
  pure function detail_(label, location) result(str)
    character(*), intent(in) :: label
    type(source_location_t), intent(in) :: location
    character(:), allocatable :: str

    str = new_line("a") // label // " " // location%as_string()

  end function detail_


  !> Lines describing the exception of a frame for diagnostic messages (empty if there is none)
  pure function exception_detail_(excf) result(str)
    class(exception_frame_t), intent(in) :: excf
    character(:), allocatable :: str

    str = ""
    if (excf%has_exception()) then
      str = new_line("a") // "contained exception: " // excf%exception_as_string()
    end if

  end function exception_detail_


  !> Stops the program with a (non-constant) message
  !!
  !! The message is written in a single write statement before stopping (instead of using it as stop
  !! code), as some parallel runtimes (e.g. gfortran's coarray runtime with -fcoarray=shared)
  !! interleave the stop codes of the stopping processes character-wise.
  !!
  subroutine stop_(msg)
    character(*), intent(in) :: msg

    write(error_unit, "(a)") msg
    flush(error_unit)
    error stop 1

  end subroutine stop_


  ! Name of the frame kind with its first letter capitalized (to start a sentence with it)
  pure function capitalized_name_(frame_kind) result(str)
    type(frame_kind_t), intent(in) :: frame_kind
    character(:), allocatable :: str

    integer, parameter :: shift = iachar("A") - iachar("a")

    str = trim(frame_kind%name)
    if (lge(str(1:1), "a") .and. lle(str(1:1), "z")) str(1:1) = achar(iachar(str(1:1)) + shift)

  end function capitalized_name_


  ! Name of the frame kind preceded by its indefinite article
  pure function name_with_article_(frame_kind) result(str)
    type(frame_kind_t), intent(in) :: frame_kind
    character(:), allocatable :: str

    str = trim(frame_kind%article) // " " // trim(frame_kind%name)

  end function name_with_article_


  ! Name of the frame initialization macro of the frame kind
  pure function init_macro_(frame_kind) result(str)
    type(frame_kind_t), intent(in) :: frame_kind
    character(:), allocatable :: str

    str = "FEXCEPT_" // trim(frame_kind%macro_infix) // "INIT_FRAME"

  end function init_macro_

end module fexcept_helpers
