#!/bin/bash
# The pressure a laminar flow loses along a square duct must not depend on
# which of the model's axes the duct lies along. conda-forge's build of
# v2412 loses a quarter more along x than along y or z: T() of a temporary
# tensor field, in the viscous stress term, came out wrong in every other
# cell (see 0001-no-restrict-on-list-data.patch).
#
# viscous.sh [processes]: with a count above 1 the ducts are run under MPI
# as well, which fails at once when the MPI layer is not where the
# programs look for it.
set -e
processes=${1:-1}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

head() { printf 'FoamFile\n{\n    version 2.0;\n    format ascii;\n    class %s;\n    object %s;\n}\n' "$1" "$2"; }

# duct <name> <the corners of a duct along x, turned>
duct() {
    local name=$1 turn=$2 dir="$work/$1"
    mkdir -p "$dir/system" "$dir/constant" "$dir/0"
    # x y z of the duct along x -> the model's axes
    local v="" p
    for p in "0 -5 -5" "100 -5 -5" "100 5 -5" "0 5 -5" "0 -5 5" "100 -5 5" "100 5 5" "0 5 5"; do
        set -- $p
        case $turn in
            x) v="$v ($1 $2 $3)" ;;
            y) v="$v ($3 $1 $2)" ;;
            z) v="$v ($2 $3 $1)" ;;
        esac
    done
    local u a b
    case $turn in
        x) u="(0.1 0 0)"; a="(0.04 0 0)"; b="(0.09 0 0)" ;;
        y) u="(0 0.1 0)"; a="(0 0.04 0)"; b="(0 0.09 0)" ;;
        z) u="(0 0 0.1)"; a="(0 0 0.04)"; b="(0 0 0.09)" ;;
    esac
    { head dictionary blockMeshDict; cat <<E
scale 0.001;
vertices ($v );
blocks ( hex (0 1 2 3 4 5 6 7) (50 10 10) simpleGrading (1 1 1) );
edges ();
boundary
(
    inlet { type patch; faces ((0 4 7 3)); }
    outlet { type patch; faces ((1 2 6 5)); }
    wall { type wall; faces ((0 1 5 4) (3 7 6 2) (0 3 2 1) (4 5 6 7)); }
);
E
    } > "$dir/system/blockMeshDict"
    { head dictionary controlDict; cat <<E
application simpleFoam;
startFrom startTime;
startTime 0;
stopAt endTime;
endTime 500;
deltaT 1;
writeControl timeStep;
writeInterval 500;
purgeWrite 1;
writeFormat ascii;
writePrecision 8;
timeFormat general;
runTimeModifiable no;
functions
{
    pressure
    {
        type probes;
        libs (sampling);
        writeControl timeStep;
        writeInterval 1;
        fields (p);
        probeLocations ($a $b);
    }
}
E
    } > "$dir/system/controlDict"
    { head dictionary fvSchemes; cat <<E
ddtSchemes { default steadyState; }
gradSchemes { default Gauss linear; }
divSchemes
{
    default none;
    div(phi,U) bounded Gauss linearUpwind grad(U);
    div((nuEff*dev2(T(grad(U))))) Gauss linear;
}
laplacianSchemes { default Gauss linear corrected; }
interpolationSchemes { default linear; }
snGradSchemes { default corrected; }
E
    } > "$dir/system/fvSchemes"
    { head dictionary fvSolution; cat <<E
solvers
{
    p { solver PCG; preconditioner DIC; tolerance 1e-9; relTol 0.05; }
    U { solver smoothSolver; smoother symGaussSeidel; tolerance 1e-10; relTol 0.1; }
}
SIMPLE
{
    nNonOrthogonalCorrectors 0;
    consistent yes;
    residualControl { p 1e-7; U 1e-8; }
}
relaxationFactors { equations { U 0.9; } }
E
    } > "$dir/system/fvSolution"
    { head dictionary decomposeParDict; echo "numberOfSubdomains $processes;"; echo "method simple;"; echo "coeffs { n ($processes 1 1); }"; } > "$dir/system/decomposeParDict"
    { head dictionary transportProperties; echo "transportModel Newtonian;"; echo "nu 0.0001;"; } > "$dir/constant/transportProperties"
    { head dictionary turbulenceProperties; echo "simulationType laminar;"; } > "$dir/constant/turbulenceProperties"
    { head volVectorField U; cat <<E
dimensions [0 1 -1 0 0 0 0];
internalField uniform (0 0 0);
boundaryField
{
    inlet { type fixedValue; value uniform $u; }
    outlet { type zeroGradient; }
    wall { type noSlip; }
}
E
    } > "$dir/0/U"
    { head volScalarField p; cat <<E
dimensions [0 2 -2 0 0 0 0];
internalField uniform 0;
boundaryField
{
    inlet { type zeroGradient; }
    outlet { type fixedValue; value uniform 0; }
    wall { type zeroGradient; }
}
E
    } > "$dir/0/p"
    (
        cd "$dir"
        blockMesh > log.blockMesh 2>&1
        if [ "$processes" -gt 1 ]; then
            decomposePar > log.decomposePar 2>&1
            mpirun -np "$processes" simpleFoam -parallel > log.simpleFoam 2>&1
        else
            simpleFoam > log.simpleFoam 2>&1
        fi
    ) || { echo "the duct along $turn did not run:"; tail -20 "$dir"/log.* ; exit 1; }
    # the last row: the time, the pressure at the two points
    awk '!/^#/ { d = $2 - $3 } END { printf "%.6g\n", d }' "$dir"/postProcessing/pressure/0/p
}

x=$(duct x x)
y=$(duct y y)
z=$(duct z z)
echo "pressure lost over 50 mm, along x $x, along y $y, along z $z (m^2/s^2)"
awk -v x="$x" -v y="$y" -v z="$z" 'BEGIN {
    worst = 0
    if (y <= 0) exit 1
    d = x / y - 1; if (d < 0) d = -d; if (d > worst) worst = d
    d = z / y - 1; if (d < 0) d = -d; if (d > worst) worst = d
    printf "the three differ by %.2f%%\n", 100 * worst
    exit worst > 0.01 ? 1 : 0
}' || { echo "FAILED: the viscous term depends on the axis the flow is along"; exit 1; }
echo "OK"
