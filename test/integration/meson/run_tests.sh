#!/usr/bin/env bash
# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Test of the Meson build: builds the Meson projects of the examples (using FExcept as subproject)
# and runs the examples.
#
# Usage: run_tests.sh [BUILDTYPE] [serial|mpi|coarray]
#
# BUILDTYPE: Meson build type (debug or release, default: debug). The FExcept debug checks are
#   enabled in debug builds.
# serial|mpi|coarray: Whether to test the serial examples only or the MPI or coarray examples as well
#   (default: serial). The optional MPI example is built without MPI and, in mode mpi, also with MPI.
#   The number of MPI processes can be set via the environment variable FEXCEPT_TEST_MPI_NPROCS, the
#   number of images via FEXCEPT_TEST_COARRAY_NIMAGES (default: 4). The compiler is selected via the
#   environment variable FC.
#
# The example projects are copied into a temporary directory. By default, they use the FExcept
# source tree as subproject (via a symbolic link). If the environment variable FEXCEPT_TEST_FROM_GIT
# is set to 1, they clone the current commit (HEAD) of the FExcept repository instead (via a wrap
# file), as Meson projects using FExcept do.
#
# The examples end with an (intentionally) unhandled exception, so their output is checked instead
# of the exit code.

set -euo pipefail

buildtype="${1:-debug}"
mode="${2:-serial}"

testdir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
rootdir="$(cd "${testdir}/../../.." && pwd)"
check_output="${testdir}/../../scripts/check_output.py"
nprocs="${FEXCEPT_TEST_MPI_NPROCS:-4}"
nimages="${FEXCEPT_TEST_COARRAY_NIMAGES:-4}"

workdir="$(mktemp -d)"
trap 'rm -rf "${workdir}"' EXIT

failed=0

# Copies an example project into the work directory, builds it and changes into its build directory
#
# Arguments: example project (folder name in example/), name of the copy, further arguments for
#   meson setup
setup_project() {
  local project="$1" name="$2"
  shift 2
  local projectdir="${workdir}/${name}"
  echo "=== Building ${name}"
  mkdir -p "${projectdir}/subprojects"
  cp -r "${rootdir}/example/${project}/app" "${rootdir}/example/${project}/meson.build" \
      "${projectdir}/"
  if [[ -f "${rootdir}/example/${project}/meson.options" ]]; then
    cp "${rootdir}/example/${project}/meson.options" "${projectdir}/"
  fi
  if [[ "${FEXCEPT_TEST_FROM_GIT:-0}" == "1" ]]; then
    printf '[wrap-git]\nurl = file://%s\nrevision = %s\n' \
        "${rootdir}" "$(git -C "${rootdir}" rev-parse HEAD)" > "${projectdir}/subprojects/fexcept.wrap"
  else
    ln -s "${rootdir}" "${projectdir}/subprojects/fexcept"
  fi
  # The fallback is forced, so that the subproject is used, even if FExcept is installed
  meson setup "${projectdir}/_build" "${projectdir}" --wrap-mode forcefallback \
      --buildtype "${buildtype}" "$@" > "${projectdir}/setup.log" 2>&1 \
      || { cat "${projectdir}/setup.log"; return 1; }
  meson compile -C "${projectdir}/_build" > "${projectdir}/compile.log" 2>&1 \
      || { cat "${projectdir}/compile.log"; return 1; }
  cd "${projectdir}/_build"
}

# Runs an example (if it was built) and checks its output
#
# Arguments: example name, regular expression for the output, launcher (optional, may be several
#   arguments)
run_example() {
  local example="$1" regex="$2"
  shift 2
  if [[ ! -x "${example}" ]]; then
    echo "--- ${example}: not built, skipped"
    return
  fi
  echo "--- ${example}"
  if ! python3 "${check_output}" "${regex}" "$@" "./${example}"; then
    echo "FAILED: ${example}"
    failed=1
  fi
}

msg='Message: Exception raised for demonstration'

setup_project serial serial
run_example simple "${msg}"'\nLocation: [^\n]*simple.F90:[0-9]+'
run_example simple_fypp "${msg}"'\nLocation: [^\n]*simple_fypp.fypp:[0-9]+'

setup_project optmpi optmpi_nompi
run_example simple "${msg}"
run_example simple_fypp "${msg}"

if [[ "${mode}" == "mpi" ]]; then
  setup_project mpi mpi
  run_example simple "${msg}" mpiexec -n "${nprocs}"
  run_example groups 'Message: Error on rank [0-9]+ of group [0-9]+' mpiexec -n "${nprocs}"
  run_example simple_fypp "${msg}" mpiexec -n "${nprocs}"

  setup_project optmpi optmpi_mpi -Dmpi=true
  run_example simple "${msg}" mpiexec -n "${nprocs}"
  run_example simple_fypp "${msg}" mpiexec -n "${nprocs}"
fi

if [[ "${mode}" == "coarray" ]]; then
  export GFORTRAN_NUM_IMAGES="${nimages}" FOR_COARRAY_NUM_IMAGES="${nimages}"
  export NAGFORTRAN_NUM_IMAGES="${nimages}"
  setup_project coarray coarray
  run_example simple "${msg}"
  run_example teams 'Message: Error on image [0-9]+ of team [0-9]+'
  run_example simple_fypp "${msg}"
fi

if (( failed )); then
  echo "Some Meson tests failed"
  exit 1
fi
echo "All Meson tests passed"
