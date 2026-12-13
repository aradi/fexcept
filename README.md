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
passed to all routines that can fail. The frames check at run time that the
exceptions are handled correctly, even when no exception actually occurs.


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
   are the same in both modes. If a code path has passed the debug checks, it
   handles exceptions correctly in production too, including actual exceptions
   which never occurred during the debug run.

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

A routine which can fail takes an exception frame as argument, initializes it
as its first statement, and raises errors into it if necessary.

```fortran
! Include fpp-style macros which all Fortran compilers can deal with
#include "fexcept.fpp"

module my_library
  use fexcept, only : down_frame_t => FEXCEPT_FRAME_TYPE, exception_frame_t, exception_t,&
      & general_error_t
...
contains

  !> This routine raises an exception under certain conditions
  subroutine may_raise(excf)
    class(exception_frame_t), intent(inout) :: excf

    ! Initialize the received exception frame as first statement of the scope
    FEXCEPT_INIT_FRAME(excf)

    ! Raise an error as exception if conditions require one
    if (...) then
      FEXCEPT_RAISE_ERROR(excf, general_error_t(message="Houston, we have a problem"))
    end if

  end subroutine may_raise
```

The caller passes a local (downstream) frame and must handle it right after the
call. It either *propagates* it to its own caller (returning immediately if an
exception was raised) ...

```fortran
  !> This routine just passes the exception status upwards
  subroutine propagate_exception(excf)
    class(exception_frame_t), intent(inout) :: excf

    ! Downstream exception frame to be passed to routines called from here
    type(down_frame_t) :: excf_down

    ! Initialize the received exception frame as first statement of the scope
    FEXCEPT_INIT_FRAME(excf)

    ! Pass the downstream frame to the routine which might raise an exception
    call may_raise(excf_down)

    ! Propagate the exception upwards if one was raised
    FEXCEPT_PROPAGATE(excf_down, excf)

    ! ... only reached if no exception was raised in may_raise()

  end subroutine propagate_exception
```

... or *catches* it and handles the exception locally:

```fortran
  !> This routine actually handles the (possible) exception
  subroutine catch_exception()

    ! Downstream exception frame to be passed to routines called from here
    type(down_frame_t) :: excf_down

    ! Storage for a possible exception (if one was raised)
    type(exception_t), allocatable :: exc

    ! Call the routine which might raise (or transfer) an exception
    call propagate_exception(excf_down)

    ! Handle the frame by extracting the exception from it
    ! (exc remains unallocated if no exception was raised)
    FEXCEPT_CATCH(excf_down, exc)
    if (allocated(exc)) then
      write(*, "(2a)") "Error: ", exc%error%as_string()
      write(*, "(2a)") "Location: ", exc%location%as_string()
    end if

  end subroutine catch_exception
```

That is the whole pattern:

* execute `FEXCEPT_INIT_FRAME` at the start of every routine *receiving* a
  frame (as `class(exception_frame_t), intent(inout)` argument), and

* execute `FEXCEPT_PROPAGATE` or `FEXCEPT_CATCH` after every call *passing* one
  (as a `type(down_frame_t)` instance).

If you forget any of these, the program stops with a run-time error in debug
mode, **even if no exception was actually raised**. Whether these checks are
carried out is decided by `FEXCEPT_FRAME_TYPE`, which resolves to different
types depending on whether the code using FExcept is built in debug or
production mode. Debug mode is selected by defining `FEXCEPT_DEBUG=1` when
compiling/preprocessing.

See the documentation about [Serial exceptions](docs/serial.md), [MPI
exceptions](docs/mpi.md) and [Coarray exceptions](docs/coarray.md) for the
details. Code which can be compiled both with and without MPI can use the
[Optional MPI exceptions](docs/optmpi.md) to avoid preprocessor branches at the
exception handling statements.


## Building and installing FExcept

FExcept is built and installed with CMake. The relevant options are:

