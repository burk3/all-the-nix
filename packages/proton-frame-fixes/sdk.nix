# Valve's ARM64 SDK contains both native build tools and LLVM-MinGW cross
# compilers for Proton's Windows components.
{
  bubblewrap,
  coreutils,
  crane,
  dockerTools,
  lib,
  libarchive,
  runCommand,
  writeShellApplication,
  winePrefix ? false,
}:
let
  image = dockerTools.pullImage {
    imageName = "registry.gitlab.steamos.cloud/proton/steamrt4/sdk/arm64-llvm";
    imageDigest = "sha256:3a8199ffdd54c51f47e1b0d059e6fe583745214043f1f8c2e2e18377e72a3776";
    finalImageTag = "4.0.20260714.251823-0";
    hash = "sha256-WGP57his+4e9F6FRLfcAeVOwKkw2DkOAS3jJQDTGTTI=";
  };

  rootfs = runCommand "proton-steamrt4-arm64-llvm-rootfs" {
    nativeBuildInputs = [ crane libarchive ];
    LC_ALL = "C.UTF-8";
  } (''
    mkdir -p "$out"
    # Apply the OCI layers in order. SDK build tools run unprivileged; avoid
    # restoring setuid modes and filesystem capabilities from the image.
    crane export - - < "${image}" | bsdtar -xf - -C "$out" \
      --no-same-owner --no-same-permissions --no-acls --no-xattrs
    # Container engines normally provide these mountpoints at run time.
    mkdir -p "$out"/{build,dev,proc,tmp,nix/store}
  '' + lib.optionalString winePrefix ''
    # Wineboot reads this to create CentralProcessor\0. FEX queries that
    # registry key when starting the 32-bit rundll32 for Wow64Install.
    mkdir -p "$out/sys/devices/system/cpu"
    echo 0 > "$out/sys/devices/system/cpu/online"
  '');
in
writeShellApplication {
  name = "proton-sdk-run";
  runtimeInputs = [ bubblewrap coreutils ];
  text = ''
    # Run from the build tree. Only declared Nix inputs and the current build
    # directory are shared with the SDK.
    : "''${NIX_BUILD_TOP:?proton-sdk-run requires a Nix build directory}"
    case "$PWD/" in
      "$NIX_BUILD_TOP/"*) ;;
      *) echo "Run proton-sdk-run from $NIX_BUILD_TOP or a subdirectory" >&2; exit 1 ;;
    esac
    mkdir -p "$NIX_BUILD_TOP/sdk-home"
    exec bwrap --die-with-parent --clearenv \
      --ro-bind ${rootfs} / \
      --ro-bind /nix/store /nix/store \
      --tmpfs /build --tmpfs /tmp --bind "$NIX_BUILD_TOP" "$NIX_BUILD_TOP" \
      --proc /proc --dev /dev --chdir "$PWD" \
      --setenv HOME "$NIX_BUILD_TOP/sdk-home" \
      --setenv NIX_BUILD_TOP "$NIX_BUILD_TOP" \
      --setenv PATH /usr/lib/ccache:/opt/llvm-mingw/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
      --setenv LC_ALL C.UTF-8 \
      --setenv SOURCE_DATE_EPOCH "''${SOURCE_DATE_EPOCH:-1}" \
      -- "$@"
  '';
}
