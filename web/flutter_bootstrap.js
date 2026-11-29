{{flutter_js}}
{{flutter_build_config}}

// A release-specific entrypoint URL bypasses older cached application code.
const kiranaRelease = '__KIRANA_RELEASE__';
for (const build of _flutter.buildConfig.builds) {
  if (build.mainJsPath) {
    build.mainJsPath += `?v=${kiranaRelease}`;
  }
}
_flutter.loader.load();