| Option | Default | Meaning |
|--------|---------|---------|
| `CMAKE_BUILD_TYPE` | `RelWithDebInfo` | `Debug` enables the debug checks in the tests and examples. **Note:** Use `Debug` only when developing FExcept itself. Consumers should use a production build of the library, whether or not they enable the debug checks in their own code. |
| `FEXCEPT_WITH_MPI`          | `OFF`                      | Builds the MPI exceptions (`fexcept_mpi`). Can not be combined with `FEXCEPT_WITH_COARRAY`. |
| `FEXCEPT_WITH_COARRAY`      | `OFF`                      | Builds the coarray exceptions (`fexcept_coarray`). All FExcept libraries are then compiled with the coarray flags. Can not be combined with `FEXCEPT_WITH_MPI`. |
| `FEXCEPT_COARRAY_FLAGS`     | empty (no defaults)        | Compiler and linker flags enabling coarrays, which select the coarray runtime (e.g. `-fcoarray=shared` for gfortran 16 or newer, `-coarray=shared` for the Intel compilers, `-coarray` for NAG). Must be set, unless the compiler needs no flags. |
| `FEXCEPT_COARRAY_LINK_FLAGS` | empty                     | Additional linker flags for coarray programs (e.g. `-lcaf_mpi` for gfortran with OpenCoarrays and `FEXCEPT_COARRAY_FLAGS=-fcoarray=lib`) |
| `FEXCEPT_BUILD_EXAMPLES`    | `ON` for the top-level project | Builds the examples                                         |
| `FEXCEPT_BUILD_TESTS`       | `ON` for the top-level project | Builds the tests (MPI tests only with `FEXCEPT_WITH_MPI`, coarray tests only with `FEXCEPT_WITH_COARRAY`) |
| `FEXCEPT_INSTALL`           | `ON` for the top-level project | Installs the libraries, module files and package files      |
| `FEXCEPT_TEST_MPI_NPROCS`   | `4`                        | Number of MPI processes for the MPI tests                   |
| `FEXCEPT_TEST_COARRAY_NIMAGES` | `4`                     | Number of images for the coarray tests                      |
| `FEXCEPT_TEST_COARRAY_LAUNCHER` | empty                  | Launcher for the coarray tests (e.g. `cafrun;-n;4` for OpenCoarrays) |

FExcept can be built in three variants, which differ in the parallel exceptions
they provide (the serial exceptions are always included):

| Variant | Options | Libraries |
|---------|---------|-----------|
| Serial  | none    | `fexcept` |
| MPI     | `-DFEXCEPT_WITH_MPI=ON` | `fexcept`, `fexcept_mpi` |
| Coarray | `-DFEXCEPT_WITH_COARRAY=ON -DFEXCEPT_COARRAY_FLAGS=<flags>` | `fexcept`, `fexcept_coarray` |

**MPI and coarray support can not be enabled in the same build.** With coarray
support, all programs using FExcept become coarray programs, which may start
several images per MPI process. Use separate FExcept installations for MPI and
for coarray projects.

In order to build and install the MPI variant, execute the following commands
(adjust the installation prefix according to your needs):

```sh
cmake -B _build -DCMAKE_BUILD_TYPE=Release -DFEXCEPT_WITH_MPI=ON -DCMAKE_INSTALL_PREFIX=<prefix>
cmake --build _build
cmake --install _build
```

For the serial variant, omit `-DFEXCEPT_WITH_MPI=ON`. For the coarray variant,
replace it by the coarray options, setting the coarray flags explicitly, unless
your compiler needs none (no defaults are chosen, so that the coarray runtime is
always selected deliberately), e.g.:

```sh
cmake -B _build -DCMAKE_BUILD_TYPE=Release -DFEXCEPT_WITH_COARRAY=ON \
    -DFEXCEPT_COARRAY_FLAGS=-fcoarray=shared -DCMAKE_INSTALL_PREFIX=<prefix>
```

