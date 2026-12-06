{ callPackage, stdenvNoCC }:

let
  compiled = callPackage ./compiled.nix { };
  sdk = callPackage ./sdk.nix { winePrefix = true; };
  toolSubdir = "share/steam/compatibilitytools.d/proton-frame-fixes";
in
stdenvNoCC.mkDerivation (finalAttrs: {
  inherit (compiled) pname version meta;
  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;
  disallowedReferences = [ compiled sdk compiled.src ];

  installPhase = ''
    runHook preInstall
    # Generate Valve's template beside the compiled DLLs so default_pfx.py
    # writes links relative to the final tool layout.
    tool="$NIX_BUILD_TOP/proton"
    cp -a "${compiled.steamcompattool}" "$tool"
    template="$tool/files/share/default_pfx_arm64"
    chmod u+w "$tool" "$tool/files/share" "$template"
    mv "$template" "$NIX_BUILD_TOP/compile-time-prefix"
    ${sdk}/bin/proton-sdk-run env USER=steamuser \
      WINESERVER="$tool/files/bin-arm64/wineserver" \
      python3 ${compiled.src}/default_pfx.py "$template" "$tool/files" 1
    for dll in ntdll.dll kernel32.dll d3d8.dll cmd.exe; do
      test -s "$template/drive_c/windows/syswow64/$dll"
    done

    mkdir -p "$out/share/steam/compatibilitytools.d"
    cp -a "$tool" "$out/${toolSubdir}"
    mv "$tool" "$NIX_BUILD_TOP/staged-tool"
    runHook postInstall
  '';

  passthru.steamcompattool = "${finalAttrs.finalPackage}/${toolSubdir}";
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    ${sdk}/bin/proton-sdk-run /bin/bash ${./check-prefix.sh} "$out/${toolSubdir}"
    runHook postInstallCheck
  '';
})
