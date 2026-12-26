{
  inputs,
  lib,
  fetchFromGitHub,
}:
let
  # b13489 added the muse-glimmer-1.5 multimodal projector (llama.cpp#35153).
  version = "13489";
  commit = "b4db4eb";
  backend = inputs.nix-amd-ai.packages.x86_64-linux.llama-cpp-vulkan;
  unwrapped = backend.unwrapped.overrideAttrs (old: {
    inherit version;
    src = fetchFromGitHub {
      owner = "ggml-org";
      repo = "llama.cpp";
      tag = "b${version}";
      hash = "sha256-+7LW7yrRtrwTX4lB+OBYvILdVK9lTxnYIAXbPxFgIZk=";
    };
    # The source tarball has no Git metadata. Use the pin for --version and /props.
    cmakeFlags =
      builtins.filter (
        flag: !(lib.hasPrefix "-DLLAMA_BUILD_NUMBER:" flag || lib.hasPrefix "-DLLAMA_BUILD_COMMIT:" flag)
      ) old.cmakeFlags
      ++ [
        (lib.cmakeFeature "LLAMA_BUILD_NUMBER" version)
        (lib.cmakeFeature "LLAMA_BUILD_COMMIT" commit)
      ];
  });
in
# Keep nix-amd-ai's matched RADV driver and Vulkan loader settings.
backend.overrideAttrs (old: {
  pname = "llama-cpp-muse-glimmer-1_5";
  inherit version;
  paths = [ unwrapped ];
  passthru = old.passthru // {
    inherit unwrapped;
    inherit (unwrapped) src dev;
  };
  meta = old.meta // {
    platforms = [ "x86_64-linux" ];
  };
})
