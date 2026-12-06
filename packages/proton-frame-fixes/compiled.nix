{
  lib,
  stdenvNoCC,
  callPackage,
  fetchurl,
  python3,
}:

let
  sdk = callPackage ./sdk.nix { };
  auxiliary = callPackage ./build-inputs.nix { };
  toolSubdir = "share/steam/compatibilitytools.d/proton-frame-fixes";
  # Commit timestamp of experimental-11.0-20261203b. Proton derives distinct
  # PE timestamps for the Wine, DXVK, and vkd3d-proton DLLs from this value.
  epoch = "1796320306";
  winePatch = fetchurl {
    url = "https://raw.githubusercontent.com/jareqpl/steam-frame-fixes/e6e9bd2be71d6cbef7f0ca9808967b71dbf06be9/patches/wine/0001-ntdll-arm64-fixed-address-syscall-dispatcher.patch";
    hash = "sha256-m4tx1ajy8Xg0cqLSk/moe8R2kLhp6n4f3iZq/iL7tQs=";
  };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "proton-frame-fixes";
  version = "experimental-11.0-20261203b";
  src = callPackage ./source.nix { };

  # The fixed-output source contains the pinned submodules with no .git
  # databases. Supply the release and submodule versions used in the redist.
  dontUpdateAutotoolsGnuConfigScripts = true;
  patches = [ ./pinned-versions.patch ];
  postPatch = ''
    patch -d wine -p1 --fuzz=0 < ${winePatch}
    substituteInPlace make/rules-meson.mk \
      --replace-fail 'ninja -C' 'ninja -j$$(J) -C'
  '';

  configurePhase = ''
    runHook preConfigure
    protonSrc=$PWD
    protonBuild="$NIX_BUILD_TOP/proton-build"
    mkdir -p "$protonBuild"
    ${auxiliary.prepare}

    # configure.sh writes this small Makefile after probing Docker. The
    # Nix builder already provides the release's Steam Runtime SDK.
    cat > "$protonBuild/Makefile" <<EOF
    SRCDIR := $protonSrc
    BUILD_NAME := Proton Experimental ARM64 (Frame fixes)
    INTERNAL_TOOL_NAME := proton_frame_fixes
    TARGET_ARCH := arm64
    CONTAINER := 1
    BASE_SOURCE_DATE_EPOCH := ${epoch}
    # Let each component use the build cores without running several Ninja
    # and Cargo processes with independent job pools at once.
    .NOTPARALLEL:
    include \$(SRCDIR)/Makefile.in
    EOF
    runHook postConfigure
  '';

  buildPhase = ''
    runHook preBuild
    cd "$protonBuild"
    # Several independent C++/LLVM compiles can exhaust the ARM builder.
    jobs=$NIX_BUILD_CORES
    if (( jobs == 0 || jobs > 6 )); then jobs=6; fi
    ${sdk}/bin/proton-sdk-run /usr/bin/env \
      USER=steamuser CCACHE_DISABLE=1 CARGO_NET_OFFLINE=true \
      SOURCE_DATE_EPOCH=${epoch} \
      make -j"$jobs" J="$jobs" redist
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/${toolSubdir}"
    cp -a "$protonBuild/redist/." "$out/${toolSubdir}/"
    runHook postInstall
  '';

  # UMU executes these ELF/PE binaries and the Proton script inside the
  # matching Steam runtime.
  dontFixup = true;
  passthru.steamcompattool = "${finalAttrs.finalPackage}/${toolSubdir}";

  doInstallCheck = true;
  nativeInstallCheckInputs = [ python3 ];
  installCheckPhase = ''
    runHook preInstallCheck
    cd "$out/${toolSubdir}"
    test -x proton
    test -x files/bin-arm64/wine
    test -x files/bin-arm64/wineserver
    cmp toolmanifest.vdf "$protonSrc/toolmanifest_arm64.vdf"
    grep -Fq '"require_tool_appid" "4185400"' toolmanifest.vdf
    grep -Fqx '${epoch} ${finalAttrs.version}' version
    # Check the release author's signature in the installed ARM64 thunks.
    python3 - <<'PY'
    from pathlib import Path

    dll = Path("files/lib/wine/aarch64-windows/ntdll.dll")
    count = dll.read_bytes().count((0x7ffe1000).to_bytes(8, "little"))
    print(f"ARM64 ntdll dispatcher references: {count}")
    if count < 100:
        raise SystemExit("Wine dispatcher patch missing from the built ntdll")
    PY
    # The installed tool tree is read-only. These conditions skip all three
    # first-run operations that would otherwise try to take its dist.lock.
    test ! -e dist
    test ! -e steampipe_fixups.json
    test -s files/share/default_pfx_arm64/system.reg
    test -s files/share/default_pfx_arm64/drive_c/windows/system32/ntdll.dll
    runHook postInstallCheck
  '';

  meta = {
    description = "Proton Experimental ARM64 with Steam Frame Wine fixes for WoW Forever";
    homepage = "https://github.com/jareqpl/steam-frame-fixes";
    platforms = [ "aarch64-linux" ];
  };
})
