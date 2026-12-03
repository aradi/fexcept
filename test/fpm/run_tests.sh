#!/usr/bin/env bash
# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

# Test of the fpm build: builds the examples in fpm projects using FExcept as dependency and runs them.
#
# Usage: run_tests.sh [PROFILE] [serial|mpi]
#
# PROFILE: fpm profile (debug or release, default: debug). The FExcept debug checks are enabled in
#   the debug profile.
# serial|mpi: Whether to test the serial exceptions only or the MPI exceptions as well (default:
#   serial). The number of MPI processes can be set via the environment variable
#   FEXCEPT_TEST_MPI_NPROCS (default: 4).
#
# The projects use the FExcept source tree (path dependency). The CI replaces it by a git dependency
# on the tested commit, as fpm projects using FExcept would do.
#
# The examples end with an (intentionally) unhandled exception, so their output is checked instead
# of the exit code.

set -euo pipefail

profile="${1:-debug}"
mode="${2:-serial}"

testdir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
check_output="${testdir}/../scripts/check_output.py"

fpm_args=(--profile "${profile}")
if [[ "${profile}" == "debug" ]]; then
  fpm_args+=(--flag "-DFEXCEPT_DEBUG=1")
fi

failed=0

# Runs an example via fpm and checks its output
#
# Arguments: example name, regular expression for the output, further arguments for fpm run
run_example() {
  local example="$1" regex="$2"
  shift 2
  echo "=== ${PWD##*/}/${example}"
  if ! python3 "${check_output}" "${regex}" fpm run "${fpm_args[@]}" "$@" "${example}"; then
    echo "FAILED: ${PWD##*/}/${example}"
    failed=1
  fi
}

cd "${testdir}/serial"
fpm build "${fpm_args[@]}"
run_example simple 'Message: Exception raised for demonstration\nLocation: [^\n]*simple.F90:[0-9]+'

if [[ "${mode}" == "mpi" ]]; then
  runner=(--runner "mpiexec -n ${FEXCEPT_TEST_MPI_NPROCS:-4}")
  cd "${testdir}/mpi"
  fpm build "${fpm_args[@]}"
  run_example simple 'Message: Exception raised for demonstration' "${runner[@]}"
  run_example groups 'Message: Error on rank [0-9]+ of group [0-9]+' "${runner[@]}"
fi

if (( failed )); then
  echo "Some fpm tests failed"
  exit 1
fi
echo "All fpm tests passed"
