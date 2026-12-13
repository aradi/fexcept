#!/usr/bin/env bash
# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Test of the fpm build: builds the fpm projects of the examples (using FExcept as dependency) and
# runs the examples.
#
# Usage: run_tests.sh [PROFILE] [serial|mpi|coarray]
#
# PROFILE: fpm profile (debug or release, default: debug). The FExcept debug checks are enabled in
#   the debug profile.
# serial|mpi|coarray: Whether to test the serial examples only or the MPI or coarray examples as well
#   (default: serial). The number of MPI processes can be set via the environment variable
#   FEXCEPT_TEST_MPI_NPROCS, the number of images via FEXCEPT_TEST_COARRAY_NIMAGES (default: 4).
#   The compiler is selected via the environment variable FPM_FC (the coarray test supports gfortran
#   with -fcoarray=shared and ifx).
#
# The example projects are copied into a temporary directory. By default, they use the FExcept
# source tree (path dependency). If the environment variable FEXCEPT_TEST_FROM_GIT is set to 1, they
# use the current commit (HEAD) of the FExcept repository instead (git dependency), as fpm projects
# using FExcept do.
#
# The examples end with an (intentionally) unhandled exception, so their output is checked instead
# of the exit code.

set -euo pipefail

profile="${1:-debug}"
mode="${2:-serial}"

testdir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
rootdir="$(cd "${testdir}/../../.." && pwd)"
check_output="${testdir}/../../scripts/check_output.py"

# Keys of the FExcept dependency replacing the git URL and branch in the example manifests
if [[ "${FEXCEPT_TEST_FROM_GIT:-0}" == "1" ]]; then
  dependency=("git = \"file://${rootdir}\"" "rev = \"$(git -C "${rootdir}" rev-parse HEAD)\"")
else
  dependency=("path = \"${rootdir}\"")
fi

fpm_args=()
if [[ "${profile}" == "debug" ]]; then
  fpm_args+=(--flag "-DFEXCEPT_DEBUG=1")
fi

workdir="$(mktemp -d)"
trap 'rm -rf "${workdir}"' EXIT

failed=0

# Copies an example project into the work directory, lets it use the tested FExcept, builds it and
# changes into it. Sets run_args, the arguments for building and running it.
#
# Arguments: example project (folder name in example/), name of the copy (default: the project),
#   suffix of the profile name (optional, e.g. -mpi for the profile debug-mpi)
setup_project() {
  local project="$1" name="${2:-$1}" suffix="${3:-}"
  local projectdir="${workdir}/${name}"
  echo "=== Building ${name}"
  mkdir -p "${projectdir}"
  cp -r "${rootdir}/example/${project}/app" "${projectdir}/"
  # The dependency is given either as inline table (keys separated by commas) or as table (keys on
  # separate lines)
  python3 - "${rootdir}/example/${project}/fpm.toml" "${projectdir}/fpm.toml" "${dependency[@]}" \
      <<'PYTHON'
import sys
source, target, keys = sys.argv[1], sys.argv[2], sys.argv[3:]
original = ('git = "https://github.com/aradi/fexcept.git"', 'branch = "main"')
text = open(source).read()
for separator in (", ", "\n"):
    text = text.replace(separator.join(original), separator.join(keys))
if "github.com/aradi/fexcept" in text:
    sys.exit(f"Unexpected FExcept dependency in {source}")
open(target, "w").write(text)
PYTHON
  cd "${projectdir}"
  run_args=(--profile "${profile}${suffix}" "${fpm_args[@]}")
  fpm build "${run_args[@]}"
}

# Runs an example via fpm and checks its output
#
# Arguments: example name, regular expression for the output, further arguments for fpm run
run_example() {
  local example="$1" regex="$2"
  shift 2
  echo "--- ${example}"
  if ! python3 "${check_output}" "${regex}" fpm run "${run_args[@]}" "$@" "${example}"; then
    echo "FAILED: ${example}"
    failed=1
  fi
}

msg='Message: Exception raised for demonstration'

setup_project serial
run_example simple "${msg}"'\nLocation: [^\n]*simple.F90:[0-9]+'

setup_project optmpi optmpi_nompi -nompi
run_example simple "${msg}"

if [[ "${mode}" == "mpi" ]]; then
  runner=(--runner "mpiexec -n ${FEXCEPT_TEST_MPI_NPROCS:-4}")
  setup_project mpi
  run_example simple "${msg}" "${runner[@]}"
  run_example groups 'Message: Error on rank [0-9]+ of group [0-9]+' "${runner[@]}"

  setup_project optmpi optmpi_mpi -mpi
  run_example simple "${msg}" "${runner[@]}"
fi

if [[ "${mode}" == "coarray" ]]; then
  nimages="${FEXCEPT_TEST_COARRAY_NIMAGES:-4}"
  export GFORTRAN_NUM_IMAGES="${nimages}" FOR_COARRAY_NUM_IMAGES="${nimages}"
  export NAGFORTRAN_NUM_IMAGES="${nimages}"
  setup_project coarray
  run_example simple "${msg}"
  run_example teams 'Message: Error on image [0-9]+ of team [0-9]+'
fi

if (( failed )); then
  echo "Some fpm tests failed"
  exit 1
fi
echo "All fpm tests passed"
