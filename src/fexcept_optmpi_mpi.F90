! This file is part of FExcept
! SPDX-FileCopyrightText: The FExcept authors
! SPDX-License-Identifier: BSD-2-Clause-Patent

! Compiled only if MPI support is requested (the build systems define FEXCEPT_WITH_MPI then)
#ifdef FEXCEPT_WITH_MPI

!> API of the FExcept library for code with optional MPI parallelism, compiled with MPI
!!
!! Exports the same names as fexcept_optmpi_nompi. The optional MPI frames are the MPI exception
!! frames, so they can be passed to code using fexcept_mpi directly.
!!
module fexcept_optmpi_mpi
  use fexcept_mpi, only : checked_exception_frame_t,&
      & checked_optmpi_exception_frame_t => checked_mpi_exception_frame_t, error_t,&
      & exception_frame_t, exception_t, general_error_t,&
      & optmpi_exception_frame_t => mpi_exception_frame_t, peer_request_t, propagation_info_t,&
      & source_location_t, stop_request_t
  implicit none (type, external)

  private
  public :: error_t, general_error_t, stop_request_t, peer_request_t, exception_t
  public :: source_location_t, propagation_info_t
  public :: exception_frame_t, checked_exception_frame_t
  public :: optmpi_exception_frame_t, checked_optmpi_exception_frame_t

end module fexcept_optmpi_mpi

#endif
