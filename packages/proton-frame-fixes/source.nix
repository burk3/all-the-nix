{ fetchgit }:

# Valve's experimental-11.0-20261203b release. The recursive checkout includes
# the Wine, FEX, DXVK and vkd3d-proton revisions selected by Valve.
fetchgit {
  url = "https://github.com/ValveSoftware/Proton.git";
  rev = "9b2d233cff80aa4070bcd0b75eb784bee7d691e4";
  fetchSubmodules = true;
  hash = "sha256-GONYOiXL2YN1UFhjt/v5B7vbIJ9o0vEYp8PoltJuyiY=";
}
