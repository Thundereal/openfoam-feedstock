#!/bin/bash

set -ex

export FOAM_DIR_NAME="${SRC_DIR}" #/openfoam-OpenFOAM-${PKG_VERSION}"

ln -s $CPP $BUILD_PREFIX/bin/cpp

sed -i 's/gcc\$(COMPILER_VERSION)/\$(GCC)\$(COMPILER_VERSION)/g' ${FOAM_DIR_NAME}/wmake/rules/General/Gcc/c
sed -i 's/g++\$(COMPILER_VERSION)/\$(GXX)\$(COMPILER_VERSION)/g' ${FOAM_DIR_NAME}/wmake/rules/General/Gcc/c++
sed -i 's/= ar/?= ar/g' ${FOAM_DIR_NAME}/wmake/rules/General/general
sed -i 's/= ranlib/?= ranlib/g' ${FOAM_DIR_NAME}/wmake/rules/General/general
sed -i 's/= cpp/?= cpp/g' ${FOAM_DIR_NAME}/wmake/rules/General/general
sed -i 's/= ld/?= ld/g' ${FOAM_DIR_NAME}/wmake/rules/General/general

# source foam dot file throws error if not compiled
# modify the the output folder of the binaries 
sed -i 's/\$WM_PROJECT_DIR\/platforms\/\$WM_OPTIONS/\$\{PREFIX\}/g' ${FOAM_DIR_NAME}/etc/config.sh/settings
source "${FOAM_DIR_NAME}/etc/bashrc" WM_COMPILER=Gcc WM_MPLIB=MPICH || true
export CONFIGSHDIR=${FOAM_DIR_NAME}/etc/config.sh

# change scotch version to the conda version
sed -i 's/^SCOTCH_VERSION=.*/SCOTCH_VERSION=scotch-system/g' ${CONFIGSHDIR}/scotch
sed -i 's/^export SCOTCH_ARCH_PATH=.*/export SCOTCH_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/scotch

sed -i 's/^ZOLTAN_VERSION=.*/ZOLTAN_VERSION=zoltan-system/g' ${CONFIGSHDIR}/zoltan
sed -i 's/^export ZOLTAN_ARCH_PATH=.*/export ZOLTAN_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/zoltan

# change kahip version to the conda version
sed -i 's/^KAHIP_VERSION=.*/KAHIP_VERSION=kahip-system/g' ${CONFIGSHDIR}/kahip
sed -i 's/^export KAHIP_ARCH_PATH=.*/export KAHIP_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/kahip

# change metis version to the conda version
sed -i 's/^METIS_VERSION=.*/METIS_VERSION=metis-system/g' ${CONFIGSHDIR}/metis
sed -i 's/^export METIS_ARCH_PATH=.*/export METIS_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/metis

# change petsc version to the conda version
sed -i 's/^petsc_version=.*/petsc_version=petsc-system/g' ${CONFIGSHDIR}/petsc
sed -i 's/^export PETSC_ARCH_PATH=.*/export PETSC_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/petsc

# change hypre version to the conda version
sed -i 's/^hypre_version=.*/hypre_version=hypre-system/g' ${CONFIGSHDIR}/hypre
sed -i 's/^export HYPRE_ARCH_PATH=.*/export HYPRE_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/hypre

# change boost and cgal version to the conda version
sed -i 's/^boost_version=.*/boost_version=boost-system/g' ${CONFIGSHDIR}/CGAL
sed -i 's/^export BOOST_ARCH_PATH=.*/export BOOST_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/CGAL
sed -i 's/^cgal_version=.*/cgal_version=cgal-system/g' ${CONFIGSHDIR}/CGAL
sed -i 's/^export CGAL_ARCH_PATH=.*/export CGAL_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/CGAL

# change fftw version to the conda version
sed -i 's/^fftw_version=.*/fftw_version=fftw-system/g' ${CONFIGSHDIR}/FFTW
sed -i 's/^export FFTW_ARCH_PATH=.*/export FFTW_ARCH_PATH=${PREFIX}/g' ${CONFIGSHDIR}/FFTW

