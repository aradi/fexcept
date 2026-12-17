<!--
This file is part of FExcept
SPDX-FileCopyrightText: The FExcept authors
SPDX-License-Identifier: BSD-2-Clause-Patent
-->

# FExcept

Library offering modern and robust exception-like error handling for serial,
MPI-parallel and coarray-parallel Fortran projects.

Fortran has no built-in exceptions. The usual workaround, returning an error
argument, is fragile because nothing forces the caller to look at it: an error
can be ignored silently, and that may go unnoticed until it actually happens in
a production run. FExcept fixes this by providing exception frames, which are
passed to all routines that can fail. In debug mode, the frames enforce correct
exception handling at runtime, even when no exception actually occurs. On code
paths which passed these checks, no exception can get lost in production either
(see [Design principles](#design-principles)). FExcept exceptions can coexist
with other error handling strategies within the same code base, allowing
existing projects to be converted routine by routine (see [Converting existing
projects](docs/converting.md)).

**Contents:**
[Design principles](#design-principles) ·
[Quick start](#quick-start) ·
[Examples](#examples) ·
[Requirements](#requirements) ·
[Obtaining FExcept](#obtaining-fexcept) ·
[Using FExcept](#using-fexcept)
([fpm](#using-fexcept-in-an-fpm-project),
[CMake](#using-fexcept-in-a-cmake-project),
[Meson](#using-fexcept-in-a-meson-project),
[pkg-config](#using-fexcept-via-pkg-config),
[Fypp](#using-fexcept-with-the-fypp-preprocessor)) ·
[General remarks](#general-remarks-on-compiling-code-using-fexcept) ·
[Tested toolchains](#tested-toolchains) ·
[Documentation](#documentation) ·
[License](#license)


## Design principles

1. **Catch or propagate.** A routine that can raise an exception receives an
   exception frame as an argument, which holds the exception if one was raised.
   After the routine returns, the caller must handle the exception frame, either
   by *catching* it (extracting the exception, if any, and handling it locally)
   or by *propagating* it (transferring the frame's status upwards to its own
   caller).

2. **Violations are detected independently of whether an exception occurred.**
   If an exception frame is not handled, the program stops with a run-time error
   in debug mode. This happens either when the exception frame goes out of scope
   or when it is passed to the next routine. It does not matter whether an
   exception was actually raised or not: running a code path once in debug mode
   is enough to verify that its exception handling is complete. This is the key
   advantage of FExcept over allocate-on-error approaches (e.g.
   [ErrorFx](https://github.com/aradi/errorfx)), which detect missing handling
   only when an error actually occurs.

3. **Debug and production modes behave the same.** The exception-handling paths
   are the same in both modes. If a code path has passed the debug checks, every
   exception raised along it in production is either caught or propagated,
   including exceptions which never occurred during the debug run.

4. **Production mode is cheap and never aborts on its own.** In production mode,
   the checks are skipped, and the library itself never turns exceptions into
   run-time errors: they propagate upwards and arrive at the top level with
   their message, source file and line number.

5. **Debug and production code can be mixed.** The library is the same for
   both modes; only the code using it is compiled in one mode or the other. A
   project can check its own exception handling in debug mode, while using other
   projects which were compiled against the same FExcept library in production
   mode (see [Mixing debug and production
   code](docs/serial.md#mixing-debug-and-production-code)).


## Quick start

A routine which can fail takes an (upstream) exception frame as argument,
initializes it as its first statement, and raises errors into it if necessary.

```fortran
! FExcept macros (fpp-style, expanded by the preprocessor of the compiler)
#include "fexcept.fpp"

module my_library
  use fexcept, only : down_frame_t => FEXCEPT_DOWN_FRAME_TYPE, exception_frame_t, exception_t,&
      & general_error_t
...
contains

  !> This routine raises an exception under certain conditions
  subroutine may_raise(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    ! Initialize the received exception frame as first statement of the scope
    FEXCEPT_INIT_UP_FRAME(up_frame)

    ! Raise an error as exception if conditions require one
    if (...) then
      FEXCEPT_RAISE_ERROR(up_frame, general_error_t(message="Houston, we have a problem"))
    end if

  end subroutine may_raise
```

The caller passes a local (downstream) frame and must handle it right after the
call. It either *propagates* it to its own caller (returning immediately if an
exception was raised) ...

```fortran
  !> This routine just passes the exception status upwards
  subroutine propagate_exception(up_frame)
    class(exception_frame_t), intent(inout) :: up_frame

    ! Downstream exception frame to be passed to routines called from here
    type(down_frame_t) :: down_frame

    ! Initialize the received exception frame as first statement of the scope
    FEXCEPT_INIT_UP_FRAME(up_frame)

    ! Pass the downstream frame to the routine which might raise an exception
    call may_raise(down_frame)

    ! Propagate the exception upwards if one was raised
    FEXCEPT_PROPAGATE(down_frame, up_frame)

    ! ... only reached if no exception was raised in may_raise()

  end subroutine propagate_exception
```

... or *catches* it and handles the exception locally:

```fortran
  !> This routine actually handles the (possible) exception
  subroutine catch_exception()

    ! Downstream exception frame to be passed to routines called from here
    type(down_frame_t) :: down_frame

    ! Storage for a possible exception (if one was raised)
    type(exception_t), allocatable :: exc

    ! Call the routine which might raise (or transfer) an exception
    call propagate_exception(down_frame)

    ! Handle the frame by extracting the exception from it
    ! (exc remains unallocated if no exception was raised)
    FEXCEPT_CATCH(down_frame, exc)
    if (allocated(exc)) then
      write(*, "(2a)") "Error: ", exc%error%as_string()
      write(*, "(2a)") "Location: ", exc%location%as_string()
    end if

  end subroutine catch_exception
```

That is the whole pattern:

* execute `FEXCEPT_INIT_UP_FRAME` at the start of every routine *receiving* an
  upstream frame as `class(exception_frame_t), intent(inout)` argument, and

* execute `FEXCEPT_PROPAGATE` or `FEXCEPT_CATCH` after every call *passing* a
  downstream one as a `type(down_frame_t)` instance.

If you forget one of these, the program stops with a run-time error in debug
mode, **even if no exception was actually raised**. Whether these checks are
carried out is decided by `FEXCEPT_DOWN_FRAME_TYPE`, which resolves to different
types depending on whether the code using FExcept is built in debug or
production mode. Debug mode is selected by defining `FEXCEPT_DEBUG` with a
non-zero value (e.g. `FEXCEPT_DEBUG=1`) when compiling/preprocessing. The mode
(debug or production) is chosen per source file, independently of the build
type of the build system, although it is usually set according to it (e.g.
debug mode in Debug builds).

When catching in the main program, declare the downstream frame within a
`block` construct: variables of the main program are not finalized, so the
frame would escape the checks otherwise (see [the example in Serial
exceptions](docs/serial.md#usage)).

Consult the documentation about [Serial exceptions](docs/serial.md), [MPI
exceptions](docs/mpi.md) and [Coarray exceptions](docs/coarray.md) for the
details, and [FExcept at a glance](docs/cheatsheet.md) for a compact overview of
all macros and rules. Existing code can be converted as described in [Converting
existing projects](docs/converting.md). Code which can be compiled both with and
without MPI can use the [Optional MPI exceptions](docs/optmpi.md) to avoid
preprocessor branches at the exception handling statements.


## Examples

The folder [example/](example) contains complete projects, which can be built
with fpm, CMake and Meson, and can be used as templates for your own projects:

| Folder | Demonstrates |
|--------|--------------|
| [example/serial](example/serial) | Serial exceptions |
| [example/mpi](example/mpi) | MPI exceptions, propagation from a sub-communicator |
| [example/optmpi](example/optmpi) | Optional MPI exceptions (code compiled with and without MPI) |
| [example/coarray](example/coarray) | Coarray exceptions, propagation out of a team |


## Requirements

* **Fortran compiler:** the compiler must support Fortran 2018.

* **Build system:** fpm 0.14 or newer; CMake 3.25 or newer; Meson 1.1 or newer.
  Make-based projects can use FExcept via pkg-config.

* **MPI library (optional):** an MPI library providing the `mpi_f08` module is
  required for the MPI exceptions.

* **Coarray support (optional):** a compiler supporting coarray teams is
  required for the coarray exceptions.

* **Fypp (optional):** only needed for projects using the Fypp include files.


## Obtaining FExcept

FExcept can be obtained in the following ways:

* **Via the build system of your project:** fpm, CMake (via `FetchContent`) and
  Meson (via a wrap file) can fetch and build FExcept automatically as part
  of the build of your project (see [Using FExcept](#using-fexcept)).

* **By building and installing it from source** with CMake (see [Building and
  installing FExcept](docs/installing.md)).

FExcept exists in three variants: serial only (library `fexcept`), serial + MPI
(additional library `fexcept_mpi`) and serial + coarray (additional library
`fexcept_coarray`).
**MPI and coarray support can not be combined in one FExcept build.** Use
separate FExcept builds for MPI and for coarray projects.


## Using FExcept

The following sections summarize how to use FExcept with the various build
systems. Complete example projects for all of them are in
[example/serial/](example/serial), [example/mpi/](example/mpi),
[example/optmpi/](example/optmpi) and [example/coarray/](example/coarray).

### Using FExcept in an fpm project

FExcept can be used as a dependency in projects built with the [Fortran package
manager](https://fpm.fortran-lang.org) (fpm 0.14 or newer).

```toml
[dependencies]
fexcept = { git = "https://github.com/aradi/fexcept.git", tag = "v0.0.0" }
```

The dependency provides the module files and the directory of the include files,
so that `#include "fexcept.fpp"` works in your sources without further settings.
Define `FEXCEPT_DEBUG=1` to compile your code in debug mode, either permanently
in your manifest (`macros = ["FEXCEPT_DEBUG=1"]` in the `[preprocess.cpp]`
table) or for a given build (e.g. `fpm build --profile debug --flag
"-DFEXCEPT_DEBUG=1"`).

Projects using the MPI exceptions should request the `mpi` feature and also
declare the MPI metapackage of fpm as a dependency:

```toml
[dependencies]
fexcept = { git = "https://github.com/aradi/fexcept.git", tag = "v0.0.0", features = ["mpi"] }
mpi = "*"
```

Projects using the coarray exceptions should request the `coarray` feature. fpm
ignores the compiler and linker flags set by dependencies, so the project must
set the coarray flags itself for all compilers it supports. Enable the coarray
flags via a feature included in the profiles:

```toml
[dependencies]
fexcept = { git = "https://github.com/aradi/fexcept.git", tag = "v0.0.0", features = ["coarray"] }

[features]
coarray.gfortran.flags = "-fcoarray=shared"
coarray.gfortran.link-time-flags = "-fcoarray=shared"
coarray.ifx.flags = "-coarray=shared"
coarray.ifx.link-time-flags = "-coarray=shared"

[profiles]
debug = ["debug", "coarray"]
release = ["release", "coarray"]
```

Code using the [optional MPI exceptions](docs/optmpi.md) needs two adjustments
for fpm:

* fpm determines the module dependencies of the sources without expanding
  macros, so the module can not be selected via the macro
  `FEXCEPT_OPTMPI_MODULE`. Name it explicitly in both branches instead:

  ```fortran
  #if FEXCEPT_OPTMPI_WITH_MPI
    use fexcept_optmpi_mpi, only : ...
  #else
    use fexcept_optmpi_nompi, only : ...
  #endif
  ```

* fpm does not allow declaring a dependency both in `[dependencies]` and within
  a feature, so a feature of your project can not enable the `mpi` feature of
  FExcept on top of a general FExcept dependency. Declare FExcept only within
  two features of your project selecting whether MPI is used, once without and
  once with its `mpi` feature. As `--profile` and `--features` can not be
  combined, select the combination via profiles, each combining a build profile
  with one of these features:

  ```toml
  [features.nompi]
  dependencies.fexcept = { git = "https://github.com/aradi/fexcept.git", tag = "v0.0.0" }
  preprocess.cpp.macros = ["FEXCEPT_OPTMPI_WITH_MPI=0"]

  [features.mpi]
  dependencies.fexcept = { git = "https://github.com/aradi/fexcept.git", tag = "v0.0.0", features = ["mpi"] }
  dependencies.mpi = "*"
  preprocess.cpp.macros = ["FEXCEPT_OPTMPI_WITH_MPI=1"]
  fortran.implicit-typing = true      # required by the MPI metapackage
  fortran.implicit-external = true

  [profiles]
  debug-nompi = ["debug", "nompi"]
  debug-mpi = ["debug", "mpi"]
  ```

  Then build with e.g. `fpm build --profile debug-mpi`.


### Using FExcept in a CMake project

Either find an already installed FExcept library as a package

```cmake
find_package(FExcept REQUIRED)                      # serial exceptions only
find_package(FExcept REQUIRED COMPONENTS mpi)       # with MPI exceptions
find_package(FExcept REQUIRED COMPONENTS coarray)   # with coarray exceptions
```

or include its source tree into your project, e.g. via `FetchContent`:

```cmake
include(FetchContent)
FetchContent_Declare(
  FExcept
  GIT_REPOSITORY https://github.com/aradi/fexcept.git
  GIT_TAG v0.0.0
)
set(FEXCEPT_WITH_MPI ON)  # only if the MPI exceptions are needed
# For the coarray exceptions, set FEXCEPT_WITH_COARRAY and FEXCEPT_COARRAY_FLAGS instead
FetchContent_MakeAvailable(FExcept)
```

The build options of FExcept (see [Building and installing
FExcept](docs/installing.md)) can be set as variables before
`FetchContent_MakeAvailable()`.

In both cases, link your targets against `FExcept::fexcept`,
`FExcept::fexcept_mpi` or `FExcept::fexcept_coarray` (the latter two include
the former):

```cmake
target_link_libraries(my_target PRIVATE FExcept::fexcept)          # serial
target_link_libraries(my_target PRIVATE FExcept::fexcept_mpi)      # MPI
target_link_libraries(my_target PRIVATE FExcept::fexcept_coarray)  # coarray
```

Code using the [optional MPI exceptions](docs/optmpi.md) should define
`FEXCEPT_OPTMPI_WITH_MPI` as 1 and link against `FExcept::fexcept_mpi` if
compiled with MPI, and define it as 0 and link against `FExcept::fexcept`
otherwise:

```cmake
if (MyProject_WITH_MPI)
  target_compile_definitions(my_target PRIVATE FEXCEPT_OPTMPI_WITH_MPI=1)
  target_link_libraries(my_target PRIVATE FExcept::fexcept_mpi)
else ()
  target_compile_definitions(my_target PRIVATE FEXCEPT_OPTMPI_WITH_MPI=0)
  target_link_libraries(my_target PRIVATE FExcept::fexcept)
endif ()
```

The FExcept targets provide the library, the module files and the include
directory containing the include files to the targets linking against them. In
a coarray enabled FExcept, they also provide the coarray compile flags (for
Fortran sources) and link flags (for executables).

You can enable the debug-mode checks for your target by defining
`FEXCEPT_DEBUG`. Typically, they are enabled in Debug builds and disabled
otherwise:

```cmake
# Enable exception handling checks for my_target in Debug builds
target_compile_definitions(my_target PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)
```


### Using FExcept in a Meson project

Meson projects can use FExcept as a subproject (e.g. via a wrap file in
`subprojects/`). For the serial exceptions:

```meson
fexcept_dep = dependency('fexcept', fallback: ['fexcept', 'fexcept_dep'])
```

For the MPI exceptions:

```meson
fexcept_dep = dependency('fexcept', fallback: ['fexcept', 'fexcept_dep'],
                         default_options: ['mpi=true'])
fexcept_mpi_dep = dependency('fexcept_mpi', fallback: ['fexcept', 'fexcept_mpi_dep'])
mpi_dep = dependency('mpi', language: 'fortran')
```

For the coarray exceptions:

```meson
coarray_flags = ['-fcoarray=shared']  # the coarray flags of your project
add_project_arguments(coarray_flags, language: 'fortran')
add_project_link_arguments(coarray_flags, language: 'fortran')
fexcept_dep = dependency('fexcept', fallback: ['fexcept', 'fexcept_dep'],
                         default_options: ['coarray=true', 'coarray_flags=' + ','.join(coarray_flags)])
fexcept_coarray_dep = dependency('fexcept_coarray', fallback: ['fexcept', 'fexcept_coarray_dep'])
```

Meson uses an installed FExcept (found via pkg-config) if available, and builds
the subproject otherwise. The library `fexcept_mpi` is built only if the
(boolean) `mpi` option is set. Pass it with the first `dependency()` call which
uses the subproject (or set it via `-Dfexcept:mpi=true`). The dependencies
provide the library, the module files and the directory of the include files, so
that `#include "fexcept.fpp"` works in your sources without further settings.
Define `FEXCEPT_DEBUG=1` (e.g. via `fortran_args`) to compile your code in debug
mode. Should you need the path of the include directory explicitly, it is
available as `fexcept_dep.get_variable('includedir')`. Link your MPI targets
against `mpi_dep` as well, as `fexcept_mpi` does not contain the MPI flags when
using an installed FExcept.

The library `fexcept_coarray` is built only if the (boolean) `coarray` option is
set. Pass the compiler flags your project uses for coarrays via the option
`coarray_flags`. FExcept compiles its libraries with them, but its dependencies
do not carry them: **your project must compile and link all its code with the
same coarray flags** (e.g. via `add_project_arguments()` and
`add_project_link_arguments()` as above), and link the coarray runtime into the
executables, if your coarray implementation requires it. The `mpi` and `coarray`
options can not be set at the same time.


### Using FExcept via pkg-config

For an installed FExcept (see [Building and installing
FExcept](docs/installing.md)), obtain the flags via pkg-config.
If FExcept was not installed into a standard location, add its pkg-config
directory to the search path first (e.g. `export
PKG_CONFIG_PATH=<prefix>/lib/pkgconfig:$PKG_CONFIG_PATH`; the library directory
may also be `lib64`, depending on your system):

```sh
# Serial exceptions
gfortran $(pkg-config --cflags fexcept) my_code.F90 $(pkg-config --libs fexcept)

# MPI exceptions (serial + MPI variant, compiled with the MPI compiler wrapper)
mpifort $(pkg-config --cflags fexcept_mpi) my_code.F90 $(pkg-config --libs fexcept_mpi)

# Coarray exceptions (serial + coarray variant, coarray flags are added automatically)
gfortran $(pkg-config --cflags fexcept_coarray) my_code.F90 $(pkg-config --libs fexcept_coarray)
```

The flags contain the module and include directories. Add `-DFEXCEPT_DEBUG=1`
to compile your code in debug mode. The MPI flags are not included; use the
compiler wrapper of your MPI implementation (e.g. `mpifort`) when compiling and
linking against `fexcept_mpi`. For a coarray enabled FExcept, the flags of all
its libraries (including `fexcept`) contain the coarray flags as well.


### Using FExcept with the Fypp preprocessor

Projects using the [Fypp](https://github.com/aradi/fypp) preprocessor can use
the include files `fexcept.fypp`, `fexcept_mpi.fypp`, `fexcept_optmpi.fypp` and
`fexcept_coarray.fypp` instead of the fpp include files. They provide the same
macros and variables as their fpp-based counterparts. The debug mode is selected
via the Fypp variable `FEXCEPT_DEBUG` when preprocessing (e.g. `fypp
-DFEXCEPT_DEBUG=1`).

Pass the directory of the include files to Fypp via `-I`. It is available as

* `FExcept_FYPP_INCLUDE_DIR` in CMake,
* `fexcept_dep.get_variable('includedir')` in Meson,
* `pkg-config --variable=includedir fexcept` for an installed FExcept.

For example, in CMake:

```cmake
add_custom_command(
  OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/my_code.f90
  COMMAND fypp -I${FExcept_FYPP_INCLUDE_DIR} -DFEXCEPT_DEBUG=$<CONFIG:Debug>
      ${CMAKE_CURRENT_SOURCE_DIR}/my_code.fypp ${CMAKE_CURRENT_BINARY_DIR}/my_code.f90
  MAIN_DEPENDENCY ${CMAKE_CURRENT_SOURCE_DIR}/my_code.fypp
  VERBATIM
)
```


### General remarks on compiling code using FExcept

* **One FExcept library per executable.** All code linked into an executable
  must use the same FExcept library (same version, compiled with the same
  compiler).

* **Preprocessing.** The macros in the include files are fpp-style macros. The
  built-in preprocessors of Fortran compilers usually handle those macros, so no
  extra preprocessing step is necessary. Make sure that your source files are
  preprocessed: either give them the `.F90` (capital F) extension or pass the
  preprocessor flag of your compiler. Projects using Fypp can use the
  corresponding `.fypp` include files instead.

* **Line length.** The expanded fpp macros may result in lines longer than 132
  characters. When enforcing a language standard (e.g. `-std=f2018`), gfortran
  rejects them unless `-ffree-line-length-none` is also given. (The Fypp macros
  are folded by Fypp, if necessary, so no extra options are needed there.)


## Tested toolchains

FExcept is tested with the following compilers, MPI libraries and coarray
runtimes. Other standard-conforming compilers and MPI libraries should work as
well.

| Compiler              | Platform     | Variants                                  |
|-----------------------|--------------|-------------------------------------------|
| gfortran 15.2         | Linux/x86_64 | serial, MPI (Open MPI, MPICH)             |
| gfortran 16.2         | Linux/x86_64 | serial, MPI (Open MPI), coarray (shared)  |
| gfortran 16.2         | macOS/arm64  | serial, MPI (Open MPI)                    |
| ifx 2026.3            | Linux/x86_64 | serial, MPI (Intel MPI), coarray (shared) |
| nagfor 7.2            | Linux/x86_64 | serial, coarray (cosmp)                   |
| flang 23.1            | Linux/x86_64 | serial                                    |
| lfortran 0.71 (1, 2)  | Linux/x86_64 | serial                                    |
| nvfortran 26.11 (3)   | Linux/x86_64 | serial, MPI (Open MPI)                    |

(1) lfortran must be invoked with the option `--separate-compilation` for all
code (FExcept and the code using it), as build systems compile each file
separately.

(2) lfortran does not reject some invalid uses of the macros at compile time
(e.g. passing an exception where an error is expected), so check your code with
one of the other compilers as well.

(3) nvfortran does not reject some invalid uses of the macros at compile time
(e.g. propagating a serial frame into an MPI frame rank-locally), so check your
code with one of the other compilers as well.


## Documentation

The detailed description of the library can be found in the following documents:

* [FExcept at a glance](docs/cheatsheet.md): compact overview of all macros,
  types and rules.

* [Converting existing projects](docs/converting.md): guidelines for converting
  an existing code base to FExcept-based error handling.

* [Building and installing FExcept](docs/installing.md): build options,
  variants, installation.

* [Serial exceptions](docs/serial.md): types, macros, error types, analyzing
  exceptions, propagation information, functions, pure and elemental
  procedures, OpenMP parallel regions, mixing debug and production code.

* [MPI exceptions](docs/mpi.md): MPI-parallel exception frames, crossing between
  serial and MPI frames.

* [Optional MPI exceptions](docs/optmpi.md): exception frames for code compiled
  both with and without MPI.

* [Coarray exceptions](docs/coarray.md): coarray-parallel exception frames,
  teams, crossing between serial and coarray frames, building coarray code.


## License

FExcept is licensed under the [BSD-2-Clause Plus Patent](LICENSE) license (SPDX
identifier `BSD-2-Clause-Patent`). The copyright holders are the FExcept authors
(see [AUTHORS](AUTHORS)). The examples in [example/](example) are licensed under
the [BSD Zero Clause License](LICENSES/0BSD.txt) (SPDX identifier `0BSD`), so
they can be freely copied into your own projects without attribution. The texts
of all licenses used can be found in the [LICENSES/](LICENSES) directory.
