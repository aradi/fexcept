<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# Building and installing FExcept

An installed FExcept is only needed when using it via `find_package()` in CMake
or via pkg-config. Otherwise, CMake (via `FetchContent`), Meson and fpm can
fetch and build FExcept automatically as part of your project (see the
[README](../README.md#obtaining-fexcept)).


## Build options

FExcept is built and installed with CMake. The relevant options are:

| Option | Default | Meaning |
|--------|---------|---------|
| `CMAKE_BUILD_TYPE` | `RelWithDebInfo` | `Debug` enables the debug checks in the tests and examples. **Note:** Use `Debug` only when developing FExcept itself. Consumers should use a production build of the library, whether or not they enable the debug checks in their own code. |
| `FEXCEPT_WITH_MPI`          | `OFF`                      | Builds the MPI exceptions (`fexcept_mpi`). Can not be combined with `FEXCEPT_WITH_COARRAY`. |
| `FEXCEPT_WITH_COARRAY`      | `OFF`                      | Builds the coarray exceptions (`fexcept_coarray`). All FExcept libraries are then compiled with the coarray flags. Can not be combined with `FEXCEPT_WITH_MPI`. |
| `FEXCEPT_COARRAY_FLAGS`     | empty (no defaults)        | Compiler and linker flags enabling coarrays, which select the coarray runtime (e.g. `-fcoarray=shared` for gfortran, `-coarray=shared` for the Intel compilers, `-coarray` for NAG). Must be set, unless the compiler needs no flags. |
| `FEXCEPT_COARRAY_LINK_LIBRARIES` | empty                     | Libraries (linker flags) for coarray programs, added after the object files and the other libraries (e.g. `-lcaf_mpi` for gfortran with OpenCoarrays and `FEXCEPT_COARRAY_FLAGS=-fcoarray=lib`) |
| `FEXCEPT_BUILD_EXAMPLES`    | `ON` for the top-level project | Builds the examples                                         |
| `FEXCEPT_BUILD_TESTS`       | `ON` for the top-level project | Builds the tests (MPI tests only with `FEXCEPT_WITH_MPI`, coarray tests only with `FEXCEPT_WITH_COARRAY`) |
| `FEXCEPT_INSTALL`           | `ON` for the top-level project | Installs the libraries, module files and package files      |
| `FEXCEPT_TEST_MPI_NPROCS`   | `4`                        | Number of MPI processes for the MPI tests                   |
| `FEXCEPT_TEST_COARRAY_NIMAGES` | `4`                     | Number of images for the coarray tests                      |
| `FEXCEPT_TEST_COARRAY_LAUNCHER` | empty                  | Launcher for the coarray tests (e.g. `cafrun;-n;4` for OpenCoarrays) |
| `FEXCEPT_TEST_KNOWN_COMPILER_BUGS` | `OFF`               | Runs the tests which are known to fail due to bugs of the compiler used (otherwise they are reported as not run) |

The MPI tests are started via the launcher found by CMake's FindMPI module. It
can be changed via its cache variables `MPIEXEC_EXECUTABLE`,
`MPIEXEC_NUMPROC_FLAG`, `MPIEXEC_PREFLAGS` and `MPIEXEC_POSTFLAGS` (e.g.
`-DMPIEXEC_PREFLAGS=--oversubscribe`).


## Variants

FExcept can be built in three variants, which differ in the parallel exceptions
they provide (the serial exceptions are always included):

| Variant          | Options | Libraries |
|------------------|---------|-----------|
| Serial only      | none    | `fexcept` |
| Serial + MPI     | `-DFEXCEPT_WITH_MPI=ON` | `fexcept`, `fexcept_mpi` |
| Serial + coarray | `-DFEXCEPT_WITH_COARRAY=ON -DFEXCEPT_COARRAY_FLAGS=<flags>` | `fexcept`, `fexcept_coarray` |

**MPI and coarray support can not be enabled in the same build.** With coarray
support, all programs using FExcept become coarray programs, which may start
several images per MPI process. Use separate FExcept installations for MPI and
for coarray projects.


## Build commands

The following commands configure, build, test (optional) and install each of the
variants. Replace `<prefix>` with the installation directory of your choice.
Install each variant into a directory of its own: the CMake package files
record which variant was installed, so installing a further variant into the
same directory replaces the previous one. As the serial + MPI variant contains
the serial exceptions as well, it can also be used by projects using only those.
MPI is then only needed if the MPI exceptions are requested (e.g. via
`find_package(FExcept REQUIRED COMPONENTS mpi)` in CMake).

**Serial only variant:**

```sh
cmake -B _build_serial -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=<prefix>
cmake --build _build_serial
ctest --test-dir _build_serial
cmake --install _build_serial
```

**Serial + MPI variant:**

```sh
cmake -B _build_mpi -DCMAKE_BUILD_TYPE=Release -DFEXCEPT_WITH_MPI=ON -DCMAKE_INSTALL_PREFIX=<prefix>
cmake --build _build_mpi
ctest --test-dir _build_mpi
cmake --install _build_mpi
```

The MPI installation is found via CMake's FindMPI module. Make sure that the
Fortran compiler (e.g. set via `-DCMAKE_Fortran_COMPILER`) matches the one of
the MPI installation.

**Serial + coarray variant** (here with gfortran and its shared memory coarray
runtime):

```sh
cmake -B _build_coarray -DCMAKE_BUILD_TYPE=Release -DCMAKE_Fortran_COMPILER=gfortran \
    -DFEXCEPT_WITH_COARRAY=ON -DFEXCEPT_COARRAY_FLAGS=-fcoarray=shared \
    -DCMAKE_INSTALL_PREFIX=<prefix>
cmake --build _build_coarray
ctest --test-dir _build_coarray
cmake --install _build_coarray
```

The coarray flags must always be set explicitly, unless your compiler needs
none: no defaults are chosen, so that the coarray runtime is always selected
deliberately. Use e.g. `-coarray=shared` for the Intel compiler (ifx) and
`-coarray` for NAG. The configuration checks whether a program using coarray
teams can be built with the coarray flags. All code using a coarray enabled
FExcept must be compiled and linked with the same coarray flags (see [Coarray
exceptions](coarray.md#building-code-using-coarray-exceptions)).


## Contents of the installation

The installation contains the libraries of the variant, the module files (in
`<libdir>/modules`, adjustable via `FEXCEPT_INSTALL_MODULEDIR`), the include
files `fexcept.*`, `fexcept_mpi.*` and `fexcept_optmpi.*` (and
`fexcept_coarray.*` in the serial + coarray variant) in `<prefix>/include`,
CMake package files and pkg-config files.
