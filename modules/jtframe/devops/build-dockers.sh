#!/bin/bash -e

BUILDER_NAME="jotego-builder"
BUILDER_NAME_MULTIARCH="jotego-multiarch-builder"

main(){
    SUCCESS=()
    FAIL=()

    parse_args "$@"

    if $BUILD_JTCORE25; then
        build_jtcore25
        return
    fi

    if $PUSH_IMAGES; then
        prepare_builder true "$BUILDER_NAME_MULTIARCH"
        docker login
    else
        prepare_builder false "$BUILDER_NAME"
    fi

    # build "jtcore-base" "linux/amd64,linux/arm64"   "$JTFRAME"
    # build "jtcore13"    "linux/amd64"               "$JTFRAME" "/opt/altera"
    # build "jtcore17"    "linux/amd64"               "/opt/intelFPGA_lite"
    # build "jtcore20"    "linux/amd64"               "/opt/intelFPGA_lite"
    # build "jtcore24"    "linux/amd64"               "/opt/intelFPGA_lite"
    build "linter"      "linux/amd64,linux/arm64"
    build "simulator"   "linux/amd64,linux/arm64"

    print_results
}

build_jtcore25() (
    set -e -o pipefail
    : "${QUARTUS_INSTALL:?Set QUARTUS_INSTALL to the staging directory containing 25.3.1}"
    if [[ ! -x $QUARTUS_INSTALL/25.3.1/quartus/bin/quartus_sh ]]; then
        echo "No Quartus 25.3.1 installation found in QUARTUS_INSTALL" >&2
        exit 2
    fi
    local install_dir archive_dir
    install_dir=$(cd -- "$QUARTUS_INSTALL" && pwd)
    cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
    archive_dir=$(mktemp -d)
    trap 'rm -rf -- "$archive_dir"' EXIT
    tr '\n' '\0' < jtcore25-files.txt |
        COPYFILE_DISABLE=1 tar --no-xattrs --no-recursion --null \
            -C "$install_dir/25.3.1" -cf - -T - |
        gzip -1 > "$archive_dir/quartus-25.3.1.tar.gz"
    local output=--load
    if $PUSH_IMAGES; then
        prepare_builder true "$BUILDER_NAME_MULTIARCH"
        docker login
        output=--push
    fi
    docker buildx build --platform linux/amd64 --file jtcore25.df \
        --build-context "altera=$archive_dir" --tag andreabogazzi/jtcore25:latest "$output" .
)

prepare_builder() {
    local multiarch=$1
    local name=$2

    if docker buildx inspect "$name" >/dev/null 2>&1; then
        docker buildx use "$name"
        docker buildx inspect --bootstrap
        return
    fi

    echo "Creating buildx builder '$name'..."
    if $multiarch; then 
        docker buildx create --name "$name" --driver "docker-container" --use
    else
        docker buildx create --name "$name" --use
    fi
    docker buildx inspect --bootstrap
}

build() {
    local image=$1; shift
    local platforms=$1; shift

    local -a build_contexts=()
    for path in "$@"; do
        build_contexts+=( --build-context "$(basename $path | tr [:upper:] [:lower:])=$path" )
    done

    echo "Building jotego/$image..."
    if $PUSH_IMAGES; then
        if docker buildx build "${build_contexts[@]}" --platform "$platforms" --file "$image.df" --tag "jotego/$image:latest" --push .; then
            SUCCESS+=("$image")
        else
            echo "Build failed for $image"
            FAIL+=("$image")
        fi
    else
        if docker buildx build "${build_contexts[@]}" --file "$image.df" --tag "jotego/$image:latest" --load .; then
            SUCCESS+=("$image")
        else
            echo "Build failed for $image"
            FAIL+=("$image")
        fi
    fi
}

parse_args() {
    PUSH_IMAGES=false
    BUILD_JTCORE25=false

	while [[ $# -gt 0 ]]; do
        case "$1" in
            --push) PUSH_IMAGES=true ;;
            --jtcore25) BUILD_JTCORE25=true ;;
            *) echo "Usage: $0 [--jtcore25] [--push]" && exit 1 ;;
        esac
        shift
    done
}

print_results() {
    echo "Builds completed:"
    if [ "${#SUCCESS[@]}" -gt 0 ]; then
        printf '  - %s\n' "${SUCCESS[@]}"
    else
        echo "  -"
    fi

    if [ "${#FAIL[@]}" -gt 0 ]; then
        echo "Builds failed:"
        printf '  - %s\n' "${FAIL[@]}"
    fi

    if $PUSH_IMAGES; then
        echo "Images were pushed to Docker Hub."
    else
        echo "Images were loaded locally"
    fi
}

main "$@"