#
# the rules of the machine's own architecture, as etc/bashrc set it above:
# linux64Gcc on x86_64, linuxARM64Gcc on aarch64
RULES="${FOAM_DIR_NAME}/wmake/rules/${WM_ARCH}${WM_COMPILER}"
test -d "${RULES}"
echo "cFLAGS += ${CFLAGS}" >> "${RULES}/c"
echo "c++FLAGS += ${CXXFLAGS}" >> "${RULES}/c++"
echo "c++FLAGS += -L ${FOAM_LIBBIN} ${LDFLAGS}" >> "${RULES}/c++"

# remove Allwmake falsely sets the headers to the system
rm "${FOAM_DIR_NAME}/applications/utilities/mesh/manipulation/setSet/Allwmake"

#   compile openfoam
${FOAM_DIR_NAME}/Allwmake -j $CPU_COUNT -q -l

#   install
echo "Installing ..."

cd ${FOAM_DIR_NAME}
# transportProperties are not referenced via
mkdir -p  ${PREFIX}/include/OpenFOAM-${PKG_VERSION}/src/
cp -Lr src/transportModels ${PREFIX}/include/OpenFOAM-${PKG_VERSION}/src/

#copy header in the include folder
for f in $(find . -type d -name lnInclude)
do
    if [ ! -d "$(dirname ${PREFIX}/include/OpenFOAM-${PKG_VERSION}/${f})" ]; then
        mkdir -p  $(dirname ${PREFIX}/include/OpenFOAM-${PKG_VERSION}/${f})
    fi
    cp -Lr ${f} $(dirname ${PREFIX}/include/OpenFOAM-${PKG_VERSION}/${f})
done

# copy wmake and modify wmake scripts
SCRIPTDIR="\${0%\/\*}"
NEW_SCRIPTDIR="\${WM_PROJECT_DIR:\?}\/wmake"
sed -i "s/$SCRIPTDIR/$NEW_SCRIPTDIR/g" wmake/w*
cp wmake/w* ${PREFIX}/bin

# copy config and script files
cp -r etc ${PREFIX} 
cp -r bin ${PREFIX}
cp -r wmake ${PREFIX}
cp -r platforms ${PREFIX}

cp -r tutorials ${PREFIX}

ACTIVATE_DIR="${PREFIX}/etc/conda/activate.d"
DEACTIVATE_DIR="${PREFIX}/etc/conda/deactivate.d"

mkdir -p "${ACTIVATE_DIR}"
mkdir -p "${DEACTIVATE_DIR}"

# the activation names the build's own architecture (linux64 on x86_64,
# where the file is installed unchanged; linuxARM64 on aarch64)
sed -e "s/^export WM_ARCH=linux64\$/export WM_ARCH=${WM_ARCH}/" \
    -e "s/^export WM_OPTIONS=linux64/export WM_OPTIONS=${WM_ARCH}/" \
    "${RECIPE_DIR}/openfoam_activate.sh" > "${ACTIVATE_DIR}/openfoam_activate.sh"
grep -q "^export WM_ARCH=${WM_ARCH}\$" "${ACTIVATE_DIR}/openfoam_activate.sh"
cp "${RECIPE_DIR}/openfoam_deactivate.sh" "${DEACTIVATE_DIR}/openfoam_deactivate.sh"

# The programs look for the MPI layer (libPstream) in lib/sys-mpich -- the
# activation script's FOAM_MPI, and the package's rpath -- and the build
# puts it in lib/mpich-<version>: without this every program loads the
# serial stand-in of lib/dummy, and a parallel run stops at once with "The
# dummy Pstream library cannot be used in parallel mode".
for d in "${PREFIX}"/lib/mpich-*; do
    if [ -d "$d" ] && [ ! -e "${PREFIX}/lib/sys-mpich" ]; then
        ln -s "$(basename "$d")" "${PREFIX}/lib/sys-mpich"
    fi
done

# openfoam-dev's part -- the headers, the tutorials, wmake -- out of the
# prefix: the openfoam package is what the build leaves there, and
# openfoam-dev's script (install_dev.sh) puts these back for that package.
DEV_STAGE="${SRC_DIR}/dev-stage"
mkdir -p "${DEV_STAGE}/include"
mv "${PREFIX}/include/OpenFOAM-${PKG_VERSION}" "${DEV_STAGE}/include/"
mv "${PREFIX}/tutorials" "${DEV_STAGE}/"
mv "${PREFIX}/wmake" "${DEV_STAGE}/"