The configuration checks whether a program using coarray teams can be built with
the coarray flags. As **all code using a coarray enabled FExcept must be
compiled and linked with the same coarray flags** (see [Coarray
exceptions](docs/coarray.md#building-code-using-coarray-exceptions)), also use
separate FExcept installations for coarray and non-coarray projects.

The installation contains the libraries of the variant, the module files (in
`<libdir>/modules`, adjustable via `FEXCEPT_INSTALL_MODULEDIR`), the include
files `fexcept.*`, `fexcept_mpi.*` and `fexcept_optmpi.*` (and `fexcept_coarray.*`
in the coarray variant) in `<prefix>/include`, CMake package files and
pkg-config files.


## Using FExcept

### Using FExcept in a CMake project

Either find an already installed FExcept library as a package

```cmake
find_package(FExcept REQUIRED)                      # serial exceptions only
find_package(FExcept REQUIRED COMPONENTS mpi)       # with MPI exceptions
find_package(FExcept REQUIRED COMPONENTS coarray)   # with coarray exceptions
```

or include its source tree into your project (e.g. via `FetchContent` or
`add_subdirectory()`). Then link your targets against `FExcept::fexcept`,
`FExcept::fexcept_mpi` or `FExcept::fexcept_coarray` (the latter two include
the former):

```cmake
target_link_libraries(my_target PRIVATE FExcept::fexcept_mpi)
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
Fortran sources) and link flags (for executables). You can enable the debug-mode
checks for your target by defining `FEXCEPT_DEBUG`. Typically, they are enabled
in Debug builds and disabled otherwise:

```cmake
# Enable exception handling checks for my_target in Debug builds
target_compile_definitions(my_target PRIVATE FEXCEPT_DEBUG=$<CONFIG:Debug>)
```

The folders [example/serial](example/serial), [example/mpi](example/mpi),
[example/optmpi](example/optmpi) and [example/coarray](example/coarray) contain
complete CMake projects. They can be built standalone against an installed
FExcept, e.g.:

```sh
cmake -S example/mpi -B build -DCMAKE_PREFIX_PATH=<prefix>
```

The optional MPI example is built without MPI by default; pass
`-DFEXCEPT_EXAMPLE_WITH_MPI=ON` to build it with MPI.


### Using FExcept via pkg-config

```sh
mpifort $(pkg-config --cflags fexcept_mpi) my_code.F90 $(pkg-config --libs fexcept_mpi)
```

Use `fexcept` instead of `fexcept_mpi` for the serial exceptions only. The
flags contain the module and include directories. Add `-DFEXCEPT_DEBUG=1` to
compile your code in debug mode. The MPI flags are not included; use the
compiler wrapper of your MPI implementation (e.g. `mpifort`) when compiling and
linking against `fexcept_mpi`. For a coarray enabled FExcept, the flags contain
the coarray flags as well (use `fexcept_coarray` for the coarray exceptions).


### Using FExcept in a Meson project

FExcept contains a minimal Meson build, which builds only the libraries (no
tests or examples), so that Meson projects can use FExcept as a subproject (e.g.
via a wrap file in `subprojects/`):

```meson
fexcept_dep = dependency('fexcept', fallback: ['fexcept', 'fexcept_dep'],
                         default_options: ['mpi=true'])  # only if MPI is needed
fexcept_mpi_dep = dependency('fexcept_mpi', fallback: ['fexcept', 'fexcept_mpi_dep'])
```

or, for the coarray exceptions:

```meson
coarray_flags = ['-fcoarray=shared']  # the coarray flags of your project
add_project_arguments(coarray_flags, language: 'fortran')
add_project_link_arguments(coarray_flags, language: 'fortran')
fexcept_dep = dependency('fexcept', fallback: ['fexcept', 'fexcept_dep'],
                         default_options: ['coarray=true', 'coarray_flags=' + ','.join(coarray_flags)])
fexcept_coarray_dep = dependency('fexcept_coarray', fallback: ['fexcept', 'fexcept_coarray_dep'])
```

Meson uses an installed FExcept (found via pkg-config) if available, and builds
the subproject otherwise. The MPI library is built only if the (boolean) `mpi`
option is set. Pass it with the first `dependency()` call which uses the
subproject (or set it via `-Dfexcept:mpi=true`). The dependencies provide the library,
the module files and the directory of the include files, so that
`#include "fexcept.fpp"` (or `"fexcept_mpi.fpp"`) works in your sources without
further settings. Define `FEXCEPT_DEBUG=1` (e.g. via `fortran_args`) to compile
your code in debug mode. Should you need the path of the include directory
explicitly, it is available as `fexcept_dep.get_variable('includedir')`. When
using an installed FExcept, `fexcept_mpi` does not contain the MPI flags: add
`dependency('mpi', language: 'fortran')` to your target as well.

The coarray library is built only if the (boolean) `coarray` option is set.
Pass the compiler flags your project uses for coarrays via the option
`coarray_flags`
(e.g. `-fcoarray=shared` for gfortran, `-coarray=shared` for ifx, `-coarray` for
NAG; empty only if your compiler needs no flags). FExcept compiles its libraries
with them, but its dependencies do not carry them: **your project must compile
and link all its code with the same coarray flags** (e.g. via
`add_project_arguments()` and `add_project_link_arguments()` as above), and link
the coarray runtime into the executables (e.g. `-lcaf_mpi` for OpenCoarrays).
(If you use Meson's built-in `coarray` dependency, note that it falls back to
single-image mode for gfortran and does not support ifx.) The `mpi` and
`coarray` options can not be set at the same time.

The folders [example/serial](example/serial), [example/mpi](example/mpi),
[example/optmpi](example/optmpi) and [example/coarray](example/coarray) contain
complete Meson projects examples. Build them with `meson setup _build && meson
compile -C _build` from within the respective folder (with `-Dmpi=true` to build
the optional MPI example with MPI).


### Using FExcept in an fpm project

FExcept can be used as a dependency in projects built with the [Fortran package
manager](https://fpm.fortran-lang.org) (fpm 0.13 or newer). fpm builds only the
library (no tests or examples). Request the `mpi` feature if you need the MPI
exceptions:

```toml
[dependencies]
fexcept = { git = "<FExcept repository URL>", tag = "<version>" }                     # serial
fexcept = { git = "<FExcept repository URL>", tag = "<version>", features = ["mpi"] } # with MPI
```

The dependency provides the module files and the directory of the include files,
so that `#include "fexcept.fpp"` (or `"fexcept_mpi.fpp"`) works in your sources
without further settings. Define `FEXCEPT_DEBUG=1` to compile your code in debug
mode, either permanently in your manifest (`macros = ["FEXCEPT_DEBUG=1"]` in the
`[preprocess.cpp]` table) or for a given build (e.g. `fpm build --profile debug
--flag "-DFEXCEPT_DEBUG=1"`). Projects using the MPI exceptions need the MPI
metapackage of fpm themselves:

```toml
[dependencies]
fexcept = { git = "<FExcept repository URL>", tag = "<version>", features = ["mpi"] }
mpi = "*"
```

Run MPI programs via `fpm run --runner "mpiexec -n 4"`.

Request the `coarray` feature if you need the coarray exceptions. fpm ignores
the compiler and linker flags set by dependencies, so your project must set the
coarray flags itself for all compilers it supports. Enable the coarray flags via
a feature included in the profiles:

```toml
[dependencies]
fexcept = { git = "<FExcept repository URL>", tag = "<version>", features = ["coarray"] }

[features]
coarray.gfortran.flags = "-fcoarray=shared"
coarray.gfortran.link-time-flags = "-fcoarray=shared"
coarray.ifx.flags = "-coarray=shared"
coarray.ifx.link-time-flags = "-coarray=shared"

[profiles]
debug = ["debug", "coarray"]
release = ["release", "coarray"]
```

Set the number of images via the environment of the coarray runtime (e.g.
`GFORTRAN_NUM_IMAGES=4 fpm run`).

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
  FExcept on top of a general FExcept dependency. Declare FExcept within the
  two features selecting the mode only, once without and once with its `mpi`
  feature. As `--profile` and `--features` can not be combined, select the
  mode via profiles combining a build profile with a mode feature:

  ```toml
  [features.nompi]
  dependencies.fexcept = { git = "<FExcept repository URL>", tag = "<version>" }
  preprocess.cpp.macros = ["FEXCEPT_OPTMPI_WITH_MPI=0"]

  [features.mpi]
  dependencies.fexcept = { git = "<FExcept repository URL>", tag = "<version>", features = ["mpi"] }
  dependencies.mpi = "*"
  preprocess.cpp.macros = ["FEXCEPT_OPTMPI_WITH_MPI=1"]
  fortran.implicit-typing = true      # required by the MPI metapackage
  fortran.implicit-external = true

  [profiles]
  debug-nompi = ["debug", "nompi"]
  debug-mpi = ["debug", "mpi"]
  ```

  Then build with e.g. `fpm build --profile debug-mpi`.

The folders [example/serial](example/serial), [example/mpi](example/mpi),
[example/optmpi](example/optmpi) and [example/coarray](example/coarray) contain
complete fpm projects. Build and run them with `fpm run` from within the
respective folder (the optional MPI example with a profile selecting the mode,
e.g. `fpm run --profile debug-nompi`).


### Using FExcept with the Fypp preprocessor

Projects using the [Fypp](https://github.com/aradi/fypp) preprocessor can use
the include files `fexcept.fypp`, `fexcept_mpi.fypp`, `fexcept_optmpi.fypp` and
`fexcept_coarray.fypp` instead of the fpp include files. They provide the same
macros and variables as their fpp-based counterparts. The debug mode is selected
via the Fypp variable `FEXCEPT_DEBUG` when preprocessing (e.g. `fypp
-DFEXCEPT_DEBUG=1`).

Pass the directory of the include files to Fypp via `-I`. It is available as

* `FExcept_FYPP_INCLUDE_DIR` in CMake (set by `find_package(FExcept)`, and also
  if FExcept is included via `FetchContent` or `add_subdirectory()`),
* `pkg-config --variable=includedir fexcept` for an installed FExcept,
* `fexcept_dep.get_variable('includedir')` in Meson.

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

* **Debug mode per source file.** Client code is compiled in debug mode with
  extra exception checks if `FEXCEPT_DEBUG` is defined with a non-zero value
  when the macros are expanded.

* **One FExcept library per executable.** All code linked into an executable
  must use the same FExcept library (same version, compiled with the same
  compiler).

* **Preprocessing.** The macros are fpp-style macros provided in the include
  files `fexcept.fpp` (serial exceptions), `fexcept_mpi.fpp` (MPI exceptions),
  `fexcept_optmpi.fpp` (optional MPI exceptions) and `fexcept_coarray.fpp`
  (coarray exceptions). The latter three include `fexcept.fpp`
  (`fexcept_optmpi.fpp` also includes `fexcept_mpi.fpp`). All popular Fortran
  compilers can handle those macros intrinsically, so no extra preprocessing
  step is necessary. Make sure that your source files are preprocessed: either
  give them the `.F90` (capital F) extension or pass the preprocessor flag of
  your compiler. Projects using Fypp can use the corresponding `.fypp` include
  files instead.

* **Line length.** The expanded fpp macros may result in lines longer than 132
  characters. When enforcing a language standard (e.g. `-std=f2018`), gfortran
  rejects them unless `-ffree-line-length-none` is also given. (The Fypp macros
  are folded by Fypp, if necessary, so no extra options are needed there.)


## Documentation

The detailed description of the library can be found in the following documents:

* [Serial exceptions](docs/serial.md): types, macros, analyzing exceptions,
  propagation information, mixing debug and production code.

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
