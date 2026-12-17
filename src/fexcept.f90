! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

!> API of the FExcept library for serial builds
module fexcept
  implicit none

  private
  public :: error_t, general_error_t, stop_request_t, peer_request_t
  public :: source_location_t, propagation_path_t
  public :: exception_t
  public :: exception_frame_t, checked_exception_frame_t


  !> Base type for all errors
  type, abstract :: error_t
  contains
    procedure(error_as_string), deferred :: as_string
  end type error_t


  abstract interface
  !> Represents the error as a string
    pure function error_as_string(this) result(str)
      import :: error_t
      implicit none

      !> Instance
      class(error_t), intent(in) :: this

      !> String representation of the error
      character(:), allocatable :: str

    end function error_as_string
  end interface


  !> Generic error carrying a message and an error code
  !!
  !! The code is meant for wrapping status values for simple cases. Errors that callers are expected
  !! to distinguish and handle should rather be represented by dedicated types extending error_t,
  !! and treated by type-based dispatch via select type.
  !!
  type, extends(error_t) :: general_error_t

    !> Message with information about the reason of the error
    character(:), allocatable :: message

    !> Error code (0: no specific code)
    integer :: code = 0

  contains
    procedure :: as_string => general_error_as_string
  end type general_error_t


  !> Special error signaling a request to terminate the program normally (without failure)
  !!
  !! It can be propagated up like any error and type-detected on the top level to terminate
  !! normally.
  !!
  type, extends(error_t) :: stop_request_t

    !> Optional message with information about the reason of the stop request
    character(:), allocatable :: message

  contains
    procedure :: as_string => stop_request_as_string
  end type stop_request_t


  !> Placeholder on peers without an own exception while some other peers had one (of any kind)
  !!
  !! Created during the synchronization of parallel exception frames (e.g. MPI).
  !!
  type, extends(error_t) :: peer_request_t
  contains
    procedure :: as_string => peer_request_as_string
  end type peer_request_t


  !> Contains a location in the source
  type :: source_location_t

    !> File
    character(:), allocatable :: file

    !> Source line
    integer :: line = 0

  contains
    procedure :: as_string => source_location_as_string
  end type source_location_t


  !> Path of an exception from the location where it was raised upwards (propagation steps)
  !!
  !! The way the steps are stored is an implementation detail; access them via the type-bound
  !! procedures only.
  !!
  type :: propagation_path_t
    private

    !> Buffer for the locations of the propagation steps (unallocated if no step was recorded).
    !! Only the first nsteps entries are valid.
    type(source_location_t), allocatable :: locations(:)

    !> Number of recorded propagation steps
    integer :: nsteps = 0

  contains
    procedure :: get_length => propagation_path_get_length
    procedure :: get_location => propagation_path_get_location
    procedure :: add_step => propagation_path_add_step
    procedure :: as_string => propagation_path_as_string
  end type propagation_path_t


  !> Exception storing the error with information about the location of its origin
  type :: exception_t

    !> The error
    class(error_t), allocatable :: error

    !> The source location of the error
    type(source_location_t) :: location

    !> Propagation steps in the order they were taken (empty if propagation was not recorded).
    !! Currently only recorded by checked exception frames.
    type(propagation_path_t) :: propagation_path

  contains
    procedure :: as_string => exception_as_string
  end type exception_t


  !> Exception frame carrying the exception status upstream (from a routine to its caller).
  !!
  !! The frame does not need handling by default and can be passed directly to a downstream routine.
  !! The receiving routine must initialize it via init() (FEXCEPT_INIT_UP_FRAME) as its first
  !! statement. From then on, the frame needs handling: the caller must catch or propagate it.
  !!
  !! This type carries out no checks. Code compiled in debug mode declares its (downstream) frames
  !! as checked_exception_frame_t instead (via FEXCEPT_DOWN_FRAME_TYPE). Responsibility for
  !! handling a frame lies with the code declaring it, so a frame declared in production code never
  !! stops the program, even if it is passed to debug code.
  !!
  !! Consumers are supposed to interact with the frames via the macros only.
  !!
  type :: exception_frame_t

    !> The exception, if one was raised
    type(exception_t), allocatable, private :: exc_

    !> Whether the frame has been initialized by the called routine and not been handled yet
    logical, private :: needs_handling_ = .false.

  contains
    procedure :: has_exception => exception_frame_has_exception
    procedure :: needs_handling => exception_frame_needs_handling
    procedure :: init => exception_frame_init
    procedure :: raise_error => exception_frame_raise_error
    procedure :: raise_exception => exception_frame_raise_exception
    procedure :: propagate => exception_frame_propagate
    procedure :: catch => exception_frame_catch
    procedure :: record_propagation => exception_frame_record_propagation
    procedure :: exception_as_string => exception_frame_exception_as_string
  end type exception_frame_t


  !> Exception frame declared in code compiled in debug mode
  !!
  !! Checks every operation on the frame and stops the program on misuse. In particular, it stops
  !! the program if it is passed to a routine or goes out of scope without having been handled.
  !!
  type, extends(exception_frame_t) :: checked_exception_frame_t

    !> Location of the last initialization (FEXCEPT_INIT_UP_FRAME in the called routine)
    type(source_location_t), private :: init_location

  contains
    procedure :: init => checked_exception_frame_init
    procedure :: raise_exception => checked_exception_frame_raise_exception
    procedure :: propagate => checked_exception_frame_propagate
    procedure :: catch => checked_exception_frame_catch
    final :: checked_exception_frame_final
  end type checked_exception_frame_t


  interface

    !> Represents the error as a string for user output
    pure module function general_error_as_string(this) result(str)

      !> Instance
      class(general_error_t), intent(in) :: this

      !> String representation of the error
      character(:), allocatable :: str

    end function general_error_as_string


    !> Represents the stop request as a string for user output
    pure module function stop_request_as_string(this) result(str)

      !> Instance
      class(stop_request_t), intent(in) :: this

      !> String representation
      character(:), allocatable :: str

    end function stop_request_as_string


    !> Represents the peer request as a string for user output
    pure module function peer_request_as_string(this) result(str)

      !> Instance
      class(peer_request_t), intent(in) :: this

      !> String representation
      character(:), allocatable :: str

    end function peer_request_as_string


    !> Represents the location in the source as string for user output
    pure module function source_location_as_string(this) result(str)

      !> Instance
      class(source_location_t), intent(in) :: this

      !> String representation
      character(:), allocatable :: str

    end function source_location_as_string


    !> Number of propagation steps in the path
    pure module function propagation_path_get_length(this) result(length)

      !> Instance
      class(propagation_path_t), intent(in) :: this

      !> Number of steps (0 if no steps were recorded)
      integer :: length

    end function propagation_path_get_length


    !> Location of a given propagation step
    pure module function propagation_path_get_location(this, ind) result(location)

      !> Instance
      class(propagation_path_t), intent(in) :: this

      !> Index of the step (1 <= ind <= get_length())
      integer, intent(in) :: ind

      !> Location of the step
      type(source_location_t) :: location

    end function propagation_path_get_location


    !> Appends a propagation step to the path
    pure module subroutine propagation_path_add_step(this, location)

      !> Instance
      class(propagation_path_t), intent(inout) :: this

      !> Location of the step
      type(source_location_t), intent(in) :: location

    end subroutine propagation_path_add_step


    !> Represents the propagation path as a string for user output
    !!
    !! Contains one line for each step (empty string if no steps were recorded).
    !!
    pure module function propagation_path_as_string(this) result(str)

      !> Instance
      class(propagation_path_t), intent(in) :: this

      !> String representation
      character(:), allocatable :: str

    end function propagation_path_as_string


    !> Represents the exception as a string for user output
    !!
    !! Contains the error, the location where it was raised and the recorded propagation steps
    !! (one per line).
    !!
    pure module function exception_as_string(this) result(str)

      !> Instance
      class(exception_t), intent(in) :: this

      !> String representation
      character(:), allocatable :: str

    end function exception_as_string


    !> Whether the frame contains an exception
    pure module function exception_frame_has_exception(this) result(has_exception)

      !> Instance
      class(exception_frame_t), intent(in) :: this

      !> Whether an exception is present
      logical :: has_exception

    end function exception_frame_has_exception


    !> Whether the frame has been initialized and not been handled (caught or propagated) yet
    pure module function exception_frame_needs_handling(this) result(needs_handling)

      !> Instance
      class(exception_frame_t), intent(in) :: this

      !> Whether the frame needs handling
      logical :: needs_handling

    end function exception_frame_needs_handling


    !> Initializes the upstream frame (which then needs handling by the caller)
    !!
    !! Should be invoked through the macro FEXCEPT_INIT_UP_FRAME
    !!
    module subroutine exception_frame_init(this, file, line)

      !> Instance (upstream exception frame)
      class(exception_frame_t), intent(inout) :: this

      !> File of the initialization
      character(*), intent(in) :: file

      !> Line of the initialization
      integer, intent(in) :: line

    end subroutine exception_frame_init


    !> Raises an exception created from an error
    !!
    !! Should be invoked through the macro FEXCEPT_RAISE_ERROR
    !!
    module subroutine exception_frame_raise_error(this, error, file, line)

      !> Instance (upstream exception frame)
      class(exception_frame_t), intent(inout) :: this

      !> Error to raise
      class(error_t), intent(in) :: error

      !> File where the error occurred
      character(*), intent(in) :: file

      !> Line where the error occurred
      integer, intent(in) :: line

    end subroutine exception_frame_raise_error


    !> Raises an existing exception by moving it into the frame
    !!
    !! If the exception is not allocated, the exception status of the frame remains unchanged.
    !!
    !! Should be invoked through the macro FEXCEPT_RAISE_EXCEPTION
    !!
    module subroutine exception_frame_raise_exception(this, exc, file, line)

      !> Instance (upstream exception frame)
      class(exception_frame_t), intent(inout) :: this

      !> Exception to raise (unallocated if there is none). Unallocated on exit.
      type(exception_t), allocatable, intent(inout) :: exc

      !> File of the raise, used as location only if the exception does not carry one yet
      character(*), intent(in) :: file

      !> Line of the raise, used as location only if the exception does not carry one yet
      integer, intent(in) :: line

    end subroutine exception_frame_raise_exception


    !> Propagates the exception status to the upstream frame (handling this frame)
    !!
    !! Should be invoked through the macro FEXCEPT_PROPAGATE
    !!
    module subroutine exception_frame_propagate(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(exception_frame_t), intent(inout) :: this

      !> Upstream exception frame
      class(exception_frame_t), intent(inout) :: upstream

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine exception_frame_propagate


    !> Catches the exception (if any) for local handling (handling the frame)
    !!
    !! Should be invoked through the macro FEXCEPT_CATCH
    !!
    module subroutine exception_frame_catch(this, exc, file, line)

      !> Instance (downstream exception frame)
      class(exception_frame_t), intent(inout) :: this

      !> Exception on exit (unallocated if there was none)
      type(exception_t), allocatable, intent(out) :: exc

      !> File of the catch
      character(*), intent(in) :: file

      !> Line of the catch
      integer, intent(in) :: line

    end subroutine exception_frame_catch


    !> Records a propagation step in the contained exception (if any)
    module subroutine exception_frame_record_propagation(this, file, line)

      !> Instance
      class(exception_frame_t), intent(inout) :: this

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine exception_frame_record_propagation


    !> Represents the contained exception (if any) as a string (empty string if there is none)
    !!
    !! Needed by frame types wrapping an exception frame (e.g. the MPI exception frames) for their
    !! diagnostic messages.
    !!
    pure module function exception_frame_exception_as_string(this) result(str)

      !> Instance
      class(exception_frame_t), intent(in) :: this

      !> String representation of the contained exception
      character(:), allocatable :: str

    end function exception_frame_exception_as_string


    !> Initializes the upstream frame after checking that it does not need handling
    !!
    !! A frame which still needs handling has been passed on without having been handled: either it
    !! was passed to a routine again after a previous call, or a routine passed its own upstream
    !! frame directly to another routine instead of using a local downstream frame.
    !!
    !! Should be invoked through the macro FEXCEPT_INIT_UP_FRAME
    !!
    module subroutine checked_exception_frame_init(this, file, line)

      !> Instance (upstream exception frame)
      class(checked_exception_frame_t), intent(inout) :: this

      !> File of the initialization
      character(*), intent(in) :: file

      !> Line of the initialization
      integer, intent(in) :: line

    end subroutine checked_exception_frame_init


    !> Raises an existing exception after checking the frame
    !!
    !! If the exception is not allocated, the exception status of the frame remains unchanged. If
    !! the exception already carries a location (re-raise), the location of the raise is recorded as
    !! a propagation step.
    !!
    !! Should be invoked through the macro FEXCEPT_RAISE_EXCEPTION
    !!
    module subroutine checked_exception_frame_raise_exception(this, exc, file, line)

      !> Instance (upstream exception frame)
      class(checked_exception_frame_t), intent(inout) :: this

      !> Exception to raise (unallocated if there is none). Unallocated on exit.
      type(exception_t), allocatable, intent(inout) :: exc

      !> File of the raise (location of the exception if it does not carry one yet)
      character(*), intent(in) :: file

      !> Line of the raise (location of the exception if it does not carry one yet)
      integer, intent(in) :: line

    end subroutine checked_exception_frame_raise_exception


    !> Propagates the exception status after checking both frames
    !!
    !! The downstream frame was declared by the code carrying out the propagation, so the checks of
    !! the upstream frame are carried out whenever that code was compiled in debug mode,
    !! independent of the type of the upstream frame.
    !!
    !! The propagation step is recorded in the propagated exception (if any).
    !!
    !! Should be invoked through the macro FEXCEPT_PROPAGATE
    !!
    module subroutine checked_exception_frame_propagate(this, upstream, file, line)

      !> Instance (downstream exception frame)
      class(checked_exception_frame_t), intent(inout) :: this

      !> Upstream exception frame
      class(exception_frame_t), intent(inout) :: upstream

      !> File of the propagation
      character(*), intent(in) :: file

      !> Line of the propagation
      integer, intent(in) :: line

    end subroutine checked_exception_frame_propagate


    !> Catches the exception after checking the frame
    !!
    !! Should be invoked through the macro FEXCEPT_CATCH
    !!
    module subroutine checked_exception_frame_catch(this, exc, file, line)

      !> Instance (downstream exception frame)
      class(checked_exception_frame_t), intent(inout) :: this

      !> Exception on exit (unallocated if there was none)
      type(exception_t), allocatable, intent(out) :: exc

      !> File of the catch
      character(*), intent(in) :: file

      !> Line of the catch
      integer, intent(in) :: line

    end subroutine checked_exception_frame_catch


    !> Finalizer of the checked frame, triggering ERROR STOP if the frame still needs handling
    module subroutine checked_exception_frame_final(this)

      !> Instance
      type(checked_exception_frame_t), intent(in) :: this

    end subroutine checked_exception_frame_final

  end interface

end module fexcept
