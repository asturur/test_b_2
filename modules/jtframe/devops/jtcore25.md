# DE25 Quartus 25 build image

The amd64 image uses the JTFRAME tools base and Quartus Prime Pro 25.3.1,
build 100, patch 1.02, with Agilex 5 device support. Use the same version
and patch when rebuilding it. The file list is relative to the 25.3.1
installation directory. It comes from traced DE25 builds and includes the
symlink aliases, command launchers and board device model files needed by
the build tools. Keep the listed Python source files alongside cached
bytecode. Python can check that the source exists without opening it,
so a file-open trace can miss that dependency.

## Rebuild locally

Place the patched Linux installation under `$QUARTUS_INSTALL/25.3.1`, then
run the existing Docker build script from the checkout.

```bash
QUARTUS_INSTALL=/path/to/altera modules/jtframe/devops/build-dockers.sh --jtcore25
```

The build script packs the listed files and passes the archive to
`jtcore25.df` as the `altera` build context. Docker extracts the archive into
the image and checks the Quartus version. The default local tag is
`andreabogazzi/jtcore25:latest`. The same build command with `--push` publishes
that tag to Docker Hub.

If the full installation is already in a running Docker container, copy
the listed entries to a host staging directory first. Preserve symlinks.

```bash
stage=$(mktemp -d)
mkdir -p "$stage/25.3.1"
docker exec -i quartus25-fixed tar -C /opt/altera/25.3.1 --no-recursion -cf - -T - < modules/jtframe/devops/jtcore25-files.txt | tar -C "$stage/25.3.1" -xf -
QUARTUS_INSTALL="$stage" modules/jtframe/devops/build-dockers.sh --jtcore25
```

## License server

Use a floating license with Agilex 5 entitlement on its licensed Linux
host. Keep the signed license file on that host. In its SERVER entry,
configure the server name and a fixed port such as 27000. In the VENDOR
entry, set the path to `alterad` and a fixed port such as 27001. Preserve
the issued host ID and signed feature lines. Allow the runner to reach
both ports on the private network. [Altera license server setup](https://docs.altera.com/r/docs/683472/25.3/altera-fpga-software-installation-and-licensing/setting-up-a-license-file-in-the-license-server)

On the license host, start and check the daemon using the paths from the
server installation.

```bash
/opt/altera/25.3.1/qcore/linux64/lmgrd -c /srv/flexlm/quartus.dat -l /var/log/quartus-flexlm.log
/opt/altera/25.3.1/qcore/linux64/lmutil lmstat -c 27000@127.0.0.1
```

On an amd64 cloud runner, set `LM_LICENSE_FILE` to the reachable server in
`port@hostname` form, then pass the variable into Docker. For a local test
with a daemon already running inside `quartus25-fixed`, use
`--network container:quartus25-fixed` and `LM_LICENSE_FILE=27000@127.0.0.1`.
[Altera client configuration](https://docs.altera.com/r/docs/683472/25.3/altera-fpga-software-installation-and-licensing/specifying-a-network-license-server-in-the-quartus-prime-software)

### License server in the build container

Stop any server already using the license before starting the container.
Use the configured floating license file with a fixed port on its `SERVER`
line. Set `QUARTUS_LICENSE_HOST` to the server name from that line and
`QUARTUS_LICENSE_MAC` to the issued NIC ID in colon-separated MAC format.
With a read-only mount at `/run/secrets/altera-license.dat`, the image starts
`lmgrd`, waits for `alterad` to report `UP`, and sets `LM_LICENSE_FILE` to the
local server before running `xjtcore.sh`. The server stops when the build exits.

`compile-custom.yaml` writes the optional `ALTERA_LICENSE` secret to a
temporary file for DE25 and mounts it at the same path. It reads the hostname
and NIC ID from the `SERVER` line and uses bridge networking to assign the
MAC. The workflow reads the FDCD QDB and its expected HPS I/O hash from the
DE25 target directory and downloads the Terasic Rev. B sources. It verifies
the QDB and Terasic archive SHA-256 digests and mounts the board inputs
read-only. A GitHub-hosted license checkout still needs verification.

## Run a core build

Use the usual `xjtcore.sh` entry point from the repository root. Mount the
DE25 HPS board inputs and reference GHRD using the target setup. The license
file and board inputs live outside the compiler image.
[DE25 target setup](../target/de25/README.md)

```bash
export LM_LICENSE_FILE=27000@quartus-license.example.internal
export JTFRAME_SEED_TRIALS=1
export DE25_PLATFORM_DIR=/absolute/path/to/platform-inputs
export DE25_GHRD_DIR=/absolute/path/to/terasic-ghrd
docker run --rm --platform linux/amd64 --network host -e LM_LICENSE_FILE -e BETAKEY -e JTFRAME_SEED_TRIALS -e DE25_PLATFORM_INPUTS=/de25/platform -e DE25_GHRD=/de25/ghrd -e DE25_EXPECTED_HPS_IO_HASH_FILE=/de25/platform/menu_v2.rbf.hps-io-hash -v "$(pwd):/jtcores" -v "$DE25_PLATFORM_DIR:/de25/platform:ro" -v "$DE25_GHRD_DIR:/de25/ghrd:ro" andreabogazzi/jtcore25:latest /jtcores/modules/jtframe/devops/xjtcore.sh gng de25
```

For an in-container server, set `ALTERA_LICENSE_FILE` to the absolute path
to the configured license. Use the same board inputs as above. The Kicker
test on Docker Desktop with Rosetta used this command.

```bash
docker run --rm --platform linux/amd64 --network bridge --hostname "$QUARTUS_LICENSE_HOST" --mac-address "$QUARTUS_LICENSE_MAC" --mount "type=bind,src=$ALTERA_LICENSE_FILE,dst=/run/secrets/altera-license.dat,readonly" -e LD_PRELOAD=/lib/x86_64-linux-gnu/libudev.so.1 -e BETAKEY -e JTFRAME_SEED_TRIALS -e DE25_PLATFORM_INPUTS=/de25/platform -e DE25_GHRD=/de25/ghrd -e DE25_EXPECTED_HPS_IO_HASH_FILE=/de25/platform/menu_v2.rbf.hps-io-hash -v "$(pwd):/jtcores" -v "$DE25_PLATFORM_DIR:/de25/platform:ro" -v "$DE25_GHRD_DIR:/de25/ghrd:ro" andreabogazzi/jtcore25:latest /jtcores/modules/jtframe/devops/xjtcore.sh kicker de25
```
