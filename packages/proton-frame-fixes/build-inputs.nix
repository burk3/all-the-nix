{
  callPackage,
  fetchurl,
  fetchFromGitHub,
  rustPlatform,
}:

let
  gstCrates = rustPlatform.fetchCargoVendor {
    name = "proton-gst-plugins-rs";
    src = "${callPackage ./source.nix { }}/gst-plugins-rs";
    hash = "sha256-Z4WjF0O1JvbjAirNHJadKsLpYnt5sQDMBx6psvbeCh4=";
  };

  gecko = arch: hash: fetchurl {
    url = "https://dl.winehq.org/wine/wine-gecko/2.47.4/wine-gecko-2.47.4-${arch}.tar.xz";
    inherit hash;
  };
  gecko32 = gecko "x86" "sha256-LPyNXJSGAuIe/4p4YT4YJvLQM9+WcsrOh/7VboMQr7Y=";
  gecko64 = gecko "x86_64" "sha256-/Yj8flN9BY16ir8MHryQxXSJKkZt6GcGom0lRxCoKBQ=";
  mono = fetchurl {
    url = "https://github.com/madewokherd/wine-mono/releases/download/wine-mono-11.3.0/wine-mono-11.3.0-arm64.tar.xz";
    hash = "sha256-Iny+75Q8cdm7y9nQDqAm3svE7Pt1g0bxPSo0p/2Oz88=";
  };
  xalia = fetchurl {
    url = "https://github.com/madewokherd/xalia/releases/download/xalia-0.5.1/xalia-0.5.1-net48-arm64-mono.zip";
    hash = "sha256-UDLNW9AXDQTuxeOoVtTnxmXev4B43jk1wFQ7XH6cows=";
  };
  onnx = fetchurl {
    url = "https://proton-archive.steamos.cloud/download/onnx/onnxruntime-linux-aarch64-1.14.1.tgz";
    hash = "sha256-IJZeBdLaag5qzt2orKGo91w/TLHXkyQDqZd7dTsbISA=";
  };
  fmt = fetchurl {
    url = "https://github.com/fmtlib/fmt/archive/refs/tags/10.0.0.zip";
    hash = "sha256-W/TVNYMB/fO9EAwBudTB+7IJHcImf7T6bXzVIrPkcXk=";
  };
  spdlog = fetchurl {
    url = "https://github.com/gabime/spdlog/archive/refs/tags/v1.12.0.zip";
    hash = "sha256-YXS/iIUodCKmxqAxLrijDo0ivPzufEim0C0YNdd2kjI=";
  };
  # espeak-ng's CMake feature probe fetches sonic even with USE_LIBSONIC off.
  sonic = fetchFromGitHub {
    owner = "waywardgeek";
    repo = "sonic";
    rev = "fbf75c3d6d846bad3bb3d456cbc5d07d9fd8c104";
    hash = "sha256-LvwfVBT+y2Q+P5huE2X+Xlsx3WBOae0JCZsY2Lgr+bA=";
  };
  espeak = fetchurl {
    url = "https://github.com/rhasspy/espeak-ng/archive/0f65aa301e0d6bae5e172cc74197d32a6182200f.zip";
    hash = "sha256-FQ/JVZJqCEp36+JcnoKHveLioXu/myOiXBR7VWg3lJ8=";
  };
in
{
  prepare = ''
    # The release Makefile normally downloads these files into the checkout.
    mkdir -p "$protonSrc/contrib"
    ln -s ${gecko32} "$protonSrc/contrib/wine-gecko-2.47.4-x86.tar.xz"
    ln -s ${gecko64} "$protonSrc/contrib/wine-gecko-2.47.4-x86_64.tar.xz"
    ln -s ${mono} "$protonSrc/contrib/wine-mono-11.3.0-arm64.tar.xz"
    ln -s ${xalia} "$protonSrc/contrib/xalia-0.5.1-net48-arm64-mono.zip"

    substituteInPlace "$protonSrc/Makefile.in" \
      --replace-fail 'https://proton-archive.steamos.cloud/download/onnx/onnxruntime-linux-aarch64-1.14.1.tgz' 'file://${onnx}'
    substituteInPlace "$protonSrc/piper-phonemize/CMakeLists.txt" \
      --replace-fail '-DUSE_LIBSONIC:BOOL=OFF' '-DUSE_LIBSONIC:BOOL=OFF -DFETCHCONTENT_SOURCE_DIR_SONIC-GIT=${sonic}' \
      --replace-fail '${espeak.url}' '${espeak}'
    substituteInPlace "$protonSrc/piper/CMakeLists.txt" \
      --replace-fail 'https://github.com/fmtlib/fmt/archive/refs/tags/''${FMT_VERSION}.zip' '${fmt}' \
      --replace-fail 'https://github.com/gabime/spdlog/archive/refs/tags/v''${SPDLOG_VERSION}.zip' '${spdlog}'

    # Cargo is invoked in a component build directory below this directory.
    mkdir -p "$protonBuild/.cargo"
    substitute ${gstCrates}/.cargo/config.toml "$protonBuild/.cargo/config.toml" \
      --subst-var-by vendor '${gstCrates}'
    printf '\n[net]\noffline = true\n' >> "$protonBuild/.cargo/config.toml"
  '';
}
