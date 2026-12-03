# This file is part of FExcept
# SPDX-FileCopyrightText: The FExcept authors
# SPDX-License-Identifier: BSD-2-Clause-Patent

"""Runs a command and checks whether its output matches a regular expression.

Usage: check_output.py REGEX COMMAND [ARGS...]

The exit code of the command is ignored. Exits with 0 if the regular expression matches the
combined standard output and standard error of the command, and with 1 otherwise.
"""

import re
import subprocess
import sys


def main():
    if len(sys.argv) < 3:
        sys.exit("Usage: check_output.py REGEX COMMAND [ARGS...]")
    regex, command = sys.argv[1], sys.argv[2:]
    result = subprocess.run(
        command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, check=False
    )
    print(result.stdout)
    if re.search(regex, result.stdout) is None:
        print(f"Output does not match regular expression: {regex!r}")
        sys.exit(1)


if __name__ == "__main__":
    main()
