"""The openfoam package holds OpenFOAM's own files and nothing of another
package's, nor openfoam-dev's: read from its record in conda-meta. (A first
build of the split, with files: globs, took 6842 files of its host
dependencies -- python, perl, mpich's programs, petsc, cmake ... --
2026-12-07.)"""

import glob
import json
import os
import re
import sys

records = glob.glob(os.path.join(os.environ["PREFIX"], "conda-meta", "openfoam-[0-9]*.json"))
if len(records) != 1:
    sys.exit("openfoam's conda-meta record: %d found" % len(records))
files = json.load(open(records[0]))["files"]
print("openfoam's files: %d" % len(files))
if len(files) < 500:
    sys.exit("too few")
foreign = re.compile(
    r"^(lib/python[0-9.]*/|lib/perl5/|lib/petsc/|lib/cmake/|lib/pkgconfig/|lib/tcl[0-9.]*/"
    r"|lib/tk[0-9.]*/|lib/ucx/|lib/libnl/|lib/libibverbs/|etc/libibverbs\.d/"
    r"|bin/mpi(exec|cc|cxx|c\+\+|chversion|fort|f77|f90)|include/|tutorials/|wmake/)"
)
own_conda = {
    "etc/conda/activate.d/openfoam_activate.sh",
    "etc/conda/deactivate.d/openfoam_deactivate.sh",
}
bad = [f for f in files if foreign.match(f) or (f.startswith("etc/conda/") and f not in own_conda)]
if bad:
    print("\n".join(bad[:5]))
    sys.exit("%d files of another package, or of openfoam-dev, in openfoam" % len(bad))
# No byte code: conda-build compiles a package's .py with the build's own
# Python (x86_64 had 3.15 from the dependencies, ARM another), so the two
# platforms shipped different names; skip_compile_pyc keeps it out.
pyc = [f for f in files if f.endswith(".pyc")]
if pyc:
    print("\n".join(pyc[:5]))
    sys.exit("%d .pyc files in openfoam" % len(pyc))
print("OK: none of another package's files, nor openfoam-dev's, nor byte code")
