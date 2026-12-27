# Backport von NixOS/nixpkgs#607160, #607248 und #607165.
# Entfernen, sobald der nixpkgs-Lock alle drei enthält.
final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pyfinal: pyprev: {
      hid-parser = pyprev.hid-parser.overridePythonAttrs {
        postPatch = ''
          substituteInPlace pyproject.toml \
            --replace-fail "'flit_core >=3.2,<4'" "'flit_core'"
        '';
      };
    })
  ];
  npm-lockfile-fix = prev.npm-lockfile-fix.overridePythonAttrs {
    postPatch = ''
      substituteInPlace setup.py \
        --replace-fail 'version="0.1.0"' 'version="0.1.1"'
    '';
  };
  ranger = prev.ranger.overridePythonAttrs { pname = "ranger-fm"; };
}
